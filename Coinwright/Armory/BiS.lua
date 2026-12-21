--[[
  Coinwright - Best gear for your level
  Coinwright builds its own list, slot by slot, of the best gear it can
  find for your spec at your level and for the next 15 levels. It doesn't
  copy any website's list: it reads every item in QuestieDB (quest
  rewards, dungeon and named-monster drops, vendors), asks the game for
  each item's stats, and scores them with your spec's stat weights
  (Profile page). Items QuestieDB has no source for are world drops or
  crafts: those point you to the Auction House, or to the character on
  your roster who can craft them.

  For every slot it knows:
    now    the best item you can get at your level, and where from
    until  the level that item stays the best
    next   what replaces it, and from which level

  "Best" means the best Coinwright can find, not a guarantee: items with
  no source in QuestieDB (most world drops, crafts nobody on your roster
  has seen) only count once a scan or a recipe shows them.

  Per character: rec.bis (the last check), rec.gearHistory (suggestions).
]]

local _, ns = ...
local S = ns.SpecData

local BiS = {}
ns.BiS = BiS

BiS.AHEAD = 15          -- levels to look ahead
BiS.BEHIND = 20         -- older items can still be your best
BiS.GOOD = 0.97         -- within 3% of the best counts as best
BiS.state = "none"      -- none, reading, loading, ready, missing

local function Safe(fn, ...)
    if type(fn) ~= "function" then return nil end
    local r = { pcall(fn, ...) }
    if not r[1] then return nil end
    return select(2, unpack(r))
end

-- Slot groups, in the order the page lists them; inventory slots per group.
BiS.GROUPS = {
    { key = "Head", slots = { 1 } }, { key = "Neck", slots = { 2 } }, { key = "Shoulders", slots = { 3 } },
    { key = "Back", slots = { 15 } }, { key = "Chest", slots = { 5 } }, { key = "Wrists", slots = { 9 } },
    { key = "Hands", slots = { 10 } }, { key = "Waist", slots = { 6 } }, { key = "Legs", slots = { 7 } },
    { key = "Feet", slots = { 8 } }, { key = "Ring", slots = { 11, 12 } }, { key = "Trinket", slots = { 13, 14 } },
    { key = "Main hand", slots = { 16 } }, { key = "Off hand", slots = { 17 } }, { key = "Ranged", slots = { 18 } },
}
local GROUP_OF_SLOT = {}
for _, g in ipairs(BiS.GROUPS) do for _, s in ipairs(g.slots) do GROUP_OF_SLOT[s] = g.key end end
BiS.GROUP_OF_SLOT = GROUP_OF_SLOT

local LOC_GROUP = {
    INVTYPE_HEAD = "Head", INVTYPE_NECK = "Neck", INVTYPE_SHOULDER = "Shoulders", INVTYPE_CLOAK = "Back",
    INVTYPE_CHEST = "Chest", INVTYPE_ROBE = "Chest", INVTYPE_WRIST = "Wrists", INVTYPE_HAND = "Hands",
    INVTYPE_WAIST = "Waist", INVTYPE_LEGS = "Legs", INVTYPE_FEET = "Feet", INVTYPE_FINGER = "Ring",
    INVTYPE_TRINKET = "Trinket", INVTYPE_2HWEAPON = "Main hand", INVTYPE_WEAPONMAINHAND = "Main hand",
    INVTYPE_WEAPON = "Main hand", INVTYPE_WEAPONOFFHAND = "Off hand", INVTYPE_SHIELD = "Off hand",
    INVTYPE_HOLDABLE = "Off hand", INVTYPE_RANGED = "Ranged", INVTYPE_RANGEDRIGHT = "Ranged",
    INVTYPE_THROWN = "Ranged", INVTYPE_RELIC = "Ranged",
}
BiS.LOC_GROUP = LOC_GROUP

---------------------------------------------------------------------------
-- Where an item comes from (QuestieDB)
---------------------------------------------------------------------------
local function Side(faction) return faction == "Alliance" and "A" or faction == "Horde" and "H" or nil end

local function DungeonInfo(name)
    for _, d in ipairs(ns.LevelingData.dungeons or {}) do
        if d.name == name then return d end
    end
end

local function NpcName(lib, id) return Safe(lib.Npc.name, id) or ("monster " .. tostring(id)) end

-- When a place on the map makes sense for you: nil for the other faction's
-- land, otherwise the level from which the trip is worth it (another race's
-- starting zone only from 12; a zone from about its lowest level).
local function PlaceLevel(rec, map, at)
    if not map then return at end
    local own = Side(rec.faction)
    local info = ns.PlaceData.maps[map]
    if info and info.side and own and info.side ~= own then return nil end
    local name = ns.Places.MapName(map)
    local Z = ns.ZoneData
    local z = Z and Z.zones[name or ""]
    if z and z.side and rec.faction and z.side ~= rec.faction then return nil end
    -- another race's starting zone: not a trip you'd make for gear
    if Z and Z.starters[name or ""] and Z.home[rec.raceFile or ""] ~= name then return nil end
    -- another race's capital: worth the trip once you travel anyway
    if Z and Z.cities[name or ""] and ns.PlaceData.homeCity[rec.raceFile or ""] ~= map then at = math.max(at, 12) end
    local lv = ns.PlaceData.levels[map] or z
    if lv and lv[1] then at = math.max(at, lv[1] - 2) end
    return at
end
BiS.PlaceLevel = PlaceLevel

-- Returns a source { kind, at, where, quest, dungeon, npc, map } or nil
-- (nil: an item this character can't reach, like another faction's quest).
-- With `all` (a table), every source found goes in it instead (1.6.1: the
-- "Gear You Can Get" list shows every way, not just the first).
function BiS.Source(lib, id, eff, rec, all)
    local faction = rec.faction
    local own = Side(faction)
    local function Got(src)
        if all then all[#all + 1] = src return nil end
        return src
    end
    -- quest rewards
    for _, qid in ipairs(Safe(lib.Item.questRewards, id) or {}) do
        local q = ns.Quests and ns.Quests.byId and ns.Quests.byId[qid]
        local at = q and math.max(eff, q.req or 0, (q.level or 0) - 3)
        -- the route can't lead you through it (Forever's library book quests)
        if q and ns.Quests.Locatable and not ns.Quests.Locatable(q, rec) then at = nil end
        if at and not q.dungeon then
            local giver = ns.Quests.Givers and (ns.Quests.Givers(q, rec) or {})[1]
            at = PlaceLevel(rec, giver and giver.map, at)
            -- by the time you'd go there, the reward is long outgrown
            if at and at > eff + 6 then at = nil end
        end
        if at then
            local r = Got({ kind = q.dungeon and "dungeon quest" or "quest", at = at, quest = qid, dungeon = q.dungeon,
                where = string.format("reward of the quest %s (level %d)%s", q.name or "?", q.level or 0,
                    q.dungeon and (" in " .. q.dungeon) or "") })
            if r then return r end
            break
        end
    end
    -- drops: a dungeon boss, a named monster, or (with `all`) ordinary monsters
    local drops = Safe(lib.Item.npcDrops, id) or {}
    if #drops > 0 and (#drops <= 4 or all) then
        local dungeons = ns.Quests and ns.Quests.dungeonAreas or {}
        local found = false
        for _, npc in ipairs(drops) do
            if found then break end
            local spawns = Safe(lib.Npc.spawns, npc) or {}
            for area in pairs(spawns) do
                local dn = dungeons[area]
                if dn and not found then
                    local d = DungeonInfo(dn)
                    local far = d and d.side and d.side ~= faction
                    local r = Got({ kind = "dungeon", at = math.max(eff, d and d.min or ((Safe(lib.Npc.minLevel, npc) or 0) - 3)), dungeon = dn, npc = npc, far = far,
                        where = string.format("drops from %s in %s%s", NpcName(lib, npc), dn, far and " (in the other faction's land: a long trip)" or "") })
                    if r then return r end
                    found = true
                end
            end
            if not found then
                for _, spot in ipairs(ns.Places.Spots(spawns)) do
                    local at = PlaceLevel(rec, spot.map, math.max(eff, (Safe(lib.Npc.minLevel, npc) or 0) - 3))
                    if at and at <= eff + 6 then
                        local points = 0
                        for _, list in pairs(spawns) do points = points + #list end
                        local r = Got({ kind = "named", at = at, npc = npc, map = spot.map, x = spot.x, y = spot.y,
                            rank = Safe(lib.Npc.rank, npc) or 0, spawnCount = points, droppers = #drops,
                            where = string.format("drops from %s in %s", NpcName(lib, npc), ns.Places.MapName(spot.map)) })
                        if r then return r end
                        found = true
                        break
                    end
                end
            end
        end
        -- the monster lives somewhere off your level or in the other faction's land
        if #drops <= 4 and not all then
            return { kind = "auction", at = eff, where = "a drop in a zone off your path: look on the Auction House" }
        end
    end
    -- vendors
    for _, npc in ipairs(Safe(lib.Item.vendors, id) or {}) do
        local f = Safe(lib.Npc.friendlyToFaction, npc)
        if not f or not own or f == "AH" or f:find(own, 1, true) then
            local spot = ns.Places.Spots(Safe(lib.Npc.spawns, npc) or {})[1]
            -- a vendor with no place in the world is a holiday or event vendor
            local at = spot and PlaceLevel(rec, spot.map, eff)
            if at then
                local r = Got({ kind = "vendor", at = at, npc = npc, map = spot and spot.map, x = spot and spot.x, y = spot and spot.y,
                    where = string.format("sold by %s%s", NpcName(lib, npc), spot and (" in " .. ns.Places.MapName(spot.map)) or "") })
                if r then return r end
                break
            end
        end
    end
    if all then return nil end
    -- crafted by someone on your roster
    local who = ns.Recipes and ns.Recipes.WhoMakes and ns.Recipes.WhoMakes(id) or {}
    if who[1] then
        return { kind = "craft", at = eff, where = ns.Gear.CraftText(id) or "crafted" }
    end
    if #drops > 4 then
        return { kind = "auction", at = eff, where = "a world drop: look on the Auction House" }
    end
    return nil -- no source we know: left out until a scan or a recipe shows it
end

-- Every source QuestieDB knows for one item (quests, drops, vendors).
function BiS.AllSources(id, rec)
    local lib = ns.Places.QDB and ns.Places.QDB()
    if not lib or not lib.Item then return {} end
    rec = rec or ns.Character.GetCurrent()
    local req = Safe(lib.Item.requiredLevel, id) or 0
    local ilvl = Safe(lib.Item.itemLevel, id) or 0
    local eff = req > 0 and req or math.max(1, ilvl - 5)
    local all = {}
    BiS.Source(lib, id, eff, rec, all)
    return all
end

---------------------------------------------------------------------------
-- Reading the candidates (once per session, in small steps)
---------------------------------------------------------------------------
local candidates, indexedFor = nil, nil

local function Usable(rec, classID, subclassID)
    local class = rec.classFile or ""
    if classID == 4 then return (S.armor[class] or {})[subclassID or -1] ~= nil end
    if classID == 2 then
        for _, sub in ipairs(S.weapons[class] or {}) do if sub == subclassID then return true end end
    end
    return false
end

-- Items that aren't real loot for you: client art ("Monster - ..."), and the
-- copies Forever's data holds of older items under new numbers (the copy
-- of a raid item that a boar "drops" at level 1 is not something to chase).
BiS.HIGH_ID = 200000
function BiS.Skip(lib, id)
    local name = Safe(lib.Item.name, id)
    if not name or name:find("^Monster %- ") then return true end
    if id >= BiS.HIGH_ID then
        for _, other in ipairs(Safe(lib.Item.IdsByName, name) or {}) do
            if other < BiS.HIGH_ID then return true end
        end
    end
    return false
end

function BiS.Index(rec, onDone)
    local lib = ns.Places.QDB and ns.Places.QDB()
    if not lib or not lib.Item or not lib.Item.GetAllIds then BiS.state = "missing" return end
    if BiS.state == "reading" then return end
    local key = (rec.classFile or "") .. (rec.faction or "") .. (rec.raceFile or "")
    if candidates and indexedFor == key then if onDone then onDone() end return end
    BiS.state = "reading"
    local ids = Safe(lib.Item.GetAllIds) or {}
    local list, i = {}, 1
    local instant = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
    local function Step()
        for n = i, math.min(i + 500, #ids) do
            local id = ids[n]
            local cls = Safe(lib.Item.class, id)
            if cls == 2 or cls == 4 then
                local _, _, _, equipLoc, _, classID, subclassID = Safe(instant, id)
                classID, subclassID = classID or cls, subclassID or Safe(lib.Item.subClass, id)
                if LOC_GROUP[equipLoc or ""] and Usable(rec, classID, subclassID) and not BiS.Skip(lib, id) then
                    local req = Safe(lib.Item.requiredLevel, id) or 0
                    local ilvl = Safe(lib.Item.itemLevel, id) or 0
                    local eff = req > 0 and req or math.max(1, ilvl - 5)
                    if eff <= 60 then
                        local src = BiS.Source(lib, id, eff, rec)
                        if src then
                            list[#list + 1] = { id = id, loc = equipLoc, group = LOC_GROUP[equipLoc], at = math.min(60, src.at), src = src }
                        end
                    end
                end
            end
        end
        i = i + 501
        if i <= #ids then
            C_Timer.After(0, function() if not ns.Try("reading gear", Step) then BiS.state = "none" end end)
        else
            candidates, indexedFor = list, key
            BiS.count = #list
            BiS.state = "ready"
            if onDone then onDone() end
        end
    end
    if not ns.Try("reading gear", Step) then BiS.state = "none" end
end

function BiS.Candidates() return candidates or {} end

-- Read everything again (new quest data, or another character).
function BiS.Reset() candidates, indexedFor = nil, nil; BiS.state = "none" end

---------------------------------------------------------------------------
-- Choosing the best per slot and level
---------------------------------------------------------------------------
local function Item(c, info, score)
    return { id = c.id, name = info.name, link = info.link, score = score, at = c.at, kind = c.src.kind,
        where = c.src.where, quest = c.src.quest, dungeon = c.src.dungeon, npc = c.src.npc,
        map = c.src.map, x = c.src.x, y = c.src.y, loc = c.loc, reqLevel = info.reqLevel,
        rank = c.src.rank, spawnCount = c.src.spawnCount, droppers = c.src.droppers }
end

-- Auction House finds from your scans join the candidates.
local function WithWanted(rec, list)
    local out = {}
    for _, c in ipairs(list) do out[#out + 1] = c end
    for id, w in pairs(rec.wanted or {}) do
        local info = ns.Gear.Info(id)
        if info and LOC_GROUP[info.equipLoc or ""] then
            out[#out + 1] = { id = id, loc = info.equipLoc, group = LOC_GROUP[info.equipLoc], at = math.max(1, info.reqLevel or 1),
                src = { kind = "auction", where = "on the Auction House" .. (w.price and (", last seen for " .. ns.FormatMoney(w.price)) or "") } }
        end
    end
    -- what you wear always counts: once a bought item leaves the Auction House,
    -- the best can't drop below it (Joey's 1.7.3 report: two-hander lost, shields suggested)
    local have = {}
    for _, c in ipairs(out) do have[c.id] = true end
    for _, g in ipairs(BiS.GROUPS) do
        for _, slot in ipairs(g.slots) do
            local link = GetInventoryItemLink and GetInventoryItemLink("player", slot)
            local info = link and ns.Gear.Info(link)
            local id = info and info.id
            if id and not have[id] and LOC_GROUP[info.equipLoc or ""] then
                have[id] = true
                out[#out + 1] = { id = id, loc = info.equipLoc, group = LOC_GROUP[info.equipLoc], at = math.max(1, info.reqLevel or 1),
                    src = { kind = "worn", where = "you wear it" } }
            end
        end
    end
    return out
end

-- The best per group at one level from scored lists (sorted best first).
local function BestAt(byGroup, rec, level)
    local out = {}
    local function First(group, skip)
        for _, e in ipairs(byGroup[group] or {}) do
            if e.at <= level and e.id ~= skip and ns.Gear.CanUse(e.info, rec, level, true) then
                if not (group == "Off hand" and e.loc == "INVTYPE_WEAPON" and not (ns.Gear.CanDualWield({ classFile = rec.classFile, level = level }))) then
                    return e
                end
            end
        end
    end
    for _, g in ipairs(BiS.GROUPS) do
        local a = First(g.key)
        out[g.key] = a and { a } or {}
        if #g.slots == 2 and a then out[g.key][2] = First(g.key, a.id) end
    end
    -- one-handers can go in the off hand when you dual wield
    if ns.Gear.CanDualWield({ classFile = rec.classFile, level = level }) then
        local off = out["Off hand"][1]
        for _, e in ipairs(byGroup["Main hand"] or {}) do
            if e.loc == "INVTYPE_WEAPON" and e.at <= level and ns.Gear.CanUse(e.info, rec, level, true)
                and (not out["Main hand"][1] or e.id ~= out["Main hand"][1].id) then
                if not off or e.score > off.score then out["Off hand"] = { e } end
                break
            end
        end
    end
    -- a two-hander against a one-hander plus the off hand
    local main = out["Main hand"][1]
    if main and main.loc == "INVTYPE_2HWEAPON" then
        local one
        for _, e in ipairs(byGroup["Main hand"] or {}) do
            if e.loc ~= "INVTYPE_2HWEAPON" and e.at <= level and ns.Gear.CanUse(e.info, rec, level, true) then one = e break end
        end
        local off = out["Off hand"][1]
        if off and one and off.id == one.id then
            -- the same item can't be in both hands: the next best off hand
            off = nil
            local dual = ns.Gear.CanDualWield({ classFile = rec.classFile, level = level })
            local function Try(list, oneHandOnly)
                for _, e in ipairs(list or {}) do
                    if e.id ~= one.id and e.at <= level and ns.Gear.CanUse(e.info, rec, level, true)
                        and (not oneHandOnly or e.loc == "INVTYPE_WEAPON")
                        and not (e.loc == "INVTYPE_WEAPON" and not dual) then
                        if not off or e.score > off.score then off = e end
                        break
                    end
                end
            end
            Try(byGroup["Off hand"])
            if dual then Try(byGroup["Main hand"], true) end
        end
        local pair = (one and one.score or 0) + (off and off.score or 0)
        if one and pair > main.score then out["Main hand"] = { one } out["Off hand"] = off and { off } or {}
        else
            -- keep the one-hand setup too: it's what you use until you hold the two-hander
            out.pairMain, out.pairOff = one, off
            out["Off hand"] = {} out.twoHand = true
        end
    end
    return out
end

local function Score(rec, info)
    return ns.Gear.Score(info, rec)
end

-- Item stats never change: keep what the game told us.
local infoCache = {}
local function InfoOf(id)
    local info = infoCache[id]
    if info == nil then
        info = ns.Gear.Info(id)
        if info then infoCache[id] = info end
    end
    return info
end
BiS.InfoOf = InfoOf

local function WornScores(rec)
    local out = {}
    for _, g in ipairs(BiS.GROUPS) do
        local list = {}
        for _, slot in ipairs(g.slots) do
            local link = GetInventoryItemLink and GetInventoryItemLink("player", slot)
            local info = link and ns.Gear.Info(link)
            list[#list + 1] = { slot = slot, info = info, score = info and Score(rec, info) or 0 }
        end
        out[g.key] = list
    end
    return out
end

-- Works out rec.bis. Asks the game for item stats it hasn't loaded yet
-- and tries again a moment later (up to a few times). onDone(result).
local building = false
function BiS.Build(rec, onDone, tries)
    rec = rec or ns.Character.GetCurrent()
    if not rec then return end
    if not candidates then
        BiS.Index(rec, function() BiS.Build(rec, onDone, tries) end)
        return
    end
    if building and not tries then return end
    building = true
    BiS.state = "loading"
    tries = tries or 0
    local level = rec.level or 1
    local byGroup, missing = {}, 0
    for _, c in ipairs(WithWanted(rec, candidates)) do
        local seen = c.src.kind ~= "auction" or (ns.Prices and ns.Prices.GetAuction and ns.Prices.GetAuction(c.id))
        if seen and c.at <= math.min(60, level + BiS.AHEAD) and (c.at >= level - BiS.BEHIND or c.src.kind == "worn") then
            local info = InfoOf(c.id)
            if info and (info.quality or 0) >= 5 then info = nil -- legendaries aren't leveling gear
            elseif info then
                local score = Score(rec, info)
                if score > 0 then
                    local e = Item(c, info, score)
                    e.info = info
                    byGroup[c.group] = byGroup[c.group] or {}
                    table.insert(byGroup[c.group], e)
                end
            else
                missing = missing + 1
            end
        end
    end
    -- the game sends item data a little later: try again a few times
    if missing > 20 and tries < 4 then
        C_Timer.After(2, function() ns.Try("best gear", function() BiS.Build(rec, onDone, tries + 1) end) end)
        return
    end
    for _, list in pairs(byGroup) do table.sort(list, function(a, b) return a.score > b.score end) end
    local now = BestAt(byGroup, rec, level)
    local ahead = {}
    for L = level + 1, math.min(60, level + BiS.AHEAD) do ahead[L] = BestAt(byGroup, rec, L) end
    local worn = WornScores(rec)
    local wornMain = worn["Main hand"] and worn["Main hand"][1] and worn["Main hand"][1].info
    local holdingTwo = wornMain and wornMain.equipLoc == "INVTYPE_2HWEAPON"
    -- best is a two-hander you don't hold yet: the off hand is judged against
    -- the one-hand setup until you do
    local offNow = now.twoHand and not holdingTwo and now.pairOff
    local result = { level = level, spec = ns.Profile.Get(rec).spec, at = time(), slots = {}, twoHand = now.twoHand, unloaded = missing }
    for _, g in ipairs(BiS.GROUPS) do
        local best = now[g.key] or {}
        if g.key == "Off hand" and offNow then best = { offNow } end
        local entry = { best = {}, worn = {} }
        if g.key == "Off hand" and now.twoHand and now["Main hand"][1] then
            entry.twoHandMain = { id = now["Main hand"][1].id, name = now["Main hand"][1].name, where = now["Main hand"][1].where }
            entry.holdingTwo = holdingTwo and true or false
        end
        for n, b in ipairs(best) do
            local plain = {}
            for k, v in pairs(b) do if k ~= "info" then plain[k] = v end end
            entry.best[n] = plain
        end
        -- the best is an Auction House find: also keep the best item you can
        -- get another way (a quest, a vendor, a drop), if it's still an upgrade
        if best[1] and best[1].kind == "auction" then
            local wornLow
            for _, w in ipairs(worn[g.key] or {}) do if not wornLow or w.score < wornLow then wornLow = w.score end end
            for _, e in ipairs(byGroup[g.key] or {}) do
                if e.kind ~= "auction" and e.at <= level and e.id ~= best[1].id and (not best[2] or e.id ~= best[2].id)
                    and ns.Gear.CanUse(e.info, rec, level, true) and (wornLow or 0) < e.score * BiS.GOOD then
                    local plain = {}
                    for k, v in pairs(e) do if k ~= "info" then plain[k] = v end end
                    plain.pctOfBest = best[1].score > 0 and e.score / best[1].score or nil
                    entry.alt = plain
                    break
                end
            end
        end
        -- nothing yet: the first level something comes along
        if not best[1] then
            for L = level + 1, math.min(60, level + BiS.AHEAD) do
                local later = ahead[L][g.key]
                if later and later[1] then entry.firstAt, entry.first = L, { id = later[1].id, name = later[1].name, where = later[1].where } break end
            end
        end
        -- how long the first one lasts, and what comes next
        if best[1] then
            for L = level + 1, math.min(60, level + BiS.AHEAD) do
                local later = ahead[L][g.key]
                local nb = later and later[1]
                if nb and nb.id ~= best[1].id and nb.score > best[1].score * 1.03 then
                    entry.untilLevel, entry.swapAt = L - 1, L
                    entry.next = { id = nb.id, name = nb.name, at = L, where = nb.where, kind = nb.kind }
                    break
                end
            end
        end
        -- what you wear against it
        local status = "best"
        for n, w in ipairs(worn[g.key] or {}) do
            entry.worn[n] = { slot = w.slot, id = w.info and w.info.id, name = w.info and w.info.name, score = w.score }
            local target = best[n] or best[1]
            if g.key == "Off hand" and now.twoHand and not offNow then
                -- holding a two-hander: nothing to put here
            elseif target and w.score < target.score * BiS.GOOD and not (w.info and w.info.id == target.id) then
                status = w.info and "upgrade" or "empty"
            end
        end
        if not best[1] then status = (worn[g.key][1] and worn[g.key][1].info) and "best" or (entry.firstAt and "later" or "none") end
        if g.key == "Off hand" and now.twoHand and not offNow then status = "twohand" end
        entry.status = status
        result.slots[g.key] = entry
    end
    rec.bis = result
    building = false
    BiS.state = "ready"
    ns.Fire("BIS_UPDATED")
    if onDone then onDone(result) end
end

---------------------------------------------------------------------------
-- Reading the result
---------------------------------------------------------------------------
-- The group's entry for an inventory slot, and which of its two items.
function BiS.ForSlot(slot, rec)
    rec = rec or ns.Character.GetCurrent()
    local g = GROUP_OF_SLOT[slot]
    local e = g and rec and rec.bis and rec.bis.slots[g]
    if not e then return nil end
    local n = (slot == 12 or slot == 14) and 2 or 1
    return e, e.best[n] or e.best[1], g
end

-- Is the item in this inventory slot your best? "best", "upgrade", "empty", "twohand",
-- "later" (nothing yet, the first comes at e.firstAt), "none" (nothing in the next
-- levels) or "unknown" (not checked yet).
function BiS.SlotStatus(slot, rec)
    local e, best = BiS.ForSlot(slot, rec)
    if not e then return "unknown" end
    if e.status == "twohand" then return "twohand" end
    if not best then
        if e.status == "best" then return "best" end
        return e.firstAt and "later" or "none"
    end
    for _, w in ipairs(e.worn) do
        if w.slot == slot then
            if w.id == best.id or (w.score or 0) >= (best.score or 0) * BiS.GOOD then return "best" end
            return w.id and "upgrade" or "empty"
        end
    end
    return "unknown"
end

function BiS.Count(rec)
    local good, total = 0, 0
    for _, g in ipairs(BiS.GROUPS) do
        for _, slot in ipairs(g.slots) do
            local st = BiS.SlotStatus(slot, rec)
            if st ~= "unknown" and st ~= "twohand" and st ~= "later" and st ~= "none" then
                total = total + 1
                if st == "best" then good = good + 1 end
            end
        end
    end
    return good, total
end

local KIND_TEXT = { quest = "Quest", ["dungeon quest"] = "Dungeon quest", dungeon = "Dungeon", named = "Named monster",
    vendor = "Vendor", craft = "Craft", auction = "Auction House" }
BiS.KIND_TEXT = KIND_TEXT

-- "Head: Tunic of X (reward of the quest Y). Swap at level 28 for Z (...)."
function BiS.SwapText(e)
    if not (e and e.next) then return nil end
    local at = e.swapAt or e.next.at or ((e.untilLevel or 0) + 1)
    return string.format("Swap at level %d for %s (%s).", at, e.next.name or "?", e.next.where or "?")
end

function BiS.Describe(slot, rec)
    rec = rec or ns.Character.GetCurrent()
    local e, best, g = BiS.ForSlot(slot, rec)
    if not e then return nil end
    if e.status == "twohand" and g == "Off hand" then
        local main = e.twoHandMain or (rec.bis.slots["Main hand"] and rec.bis.slots["Main hand"].best[1])
        if e.holdingTwo then
            return string.format("Off hand: free, because you hold a two-hander%s.", main and (" (" .. (main.name or "?") .. " is your best)") or "")
        end
        return string.format("Off hand: nothing needed. Your best main hand is the two-hander %s (%s), and it uses both hands.",
            main and main.name or "?", main and main.where or "?")
    end
    if not best then
        if e.firstAt then
            return string.format("%s: nothing for this slot at your level yet. The first comes at level %d: %s (%s).", g, e.firstAt, e.first.name or "?", e.first.where or "?")
        end
        if e.status == "best" then return g .. ": what you wear is the best I can find." end
        return string.format("%s: nothing for this slot within the next %d levels.", g, BiS.AHEAD)
    end
    local text = string.format("%s: %s (%s).", g, best.name or "?", best.where or "?")
    local swap = BiS.SwapText(e)
    if swap then text = text .. " " .. swap end
    if g == "Off hand" and e.twoHandMain and not e.holdingTwo then
        text = text .. string.format(" Keep it until you get %s (%s): that two-hander beats a one-hander and %s together, and then the off hand stays empty.",
            e.twoHandMain.name or "?", e.twoHandMain.where or "?", best.name or "this")
    end
    return text
end

---------------------------------------------------------------------------
-- Reminders and history
---------------------------------------------------------------------------
local function History(rec)
    rec.gearHistory = rec.gearHistory or {}
    return rec.gearHistory
end

function BiS.History(rec)
    rec = rec or ns.Character.GetCurrent()
    return rec and History(rec) or {}
end

-- What's missing: { {slot, group, best, worn, text}, ... }
function BiS.Missing(rec)
    rec = rec or ns.Character.GetCurrent()
    local out = {}
    if not rec or not rec.bis then return out end
    for _, g in ipairs(BiS.GROUPS) do
        for _, slot in ipairs(g.slots) do
            local st = BiS.SlotStatus(slot, rec)
            if st == "upgrade" or st == "empty" then
                local e, best = BiS.ForSlot(slot, rec)
                out[#out + 1] = { slot = slot, group = g.key, best = best, status = st, text = BiS.Describe(slot, rec),
                    alt = best and best.kind == "auction" and e.alt or nil }
            end
        end
    end
    return out
end

-- A pop-up for upgrades you haven't been told about at this level.
-- force: "Check my gear" (says everything, even what you've seen).
function BiS.Remind(rec, force)
    rec = rec or ns.Character.GetCurrent()
    if not rec or not rec.bis then return end
    if InCombatLockdown and InCombatLockdown() then
        local f = CreateFrame("Frame")
        f:RegisterEvent("PLAYER_REGEN_ENABLED")
        f:SetScript("OnEvent", function(self) self:UnregisterAllEvents(); BiS.Remind(rec, force) end)
        return
    end
    local told = rec.gearTold or {}
    rec.gearTold = told
    local missing = BiS.Missing(rec)
    local fresh = {}
    for _, m in ipairs(missing) do
        local key = (m.best and m.best.id or 0) .. ":" .. m.slot
        if force or not told[key] then fresh[#fresh + 1] = m end
        told[key] = rec.level
    end
    local good, total = BiS.Count(rec)
    if #fresh == 0 then
        if force then
            ns.Popup.Show({ title = "Your Gear", dwarf = "guideAsk",
                text = string.format("Every slot I know about is the best I can find for your %s at level %d (%d of %d).%s",
                    rec.bis.spec or "spec", rec.level or 1, good, total,
                    (rec.bis.unloaded or 0) > 20 and "\n\nThe game hadn't sent me every item yet; I'll check again on your next level." or ""),
                accept = "Good" })
        end
        return
    end
    local lines = {}
    local h = History(rec)
    for n, m in ipairs(fresh) do
        if n <= 6 then lines[#lines + 1] = "- " .. (m.text or m.group) end
        table.insert(h, 1, { t = time(), level = rec.level, group = m.group, id = m.best and m.best.id, name = m.best and m.best.name,
            where = m.best and m.best.where, kind = m.best and m.best.kind })
    end
    while #h > 60 do table.remove(h) end
    if #fresh > 6 then lines[#lines + 1] = string.format("...and %d more on the Gear page.", #fresh - 6) end
    -- the "Get it?" list: every missing item with its ways to get it
    if ns.AcquireUI and ns.AcquireUI.Show(rec, force) then return end
    ns.Popup.Show({
        title = "Gear Upgrades You Can Get",
        dwarf = "guideAsk",
        text = string.format("%d of %d slots are already the best I can find for your %s at level %d. These can be better:\n\n%s\n\nThe Gear page (Armory) keeps this list, and the history of what I've suggested.",
            good, total, rec.bis.spec or "spec", rec.level or 1, table.concat(lines, "\n")),
        accept = "Show me", onAccept = function() ns.Journal.Open("gear") end,
        cancel = "Later",
    })
    ns.Fire("BIS_UPDATED")
end

-- "Check my gear": build now and say everything.
function BiS.Check()
    local rec = ns.Character.GetCurrent()
    if not rec then return end
    if BiS.state == "missing" or not (ns.Places.QDB and ns.Places.QDB()) then
        ns.Print("Checking your gear needs Questie (it holds the quest and dungeon items). Install it from CurseForge.")
    end
    ns.Print("Checking your gear against every item I know for your level...")
    BiS.Build(rec, function() BiS.Remind(rec, true) end)
end

---------------------------------------------------------------------------
-- Keeping it fresh: on login, level up, spec change and new gear
---------------------------------------------------------------------------
local pending
local function Soon(remind, delay)
    if pending then return end
    pending = true
    C_Timer.After(delay or 3, function()
        pending = false
        local rec = ns.Character.GetCurrent()
        if not rec or ns.db.settings.gearReminders == false and remind then remind = false end
        if rec and ns.Places.QDB and ns.Places.QDB() and (not ns.Quests or ns.Quests.state == "ready") then
            ns.Try("best gear", function() BiS.Build(rec, function() if remind then BiS.Remind(rec) end end) end)
        end
    end)
end
BiS.Soon = Soon
ns.On("QUESTS_READY", function() BiS.Reset(); Soon(true, 10) end)
ns.RegisterEvent("PLAYER_LEVEL_UP", function() Soon(true, 6) end)
ns.On("PROFILE_CHANGED", function(key) if key == "spec" or key == "statWeights" then Soon(true) end end)
ns.On("WANTED_UPDATED", function() Soon(false) end)
ns.RegisterEvent("PLAYER_EQUIPMENT_CHANGED", function() if not (InCombatLockdown and InCombatLockdown()) then Soon(false, 2) end end)
