--[[
  Coinwright - The guide
  Looks at your character (level, faction, professions, recipes, bags)
  and writes a plan: a short list of steps, best first. Each step says
  what to do, why, and how. Press Start and the arrow walks you through
  it; when a step is done Coinwright notices and moves to the next.

  Step: { id, kind, title, what, why, how, place | loop | nil,
          prof, target, progress = function() -> text, done = function() -> bool }
]]

local _, ns = ...

local Guide = {}
ns.Guide = Guide

local Data = ns.PlaceData
local Places = ns.Places

local function State()
    ns.db.settings.guide = ns.db.settings.guide or {}
    local s = ns.db.settings.guide
    s.skipped = s.skipped or {}
    return s
end

local function Money(c) return ns.FormatMoney(math.floor(c or 0)) end

local function CurrentProf(skillLine)
    local rec = ns.Character.GetCurrent()
    for _, prof in ipairs(rec and rec.professions or {}) do
        if prof.skillLine == skillLine then return prof end
    end
end

local function ProfKey(prof)
    local info = ns.ProfessionData.Get(prof.skillLine) or ns.ProfessionData.FindByName(prof.name)
    return info and info.key, info
end

---------------------------------------------------------------------------
-- Farming loops: the patches the arrow visits, round and round
---------------------------------------------------------------------------
local function Cluster(points, maxPoints)
    -- merge nearby spots into patches, then keep the busiest
    local patches = {}
    for _, p in ipairs(points) do
        local hit
        for _, c in ipairs(patches) do
            local dx, dy = c.x - p.x, c.y - p.y
            if dx * dx + dy * dy < 0.0025 then hit = c break end -- 5% of the map
        end
        if hit then
            hit.n = hit.n + (p.n or 1)
        else
            patches[#patches + 1] = { x = p.x, y = p.y, n = p.n or 1 }
        end
    end
    table.sort(patches, function(a, b) return a.n > b.n end)
    while #patches > maxPoints do table.remove(patches) end
    return patches
end

local function OrderLoop(points)
    if #points < 3 then return points end
    -- walk round the middle so the loop doesn't zig-zag
    local cx, cy = 0, 0
    for _, p in ipairs(points) do cx, cy = cx + p.x, cy + p.y end
    cx, cy = cx / #points, cy / #points
    table.sort(points, function(a, b) return math.atan2(a.y - cy, a.x - cx) < math.atan2(b.y - cy, b.x - cx) end)
    return points
end

function Guide.FarmLoop(prof, map, tier)
    local points, learned = {}, 0
    for _, s in ipairs(ns.Learn.Spots(prof, map)) do
        points[#points + 1] = { x = s[1], y = s[2], n = (s[3] or 1) * 3 } -- your own spots count extra
        learned = learned + 1
    end
    if Places.HasQuestie() then
        for _, s in ipairs(Places.NodeSpots(tier.nodes, map)) do points[#points + 1] = { x = s.x, y = s.y, n = 1 } end
    end
    local loop = OrderLoop(Cluster(points, 8))
    local source = learned > 0 and "learned" or (#loop > 0 and "questie" or "guess")
    if #loop < 3 then
        -- nothing known yet: a ring through the zone; your gathering will refine it
        loop = {}
        for i = 0, 5 do
            local a = i * math.pi / 3
            loop[#loop + 1] = { x = 0.5 + 0.22 * math.cos(a), y = 0.5 + 0.22 * math.sin(a) }
        end
        source = "guess"
    end
    local name = Places.MapName(map)
    for i, p in ipairs(loop) do
        p.map, p.name, p.title = map, name, string.format("Patch %d of %d", i, #loop)
        p.source = source
    end
    return loop, source
end

---------------------------------------------------------------------------
-- Building the plan
---------------------------------------------------------------------------
local function TrainSteps(rec, steps)
    for _, prof in ipairs(rec.professions or {}) do
        local hint, state = ns.ProfessionData.GetTrainingHint(prof.rank, prof.maxRank, rec.level)
        local key = ProfKey(prof)
        if state == "ready" and key then
            local cap = prof.maxRank
            local place = Places.Find("prof:" .. key, rec)
            steps[#steps + 1] = {
                id = "train:" .. key, kind = "train", place = place, prof = prof.skillLine,
                title = string.format("Train %s", prof.name or key),
                what = string.format("Visit the %s trainer%s and learn the next rank.", key, place and place.name and (" (" .. place.name .. ")") or ""),
                why = string.format("Your skill is stuck at %d/%d. Training raises the cap, so every point you earn counts again.", prof.rank or 0, cap or 0),
                how = "Learn any new recipes the trainer shows in orange or yellow too; they give skill points.",
                progress = function() return hint end,
                done = function()
                    local p = CurrentProf(prof.skillLine)
                    return p and (p.maxRank or 0) > (cap or 0)
                end,
            }
        end
    end
    local level = rec.level or 1
    if level % 2 == 0 and (rec.classTrainedAt or 0) < level and level >= 2 then
        local place = Places.Find("class:" .. (rec.classFile or ""), rec)
        if place then
            steps[#steps + 1] = {
                id = "train:class" .. level, kind = "train", place = place,
                title = string.format("Learn new %s spells", rec.className or "class"),
                what = "Visit your class trainer.",
                why = "New spells and ranks arrive every even level; they make every fight (and farm) faster.",
                how = "Buy the spells you use. If gold is tight, skip ones you rarely cast.",
                progress = function() return "Level " .. level end,
                done = function()
                    local r = ns.Character.GetCurrent()
                    return r and (r.classTrainedAt or 0) >= level
                end,
            }
        end
    end
end

local function SellStep(rec, steps)
    local count, gold = 0, 0
    for _, entry in ipairs(ns.Advisor.ReviewBags()) do
        if entry.advice.label == "sell" then count, gold = count + 1, gold + (entry.total or 0) end
    end
    if count < 3 then return end
    steps[#steps + 1] = {
        id = "sell", kind = "sell", place = Places.Find("auction", rec),
        title = string.format("Sell %d items at the Auction House", count),
        what = "Go to the Auction House and list the items marked LIST IT!.",
        why = string.format("They pass every one of your selling rules and should bring about %s.", Money(gold)),
        how = "Open the Market tab there and right-click each green row: Coinwright fills in a fair price. Press Post on each.",
        progress = function() return string.format("%d to list", count) end,
        done = function()
            for _, entry in ipairs(ns.Advisor.ReviewBags()) do
                if entry.advice.label == "sell" then return false end
            end
            return true
        end,
    }
end

local function GatherStep(rec, prof, key, steps)
    local tierPlace, tier = Places.FarmSpot(key, prof.rank, rec)
    if not tierPlace then return end
    local target = math.min(prof.maxRank or 75, tier.max)
    if (prof.rank or 0) >= target then target = prof.maxRank end
    local capped = (prof.rank or 0) >= (prof.maxRank or 0)
    local loop, source = Guide.FarmLoop(key, tierPlace.map, tier)
    local levels = tierPlace.levels
    local why
    if capped then
        why = string.format("You're at your skill cap, but %s still sell. Farm for gold until you can train.", table.concat(tier.nodes, " and "))
    else
        why = string.format("%s give skill points at %d and sell well. %s is the best %s zone for you%s.",
            table.concat(tier.nodes, " and "), prof.rank or 0, tierPlace.name, rec.faction or "",
            tierPlace.rate and string.format(" (you gathered about %d an hour here)", tierPlace.rate) or "")
    end
    local how = Data.strategy[key] or ""
    if tierPlace.danger and levels then
        how = string.format("Careful: monsters here are level %d-%d. Stick to the edges and avoid camps. ", levels[1], levels[2]) .. how
    end
    if source == "guess" then
        how = how .. " I don't know the best patches here yet: I'll learn them from every node you gather."
    end
    steps[#steps + 1] = {
        id = "gather:" .. key, kind = "gather", loop = loop, prof = prof.skillLine, map = tierPlace.map, profKey = key,
        title = string.format("%s in %s", key == "Skinning" and "Skin beasts" or key == "Fishing" and "Fish" or ("Gather " .. tier.nodes[1]), tierPlace.name),
        what = capped and string.format("Farm %s in %s for gold.", table.concat(tier.nodes, " and "), tierPlace.name)
            or string.format("Gather in %s until %s reaches %d.", tierPlace.name, prof.name or key, target),
        why = why, how = how,
        progress = function()
            local p = CurrentProf(prof.skillLine)
            return string.format("Skill %d / %d", p and p.rank or 0, target)
        end,
        done = function()
            if capped then return false end
            local p = CurrentProf(prof.skillLine)
            return p and (p.rank or 0) >= target
        end,
    }
end

---------------------------------------------------------------------------
-- Crafting: what you need, and two ways to get it (buy or farm)
---------------------------------------------------------------------------
local Mats = ns.MaterialData

local function Bags() return ns.Items.ReadBags() end

-- Picks the cheapest skill-up recipe and works out every material.
function Guide.CraftInfo(rec, prof)
    local book = rec.recipes and rec.recipes[prof.skillLine]
    if not book then return nil end
    local best, bestCost
    for recipeID, recipe in pairs(book) do
        if recipe.d and recipe.d <= 1 then
            local eval = ns.Advisor.EvaluateRecipe(recipe)
            local cost = eval.skill and eval.skill.perPoint or (eval.cost or math.huge)
            if not bestCost or cost < bestCost then best, bestCost = { id = recipeID, recipe = recipe }, cost end
        end
    end
    if not best then return nil end
    local r = best.recipe
    local perCraft = ns.Learn.PointsPerCraft(best.id) or (r.d == 0 and 1 or 0.6)
    local target = math.min(prof.maxRank or 0, (prof.rank or 0) + 10)
    local count = math.max(1, math.ceil((target - (prof.rank or 0)) / perCraft))
    local info = { id = best.id, recipe = r, name = r.n or ns.Items.GetName(r.o), count = count, target = target,
        perPoint = bestCost, needs = {}, buyCost = 0, shortAny = false, bankAny = false, unknownPrice = false }
    local bags, bank = Bags(), ns.Items.GetBank()
    for itemID, per in pairs(r.r or {}) do
        local name = ns.Items.GetName(itemID)
        local need = per * count
        local inBags, inBank = bags[itemID] or 0, bank[itemID] or 0
        local fromBank = math.min(inBank, math.max(0, need - inBags))
        local short = math.max(0, need - inBags - fromBank)
        local unit, source = ns.Prices.GetCost(itemID)
        if Mats.vendor[name] then source = "vendor" end
        if short > 0 then
            info.shortAny = true
            if unit then info.buyCost = info.buyCost + unit * short else info.unknownPrice = true end
        end
        if fromBank > 0 then info.bankAny = true end
        info.needs[#info.needs + 1] = { itemID = itemID, name = name, need = need, bags = inBags, fromBank = fromBank,
            short = short, unit = unit, source = source or "ah", mat = Mats.items[name] }
    end
    table.sort(info.needs, function(a, b) return a.name < b.name end)
    info.purse = ns.Goals and ns.Goals.Purse() or GetMoney()
    info.affordable = info.buyCost <= info.purse
    return info
end

local function Count(bags, n)
    if n.itemID then return bags[n.itemID] or 0 end
    local total = 0
    for itemID, c in pairs(bags) do
        if ns.Items.GetName(itemID) == n.name then total = total + c end
    end
    return total
end

local function HaveAll(list)
    local bags = Bags()
    for _, n in ipairs(list) do
        if Count(bags, n) < n.need then return false end
    end
    return true
end

local function ListText(list, field, priced)
    local parts = {}
    for _, n in ipairs(list) do
        local amount = n[field]
        if amount and amount > 0 then
            local text = string.format("%d %s", amount, n.name)
            if priced and n.unit then text = text .. " (~" .. Money(n.unit * amount) .. ")" end
            parts[#parts + 1] = text
        end
    end
    return table.concat(parts, ", ")
end

local function KnowsProf(rec, key)
    for _, prof in ipairs(rec.professions or {}) do
        local k = ProfKey(prof)
        if k == key then return prof end
    end
end

-- The safest, nearest zone from a list for this character.
local function PickZone(rec, zones)
    local enemy = rec.faction == "Alliance" and "H" or rec.faction == "Horde" and "A" or nil
    local level = rec.level or 1
    local safe, risky = {}, {}
    for _, map in ipairs(zones or {}) do
        local info = Data.maps[map]
        if not info or info.side ~= enemy then
            local lv = Data.levels[map]
            local p = { map = map, x = 0.5, y = 0.5, name = Places.MapName(map), levels = lv }
            if not lv or lv[1] <= level + 3 then safe[#safe + 1] = p else risky[#risky + 1] = p end
        end
    end
    local pool = #safe > 0 and safe or risky
    local best, bestD
    for _, p in ipairs(pool) do
        local d = Places.Measure(p)
        if d and (not bestD or d < bestD) then best, bestD = p, d end
    end
    best = best or pool[1]
    if best then best.danger = #safe == 0 end
    return best
end

local function CraftDoneCheck(prof, info)
    return function()
        local p = CurrentProf(prof.skillLine)
        if p and (p.rank or 0) >= info.target then return true end
        local now = ns.Character.GetCurrent()
        local book = now and now.recipes and now.recipes[prof.skillLine]
        return book and book[info.id] and (book[info.id].d or 0) >= 2
    end
end

local function SkillProgress(prof, target)
    return function()
        local p = CurrentProf(prof.skillLine)
        return string.format("Skill %d / %d", p and p.rank or 0, target)
    end
end

local function BagProgress(list)
    return function()
        local bags, have, need = Bags(), 0, 0
        for _, n in ipairs(list) do
            have = have + math.min(Count(bags, n), n.need)
            need = need + n.need
        end
        return string.format("%d / %d gathered", have, need)
    end
end

local function BankStep(rec, key, info, steps)
    local list = {}
    for _, n in ipairs(info.needs) do if n.fromBank > 0 then list[#list + 1] = n end end
    if #list == 0 then return end
    local place = Places.Find("bank", rec)
    steps[#steps + 1] = {
        id = "bank:" .. key, kind = "bank", place = place,
        title = "Fetch materials from your bank",
        what = "Take out " .. ListText(list, "fromBank") .. ".",
        why = "You already own these. No point buying or farming them again.",
        how = "Talk to a banker" .. (place and place.name and (" (" .. place.name .. ")") or "") .. " and drag them into your bags.",
        look = "a banker: look for the bank building and the NPCs with <Banker> under their names",
        progress = BagProgress(list), done = function() return HaveAll(list) end,
    }
end

local function BuyStep(rec, key, list, source, steps)
    if #list == 0 then return end
    local vendor = source == "vendor"
    local place = Places.Find(vendor and "supplies" or "auction", rec)
    local total = 0
    for _, n in ipairs(list) do total = total + (n.unit or 0) * n.short end
    steps[#steps + 1] = {
        id = (vendor and "vendor:" or "buy:") .. key, kind = "buy", place = place,
        title = vendor and "Buy from a trade supplies vendor" or "Buy materials at the Auction House",
        what = "Buy " .. ListText(list, "short", true) .. ".",
        why = (list[1].reason and ("You can't farm these: " .. list[1].reason .. ". ") or "")
            .. (vendor and "Vendors sell them at a fixed low price."
            or string.format("Based on your last scan this costs about %s.", Money(total))),
        how = vendor and "Merchants with <Trade Supplies> under their names sell them."
            or "Search each item by name and buy the cheapest stacks first. Don't buy more than you need.",
        look = vendor and "an NPC with <Trade Supplies> under the name" or "the Auction House: auctioneers stand at the counters inside",
        progress = BagProgress(list), done = function() return HaveAll(list) end,
    }
end

-- Turns a source's spots into a farming loop the arrow walks round.
local function LoopFromSource(src, profForLearning, nodeName)
    if src.spots and #src.spots >= 3 then
        local points = {}
        for _, s in ipairs(src.spots) do points[#points + 1] = { x = s.x, y = s.y, n = 1 } end
        for _, s in ipairs(profForLearning and ns.Learn.Spots(profForLearning, src.map) or {}) do
            points[#points + 1] = { x = s[1], y = s[2], n = (s[3] or 1) * 3 }
        end
        local loop = OrderLoop(Cluster(points, 8))
        local name = Places.MapName(src.map)
        for i, p in ipairs(loop) do
            p.map, p.name, p.title, p.source = src.map, name, string.format("Spot %d of %d", i, #loop), "questie"
        end
        if #loop >= 2 then return loop end
    end
    return (Guide.FarmLoop(profForLearning or "Loot", src.map, { nodes = { nodeName } }))
end

local function FarmSteps(rec, key, info, steps)
    local buyAH, buyVendor = {}, {}
    local knows = function(p) return p and KnowsProf(rec, p) ~= nil end
    for _, n in ipairs(info.needs) do
        if n.short > 0 then
            local src = ns.Sources.Find(n.itemID, n.name, rec, knows)
            local smelt = src.how == "smelt"
            local gatherName, gatherNeed, gatherID = n.name, n.short, n.itemID
            if smelt then
                gatherName, gatherNeed, gatherID = src.ore, math.ceil(n.short * (src.per or 1)), nil
                src = ns.Sources.Find(-1, src.ore, rec, knows) -- the ore itself
                if src.how == "vendor" or src.how == "unknown" then src = { how = "needprof", prof = "Mining" } end
            end
            if src.how == "vendor" then
                n.reason = "it can only be bought, not farmed"
                buyVendor[#buyVendor + 1] = n
            elseif src.how == "needprof" or src.how == "unknown" or not src.map then
                n.reason = src.how == "needprof" and ("you'd need " .. src.prof .. " to gather it")
                    or "I don't know where it drops yet (QuestieDB would tell me)"
                buyAH[#buyAH + 1] = n
            else
                local verb = src.how == "loot" and "Collect" or (src.prof == "Skinning" and "Skin for" or "Gather")
                local loop = LoopFromSource(src, src.prof, src.node or gatherName)
                local how = src.how == "loot"
                    and "Follow the arrow from spot to spot. Kill the monsters there one at a time and loot every body; drops are random, so keep going until the counter is full."
                    or (Data.strategy[src.prof] or "")
                if src.danger and src.levels then
                    how = string.format("Careful: monsters here are level %d-%d. Stick to the edges. ", src.levels[1], src.levels[2]) .. how
                end
                local target = { itemID = gatherID, name = gatherName, need = smelt and gatherNeed or n.need }
                steps[#steps + 1] = {
                    id = "farm:" .. key .. ":" .. gatherName, kind = "gather", loop = loop, map = src.map, profKey = src.prof,
                    title = string.format("%s %d %s in %s", verb, gatherNeed, gatherName, src.zoneName),
                    what = string.format("Go to %s and %s %d %s.", src.zoneName, verb:lower(), gatherNeed, gatherName),
                    why = string.format("It's free, and you need it to craft %s for your %s.", info.name, key),
                    how = how,
                    look = src.look,
                    progress = BagProgress({ target }),
                    done = function() return HaveAll({ target }) end,
                }
                if smelt then
                    steps[#steps + 1] = {
                        id = "smelt:" .. key .. ":" .. n.name, kind = "smelt",
                        title = "Smelt " .. n.name,
                        what = string.format("Smelt your ore into %d %s at a forge.", n.need, n.name),
                        why = "Recipes use bars, not raw ore.",
                        how = "Every capital and most towns have a forge. Open Smelting from your spellbook while standing next to one.",
                        look = "a forge: a glowing furnace, usually beside an anvil",
                        progress = BagProgress({ n }), done = function() return HaveAll({ n }) end,
                    }
                end
            end
        end
    end
    BuyStep(rec, key, buyVendor, "vendor", steps)
    BuyStep(rec, key, buyAH, "ah", steps)
end

local function CraftStep(rec, prof, key, steps)
    if (prof.rank or 0) >= (prof.maxRank or 0) then return end
    local book = rec.recipes and rec.recipes[prof.skillLine]
    if not book or not next(book) then
        steps[#steps + 1] = {
            id = "read:" .. key, kind = "read", prof = prof.skillLine,
            title = "Open your " .. (prof.name or key) .. " window",
            what = string.format("Open your %s window once.", prof.name or key),
            why = "So I can read your recipes and work out the cheapest way to level it.",
            how = "Click the profession in your spellbook (or press K and pick it). That's all.",
            progress = function() return "" end,
            done = function()
                local r = ns.Character.GetCurrent()
                return r and r.recipes and r.recipes[prof.skillLine] and next(r.recipes[prof.skillLine]) ~= nil
            end,
        }
        return
    end
    local info = Guide.CraftInfo(rec, prof)
    if not info then return end
    local s = State()
    s.craftChoice = s.craftChoice or {}
    local choiceKey = key .. ":" .. tostring(info.id)
    local choice = s.craftChoice[choiceKey]

    if info.shortAny and not choice then
        local scanned = ns.Prices.GetScanInfo()
        steps[#steps + 1] = {
            id = "choose:" .. key, kind = "choose", prof = prof.skillLine, info = info, choiceKey = choiceKey,
            title = string.format("Buy or farm for %s?", info.name),
            what = string.format("To craft %s %d times you still need %s.", info.name, info.count, ListText(info.needs, "short")),
            why = (info.unknownPrice and "Some prices are unknown: scan the Auction House to fill them in. " or "")
                .. string.format("Buying costs about %s and you carry %s%s.", Money(info.buyCost), Money(info.purse),
                    info.affordable and "" or " (not enough!)")
                .. (info.bankAny and (" You also have " .. ListText(info.needs, "fromBank") .. " in your bank.") or ""),
            how = (scanned and "" or "Your Auction House prices are missing, so the cost is a guess. ")
                .. "Buying is quick. Farming is free and earns skill in your gathering profession too.",
            choices = {
                { label = "Buy them", value = "buy" },
                { label = "Farm them", value = "farm" },
            },
            progress = function() return info.affordable and "You can afford it" or "Short on gold" end,
            done = function() return State().craftChoice and State().craftChoice[choiceKey] ~= nil end,
        }
        return
    end

    BankStep(rec, key, info, steps)
    if info.shortAny then
        if choice == "farm" then
            FarmSteps(rec, key, info, steps)
        else
            local ah, vendor = {}, {}
            for _, n in ipairs(info.needs) do
                if n.short > 0 then
                    if n.source == "vendor" or Mats.vendor[n.name] then vendor[#vendor + 1] = n else ah[#ah + 1] = n end
                end
            end
            BuyStep(rec, key, vendor, "vendor", steps)
            BuyStep(rec, key, ah, "ah", steps)
        end
    end
    steps[#steps + 1] = {
        id = "craft:" .. key, kind = "craft", prof = prof.skillLine,
        title = string.format("Craft %s x%d", info.name, info.count),
        what = string.format("Open your %s window and craft %s %d times.", prof.name or key, info.name, info.count),
        why = string.format("It's the cheapest recipe that still gives skill points%s. That takes %s from %d to about %d.",
            info.perPoint and info.perPoint < math.huge and (": about " .. Money(info.perPoint) .. " a point") or "",
            prof.name or key, prof.rank or 0, info.target),
        how = "When the recipe turns green it gives fewer points, and I'll pick a new one. Sell or keep what you make, as the Market tab says.",
        progress = SkillProgress(prof, info.target),
        done = CraftDoneCheck(prof, info),
        blocked = function() return not HaveAll(info.needs) end,
    }
end

-- The player's answer to "buy or farm?" (key is the step's choiceKey).
function Guide.Choose(key, value)
    local s = State()
    s.craftChoice = s.craftChoice or {}
    s.craftChoice[key] = value
    Guide.Invalidate()
    ns.Dwarf.Say(value == "farm" and "guideFarm" or "guideBuy", true)
    Guide.Check()
    ns.Fire("GUIDE_CHANGED")
end

-- The whole plan for the current character, best first. Rebuilt at most
-- once a second (it's asked for by several things at once).
local planCache, planTime = nil, -10
function Guide.Invalidate() planCache = nil end

function Guide.BuildPlan()
    if planCache and GetTime() - planTime < 1 then
        local fresh = {}
        for _, step in ipairs(planCache) do if not step.done() then fresh[#fresh + 1] = step end end
        return fresh
    end
    planCache = Guide.BuildPlanNow()
    planTime = GetTime()
    return planCache
end

function Guide.BuildPlanNow()
    local rec = ns.Character.GetCurrent()
    if not rec then return {} end
    local steps = {}
    TrainSteps(rec, steps)
    SellStep(rec, steps)
    local gathering, crafting = {}, {}
    for _, prof in ipairs(rec.professions or {}) do
        local key, info = ProfKey(prof)
        if key and Data.farming[key] and key ~= "Fishing" then
            gathering[#gathering + 1] = { prof, key }
        elseif info and info.role == "crafting" then
            crafting[#crafting + 1] = { prof, key }
        end
    end
    -- crafting first when you can level it from your bags, gathering otherwise
    for _, g in ipairs(gathering) do GatherStep(rec, g[1], g[2], steps) end
    for _, c in ipairs(crafting) do CraftStep(rec, c[1], c[2], steps) end
    local s = State()
    local out = {}
    for _, step in ipairs(steps) do
        local skippedAt = s.skipped[step.id]
        if not (skippedAt and time() - skippedAt < 3600) and not step.done() then out[#out + 1] = step end
    end
    return out
end

---------------------------------------------------------------------------
-- Running the guide
---------------------------------------------------------------------------
function Guide.IsRunning() return State().running and Guide.step ~= nil end

local function Follow(step)
    Guide.step = step
    ns.Navigator.guideStep = step
    if step.choices then
        ns.Popup.Show({
            title = step.title,
            text = step.what .. "\n\n" .. step.why,
            dwarf = "guideAsk",
            accept = step.choices[1].label, onAccept = function() Guide.Choose(step.choiceKey, step.choices[1].value) end,
            cancel = step.choices[2].label, onCancel = function() Guide.Choose(step.choiceKey, step.choices[2].value) end,
        })
    end
    if step.loop then
        ns.Navigator.StartLoop(step.loop, true)
    elseif step.place then
        ns.Navigator.Go(step.place)
    else
        ns.Navigator.ShowStepOnly()
    end
    ns.Fire("GUIDE_CHANGED")
end

function Guide.Start()
    local plan = Guide.BuildPlan()
    if #plan == 0 then
        ns.Dwarf.Print("guideNothing", true)
        return false
    end
    State().running = true
    ns.Dwarf.Say("guideStart", true)
    Follow(plan[1])
    return true
end

function Guide.Stop()
    State().running = false
    Guide.step = nil
    ns.Navigator.guideStep = nil
    ns.Navigator.Stop()
    ns.Fire("GUIDE_CHANGED")
end

function Guide.Skip()
    if not Guide.step then return end
    State().skipped[Guide.step.id] = time()
    Guide.Invalidate()
    Guide.Next(true)
end

function Guide.Next(skipped)
    local plan = Guide.BuildPlan()
    if not skipped then ns.Dwarf.Print("guideStepDone", true) end
    if #plan == 0 then
        ns.Dwarf.Print("guideNothing", true)
        Guide.Stop()
        return
    end
    Follow(plan[1])
end

-- Is the current step done? Called whenever something changes.
function Guide.Check()
    if not Guide.IsRunning() then return end
    local step = Guide.step
    if step.done() then
        Guide.Next()
    else
        ns.Fire("GUIDE_CHANGED")
    end
end

local queued = false
local function QueueCheck()
    if queued or not ns.db or not Guide.IsRunning() then return end
    queued = true
    C_Timer.After(1, function() queued = false; Guide.Check() end)
end
for _, m in ipairs({ "CHARACTER_UPDATED", "RECIPES_UPDATED", "PRICES_UPDATED", "LEARNED" }) do ns.On(m, QueueCheck) end
ns.RegisterEvent("BAG_UPDATE_DELAYED", QueueCheck)

-- Time spent farming counts towards how good each zone is for you.
local farmTicker
ns.On("GUIDE_CHANGED", function()
    if farmTicker then return end
    if not (C_Timer and C_Timer.NewTicker) then return end
    farmTicker = C_Timer.NewTicker(10, function()
        local step = Guide.IsRunning() and Guide.step
        if step and step.kind == "gather" then
            local map = Places.PlayerPos()
            if map == step.map and step.profKey then ns.Learn.AddFarmTime(step.profKey, map, 10) end
        end
    end)
end)

-- Carry on after a reload.
ns.On("PLAYER_READY", function()
    if ns.db and State().running then
        C_Timer.After(6, function() if not Guide.step then Guide.Start() end end)
    end
end)
