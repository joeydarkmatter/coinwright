-- Route simulation: real QuestieDB (Forever) + Coinwright's planner.
-- Run from a QuestieDB checkout (github.com/Questie/QuestieDB):  lua5.1 <coinwright>/tools/route_sim/sim.lua <persona> [maxLevel]
local PERSONAS = {
    dwarf   = { race = "Dwarf", raceFile = "Dwarf", raceId = 3, faction = "Alliance", className = "Warrior", classFile = "WARRIOR", classId = 1, map = 1426, x = 0.290, y = 0.715 },
    gnome   = { race = "Gnome", raceFile = "Gnome", raceId = 7, faction = "Alliance", className = "Mage", classFile = "MAGE", classId = 8, map = 1426, x = 0.290, y = 0.715 },
    human   = { race = "Human", raceFile = "Human", raceId = 1, faction = "Alliance", className = "Paladin", classFile = "PALADIN", classId = 2, map = 1429, x = 0.482, y = 0.425 },
    nelf    = { race = "Night Elf", raceFile = "NightElf", raceId = 4, faction = "Alliance", className = "Hunter", classFile = "HUNTER", classId = 3, map = 1438, x = 0.586, y = 0.440 },
    orc     = { race = "Orc", raceFile = "Orc", raceId = 2, faction = "Horde", className = "Warrior", classFile = "WARRIOR", classId = 1, map = 1411, x = 0.435, y = 0.690 },
    troll   = { race = "Troll", raceFile = "Troll", raceId = 8, faction = "Horde", className = "Priest", classFile = "PRIEST", classId = 5, map = 1411, x = 0.435, y = 0.690 },
    tauren  = { race = "Tauren", raceFile = "Tauren", raceId = 6, faction = "Horde", className = "Druid", classFile = "DRUID", classId = 11, map = 1412, x = 0.448, y = 0.770 },
    undead  = { race = "Undead", raceFile = "Scourge", raceId = 5, faction = "Horde", className = "Rogue", classFile = "ROGUE", classId = 4, map = 1420, x = 0.305, y = 0.660 },
    skyA    = { race = "Skyborne", raceFile = "Skyborne", raceId = 95, faction = "Alliance", className = "Warrior", classFile = "WARRIOR", classId = 1, map = 2521 },
    skyH    = { race = "Skyborne", raceFile = "Skyborne", raceId = 96, faction = "Horde", className = "Warrior", classFile = "WARRIOR", classId = 1, map = 2521 },
}
local who = arg[1] or "dwarf"
local MAXLEVEL = tonumber(arg[2] or "10")
P = assert(PERSONAS[who], "persona?")
SIM_LEVEL = 1

-- 1. the real QuestieDB, loaded as this character
local client = dofile("emulator/client.lua")
local emulator = dofile("emulator/metadata.lua")
local config = dofile("src/config.lua")
client.reset()
client.install({ expansion = "Forever", gameType = "forever", faction = P.faction, classFile = P.classFile, classId = P.classId,
    className = P.className, raceName = P.race, raceFile = P.raceFile, raceId = P.raceId, level = 1 })
emulator.loadAddon("QuestieDB.toc", config.addonName)
local REAL_GET = GetLibQuestieDB
local LIB = REAL_GET(6, "Coinwright")

-- 2. rough world layout (yards): continent, centre x, centre y, width, height
local R = {
    -- Eastern Kingdoms (0)
    [1420] = { 0, 2000, 1500, 4518, 3012 }, [1458] = { 0, 2300, 2000, 959, 640 }, [1421] = { 0, 1300, 4300, 4200, 2800 },
    [1424] = { 0, 3400, 5600, 3200, 2133 }, [1416] = { 0, 3600, 3700, 2800, 1866 }, [1422] = { 0, 5000, 1800, 4300, 2866 },
    [1423] = { 0, 8400, 1800, 4031, 2687 }, [1417] = { 0, 6000, 5800, 3600, 2400 }, [1425] = { 0, 7600, 3900, 3850, 2566 },
    [1437] = { 0, 6400, 8300, 4135, 2756 }, [1432] = { 0, 7800, 10500, 2758, 1839 }, [1426] = { 0, 5100, 11500, 4925, 3283 },
    [1455] = { 0, 5700, 11200, 790, 527 }, [1418] = { 0, 8800, 12400, 2487, 1658 }, [1427] = { 0, 6600, 12700, 2231, 1487 },
    [1428] = { 0, 6800, 13900, 3152, 2101 }, [1433] = { 0, 7600, 15100, 2170, 1447 }, [1429] = { 0, 4700, 14600, 3470, 2314 },
    [1453] = { 0, 3200, 13900, 1737, 1158 }, [1436] = { 0, 2700, 16600, 3500, 2333 }, [1431] = { 0, 4900, 17000, 2700, 1800 },
    [1430] = { 0, 6400, 17300, 2500, 1666 }, [1435] = { 0, 8000, 17000, 2293, 1529 }, [1419] = { 0, 8800, 18800, 3350, 2233 },
    [1434] = { 0, 3800, 20500, 6381, 4254 },
    -- Kalimdor (1)
    [1438] = { 1, 2600, 500, 5091, 3393 }, [1457] = { 1, 1900, 0, 1058, 705 }, [1439] = { 1, 4600, 3600, 6550, 4366 },
    [1440] = { 1, 5200, 7400, 5766, 3843 }, [1442] = { 1, 3200, 9300, 4883, 3254 }, [1447] = { 1, 9800, 6200, 5070, 3380 },
    [1411] = { 1, 11000, 9800, 5287, 3525 }, [1454] = { 1, 10400, 7900, 1739, 1159 }, [1413] = { 1, 7600, 13300, 10133, 6756 },
    [1412] = { 1, 5600, 16700, 5137, 3425 }, [1456] = { 1, 4600, 15700, 1043, 695 }, [1443] = { 1, 1800, 12800, 4495, 2997 },
    [1445] = { 1, 10200, 16600, 5250, 3500 }, [1441] = { 1, 7800, 19800, 4400, 2933 },
    -- Zephras Isle: own island
    [2521] = { 7, 0, 0, 3000, 2000 },
}
local function WorldXY(map, x, y)
    local r = R[map]
    if not r then return nil end
    return r[1], r[2] - r[4] / 2 + x * r[4], r[3] - r[5] / 2 + y * r[5]
end

-- 3. Coinwright with stubbed game
dofile((os.getenv("COINWRIGHT_DIR") or "/home/user/coinwright") .. "/tools/route_sim/stubs.lua")
GetLibQuestieDB = function(c, w) return REAL_GET(c, w) end
local function Pump()
    local n = 0
    while #TIMERS > 0 do
        local fn = table.remove(TIMERS, 1)
        fn(); n = n + 1
        if n > 100000 then error("timer storm") end
    end
end

PLAYER_MAP, PLAYER_X, PLAYER_Y = P.map, P.x or 0.5, P.y or 0.5
C_Map.GetBestMapForUnit = function() return PLAYER_MAP end
C_Map.GetPlayerMapPosition = function() return CreateVector2D(PLAYER_X, PLAYER_Y) end
C_Map.GetWorldPosFromMapPos = function(map, v)
    local c, wx, wy = WorldXY(map, v.x, v.y)
    if not c then return nil end
    return c, CreateVector2D(wx, wy)
end
local MAPNAMES = { [1426] = "Dun Morogh", [1429] = "Elwynn Forest", [1438] = "Teldrassil", [1411] = "Durotar", [1412] = "Mulgore",
    [1420] = "Tirisfal Glades", [1455] = "Ironforge", [1453] = "Stormwind City", [1457] = "Darnassus", [1454] = "Orgrimmar",
    [1456] = "Thunder Bluff", [1458] = "Undercity", [1432] = "Loch Modan", [1436] = "Westfall", [1439] = "Darkshore",
    [1413] = "The Barrens", [1421] = "Silverpine Forest", [2521] = "Zephras Isle", [1437] = "Wetlands", [1433] = "Redridge Mountains",
    [1431] = "Duskwood", [1440] = "Ashenvale", [1442] = "Stonetalon Mountains", [1424] = "Hillsbrad Foothills" }
C_Map.GetMapInfo = function(id) return { name = MAPNAMES[id] or ("Map" .. id) } end
GetRealZoneText = function() return MAPNAMES[PLAYER_MAP] or "?" end

QUEST_LOG, COMPLETED = {}, {}
C_QuestLog.GetMaxNumQuestsCanAccept = function() return 20 end
C_QuestLog.GetQuestObjectives = function(id)
    for _, q in ipairs(QUEST_LOG) do
        if q.id == id then
            local out = {}
            for i, o in ipairs(q.objectives) do out[i] = { text = o.text, finished = o.done, numFulfilled = o.done and 1 or 0, numRequired = 1 } end
            return out
        end
    end
    return {}
end

local ev = frames[1]._scripts.OnEvent
ev(frames[1], "ADDON_LOADED", "Coinwright")
ev(frames[1], "PLAYER_LOGIN")
Pump()
local NS = NS
local Q, Lev = NS.Quests, NS.Leveling
local rec = NS.Character.GetCurrent()
rec.level = 1
NS.Quests.Index(); Pump()
print(string.format("== %s %s %s: %d quests usable, Questie %s", P.faction, P.race, P.className, Q.count, tostring(Q.state)))

-- Skyborne: start at the giver of the lowest Skyborne-only quest on Zephras Isle
if not P.x then
    local best
    for id, q in pairs(Q.byId) do
        local g = Q.Givers(q, rec)
        for _, s in ipairs(g) do if s.map == 2521 and q.req <= 1 and (not best or q.level < best.level) then best = q; P.x, P.y = s.x, s.y end end
    end
    PLAYER_X, PLAYER_Y = P.x or 0.5, P.y or 0.5
    print("Skyborne start near", best and best.name, PLAYER_X, PLAYER_Y)
end

-- 4. play
local XP = NS.LevelingData and NS.LevelingData.xp
local D = NS.LevelingData or {}
local xpNeed = { 400, 900, 1400, 2100, 2800, 3600, 4500, 5400, 6500, 7600, 8800, 10100, 11400, 12900, 14400, 16000, 17700, 19400, 21300 }
local xp, totalYards, minutes = 0, 0, 0
local lastPos = { map = PLAYER_MAP, x = PLAYER_X, y = PLAYER_Y }
local function MoveTo(place)
    local d = Q.Distance(lastPos, place)
    if d then totalYards = totalYards + d; minutes = minutes + d / (7 * 60) else minutes = minutes + 5 end
    if place.map ~= PLAYER_MAP then
        print(string.format("     (travel %s -> %s)  why: %s", MAPNAMES[PLAYER_MAP] or PLAYER_MAP, MAPNAMES[place.map] or place.map, tostring(NS.Leveling.why)))
        if os.getenv("PROBE") then
            for id, q in pairs(Q.byId) do
                if q.name == os.getenv("PROBE") then
                    local ok, r = Lev.Worth(q, rec)
                    print("        probe", id, q.level, q.req, Q.WhyNot(q, rec, (Q.Log())), ok, r, #Q.Givers(q, rec), Q.IsGrey(q, rec.level))
                    for _, p in ipairs(q.preGroup or {}) do print("          preGroup", p, Q.byId[p] and Q.byId[p].name, COMPLETED[p]) end
                    for _, p in ipairs(q.preSingle or {}) do print("          preSingle", p, Q.byId[p] and Q.byId[p].name, COMPLETED[p]) end
                end
            end
        end
        if os.getenv("PROBEMAP") and PLAYER_MAP == tonumber(os.getenv("PROBEMAP")) then
            local log = (Q.Log())
            for id, q in pairs(Q.byId) do
                local g = Q.Givers(q, rec)
                if g[1] and g[1].map == PLAYER_MAP and not COMPLETED[id] then
                    local ok, r = Lev.Worth(q, rec)
                    print(string.format("        zq %d %-30s L%d r%d why=%s worth=%s %s", id, q.name, q.level, q.req, tostring(Q.WhyNot(q, rec, log)), tostring(ok), tostring(r)))
                end
            end
        end
        if os.getenv("HUBS") then
            for i, h in ipairs(NS.Leveling.lastHubs or {}) do
                if i > 4 then break end
                print(string.format("        hub %s %dq xp%d %.0fmin fit%.2f score%.2f", h.zone or "?", #h.quests, h.xp, h.minutes, h.fit, h.score))
            end
        end
    end
    PLAYER_MAP, PLAYER_X, PLAYER_Y = place.map, place.x, place.y
    lastPos = { map = place.map, x = place.x, y = place.y }
end
local function Gain(n, why)
    xp = xp + n
    while xpNeed[rec.level] and xp >= xpNeed[rec.level] do
        xp = xp - xpNeed[rec.level]
        rec.level = rec.level + 1; SIM_LEVEL = rec.level
        print(string.format("  ** level %d (%.0f min)", rec.level, minutes))
    end
end
local function LogEntry(id) for i, e in ipairs(QUEST_LOG) do if e.id == id then return e, i end end end
local function Refresh() Q.ForgetLog(); Q.completed = nil end

local seen, stalls, steps = {}, 0, 0
local turned, rejects = {}, {}
while rec.level < MAXLEVEL and steps < 800 do
    Refresh()
    NS.Leveling.why = nil; NS.Leveling.lastHubs = nil
    local plan = Lev.PlanNow(rec)
    local step = plan[1]
    if not step then
        print("  !! no steps at level " .. rec.level .. ": " .. tostring(Lev.why))
        break
    end
    steps = steps + 1
    seen[step.id] = (seen[step.id] or 0) + 1
    if seen[step.id] > 3 then print("  !! loop on " .. step.id .. " " .. step.title) break end
    local q = Q.byId[step.quest]
    MoveTo(step.place)
    if step.kind == "pickup" then
        local objs = Q.Objectives(q)
        local e = { id = q.id, title = q.name, level = q.level, objectives = {} }
        for i, o in ipairs(objs) do e.objectives[i] = { text = (o.name or "?"), done = false, kind = o.kind } end
        e.complete = #objs == 0
        QUEST_LOG[#QUEST_LOG + 1] = e
        minutes = minutes + 0.3
        print(string.format("  [%d] pick  %-38s L%d/r%d  %s %s", rec.level, q.name, q.level, q.req, MAPNAMES[step.place.map] or step.place.map, step.place.name or ""))
    elseif step.kind == "objective" then
        local e = LogEntry(q.id)
        local idx = tonumber(step.id:match(":(%d+)$"))
        if e then
            local o = e.objectives[idx] or e.objectives[1]
            if o then o.done = true end
            local all = true
            for _, o2 in ipairs(e.objectives) do if not o2.done then all = false end end
            e.complete = all
            local k = o and o.kind == "kill" and 8 or 4
            minutes = minutes + 4
            Gain(k * (45 + rec.level * 5) / 3, "kills")
        end
        print(string.format("  [%d] do    %-38s (%s)", rec.level, step.title:sub(1, 38), q.name))
    elseif step.kind == "turnin" then
        local e, i = LogEntry(q.id)
        if e then table.remove(QUEST_LOG, i) end
        COMPLETED[q.id] = true
        local gx = Q.XP(q, rec.level)
        minutes = minutes + 0.3
        turned[#turned + 1] = q
        print(string.format("  [%d] turn  %-38s +%d xp", rec.level, q.name, gx))
        Gain(gx)
    else
        print("  [" .. rec.level .. "] other " .. tostring(step.kind) .. " " .. tostring(step.title))
        seen[step.id] = 99
    end
end
print(string.format("== reached level %d in %d steps, %d quests, ~%.0f min, %.0f yards walked, log %d", rec.level, steps, #turned, minutes, totalYards, #QUEST_LOG))
-- what it refused and why (level-appropriate quests only)
local why = {}
Refresh()
for id, q in pairs(Q.byId) do
    if q.level <= MAXLEVEL + 2 and not COMPLETED[id] then
        local wn = Q.WhyNot(q, rec, {})
        local ok, r = Lev.Worth(q, rec)
        local g = Q.Givers(q, rec)
        local gz = g[1] and (MAPNAMES[g[1].map] or g[1].map) or "no giver"
        if not wn and not ok then why[#why + 1] = string.format("  skip %-36s L%d (%s): %s", q.name, q.level, gz, r) end
    end
end
table.sort(why)
print("-- available but rejected by Worth:")
for _, l in ipairs(why) do print(l) end
