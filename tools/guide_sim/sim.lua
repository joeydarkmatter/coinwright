-- Guide sim: real QuestieDB (Forever) + Coinwright's whole guide (route, errands,
-- training, professions, tools). Plays each step and checks:
--   1. every NPC step points at a real NPC from QuestieDB (not a guess), and the nearest one
--   2. every step says it's done once you've done it
-- Run from a QuestieDB checkout:  lua5.1 <coinwright>/tools/guide_sim/sim.lua <persona> [maxLevel]
local DIR = os.getenv("COINWRIGHT_DIR") or "/home/user/coinwright"
local PERSONAS = {
    dwarf  = { race = "Dwarf", raceFile = "Dwarf", raceId = 3, faction = "Alliance", className = "Warrior", classFile = "WARRIOR", classId = 1, map = 1426, x = 0.290, y = 0.715 },
    gnome  = { race = "Gnome", raceFile = "Gnome", raceId = 7, faction = "Alliance", className = "Mage", classFile = "MAGE", classId = 8, map = 1426, x = 0.290, y = 0.715 },
    human  = { race = "Human", raceFile = "Human", raceId = 1, faction = "Alliance", className = "Paladin", classFile = "PALADIN", classId = 2, map = 1429, x = 0.482, y = 0.425 },
    nelf   = { race = "Night Elf", raceFile = "NightElf", raceId = 4, faction = "Alliance", className = "Hunter", classFile = "HUNTER", classId = 3, map = 1438, x = 0.586, y = 0.440 },
    orc    = { race = "Orc", raceFile = "Orc", raceId = 2, faction = "Horde", className = "Warrior", classFile = "WARRIOR", classId = 1, map = 1411, x = 0.435, y = 0.690 },
    troll  = { race = "Troll", raceFile = "Troll", raceId = 8, faction = "Horde", className = "Priest", classFile = "PRIEST", classId = 5, map = 1411, x = 0.435, y = 0.690 },
    tauren = { race = "Tauren", raceFile = "Tauren", raceId = 6, faction = "Horde", className = "Druid", classFile = "DRUID", classId = 11, map = 1412, x = 0.448, y = 0.770 },
    undead = { race = "Undead", raceFile = "Scourge", raceId = 5, faction = "Horde", className = "Rogue", classFile = "ROGUE", classId = 4, map = 1420, x = 0.305, y = 0.660 },
}
local who = arg[1] or "dwarf"
local MAXLEVEL = tonumber(arg[2] or "12")
P = assert(PERSONAS[who], "persona?")
SIM_LEVEL = 1

local client = dofile("emulator/client.lua")
local emulator = dofile("emulator/metadata.lua")
local config = dofile("src/config.lua")
client.reset()
client.install({ expansion = "Forever", gameType = "forever", faction = P.faction, classFile = P.classFile, classId = P.classId,
    className = P.className, raceName = P.race, raceFile = P.raceFile, raceId = P.raceId, level = 1 })
emulator.loadAddon("QuestieDB.toc", config.addonName)
local REAL_GET = GetLibQuestieDB
dofile(DIR .. "/tools/route_sim/world.lua")
dofile(DIR .. "/tools/route_sim/stubs.lua")
GetLibQuestieDB = function(c, w) return REAL_GET(c, w) end
local function Pump()
    local n = 0
    while #TIMERS > 0 do
        local fn = table.remove(TIMERS, 1)
        fn(); n = n + 1
        if n > 200000 then error("timer storm") end
    end
end

PLAYER_MAP, PLAYER_X, PLAYER_Y = P.map, P.x, P.y
C_Map.GetBestMapForUnit = function() return PLAYER_MAP end
C_Map.GetPlayerMapPosition = function() return CreateVector2D(PLAYER_X, PLAYER_Y) end
C_Map.GetWorldPosFromMapPos = function(map, v)
    local c, wx, wy = WorldXY(map, v.x, v.y)
    if not c then return nil end
    return c, CreateVector2D(wx, wy)
end
C_Map.GetMapInfo = function(id) return { name = MAPNAMES[id] or ("Map" .. id) } end
GetRealZoneText = function() return MAPNAMES[PLAYER_MAP] or "?" end
-- the game's state the steps change
SIM_PROFS, HAVE_ITEMS, BIND_NAME, SUBZONE = {}, { [6948] = 1 }, "Start", "Somewhere"
GetBindLocation = function() return BIND_NAME end
GetSubZoneText = function() return SUBZONE end
GetProfessions = function() local t = {} for i in ipairs(SIM_PROFS) do t[i] = i end return unpack(t) end
GetProfessionInfo = function(i) local p = SIM_PROFS[i]; return p.name, 134400, p.rank, p.max, 0, 0, p.line, 0 end
GetNumSkillLines = function() return 0 end
C_Item.GetItemCount = function(id) return HAVE_ITEMS[id] or 0 end
C_Item.IsEquippedItem = function() return false end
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
local function Event(name, ...) ev(frames[1], name, ...) Pump() end
Event("ADDON_LOADED", "Coinwright")
Event("PLAYER_LOGIN")
local NS = NS
local Q, Lev, G, Places = NS.Quests, NS.Leveling, NS.Guide, NS.Places
local rec = NS.Character.GetCurrent()
rec.level = 1
Q.Index(); Pump()
Places.IndexQuestie(); Pump()
print(string.format("== %s %s %s: %d quests, places %s", P.faction, P.race, P.className, Q.count or 0, Places.questie.state))

local problems = {}
local function Problem(fmt, ...)
    local text = string.format(fmt, ...)
    problems[#problems + 1] = text
    print("  !! " .. text)
end

-- the nearest real NPC of a kind, by QuestieDB
local function NearestReal(kind)
    local own = P.faction == "Alliance" and "A" or "H"
    local best, bd
    for _, s in ipairs(Places.questie.kinds[kind] or {}) do
        if not s.side or s.side == "" or s.side:find(own, 1, true) then
            local d, same = Places.Measure(s)
            if d and same and (not bd or d < bd) then best, bd = s, d end
        end
    end
    return best, bd
end
local KIND_OF = { learn = function(s) return "prof:" .. s.id:match("^learn:(.+)$") end,
    train = function(s) return s.id:find("class") and ("class:" .. P.classFile) or ("prof:" .. (s.id:match("^train:(.+)$") or "")) end,
    hearth = function() return "inn" end, restock = function() return "inn" end }
local NPC_KINDS = { learn = true, train = true, hearth = true, restock = true, tool = true, flight = true, repair = true }

local xpNeed = { 400, 900, 1400, 2100, 2800, 3600, 4500, 5400, 6500, 7600, 8800, 10100, 11400, 12900, 14400 }
local xp = 0
local function Gain(n)
    xp = xp + n
    while xpNeed[rec.level] and xp >= xpNeed[rec.level] do
        xp = xp - xpNeed[rec.level]
        rec.level = rec.level + 1; SIM_LEVEL = rec.level
        print(string.format("  ** level %d", rec.level))
        Event("PLAYER_LEVEL_UP", rec.level)
    end
end
local function LogEntry(id) for i, e in ipairs(QUEST_LOG) do if e.id == id then return e, i end end end
local PROF_LINES = { Mining = 186, Herbalism = 182, Skinning = 393 }
SKILL_NAMES = { [186] = "mining", [182] = "herbalism", [393] = "skinning", [185] = "cooking", [129] = "first aid", [356] = "fishing",
    [164] = "blacksmithing", [171] = "alchemy", [202] = "engineering", [165] = "leatherworking", [197] = "tailoring", [333] = "enchanting" }

local seen, steps = {}, 0
local guessSeen, cityWork, visited = {}, {}, {}
-- pretend Forever moved these (map, x, y): 1.5.3 report, Yarr wasn't at Questie's spot
MOVED_NPCS = { ["Yarr Hammerstone"] = { 1426, 0.503, 0.478 }, ["Eric Brighthammer"] = { 1426, 0.462, 0.545 } }
local movedSeen = {}
local CITY = { [1453] = true, [1454] = true, [1455] = true, [1456] = true, [1457] = true, [1458] = true }
local counts = {}
while rec.level < MAXLEVEL and steps < 900 do
    Q.ForgetLog(); Q.completed = nil
    -- answer the profession pop-up the way a player who accepts would
    NS.GoldPlan.MaybeAsk()
    if NS.Popup.frame and NS.Popup.frame._shown then
        local title = NS.Popup.frame.title:GetText()
        local fn = NS.Popup.frame.onAccept
        NS.Popup.frame:Hide()
        if title == "Choose Your Professions" and fn then fn(); print("  [" .. rec.level .. "] accepted: " .. table.concat(rec.profPick.list, " + ")) end
    end
    G.Invalidate()
    local plan = G.BuildPlanNow()
    local step = plan[1]
    if not step then print("  !! no steps at level " .. rec.level) break end
    steps = steps + 1
    counts[step.kind] = (counts[step.kind] or 0) + 1
    seen[step.id] = (seen[step.id] or 0) + 1
    if seen[step.id] > 3 then Problem("loop on %s (%s): it never finishes", step.id, step.title) break end
    local place = step.place or (step.loop and step.loop[1])
    -- 0. gather loops come from Questie (or your own spots), never a made-up ring
    for _, s2 in ipairs(plan) do
        if s2.loop and s2.loop[1] and s2.loop[1].source == "guess" and not guessSeen[s2.id] then
            guessSeen[s2.id] = true
            Problem("%s: loop is a guess (%s)", s2.title, tostring(s2.nodeInfo))
        end
    end
    -- 0b. no walking out of a city and back for the same quest
    if place and step.quest and CITY[place.map] then
        local p0 = cityWork[step.quest]
        if step.kind == "objective" then cityWork[step.quest] = { map = place.map, at = steps }
        elseif step.kind == "turnin" and p0 and p0.map == place.map then
            for n = p0.at + 1, steps - 1 do
                if visited[n] and visited[n] ~= place.map then
                    Problem("%s: left %s after the objective and came back for the hand-in", step.title, MAPNAMES[place.map] or place.map)
                    break
                end
            end
        end
    end
    visited[steps] = place and place.map
    -- 1. a real NPC, and the nearest one
    if NPC_KINDS[step.kind] then
        if not place then Problem("%s has no place", step.title)
        elseif place.source == "guess" then Problem("%s: guessed place %s (%s)", step.title, tostring(place.name), MAPNAMES[place.map] or place.map) end
        local kf = KIND_OF[step.kind]
        if kf and place then
            local real, rd = NearestReal(kf(step))
            local d = Places.Measure(place)
            -- a place you've been to may win, but not when Questie knows one much nearer
            local slack = place.source == "learned" and 300 or 60
            if real and rd and (d and d > rd + slack or (not d and place.source == "learned")) then Problem("%s: %s is %d yards away, %s is nearer (%d)", step.title, tostring(place.name), d, real.name, rd) end
        end
    end
    if place then PLAYER_MAP, PLAYER_X, PLAYER_Y = place.map, place.x, place.y end
    -- an NPC Forever moved: you find them at their real spot, and every later
    -- step for them must go there (live memory beats Questie)
    local moved = place and place.name and MOVED_NPCS[place.name]
    if moved then
        if movedSeen[place.name] then
            local dx, dy = place.x - moved[2], place.y - moved[3]
            if place.map ~= moved[1] or dx * dx + dy * dy > 0.0001 then
                Problem("%s: still at Questie's old spot for %s after you met them elsewhere", step.title, place.name)
            end
        end
        PLAYER_MAP, PLAYER_X, PLAYER_Y = moved[1], moved[2], moved[3]
        movedSeen[place.name] = true
    end
    local where = place and string.format("%s %s (%s)", MAPNAMES[place.map] or place.map, place.name or "", place.source or "?") or ""
    -- 2. do it, then it must say it's done
    local q = step.quest and Q.byId[step.quest]
    local expectDone = true
    -- talking to quest givers and finishers: the live NPC memory sees them
    if (step.kind == "pickup" or step.kind == "turnin") and place and place.name then
        NPC_NAME = place.name
        Event(step.kind == "pickup" and "QUEST_DETAIL" or "QUEST_COMPLETE")
    end
    if step.kind == "pickup" then
        local objs = Q.Objectives(q)
        local e = { id = q.id, title = q.name, level = q.level, objectives = {} }
        if Q.SkillQuest(q) then
            -- what Forever's quest log really says (QuestieDB names a trainer instead)
            local lib = Places.QDB()
            local rs = lib.Quest.requiredSkill(q.id)
            local name = rs and SKILL_NAMES[rs[1]] or "mining"
            e.objectives[1] = { text = "Raise your " .. name .. " skill to 20", done = false }
            objs = {}
        else
            for i, o in ipairs(objs) do e.objectives[i] = { text = (o.name or "?"), done = false, kind = o.kind } end
        end
        e.complete = #e.objectives == 0
        QUEST_LOG[#QUEST_LOG + 1] = e
        Q.ForgetLog()
    elseif step.kind == "objective" or step.kind == "kill" then
        local e = LogEntry(q.id)
        local idx = tonumber(step.id:match(":(%d+)$"))
        -- 3. every objective step must be one the quest log lists
        if e and not (idx and e.objectives[idx]) then
            Problem("%s: not an objective in the quest log of %s", step.title, q.name)
        elseif e and not step.skillGoal and NS.Leveling.SkillObjective(e.objectives[idx].text) then
            Problem("%s: the quest log says \"%s\"", step.title, e.objectives[idx].text)
        end
        if step.skillGoal then
            local target = tonumber(step.title:match("(%d+)$"))
            for _, p in ipairs(SIM_PROFS) do if p.name == step.profKey then p.rank = math.max(p.rank, target or 20) end end
            NS.Character.Scan()
        end
        if e then
            local o = e.objectives[idx] or e.objectives[1]
            if o then o.done = true end
            local all = true
            for _, o2 in ipairs(e.objectives) do if not o2.done then all = false end end
            e.complete = all
            Gain(6 * (45 + rec.level * 5) / 3)
        end
        Q.ForgetLog()
    elseif step.kind == "turnin" then
        local e, i = LogEntry(q.id)
        if e then table.remove(QUEST_LOG, i) end
        COMPLETED[q.id] = true
        Q.ForgetLog(); Q.completed = nil
        Gain(Q.XP(q, rec.level))
    elseif step.kind == "hearth" then
        BIND_NAME, SUBZONE = "Sim Inn " .. steps, "Sim Inn " .. steps
        NPC_NAME, NPC_TITLE = place and place.name or "Innkeeper", "Innkeeper"
        Event("GOSSIP_SHOW")
        Event("HEARTHSTONE_BOUND")
    elseif step.kind == "learn" then
        local prof = step.id:match("^learn:(.+)$")
        SIM_PROFS[#SIM_PROFS + 1] = { name = prof, rank = 1, max = 75, line = PROF_LINES[prof] or 0 }
        NPC_NAME, NPC_TITLE = place and place.name or "Trainer", place and place.title or (prof .. " Trainer")
        Event("TRAINER_SHOW")
        Event("SKILL_LINES_CHANGED")
        NS.Character.Scan()
    elseif step.kind == "tool" then
        HAVE_ITEMS[NS.Guide.TOOLS[step.profKey].buy[1]] = 1
        Event("BAG_UPDATE_DELAYED")
    elseif step.kind == "train" then
        NPC_NAME, NPC_TITLE = place and place.name or "Trainer", place and place.title or (P.className .. " Trainer")
        Event("TRAINER_SHOW")
        if not step.id:find("class") then
            for _, p in ipairs(SIM_PROFS) do p.max = p.max + 75 end
            NS.Character.Scan()
        end
    elseif step.kind == "flight" then
        NPC_NAME, NPC_TITLE = place and place.name or "Flight Master", "Flight Master"
        Event("TAXIMAP_OPENED")
    elseif step.kind == "detour" then
        -- standing on the spot
    else
        expectDone = false -- farming, selling, mail, crafting: not played here
        NS.db.settings.guide.skipped[step.id] = time()
    end
    Pump()
    print(string.format("  [%d] %-7s %-44s %s", rec.level, step.kind, step.title:sub(1, 44), where))
    if expectDone and not step.done() then Problem("%s (%s) did not finish after doing it", step.title, step.kind) end
end
local kinds = {}
for k, n in pairs(counts) do kinds[#kinds + 1] = k .. " " .. n end
table.sort(kinds)
print(string.format("== %s reached level %d in %d steps; %s", who, rec.level, steps, table.concat(kinds, ", ")))
print(string.format("== %d problem%s", #problems, #problems == 1 and "" or "s"))
