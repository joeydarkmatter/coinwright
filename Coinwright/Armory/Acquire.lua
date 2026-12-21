--[[
  Coinwright - Getting your missing gear (gear module part 2)

  For every slot where the best item for your level isn't on you yet:
    - every way to get it: quest, dungeon boss, named monster, vendor,
      Auction House, crafting it yourself, or an alt on your roster
    - ranked by total cost: gold plus your time, counted as gold at the rate
      you make it (cheapest and fastest first)
    - "Get it" puts steps in the guide's arrow (after checking the quests
      that must come first), "Later" asks again next level, "Never" stops
      asking about that item

  Saved per character:
    rec.gearPlan[itemID]  = { kind, slot, name, at = time, option = {...} }
    rec.gearNever[itemID] = true
    rec.gearLater[itemID] = level when you said "Later"
  Saved for all characters:
    ns.db.wishes = { { id, item, name, from (key), fromName, crafter (key), state, at } }
      state: "open" -> "made" -> "sent"
]]

local _, ns = ...

local Acquire = {}
ns.Acquire = Acquire

local function Money(c) return ns.FormatMoney(math.floor(c or 0)) end

---------------------------------------------------------------------------
-- What you have
---------------------------------------------------------------------------
function Acquire.Have(id)
    if not id then return false end
    if IsEquippedItem then
        local ok, worn = pcall(IsEquippedItem, id)
        if ok and worn then return true end
    end
    local count = C_Item and C_Item.GetItemCount or GetItemCount
    if count then
        local ok, n = pcall(count, id, true)
        if ok and n and n > 0 then return true end
    end
    return false
end

local function GetMoneyNow() return GetMoney and GetMoney() or 0 end

---------------------------------------------------------------------------
-- Time is gold: what a minute of your time is worth
---------------------------------------------------------------------------
-- About what a character makes per minute at a level by questing and
-- selling what drops (6: ~28s an hour, 30: ~5g, 60: ~22g). Used only to
-- compare "buy now" with "spend time getting it".
function Acquire.GoldPerMinute(rec)
    local level = (rec and rec.level) or 1
    return level * level * 10 + 100
end

local function TravelMinutes(place)
    if not place then return 5 end
    local d, same = ns.Places.Measure(place)
    if same == false then return 15 end -- another continent: boat or zeppelin
    if not d then return 5 end
    return d / 7 / 60 -- running speed, about 7 yards a second
end

---------------------------------------------------------------------------
-- Quests that must come first
---------------------------------------------------------------------------
local function QuestById(id) return ns.Quests and ns.Quests.byId and ns.Quests.byId[id] end

-- The first quest of the chain you still have to do, or the quest itself.
-- Returns quest, number of quests before it, why (if it can't be done yet).
function Acquire.ChainStart(q, rec, depth)
    depth = depth or 0
    if not q or depth > 8 then return q, 0 end
    local Q = ns.Quests
    local before = {}
    for _, id in ipairs(q.preSingle or {}) do
        if Q.IsDone(id) then before = nil break end
        before[#before + 1] = id
    end
    local group = {}
    for _, id in ipairs(q.preGroup or {}) do
        if not Q.IsDone(id) then group[#group + 1] = id end
    end
    local need = group[1] or (before and before[1])
    if need then
        local pre = QuestById(need)
        if pre then
            local first, n, why = Acquire.ChainStart(pre, rec, depth + 1)
            return first, n + 1, why
        end
        return q, 0, "needs a quest Coinwright can't find"
    end
    if (q.req or 1) > (rec.level or 1) then return q, 0, string.format("from level %d", q.req) end
    return q, 0
end

---------------------------------------------------------------------------
-- Every way to get one item
---------------------------------------------------------------------------
local function OwnRecipe(rec, id)
    for skillLine, book in pairs(rec.recipes or {}) do
        for recipeID, r in pairs(book) do
            if r.o == id then return recipeID, r, skillLine end
        end
    end
end

-- Materials for one craft: short list and what buying them costs.
function Acquire.Mats(recipe, bags)
    bags = bags or ns.Items.ReadBags()
    local bank = ns.Items.GetBank()
    local out, cost, unknown = {}, 0, false
    for itemID, per in pairs(recipe.r or {}) do
        local have = (bags[itemID] or 0) + (bank[itemID] or 0)
        local short = math.max(0, per - have)
        local unit = ns.Prices.GetCost(itemID)
        if short > 0 then
            if unit then cost = cost + unit * short else unknown = true end
        end
        out[#out + 1] = { itemID = itemID, name = ns.Items.GetName(itemID), need = per, have = have, short = short, unit = unit }
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out, cost, unknown
end

-- A "named" drop that really comes from ordinary monsters (several kinds, or
-- one kind with many spawn points, not rare or elite): a world drop.
function Acquire.CommonDrop(entry)
    if not entry or entry.rank == nil then return false end -- saved before 1.6: can't tell
    if (entry.droppers or 1) > 1 then return true end
    return (entry.rank or 0) == 0 and (entry.spawnCount or 0) > 2
end

---------------------------------------------------------------------------
-- Training first: a weapon you can't use yet (Joey: the gun)
---------------------------------------------------------------------------
-- nil when you can use it; else { skill, from (level), place (weapon
-- master), never = true when your class can never use it }.
function Acquire.Training(id, rec)
    rec = rec or ns.Character.GetCurrent()
    local info = ns.Gear and ns.Gear.Info and ns.Gear.Info(id)
    if not info or info.classID ~= 2 then return nil end
    local status, from, skill = ns.Gear.WeaponSkill(info.subclassID, rec)
    if status == "known" then return nil end
    if status == "never" then return { skill = skill or "that weapon type", never = true } end
    return { skill = skill, sub = info.subclassID, from = from, place = ns.Gear.WeaponMaster(info.subclassID, rec) }
end

function Acquire.TrainingText(t)
    if not t then return "" end
    if t.never then return string.format("Your class can't learn %s.", t.skill) end
    local who = t.place and string.format("%s in %s", t.place.name or "a weapon master", ns.Places.MapName(t.place.map) or "?")
        or "a weapon master (Coinwright doesn't know where yet)"
    return string.format("First train %s at %s%s.", t.skill, who, t.from and t.from > 1 and string.format(", from level %d", t.from) or "")
end

-- Where to farm a random world drop: monsters around the item's level that
-- you can fight now, in a zone you'd go to (not another race's starting zone).
-- { map, x, y, name, loop, lo, hi } or nil.
function Acquire.WorldDropSpot(info, rec)
    rec = rec or ns.Character.GetCurrent()
    if not ns.Places.MobSpot then return nil end
    local ilvl = tonumber(info.itemLevel) or tonumber(info.reqLevel) or 0
    if ilvl <= 0 then return nil end
    local lo = math.max(2, ilvl - 3) -- level 1 is critters and props
    local hi = math.min(ilvl + 3, (rec.level or 1) + 2)
    if hi < lo then return nil end
    local Z = ns.ZoneData
    local okMap = function(map)
        -- not the animals and guards of a capital city
        if Z and Z.cities and Z.cities[ns.Places.MapName(map) or ""] then return false end
        local at = ns.BiS and ns.BiS.PlaceLevel and ns.BiS.PlaceLevel(rec, map, 1)
        return at ~= nil and at <= (rec.level or 1) + 2
    end
    local spot = ns.Places.MobSpot(lo, hi, rec, okMap)
    if not spot then return nil end
    spot.lo, spot.hi = math.max(lo, spot.min or lo), math.min(hi, spot.max or hi)
    if spot.hi < spot.lo then spot.lo, spot.hi = spot.min or lo, spot.max or hi end
    return spot
end

-- { { kind, text, cost (copper), minutes, total, place, ... }, ... } cheapest first.
function Acquire.Options(id, rec, entry)
    rec = rec or ns.Character.GetCurrent()
    local out = {}
    local gpm = Acquire.GoldPerMinute(rec)
    local function Add(o)
        o.total = (o.cost or 0) + (o.minutes or 0) * gpm
        out[#out + 1] = o
    end
    local name = entry and entry.name or ns.Items.GetName(id)
    local watched = false
    local function AddSource(entry)
    local kind = entry and entry.kind
    if kind == "quest" or kind == "dungeon quest" then
        local q = QuestById(entry.quest)
        local first, before, why = Acquire.ChainStart(q, rec)
        local giver = first and ns.Quests.Givers(first, rec) or {}
        local place = giver[1]
        -- a chain the arrow can't lead you through (a missing quest, or one
        -- that starts from an item you'd have to find) is no real option
        if not place or (why and not why:find("^from level")) then
            first = nil
        end
        local minutes = 12 + before * 10 + TravelMinutes(place) + (kind == "dungeon quest" and 50 or 0) + (why and 30 or 0)
        if first then Add({ kind = "quest", quest = entry.quest, first = first and first.id, before = before, blocked = why,
            place = place, cost = 0, minutes = minutes,
            text = string.format("Quest %s%s", q and q.name or "?",
                before > 0 and string.format(" (%d quest%s before it, starting with %s)", before, before == 1 and "" or "s", first.name or "?") or "")
                .. (why and (" - " .. why) or "") }) end
    elseif kind == "dungeon" then
        local entrance = ns.Quests.dungeonEntrances and ns.Quests.dungeonEntrances[entry.dungeon]
        local place = entrance and entrance[1]
        Add({ kind = "dungeon", dungeon = entry.dungeon, npc = entry.npc, place = place, cost = 0,
            minutes = 50 + TravelMinutes(place), group = true,
            text = string.format("Run %s: %s (needs a group; it doesn't always drop)", entry.dungeon or "the dungeon", entry.where or "") })
    elseif kind == "named" and Acquire.CommonDrop(entry) then
        -- drops from ordinary monsters all over: a world drop. The Auction
        -- House comes first; farming them is there too, as an honest option.
        local who = entry.where and entry.where:match("drops from (.-) in ") or "monsters"
        if not ns.Prices.GetAuction(id) and not watched then
            watched = true
            Add({ kind = "auction", watch = true, cost = 0, priceUnknown = true, minutes = 3,
                text = string.format("World drop (from %s and other monsters, rarely). Coinwright watches the Auction House for it", who) })
        end
        local place = entry.map and { map = entry.map, x = entry.x, y = entry.y, name = who }
        Add({ kind = "named", npc = entry.npc, place = place, cost = 0, farm = true, minutes = 120 + TravelMinutes(place),
            text = string.format("Farm it: %s. It's a rare drop from ordinary monsters, so this can take hours", entry.where or "") })
    elseif kind == "named" then
        local place = entry.map and { map = entry.map, x = entry.x, y = entry.y, name = name }
        Add({ kind = "named", npc = entry.npc, place = place, cost = 0, minutes = 12 + TravelMinutes(place),
            text = string.format("Hunt: %s (it doesn't always drop)", entry.where or "") })
    elseif kind == "vendor" then
        local place = entry.map and { map = entry.map, x = entry.x, y = entry.y }
        local price = ns.Prices.GetVendorBuy(id)
        if not price then
            local sell = ns.Items.GetVendorSellPrice and ns.Items.GetVendorSellPrice(id)
            price = sell and sell * 4
        end
        Add({ kind = "vendor", npc = entry.npc, place = place, cost = price or 0, priceGuess = not ns.Prices.GetVendorBuy(id), priceUnknown = not price,
            minutes = 2 + TravelMinutes(place), text = entry.where or "a vendor" })
    end
    end
    -- the source the gear engine found, then every other one QuestieDB knows
    local seen = {}
    local function Key(e) return tostring(e.kind) .. ":" .. tostring(e.quest or e.npc or e.dungeon or "") end
    if entry and entry.kind and entry.kind ~= "auction" then seen[Key(entry)] = true; AddSource(entry) end
    for _, src in ipairs(ns.BiS and ns.BiS.AllSources and ns.BiS.AllSources(id, rec) or {}) do
        if not seen[Key(src)] then
            seen[Key(src)] = true
            src.name = name
            AddSource(src)
        end
    end
    -- the Auction House, when a scan has seen it
    local ah = ns.Prices.GetAuction(id)
    if ah then
        local place = ns.Places.Find("auction", rec)
        Add({ kind = "auction", place = place, cost = ah, minutes = 3 + TravelMinutes(place),
            text = string.format("Auction House, last seen for %s", Money(ah)) })
    end
    -- you can craft it
    local recipeID, recipe = OwnRecipe(rec, id)
    if recipe then
        local mats, cost, unknown = Acquire.Mats(recipe)
        local short = 0
        for _, m in ipairs(mats) do short = short + m.short end
        Add({ kind = "craft", recipe = recipeID, mats = mats, cost = 0, buyCost = cost, unknownPrice = unknown,
            minutes = 2 + short * 2,
            text = short == 0 and "Craft it yourself: you have the materials"
                or string.format("Craft it yourself: farm %d material%s (or buy them for about %s)", short, short == 1 and "" or "s", Money(cost)) })
    end
    -- an alt on your roster can craft it; or has the profession but not the recipe yet
    local who = ns.Recipes.WhoMakes(id)
    local altAdded = false
    for _, w in ipairs(who) do
        if w.learned and w.key ~= ns.currentKey then
            Add({ kind = "alt", crafter = w.key, crafterName = w.char, cost = 0, minutes = 20,
                text = string.format("Wish list for %s (%s): they craft it and mail it to you", w.char or "your alt", w.prof or "") })
            altAdded = true
            break
        end
    end
    if not altAdded and not recipe then
        for _, w in ipairs(who) do
            if not w.learned then
                local trainer = ns.Places.Find("prof:" .. (w.prof or ""), ns.db.characters[w.key] or rec)
                local trainerText = trainer and string.format("%s trainer: %s, %s", w.prof or "the", trainer.name or "?", ns.Places.MapName(trainer.map) or "?") or nil
                local source = w.source and w.source ~= "" and w.source or nil
                local me = w.key == ns.currentKey
                Add({ kind = "learn", crafter = w.key, crafterName = w.char, recipeName = w.recipe, prof = w.prof, source = source,
                    trainer = trainer, cost = 0, minutes = 25 + TravelMinutes(trainer),
                    text = string.format("Learn to craft it: %s %s %s but not this recipe (%s). %s%s",
                        me and "you" or (w.char or "your alt"), me and "know" or "knows", w.prof or "the profession", w.recipe or "?",
                        source and ("Where it comes from: " .. source .. ".") or (trainerText and (trainerText .. ". If the trainer doesn't teach it, it's a recipe you find or buy.") or "Coinwright doesn't know where it's taught yet."),
                        me and "" or " Then the wish list starts.") })
                break
            end
        end
    end
    -- a random world drop (no monster listed anywhere): farm monsters of its level
    local hasFarm = false
    for _, o in ipairs(out) do if o.farm or o.kind == "named" or o.kind == "dungeon" or o.kind == "quest" or o.kind == "vendor" then hasFarm = true end end
    local info = ns.Gear and ns.Gear.Info and ns.Gear.Info(id)
    if not hasFarm and #who == 0 and info and (info.quality or 0) >= 2 and (info.quality or 0) <= 3 and info.bindType ~= 1 then
        local spot = Acquire.WorldDropSpot(info, rec)
        if spot then
            local place = { map = spot.map, x = spot.x, y = spot.y, name = spot.name }
            Add({ kind = "named", farm = true, world = true, place = place, loop = spot.loop, mobMin = spot.lo, mobMax = spot.hi, cost = 0,
                minutes = 150 + TravelMinutes(place),
                text = string.format("Farm it: random drop from any level %d to %d monster. Nearest spot: %s, %s. It's random, so it can take hours",
                    spot.lo, spot.hi, spot.name or "monsters", ns.Places.MapName(spot.map) or "?") })
        end
    end
    -- a weapon you must train first: say so on every way, and count the trip
    local train = Acquire.Training(id, rec)
    if train and train.never then return {} end
    if train then
        local extra = 8 + TravelMinutes(train.place)
        for _, o in ipairs(out) do
            o.train = train
            o.minutes = (o.minutes or 0) + extra
            o.total = (o.cost or 0) + o.minutes * gpm
            o.text = (o.text or o.kind) .. ". " .. Acquire.TrainingText(train)
        end
    end
    table.sort(out, function(a, b) return a.total < b.total end)
    return out
end

-- One line comparing the options: "Buy for 2g (now) or quest (free, about 25 min)".
function Acquire.Compare(opts)
    local parts = {}
    for i = 1, math.min(3, #opts) do
        local o = opts[i]
        local cost = o.priceUnknown and "price not seen yet" or (o.cost or 0) > 0 and Money(o.cost) or "free"
        local time = (o.minutes or 0) < 4 and "now" or string.format("about %d min", math.floor(o.minutes + 0.5))
        local label = o.farm and "farm" or o.altItem and "other item" or ({ quest = "quest", dungeon = "dungeon", named = "hunt", vendor = "vendor", auction = "buy",
            craft = "craft", alt = "alt crafts it", learn = "learn the recipe" })[o.kind] or o.kind
        parts[#parts + 1] = string.format("%s (%s, %s)", label, cost, time)
    end
    return table.concat(parts, " or ")
end

---------------------------------------------------------------------------
-- Choosing
---------------------------------------------------------------------------
local function Plan(rec)
    rec.gearPlan = rec.gearPlan or {}
    rec.gearNever = rec.gearNever or {}
    rec.gearLater = rec.gearLater or {}
    return rec.gearPlan
end

function Acquire.Get(rec, id, slot, option, name)
    rec = rec or ns.Character.GetCurrent()
    if not rec or not option then return end
    -- a new way for an item that had a wish list: that wish list ends
    for n, w in ipairs(Acquire.Wishes()) do
        if w.item == id and w.from == ns.currentKey and Acquire.WishActive(w)
            and not ((option.kind == "alt" or option.kind == "learn") and option.crafter == w.crafter) then
            Acquire.Cancel(n)
        end
    end
    Plan(rec)[id] = { kind = option.kind, slot = slot, name = name or ns.Items.GetName(id), at = time(), option = {
        kind = option.kind, quest = option.quest, first = option.first, dungeon = option.dungeon, npc = option.npc,
        recipe = option.recipe, crafter = option.crafter, crafterName = option.crafterName, cost = option.cost, watch = option.watch, farm = option.farm,
        place = option.place and { map = option.place.map, x = option.place.x, y = option.place.y, name = option.place.name } or nil,
        loop = option.loop, world = option.world, mobMin = option.mobMin, mobMax = option.mobMax,
        recipeName = option.recipeName, prof = option.prof, source = option.source,
        text = option.text } }
    rec.gearLater[id], rec.gearNever[id] = nil, nil
    if option.kind == "alt" or (option.kind == "learn" and option.crafter ~= ns.currentKey) then
        local w = Acquire.Wish(rec, id, option)
        if option.kind == "learn" then w.learn, w.prof = option.recipeName or "the recipe", option.prof end
    end
    if option.kind == "quest" then
        rec.gearQuests = rec.gearQuests or {}
        rec.gearQuests[option.quest] = true
        if option.first then rec.gearQuests[option.first] = true end
    end
    ns.Fire("GEAR_PLAN_CHANGED")
    if ns.Guide and ns.Guide.Invalidate then ns.Guide.Invalidate() end
end

function Acquire.Later(rec, id) Plan(rec); rec.gearLater[id] = rec.level or 1; ns.Fire("GEAR_PLAN_CHANGED") end
function Acquire.Never(rec, id) Plan(rec); rec.gearNever[id] = true; rec.gearPlan[id] = nil; ns.Fire("GEAR_PLAN_CHANGED") end
function Acquire.Drop(rec, id) Plan(rec); rec.gearPlan[id] = nil; ns.Fire("GEAR_PLAN_CHANGED") end

-- Missing items to ask about now: not planned, not "never", not "later" this level.
function Acquire.ToAsk(rec)
    rec = rec or ns.Character.GetCurrent()
    local out = {}
    if not rec or not ns.BiS then return out end
    Plan(rec)
    local seen = {}
    for _, m in ipairs(ns.BiS.Missing(rec)) do
        local id = m.best and m.best.id
        if id and not seen[id] and not rec.gearPlan[id] and not rec.gearNever[id]
            and not (rec.gearLater[id] and rec.gearLater[id] >= (rec.level or 1)) and not Acquire.Have(id) then
            seen[id] = true
            local opts = Acquire.Options(id, rec, m.best)
            -- or a different item you can get without the Auction House
            local alt = m.alt
            if alt and alt.id and not rec.gearPlan[alt.id] and not rec.gearNever[alt.id] and not Acquire.Have(alt.id) then
                local pct = Acquire.AltPct(alt, id, rec)
                for _, o in ipairs(Acquire.Options(alt.id, rec, alt)) do
                    if o.kind ~= "auction" then
                        o.altItem = { id = alt.id, name = alt.name }
                        o.text = string.format("Or get %s instead%s: %s", alt.name or "another item", pct and (" (" .. pct .. ")") or "", o.text or o.kind)
                        opts[#opts + 1] = o
                    end
                end
            end
            if opts[1] then out[#out + 1] = { id = id, slot = m.slot, group = m.group, name = m.best.name, options = opts } end
        end
    end
    return out
end

-- "+11% better than what you wear" for the other item, when it can be measured.
function Acquire.AltPct(alt, id, rec)
    if not (ns.Gear and ns.Gear.Upgrade) then return nil end
    local pct = ns.Gear.Upgrade(alt.id, rec)
    local t = pct and ns.Gear.UpgradeText(pct)
    if not t then return nil end
    if t:sub(1, 1) == "+" then return t .. " on what you wear" end
    return t
end

-- Where to get a material: a place for the arrow, from Sources.
local function MatPlace(m, rec)
    if not (ns.Sources and ns.Sources.Find) then return nil end
    local function Knows(prof)
        for _, p in ipairs(rec.professions or {}) do if p.name == prof then return true end end
        return false
    end
    local ok, src = pcall(ns.Sources.Find, m.itemID, m.name, rec, Knows)
    if not ok or not src then return nil, nil end
    local spot = src.spots and src.spots[1]
    if spot then return { map = spot.map, x = spot.x, y = spot.y, name = m.name, source = "questie" }, src end
    if src.map then return { map = src.map, x = 0.5, y = 0.5, name = m.name, source = "guess" }, src end
    return nil, src
end

---------------------------------------------------------------------------
-- Steps for the arrow
---------------------------------------------------------------------------
local function Done(id, rec, p)
    return function()
        if Acquire.Have(id) then return true end
        local r = ns.Character.GetCurrent()
        return not (r and r.gearPlan and r.gearPlan[id])
    end
end

-- Not enough gold for it yet: farm until you have it.
local function FundsStep(rec, id, p, price)
    local prof, key = ns.GoldPlan and ns.GoldPlan.FarmProf(rec)
    local spot, tier = key and ns.Places.FarmSpot(key, prof.rank or 0, rec)
    local loop = spot and ns.Guide.FarmLoop(key, spot.map, tier)
    if loop and not loop[1] then loop = nil end
    local step = {
        id = "gearfunds:" .. id, kind = "gearfunds", gear = id, loop = loop, place = loop and loop[1] or nil, map = spot and spot.map, profKey = key,
        title = string.format("Gold for %s: %s more", p.name or "?", Money(price - GetMoneyNow())),
        what = string.format("%s costs about %s. You have %s.", p.name or "It", Money(price), Money(GetMoneyNow())),
        why = "You said yes to getting it. Once you have the gold, the arrow takes you to buy it.",
        how = key and string.format("Gather on the loop with %s and sell what you gather. Selling junk helps too.", key)
            or "Keep questing and sell what drops; Coinwright tells you when you have enough.",
        look = "",
        progress = function() return string.format("%s / %s", Money(GetMoneyNow()), Money(price)) end,
        done = function() return GetMoneyNow() >= price or Done(id, rec, p)() end,
    }
    step.tier = tier
    -- no known spots for the gathering: no arrow, the plain words instead
    if spot and not loop and ns.Guide.TRACKING and ns.Guide.TRACKING[key] then ns.Guide.NoArrow(step, key, spot.map, tier and tier.nodes) end
    return step
end

function Acquire.Steps(rec)
    rec = rec or ns.Character.GetCurrent()
    local steps = {}
    if not rec then return steps end
    local short = {} -- chosen buys you can't afford yet
    for id, p in pairs(Plan(rec)) do
        local o = p.option or {}
        local done = Done(id, rec, p)
        local train = Acquire.Training(id, rec)
        if train and not done() then
            -- training comes first; the item's own steps wait for it
            if not train.never and (rec.level or 1) >= (train.from or 1) then
                local sub = train.sub
                steps[#steps + 1] = {
                    id = "geartrain:" .. tostring(sub), kind = "geartrain", gear = id,
                    place = train.place and { map = train.place.map, x = train.place.x, y = train.place.y, name = train.place.name,
                        title = "Weapon Master", source = train.place.source } or nil,
                    title = string.format("Train %s at %s", train.skill, train.place and train.place.name or "a weapon master"),
                    what = string.format("Talk to %s and learn %s, so you can use %s.", train.place and train.place.name or "the weapon master", train.skill, p.name or "your new weapon"),
                    why = string.format("You chose to get %s. You can't use it until you know %s.", p.name or "it", train.skill),
                    how = "Right-click the weapon master, choose the skill and press Train. It costs a little silver.",
                    look = train.place and train.place.name or "",
                    progress = function() return "" end,
                    done = function() return ns.Gear.WeaponSkill(sub, ns.Character.GetCurrent()) == "known" or done() end,
                }
            end
        elseif not done() then
            local base = { id = "gear:" .. id, gear = id, title = "", what = "", why = string.format("The best %s for you right now. You chose to get it.", p.slot and ("item for slot " .. tostring(p.slot)) or "item"),
                how = "", look = p.name or "", progress = function() return "" end, done = done }
            if o.kind == "quest" then
                local q = QuestById(o.first or o.quest)
                local first, _, why = Acquire.ChainStart(q, rec)
                local inLog = ns.Quests.Log and select(1, ns.Quests.Log())[first and first.id or 0]
                if first and not why and not inLog and not ns.Quests.IsDone(first.id) then
                    local giver = ns.Quests.Givers(first, rec)[1]
                    if giver then
                        base.kind, base.place = "pickup", { map = giver.map, x = giver.x, y = giver.y, name = giver.name, title = "quest giver", source = giver.source or "questie" }
                        base.id = "gearq:" .. first.id
                        base.title = "Pick up: " .. (first.name or "quest")
                        base.what = string.format("Talk to %s and accept \"%s\". It leads to %s.", giver.name or "the quest giver", first.name or "?", p.name or "your gear")
                        base.how = "Right-click them, choose the quest (yellow !), then Accept. The guide does the rest of the quest."
                        local fid = first.id
                        base.done = function() return done() or ns.Quests.IsDone(fid) or (select(1, ns.Quests.Log())[fid] ~= nil) end
                        steps[#steps + 1] = base
                    end
                end
                -- once it's in your log, the leveling route leads you through it
            elseif o.kind == "dungeon" or o.kind == "named" or o.kind == "vendor" then
                if o.place then
                    base.place = { map = o.place.map, x = o.place.x, y = o.place.y, name = o.place.name or p.name, title = p.name, source = "questie" }
                end
                if o.kind == "dungeon" then
                    base.kind = "geardungeon"
                    base.title = string.format("Run %s for %s", o.dungeon or "the dungeon", p.name or "?")
                    base.what = o.text or ""
                    base.how = "Find a group (the Group Finder or a city's chat), go in and kill the boss. It doesn't drop every time."
                elseif o.kind == "named" then
                    base.kind = "gearhunt"
                    base.title = (o.farm and "Farm for " or "Hunt for ") .. (p.name or "?")
                    base.what = o.text or ""
                    base.how = "Kill it and loot it. It doesn't drop every time, and named monsters take a while to come back."
                    if o.world then
                        base.what = string.format("%s is a random drop from monsters of level %d to %d. Kill any of them here until it drops.",
                            p.name or "It", o.mobMin or 1, o.mobMax or 60)
                        base.how = "The arrow leads you around the camp. Any monster of the right level can drop it, so loot everything. Sell what you don't need."
                        if o.loop then base.loop = o.loop end
                    end
                else
                    local price = o.cost or 0
                    if price > GetMoneyNow() then
                        short[#short + 1] = { id = id, p = p, price = price }
                        base = {}
                    else
                        base.kind = "gearbuy"
                        base.title = "Buy " .. (p.name or "?")
                        base.what = o.text or ""
                        base.how = "Right-click the vendor and buy it."
                    end
                end
                if base.place or base.loop then steps[#steps + 1] = base end
            elseif o.kind == "auction" then
                local price = ns.Prices.GetAuction(id) or (not o.watch and o.cost) or nil
                if not price then
                    -- watching: no trip until a scan sees one ("Find my gear" still searches)
                elseif price > GetMoneyNow() then
                    short[#short + 1] = { id = id, p = p, price = price }
                else
                    local place = ns.Places.Find("auction", rec)
                    if place then
                        base.kind, base.place = "gearah", place
                        base.title = "Buy " .. (p.name or "?") .. " at the Auction House"
                        base.what = string.format("Open the Auction House and press \"Find my gear\". Last seen for %s.", Money(price))
                        base.how = "Coinwright searches for it and asks before buying each item, one click each."
                        steps[#steps + 1] = base
                    end
                end
            elseif o.kind == "craft" or (o.kind == "learn" and o.crafter == ns.currentKey and OwnRecipe(rec, id)) then
                local step = Acquire.CraftStep(rec, id, p)
                if step then steps[#steps + 1] = step end
            elseif o.kind == "learn" and o.crafter == ns.currentKey then
                local trainer = ns.Places.Find("prof:" .. (o.prof or ""), rec)
                if trainer then
                    base.kind, base.place = "gearlearn", trainer
                    base.id = "gearlearn:" .. id
                    base.title = string.format("Learn %s", o.recipeName or "the recipe")
                    base.what = string.format("Learn %s from %s, then open your %s window once so Coinwright sees it.", o.recipeName or "the recipe", trainer.name or "the trainer", o.prof or "profession")
                    base.how = o.source and ("Where it comes from: " .. o.source .. ".") or "If the trainer doesn't teach it, it's a recipe you find or buy."
                    base.look = trainer.name or ""
                    base.done = function() return done() or OwnRecipe(ns.Character.GetCurrent() or rec, id) ~= nil end
                    steps[#steps + 1] = base
                end
            end
            -- "alt": the wish list waits for that character (see below)
        end
    end
    -- one gold step for all of them: the cheapest first, the rest queued
    if #short > 0 then
        table.sort(short, function(a, b) return a.price < b.price end)
        local first = short[1]
        local step = FundsStep(rec, first.id, first.p, first.price)
        if #short > 1 then
            local rest = {}
            for i = 2, math.min(4, #short) do rest[#rest + 1] = string.format("%s (%s)", short[i].p.name or "?", Money(short[i].price)) end
            step.what = step.what .. string.format(" After it: %s%s.", table.concat(rest, ", "), #short > 4 and string.format(" and %d more", #short - 4) or "")
        end
        step.title = string.format("Gold for your gear: %s next (%s more)", first.p.name or "?", Money(first.price - GetMoneyNow()))
        steps[#steps + 1] = step
    end
    for _, s in ipairs(Acquire.WishSteps(rec)) do steps[#steps + 1] = s end
    return steps
end

---------------------------------------------------------------------------
-- Every item you chose, as a wish list card (Joey, after 1.7.0: one card
-- for every chosen item, whatever the way)
---------------------------------------------------------------------------
local function Worn(id)
    if not IsEquippedItem then return false end
    local ok, worn = pcall(IsEquippedItem, id)
    return ok and worn and true or false
end

-- Items this character chose and doesn't wear yet, not the ones an alt
-- crafts (those have their own wish list). { {id, p}, ... } oldest first.
function Acquire.PlanCards(rec)
    rec = rec or ns.Character.GetCurrent()
    local out = {}
    if not rec or not rec.gearPlan then return out end
    for id, p in pairs(rec.gearPlan) do
        local o = p.option or {}
        local altWay = o.kind == "alt" or (o.kind == "learn" and o.crafter and o.crafter ~= ns.currentKey)
        if not altWay and not Worn(id) then out[#out + 1] = { id = id, p = p } end
    end
    table.sort(out, function(a, b) return (a.p.at or 0) < (b.p.at or 0) end)
    return out
end

-- A short name for the way: "farm it", "Auction House", "quest".
function Acquire.WayName(o)
    o = o or {}
    if o.world or o.farm then return "farm it" end
    return ({ auction = "Auction House", vendor = "buy from a vendor", quest = "quest", dungeon = "dungeon", named = "hunt it",
        craft = "craft it yourself", learn = "learn the recipe, then craft it", alt = "an alt crafts it" })[o.kind] or (o.kind or "?")
end

-- The stages of one chosen item, like a wish list's: { key, text, who,
-- whoName, done, ready }. Each one ticks itself off.
function Acquire.PlanStages(rec, id)
    rec = rec or ns.Character.GetCurrent()
    local p = rec and rec.gearPlan and rec.gearPlan[id]
    if not p then return {} end
    local o = p.option or {}
    local stages = {}
    local have = Acquire.Have(id)
    local function Add(key, text, done)
        stages[#stages + 1] = { key = key, text = text, who = ns.currentKey, whoName = rec.name, done = done and true or false }
    end
    local train = Acquire.Training(id, rec)
    if train and not train.never then Add("train", "Train " .. (train.skill or "the weapon skill"), have) end
    local spot = o.place and o.place.name and ns.Places.MapName(o.place.map) and string.format(" at %s, %s", o.place.name, ns.Places.MapName(o.place.map)) or ""
    if o.kind == "auction" or o.kind == "vendor" then
        local price = (o.kind == "auction" and ns.Prices.GetAuction(id)) or ((not o.watch) and o.cost) or nil
        if price and price > 0 then Add("gold", "Have " .. Money(price), have or GetMoneyNow() >= price) end
        Add("buy", o.kind == "auction" and "Buy it at the Auction House" or ("Buy it from the vendor" .. spot), have)
    elseif o.kind == "quest" then
        local q = QuestById(o.first or o.quest)
        local qid = q and q.id
        Add("pickup", "Pick up " .. (q and q.name or "the quest"), have or (qid and (ns.Quests.IsDone(qid) or (select(1, ns.Quests.Log())[qid] ~= nil))))
        Add("quest", "Finish the quest and take the reward", have)
    elseif o.kind == "named" or o.kind == "dungeon" then
        Add("farm", (o.world and "Farm level " .. (o.mobMin or "?") .. " to " .. (o.mobMax or "?") .. " monsters until it drops" or o.kind == "dungeon" and ("Run " .. (o.dungeon or "the dungeon")) or "Hunt it until it drops") .. spot, have)
    elseif o.kind == "craft" or o.kind == "learn" then
        local _, recipe = OwnRecipe(rec, id)
        if o.kind == "learn" then Add("learn", "Learn " .. (o.recipeName or "the recipe"), recipe ~= nil or have) end
        local short = 0
        if recipe then for _, m in ipairs(Acquire.Mats(recipe)) do short = short + m.short end end
        Add("mats", "Get the materials", have or (recipe ~= nil and short == 0))
        Add("craft", "Craft it", have)
    end
    Add("equip", "Equip it", Worn(id))
    for i, st in ipairs(stages) do
        local ready = true
        for j = 1, i - 1 do if not stages[j].done then ready = false end end
        st.ready = ready
    end
    return stages
end

-- The arrow step for a chosen item, if it has one now.
function Acquire.PlanStep(rec, id)
    for _, step in ipairs(Acquire.Steps(rec)) do
        if step.gear == id then return step end
    end
end

-- Crafting it yourself: get the materials, then craft.
function Acquire.CraftStep(rec, id, p)
    local recipeID, recipe = OwnRecipe(rec, id)
    if not recipe then return nil end
    local mats = Acquire.Mats(recipe)
    local short
    for _, m in ipairs(mats) do if m.short > 0 then short = short or m end end
    if short then
        local place, src = MatPlace(short, rec)
        return {
            id = "gearmat:" .. id .. ":" .. short.itemID, kind = "gearmat", gear = id, place = place,
            title = string.format("Get %d %s for %s", short.short, short.name, p.name or "?"),
            what = string.format("%s needs %d %s. You have %d.", p.name or "It", short.need, short.name, short.have),
            why = "You chose to craft it yourself.",
            how = src and src.how == "vendor" and "A vendor sells it." or (short.unit and string.format("Gather or loot it, or buy it at the Auction House for about %s each.", Money(short.unit)))
                or "Gather or loot it.",
            look = short.name,
            progress = function() local b = ns.Items.ReadBags(); return string.format("%d / %d", b[short.itemID] or 0, short.need) end,
            done = function() local b = ns.Items.ReadBags(); return (b[short.itemID] or 0) >= short.need or Acquire.Have(id) end,
        }
    end
    return {
        id = "gearcraft:" .. id, kind = "gearcraft", gear = id,
        title = "Craft " .. (p.name or "?"),
        what = string.format("Open your profession window and craft %s. You have every material.", p.name or "it"),
        why = "You chose to craft it yourself.", how = "", look = "",
        progress = function() return "" end,
        done = function() return Acquire.Have(id) end,
    }
end

---------------------------------------------------------------------------
-- Wish lists: an alt crafts it and mails it to you
---------------------------------------------------------------------------
local function Wishes()
    ns.db.wishes = ns.db.wishes or {}
    return ns.db.wishes
end
Acquire.Wishes = Wishes

local function Active(w) return w.state ~= "done" and w.state ~= "cancelled" end
Acquire.WishActive = Active

function Acquire.Wish(rec, id, option)
    for _, w in ipairs(Wishes()) do
        if w.item == id and w.from == ns.currentKey and Active(w) then return w end
    end
    local w = { item = id, name = ns.Items.GetName(id), from = ns.currentKey, fromName = rec.name, crafter = option.crafter,
        crafterName = option.crafterName, state = "open", at = time(), slot = rec.gearPlan and rec.gearPlan[id] and rec.gearPlan[id].slot }
    table.insert(Wishes(), w)
    return w
end

local function CrafterRecipe(crafterRec, id)
    if not crafterRec then return nil end
    local _, recipe = OwnRecipe(crafterRec, id)
    return recipe
end

-- The bags of a character: live for the one you're playing, saved for the rest.
local function BagsOf(key)
    if key == ns.currentKey then return ns.Items.ReadBags() end
    local r = ns.db.characters[key]
    return (r and r.bags) or {}
end


-- Materials the main will mail: { {itemID, name, count} }, from the main's bags.
local function ToSend(w)
    if w.matsSent or w.state ~= "open" then return {} end
    return Acquire.MatsToSend(w, BagsOf(w.from))
end

-- Keeps each wish's state up to date: made, then done once the main wears it.
function Acquire.UpdateWishes()
    for _, w in ipairs(Wishes()) do
        if w.state == "open" and (BagsOf(w.crafter)[w.item] or 0) > 0 then w.state = "made" end
        if Active(w) and w.from == ns.currentKey and IsEquippedItem then
            local ok, worn = pcall(IsEquippedItem, w.item)
            if ok and worn then w.state = "done"; w.doneAt = time() end
        end
    end
end

-- One wish as a quest: five stages, in order (Joey: gather the materials, then
-- pass them on to crafting, then finish). Each stage:
-- { key, text, who (character key), whoName, done, ready (earlier stages done) }
function Acquire.Stages(w)
    local crafter = ns.db.characters[w.crafter]
    local recipe = CrafterRecipe(crafter, w.item)
    local cBags = BagsOf(w.crafter)
    local made = w.state ~= "open" or (cBags[w.item] or 0) > 0
    local stages = {}
    local function Add(key, text, who, whoName, done)
        stages[#stages + 1] = { key = key, text = text, who = who, whoName = whoName, done = done and true or false }
    end
    -- 0. (learn way) the crafter learns the recipe first
    if w.learn then
        local learned = recipe ~= nil
        if not learned then
            for _, m in ipairs(ns.Recipes.WhoMakes(w.item)) do
                if m.key == w.crafter and m.learned then learned = true end
            end
        end
        Add("learn", string.format("Learn %s (%s)", w.learn, w.prof or "profession"), w.crafter, w.crafterName, learned or made)
    end
    -- 1. the main mails what it has
    local send = ToSend(w)
    local sendNames = {}
    for _, m in ipairs(send) do sendNames[#sendNames + 1] = string.format("%d %s", m.count, m.name) end
    if w.matsSent then
        Add("send", "Mail materials to " .. (w.crafterName or "?"), w.from, w.fromName, true)
    elseif #send > 0 and not made then
        Add("send", string.format("Mail %s to %s", table.concat(sendNames, ", "), w.crafterName or "?"), w.from, w.fromName, false)
    else
        Add("send", string.format("Mail materials to %s (nothing to send)", w.crafterName or "?"), w.from, w.fromName, true)
    end
    -- 2. the crafter gets the rest (not what the main is about to mail)
    local coming = {}
    for _, m in ipairs(send) do coming[m.itemID] = m.count end
    local short, waitingMail
    if recipe and not made then
        for _, m in ipairs(Acquire.Mats(recipe, cBags)) do
            local still = m.short - (coming[m.itemID] or 0)
            if still > 0 and not short then short = m; short.still = still end
        end
        for _, m in ipairs(w.matsList or {}) do
            if (cBags[m.itemID] or 0) < m.count then waitingMail = true end
        end
    end
    if made or not recipe then
        Add("gather", "Get the materials", w.crafter, w.crafterName, made)
    elseif waitingMail then
        Add("gather", "Collect the materials from the mailbox", w.crafter, w.crafterName, false)
        stages[#stages].mailbox = true
    elseif short then
        Add("gather", string.format("Get %d %s", short.still, short.name), w.crafter, w.crafterName, false)
        stages[#stages].mat = short
    else
        Add("gather", "Get the materials", w.crafter, w.crafterName, #send == 0)
    end
    -- 3. craft it, 4. mail it back, 5. wear it
    Add("craft", "Craft " .. (w.name or "it"), w.crafter, w.crafterName, made)
    Add("mail", "Mail it to " .. (w.fromName or "?"), w.crafter, w.crafterName, w.state == "sent" or w.state == "done")
    Add("equip", "Equip it", w.from, w.fromName, w.state == "done")
    -- a stage can start once the ones before it are done; gathering can
    -- start while the main still has to mail its share
    for i, st in ipairs(stages) do
        local ready = true
        for j = 1, i - 1 do
            if not stages[j].done and not (st.key == "gather" and stages[j].key == "send") then ready = false end
        end
        st.ready = ready
    end
    return stages
end

-- The arrow step for one stage, when it's this character's to do.
function Acquire.StageStep(w, n, st, rec)
    if st.done or not st.ready or st.who ~= ns.currentKey then return nil end
    rec = rec or ns.Character.GetCurrent()
    local id = string.format("wish%s:%d", st.key, n)
    local step = { id = id, kind = "wish" .. st.key, wish = n, goNow = w.goNow, title = st.text,
        what = "", why = string.format("Wish list: %s for %s.", w.name or "?", w.fromName or "?"), how = "", look = "",
        progress = function() return "" end }
    local mailbox = ns.Places.Find("mailbox", rec)
    local function Stage()
        for _, s2 in ipairs(Acquire.Stages(w)) do if s2.key == st.key then return s2 end end
    end
    step.done = function() Acquire.UpdateWishes(); local s2 = Stage(); return not Active(w) or not s2 or s2.done end
    if st.key == "learn" then
        local trainer = ns.Places.Find("prof:" .. (w.prof or ""), rec)
        step.place, step.look = trainer, trainer and trainer.name or ""
        step.what = string.format("Learn %s. Then open your %s window once, so Coinwright sees it.", w.learn or "the recipe", w.prof or "profession")
        step.how = trainer and string.format("Ask %s (the %s trainer). If they don't teach it, it's a recipe you find or buy.", trainer.name or "the trainer", w.prof or "")
            or "Coinwright doesn't know where it's taught yet."
        if not trainer then return nil end
    elseif st.key == "send" then
        step.place, step.look = mailbox, "a mailbox"
        step.title = st.text
        step.what = string.format("Open a mailbox and press \"Send materials\". Coinwright fills in the letter to %s.", w.crafterName or "your alt")
        step.how = "One click sends them. Postage is 30 copper a letter."
        step.done = function() local s2 = Stage(); return not Active(w) or not s2 or s2.done end
    elseif st.key == "gather" then
        if st.mailbox then
            step.place, step.look = mailbox, "a mailbox"
            step.what = string.format("%s mailed you materials for %s. Open a mailbox and take them.", w.fromName or "Your other character", w.name or "it")
            step.how = "Click each letter, then the items in it."
        elseif st.mat then
            local m = st.mat
            step.place = MatPlace(m, rec)
            step.title = string.format("Get %d %s for %s", m.still, m.name, w.name or "your wish")
            step.what = string.format("%s needs %d %s. You have %d.", w.name or "It", m.need, m.name, m.have)
            step.how = string.format("Gather, loot or buy it%s.", m.unit and (" (about " .. Money(m.unit) .. " each)") or "")
            step.look = m.name
            step.progress = function() local b = ns.Items.ReadBags(); return string.format("%d / %d", b[m.itemID] or 0, m.need) end
        else
            return nil
        end
    elseif st.key == "craft" then
        step.what = string.format("Open your profession window and craft %s. You have every material.", w.name or "it")
        step.how = "Coinwright ticks this off as soon as it's in your bags."
    elseif st.key == "mail" then
        step.place, step.look = mailbox, "a mailbox"
        step.what = string.format("Open a mailbox and press \"Send %s\". Coinwright fills in the letter.", w.name or "it")
        step.how = "One click sends it. Postage is 30 copper."
    elseif st.key == "equip" then
        if (ns.Items.ReadBags()[w.item] or 0) > 0 then
            step.title = "Equip " .. (w.name or "it")
            step.what = string.format("%s is in your bags. Right-click it to put it on.", w.name or "It")
        else
            step.place, step.look = mailbox, "a mailbox"
            step.title = string.format("Collect %s and equip it", w.name or "it")
            step.what = string.format("%s mailed it to you. Open a mailbox, take it, then right-click it in your bags.", w.crafterName or "Your alt")
        end
        step.how = "Coinwright ticks this off once you wear it."
    end
    if (st.key == "send" or st.key == "mail" or (st.key == "gather" and st.mailbox) or (st.key == "equip" and step.place)) and not step.place then
        return nil -- no mailbox known yet
    end
    return step
end

-- The materials of a wish, for the window: { itemID, name, need, have
-- (crafter), coming (the main mails), sent, still (to get), unit price,
-- where (words) }.
function Acquire.WishMats(w)
    local crafter = ns.db.characters[w.crafter]
    local recipe = CrafterRecipe(crafter, w.item)
    if not recipe then return {} end
    local cBags = BagsOf(w.crafter)
    local coming = {}
    for _, m in ipairs(ToSend(w)) do coming[m.itemID] = m.count end
    local sent = {}
    for _, m in ipairs(w.matsList or {}) do sent[m.itemID] = m.count end
    local out = {}
    for _, m in ipairs(Acquire.Mats(recipe, cBags)) do
        m.coming, m.sent = coming[m.itemID] or 0, sent[m.itemID] or 0
        m.still = math.max(0, m.short - m.coming)
        local _, src = MatPlace(m, crafter or {})
        local map = src and src.map and ns.Places.MapName(src.map)
        m.where = src and (src.how == "gather" and ("Gather it" .. (map and (" in " .. map) or ""))
            or src.how == "vendor" and "Sold by vendors"
            or src.how == "smelt" and "Smelt it from ore"
            or (src.how == "mob" or src.how == "drop" or src.how == "loot") and ("Loot it from monsters" .. (map and (" in " .. map) or ""))) or nil
        out[#out + 1] = m
    end
    return out
end

-- A step for one material: "farm" (where it comes from) or "buy" (the
-- Auction House). Only for the crafter, while it's their turn to gather.
function Acquire.MatStep(n, itemID, how)
    local w = Wishes()[n]
    if not w or w.crafter ~= ns.currentKey then return nil end
    local rec = ns.Character.GetCurrent()
    for _, m in ipairs(Acquire.WishMats(w)) do
        if m.itemID == itemID and m.still > 0 then
            local need = m.have + m.still
            local step = { id = string.format("wish%s:%d:%d", how, n, itemID), kind = "wishgather", wish = n, goNow = true,
                title = string.format("%s %d %s for %s", how == "buy" and "Buy" or "Get", m.still, m.name, w.name or "your wish"),
                what = string.format("%s needs %d %s. You have %d.", w.name or "It", m.need, m.name, m.have),
                why = string.format("Wish list: %s for %s.", w.name or "?", w.fromName or "?"), look = m.name,
                progress = function() return string.format("%d / %d", ns.Items.ReadBags()[itemID] or 0, need) end,
                done = function() return (ns.Items.ReadBags()[itemID] or 0) >= need end }
            if how == "buy" then
                step.place = ns.Places.Find("auction", rec)
                local price = ns.Prices.GetAuction(itemID)
                step.how = price and string.format("At the Auction House, search for %s. Last seen for about %s each.", m.name, Money(price))
                    or string.format("At the Auction House, search for %s.", m.name)
            else
                step.place = MatPlace(m, rec)
                step.how = m.where and (m.where .. ".") or "Gather, loot or buy it."
            end
            return step
        end
    end
end

-- Steps for the character you're playing, from every wish list.
function Acquire.WishSteps(rec)
    Acquire.UpdateWishes()
    local out = {}
    for n, w in ipairs(Wishes()) do
        if Active(w) and not w.paused and (w.crafter == ns.currentKey or w.from == ns.currentKey) then
            for _, st in ipairs(Acquire.Stages(w)) do
                local step = Acquire.StageStep(w, n, st, rec)
                if step then out[#out + 1] = step end
            end
        end
    end
    return out
end

function Acquire.Cancel(n)
    local w = Wishes()[n]
    if not w then return end
    w.state = "cancelled"
    local from = ns.db.characters[w.from]
    if from and from.gearPlan then from.gearPlan[w.item] = nil end
    ns.Fire("GEAR_PLAN_CHANGED")
    if ns.Guide and ns.Guide.Invalidate then ns.Guide.Invalidate() end
end

function Acquire.GoNow(n)
    local w = Wishes()[n]
    if not w then return end
    w.goNow = true
    if ns.Guide and ns.Guide.Invalidate then ns.Guide.Invalidate() end
    for _, step in ipairs(Acquire.WishSteps()) do
        if step.wish == n then
            if ns.Guide.Go then ns.Guide.Go(step) end
            return step
        end
    end
end

-- Wishes waiting for this character, for the pop-up when they log in.
function Acquire.OpenWishesFor(key)
    local out = {}
    for _, w in ipairs(Wishes()) do
        if w.crafter == key and (w.state == "open" or w.state == "made") then out[#out + 1] = w end
    end
    return out
end

-- Materials the main has for a wish: { {itemID, name, count} }.
function Acquire.MatsToSend(w, mine)
    local crafter = ns.db.characters[w.crafter]
    local recipe = CrafterRecipe(crafter, w.item)
    if not recipe then return {} end
    mine = mine or ns.Items.ReadBags()
    local theirs = (crafter and crafter.bags) or {}
    local out = {}
    for itemID, per in pairs(recipe.r or {}) do
        local short = math.max(0, per - (theirs[itemID] or 0))
        local give = math.min(short, mine[itemID] or 0)
        if give > 0 then out[#out + 1] = { itemID = itemID, name = ns.Items.GetName(itemID), count = give } end
    end
    return out
end

---------------------------------------------------------------------------
-- Mailing (only ever from your click, with the mailbox open)
---------------------------------------------------------------------------
local function FindInBags(itemID, want)
    if not (C_Container and C_Container.GetContainerNumSlots) then return {} end
    local out = {}
    for bag = 0, 4 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.itemID == itemID and not info.isBound then
                out[#out + 1] = { bag = bag, slot = slot, count = info.stackCount or 1 }
            end
        end
    end
    return out
end

-- Attaches items and sends one letter. list = { {itemID, count} }.
-- A stack bigger than needed is split, so only what's needed is sent.
-- Returns how many attachments went in.
function Acquire.SendMail(to, subject, list)
    if not (SendMail and ClickSendMailItemButton and C_Container and C_Container.PickupContainerItem) then return 0, "the game's mail functions are missing" end
    -- the Send Mail tab must be open for attachments
    if MailFrameTab_OnClick and MailFrameTab2 then pcall(MailFrameTab_OnClick, MailFrameTab2, 2) end
    if ClearSendMail then ClearSendMail() end
    local n = 0
    for _, it in ipairs(list) do
        local left = it.count
        for _, spot in ipairs(FindInBags(it.itemID)) do
            if left <= 0 or n >= 12 then break end
            if spot.count <= left then
                C_Container.PickupContainerItem(spot.bag, spot.slot)
                n = n + 1
                ClickSendMailItemButton(n)
                left = left - spot.count
            elseif C_Container.SplitContainerItem then
                -- the split goes onto the cursor; the mail slot takes it from there
                C_Container.SplitContainerItem(spot.bag, spot.slot, left)
                n = n + 1
                ClickSendMailItemButton(n)
                left = 0
            end
        end
    end
    if n == 0 then return 0, "nothing to attach" end
    SendMail(to, subject, "Sent by Coinwright.")
    return n
end

ns.RegisterEvent("MAIL_SHOW", function()
    ns.Try("wish mail", function()
        local rec = ns.Character.GetCurrent()
        if not rec then return end
        -- the crafter: send finished wishes
        for _, w in ipairs(Acquire.OpenWishesFor(ns.currentKey)) do
            if (ns.Items.ReadBags()[w.item] or 0) > 0 then
                ns.Popup.Show({ title = "Wish List", dwarf = "goalHalf",
                    text = string.format("%s is ready for %s.\n\nSend it now? Postage is 30 copper.", w.name or "?", w.fromName or "?"),
                    accept = "Send " .. (w.name or "it"), onAccept = function()
                        local n, why = Acquire.SendMail(w.fromName, w.name or "Your gear", { { itemID = w.item, count = 1 } })
                        if n > 0 then w.state = "sent"; ns.Print(string.format("Sent %s to %s.", w.name or "it", w.fromName or "?"))
                        else ns.Print("Couldn't send it: " .. tostring(why)) end
                        ns.Fire("GEAR_PLAN_CHANGED")
                    end, cancel = "Later" })
                return
            end
        end
        -- the main: send materials you have for a wish
        for _, w in ipairs(Wishes()) do
            if w.from == ns.currentKey and w.state == "open" then
                local list = Acquire.MatsToSend(w)
                if #list > 0 then
                    local names = {}
                    for _, m in ipairs(list) do names[#names + 1] = string.format("%d %s", m.count, m.name) end
                    ns.Popup.Show({ title = "Wish List", dwarf = "goalHalf",
                        text = string.format("%s needs materials for %s. You have:\n%s\n\nSend them?", w.crafterName or "Your alt", w.name or "?", table.concat(names, "\n")),
                        accept = "Send materials", onAccept = function()
                            local n, why = Acquire.SendMail(w.crafterName, "Materials for " .. (w.name or "your craft"), list)
                            if n > 0 then w.matsSent = time(); w.matsList = list; ns.Print(string.format("Sent %d stack%s to %s.", n, n == 1 and "" or "s", w.crafterName or "?"))
                            else ns.Print("Couldn't send them: " .. tostring(why)) end
                        end, cancel = "Not now" })
                    return
                end
            end
        end
    end)
end)

-- The crafter logs in: tell them about the wish list.
ns.On("PLAYER_READY", function()
    if not ns.db then return end
    local wishes = Acquire.OpenWishesFor(ns.currentKey)
    if #wishes == 0 or not (C_Timer and C_Timer.After) then return end
    C_Timer.After(6, function()
        local lines = {}
        for _, w in ipairs(wishes) do lines[#lines + 1] = string.format("- %s for %s", w.name or "?", w.fromName or "?") end
        ns.Popup.Show({ title = "Your Wish List", dwarf = "goals",
            text = "Your other characters asked you to craft:\n\n" .. table.concat(lines, "\n")
                .. "\n\nThe arrow takes you through it: materials, crafting, then the mailbox.",
            accept = "Show me", onAccept = function() if ns.Guide and ns.Guide.Start then ns.Guide.Start() end end, cancel = "Later" })
    end)
end)

-- Bags of every character, for the wish list (what the crafter already has).
ns.RegisterEvent("BAG_UPDATE_DELAYED", function()
    local rec = ns.Character.GetCurrent()
    if rec then rec.bags = ns.Items.ReadBags() end
end)

---------------------------------------------------------------------------
-- Report
---------------------------------------------------------------------------
function Acquire.Report(add, rec)
    rec = rec or ns.Character.GetCurrent()
    if not rec then return end
    Plan(rec)
    local n = 0
    for id, p in pairs(rec.gearPlan) do
        n = n + 1
        add("  getting: %s by %s (%s)%s", p.name or tostring(id), p.kind or "?", p.option and p.option.text or "", Acquire.Have(id) and " - HAVE IT" or "")
        local t = Acquire.Training(id, rec)
        if t then add("    needs training: %s", Acquire.TrainingText(t)) end
    end
    for id in pairs(rec.gearNever) do add("  never: %s", ns.Items.GetName(id)) end
    for _, w in ipairs(Wishes()) do
        add("  wish: %s from %s for %s, %s", w.name or "?", w.fromName or "?", w.crafterName or "?", w.state or "?")
        if Active(w) then
            for _, st in ipairs(Acquire.Stages(w)) do
                add("    %s %s (%s)%s", st.done and "[x]" or "[ ]", st.text, st.whoName or "?", (not st.done and not st.ready) and " - waits" or "")
            end
        end
    end
    for _, a in ipairs(Acquire.ToAsk(rec)) do
        add("  to ask: %s: %s", a.name or "?", Acquire.Compare(a.options))
    end
    if n == 0 then add("  nothing chosen yet") end
    -- weapon skills, so a report shows what the game says you know
    local S = ns.SpecData
    local parts = {}
    for _, sub in ipairs(S.weapons[rec.classFile or ""] or {}) do
        local status, from, skill = ns.Gear.WeaponSkill(sub, rec)
        local ok, spell = pcall(IsPlayerSpell or function() return nil end, S.weaponSkill[sub] and S.weaponSkill[sub][2])
        parts[#parts + 1] = string.format("%s %s%s (spell %s)", skill or tostring(sub), status, status == "train" and (" from " .. tostring(from)) or "",
            ok and tostring(spell) or "?")
    end
    add("  weapon skills: %s", table.concat(parts, "; "))
end

local OFF_HAND = { INVTYPE_SHIELD = true, INVTYPE_HOLDABLE = true, INVTYPE_WEAPONOFFHAND = true }
local function HoldingBestTwoHander(rec)
    local e = rec.bis and rec.bis.slots and rec.bis.slots["Off hand"]
    return e and e.status == "twohand" and e.holdingTwo and true or false
end

-- Gear you now wear is done: take it off the list, so its card and its
-- "Equip it" step go away (Joey's 1.7.3 report: worn items still "getting").
function Acquire.Tidy(rec)
    rec = rec or ns.Character.GetCurrent()
    if not rec or not rec.gearPlan then return 0 end
    local done = 0
    for id, p in pairs(rec.gearPlan) do
        local name = (type(p) == "table" and p.name) or "your new gear"
        if type(id) == "number" and Worn(id) then
            rec.gearPlan[id] = nil
            done = done + 1
            ns.Print(string.format("Got it: %s is on. It's off your gear list.", name))
        elseif type(id) == "number" and OFF_HAND[(ns.Gear.Info(id) or {}).equipLoc or ""] and HoldingBestTwoHander(rec) then
            -- an off hand while you hold the two-hander that's your best: no use
            rec.gearPlan[id] = nil
            done = done + 1
            ns.Print(string.format("Took %s off your gear list: your two-hander is better, and it uses both hands.", name))
        end
    end
    if done > 0 then ns.Fire("GEAR_PLAN_CHANGED") end
    return done
end

ns.RegisterEvent("PLAYER_EQUIPMENT_CHANGED", function() ns.Try("gear tidy", function() Acquire.Tidy() end) end)
ns.On("PLAYER_READY", function() ns.Try("gear tidy", function() Acquire.Tidy() end) end)
ns.On("BIS_UPDATED", function() ns.Try("gear tidy", function() Acquire.Tidy() end) end)
