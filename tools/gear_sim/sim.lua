-- Gear sim: real QuestieDB (Forever) + Coinwright's best-gear engine.
-- Run from a QuestieDB checkout:  lua5.1 <coinwright>/tools/gear_sim/sim.lua [class] [level]
-- Offline there is no item data from the game, so equip slots and stats are
-- made up from QuestieDB's item level: this checks sources and timing, not scores.
local CLASS = arg[1] or "WARRIOR"
local LEVEL = tonumber(arg[2] or "20")
local RACES = { Dwarf = { 3, "Alliance" }, Human = { 1, "Alliance" }, Orc = { 2, "Horde" }, Troll = { 8, "Horde" }, Gnome = { 7, "Alliance" },
    Undead = { 5, "Horde" }, Tauren = { 6, "Horde" }, NightElf = { 4, "Alliance" } }
local RACE = arg[3] or "Orc"
local RID, FACTION = RACES[RACE][1], RACES[RACE][2]
local client = dofile("emulator/client.lua")
local emulator = dofile("emulator/metadata.lua")
local config = dofile("src/config.lua")
client.reset()
client.install({ expansion = "Forever", gameType = "forever", faction = FACTION, classFile = CLASS, classId = 1,
    className = CLASS, raceName = RACE, raceFile = RACE, raceId = RID, level = LEVEL })
emulator.loadAddon("QuestieDB.toc", config.addonName)
local REAL_GET = GetLibQuestieDB
local LIB = REAL_GET(6, "Coinwright")
P = { race = RACE, raceFile = RACE, raceId = RID, faction = FACTION, className = CLASS, classFile = CLASS, classId = 1 }
SIM_LEVEL = LEVEL
dofile((os.getenv("COINWRIGHT_DIR") or "/home/user/coinwright") .. "/tools/route_sim/stubs.lua")
GetLibQuestieDB = function(c, w) return REAL_GET(c, w) end
local function Pump()
    local n = 0
    while #TIMERS > 0 do local fn = table.remove(TIMERS, 1); fn(); n = n + 1; if n > 200000 then error("timer storm") end end
end
-- made-up item data from QuestieDB
local LOCS = { [1] = { "INVTYPE_HEAD", "INVTYPE_CHEST", "INVTYPE_LEGS", "INVTYPE_FEET", "INVTYPE_HAND", "INVTYPE_WRIST", "INVTYPE_WAIST", "INVTYPE_SHOULDER" } }
local function Loc(id)
    local cls, sub = LIB.Item.class(id), LIB.Item.subClass(id)
    if cls == 2 then return (sub == 1 or sub == 5 or sub == 8 or sub == 6 or sub == 10) and "INVTYPE_2HWEAPON" or (sub == 2 or sub == 3 or sub == 18) and "INVTYPE_RANGED" or "INVTYPE_WEAPON" end
    if sub == 6 then return "INVTYPE_SHIELD" end
    if sub == 0 then local m = { "INVTYPE_FINGER", "INVTYPE_NECK", "INVTYPE_TRINKET", "INVTYPE_CLOAK" }; return m[id % 4 + 1] end
    return LOCS[1][id % 8 + 1]
end
C_Item = C_Item or {}
C_Item.GetItemInfoInstant = function(id) return id, "", "", Loc(id), 0, LIB.Item.class(id), LIB.Item.subClass(id) end
C_Item.GetItemInfo = function(id)
    if type(id) == "string" then id = tonumber(id:match("item:(%d+)")) end
    local name = LIB.Item.name(id)
    if not name then return nil end
    return name, "item:" .. id, 2, LIB.Item.itemLevel(id), LIB.Item.requiredLevel(id) or 0, "", "", 1, Loc(id), 0, 0, LIB.Item.class(id), LIB.Item.subClass(id)
end
C_Item.GetItemStats = function(link)
    local id = tonumber(link:match("item:(%d+)"))
    local il = LIB.Item.itemLevel(id) or 1
    return { ITEM_MOD_STRENGTH_SHORT = math.floor(il / 3), ITEM_MOD_STAMINA_SHORT = math.floor(il / 4) }
end
C_TooltipInfo = nil
local MAPNAMES = { [1426] = "Dun Morogh", [1429] = "Elwynn Forest", [1438] = "Teldrassil", [1411] = "Durotar", [1412] = "Mulgore",
    [1420] = "Tirisfal Glades", [1455] = "Ironforge", [1453] = "Stormwind City", [1457] = "Darnassus", [1454] = "Orgrimmar",
    [1456] = "Thunder Bluff", [1458] = "Undercity", [1432] = "Loch Modan", [1436] = "Westfall", [1439] = "Darkshore",
    [1413] = "The Barrens", [1421] = "Silverpine Forest", [2521] = "Zephras Isle", [1437] = "Wetlands", [1433] = "Redridge Mountains",
    [1431] = "Duskwood", [1440] = "Ashenvale", [1442] = "Stonetalon Mountains", [1424] = "Hillsbrad Foothills", [1434] = "Stranglethorn Vale",
    [1450] = "Moonglade", [2482] = "Mount Hyjal", [2524] = "Darkspear Islands" }
C_Map.GetMapInfo = function(id) return { name = MAPNAMES[id] or ("Map" .. id) } end
local ev = frames[1]._scripts.OnEvent
ev(frames[1], "ADDON_LOADED", "Coinwright")
ev(frames[1], "PLAYER_LOGIN")
Pump()
local NS = NS
local rec = NS.Character.GetCurrent()
rec.level = LEVEL
NS.Quests.Index(); Pump()
NS.BiS.Reset()
local t0 = os.clock()
NS.BiS.Index(rec); Pump()
print(string.format("indexed %d candidates in %.2fs (state %s)", NS.BiS.count or 0, os.clock() - t0, NS.BiS.state))
local kinds = {}
for _, c in ipairs(NS.BiS.Candidates()) do kinds[c.src.kind] = (kinds[c.src.kind] or 0) + 1 end
for k, v in pairs(kinds) do print("  " .. k, v) end
t0 = os.clock()
NS.BiS.Build(rec); Pump()
print(string.format("built in %.2fs", os.clock() - t0))
for id, q in pairs(NS.Quests.byId) do if q.name == "Rare Books" then
    local g = NS.Quests.Givers(q, rec)[1]
    print("Rare Books", id, NS.Quests.Locatable(q, rec), g and g.map, #NS.Quests.Objectives(q))
    for _, o in ipairs(NS.Quests.Objectives(q)) do print("  obj", o.kind, o.name, o.spots and #o.spots, o.worldDrop) end
end end
for _, g in ipairs(NS.BiS.GROUPS) do
    print(NS.BiS.Describe(g.slots[1], rec), "[" .. tostring(rec.bis.slots[g.key].status) .. "]")
end

-- 1.6: every way to get each missing item, from real QuestieDB data
print("== ways to get it ==")
local problems = 0
local asks = NS.Acquire.ToAsk(rec)
for _, a in ipairs(asks) do
    print(string.format("%s (%s): %s", a.name or "?", a.group or "?", NS.Acquire.Compare(a.options)))
    local e = select(2, NS.BiS.ForSlot(a.slot, rec))
    if e and e.kind == "named" then print(string.format("   dropper rank %s, %s spawn points, %s droppers", tostring(e.rank), tostring(e.spawnCount), tostring(e.droppers))) end
    for _, o in ipairs(a.options) do
        print("   " .. (o.text or o.kind) .. (o.place and string.format("  @%s %.2f %.2f", tostring(o.place.map), o.place.x or 0, o.place.y or 0) or "  (no place)"))
        if (o.kind == "quest" or o.kind == "vendor" or o.kind == "named") and not o.place and not o.blocked then
            problems = problems + 1
            print("   PROBLEM: no place for the arrow")
        end
    end
    -- choosing it must give the arrow a step (or say why not)
    NS.Acquire.Get(rec, a.id, a.slot, a.options[1], a.name)
end
-- 1.7.1: an Auction House find for every slot: the best item you can get another way shows beside it
do
    rec.gearPlan, rec.wanted = {}, {}
    local realAH = NS.Prices.GetAuction
    NS.Prices.GetAuction = function(id) return rec.wanted[id] and 5000 or realAH(id) end
    -- a strong made-up find per group: the highest item level QuestieDB has a little above your level
    local byLoc = {}
    for _, id in ipairs(LIB.Item.GetAllIds()) do
        local il, req = LIB.Item.itemLevel(id) or 0, LIB.Item.requiredLevel(id) or 0
        if req <= LEVEL and req >= LEVEL - 3 and il > 0 and id < 200000 and (LIB.Item.class(id) == 4 or LIB.Item.class(id) == 2) then
            local loc = Loc(id)
            if not byLoc[loc] or il > byLoc[loc][2] then byLoc[loc] = { id, il } end
        end
    end
    for _, v in pairs(byLoc) do rec.wanted[v[1]] = { price = 5000 } end
    NS.BiS.Build(rec); Pump()
    local withAlt, total = 0, 0
    for _, m in ipairs(NS.BiS.Missing(rec)) do
        if m.best and m.best.kind == "auction" then
            total = total + 1
            if m.alt then withAlt = withAlt + 1 end
        end
    end
    local alts = 0
    for _, a in ipairs(NS.Acquire.ToAsk(rec)) do
        for _, o in ipairs(a.options) do if o.altItem then alts = alts + 1 print("   " .. a.name .. ": " .. o.text) break end end
    end
    print(string.format("== AH finds: %d missing slots pick an AH item, %d have another item beside it, %d shown", total, withAlt, alts))
    if withAlt ~= alts then problems = problems + 1 print("   PROBLEM: an other item didn't show") end
    NS.Prices.GetAuction = realAH
    rec.wanted, rec.gearPlan = {}, {}
    NS.BiS.Build(rec); Pump()
    for _, a in ipairs(asks) do NS.Acquire.Get(rec, a.id, a.slot, a.options[1], a.name) end
end

-- 1.7.1: where to farm a random world drop of about your level
print("== world drop farm spots ==")
-- stand in your race's starting zone (the test world is flat: other maps can't be told apart by distance)
local HOME = { Dwarf = 1426, Gnome = 1426, Human = 1429, NightElf = 1438, Orc = 1411, Troll = 1411, Tauren = 1412, Undead = 1420 }
PLAYER_MAP, PLAYER_X, PLAYER_Y = HOME[RACE], 0.5, 0.5
for _, il in ipairs({ math.max(1, LEVEL - 2), LEVEL, LEVEL + 2 }) do
    local spot = NS.Acquire.WorldDropSpot({ itemLevel = il }, rec)
    if spot then
        local ok = NS.BiS.PlaceLevel(rec, spot.map, 1)
        print(string.format("  item level %d: %s (level %d-%d) in %s @%.2f %.2f, loop %d%s", il, spot.name or "?", spot.lo, spot.hi,
            MAPNAMES[spot.map] or ("Map" .. spot.map), spot.x, spot.y, spot.loop and #spot.loop or 0, ok and "" or "  PROBLEM: a zone you wouldn't go to"))
        if not ok or spot.hi > LEVEL + 2 then problems = problems + 1 end
    else
        print(string.format("  item level %d: no camp found  PROBLEM", il))
        problems = problems + 1
    end
end
local steps = NS.Acquire.Steps(rec)
local planned = 0
for _ in pairs(rec.gearPlan or {}) do planned = planned + 1 end
for _, s in ipairs(steps) do
    print(string.format("  step %-12s %s%s", s.kind or "?", s.title or "?", (s.place or s.loop) and "" or "  (no place)"))
    if not s.title or s.title == "" then problems = problems + 1 print("   PROBLEM: step without a title") end
end
print(string.format("== %d items, %d planned, %d steps, %d problems", #asks, planned, #steps, problems))
