--[[
  Coinwright - Quest reader
  Reads the QuestieDB addon's quest database while you play (Coinwright
  never ships that data itself), keeps the quests your character could
  ever take, and answers:
    Quests.Available()   quests you can pick up right now
    Quests.Log()         the quests in your log, with objective progress
    Quests.Objectives(q) where each objective is (monsters, objects, items)
    Quests.XP(q, level)  what a quest is worth to you at your level

  Reading is spread over many frames, so logging in never stutters.
]]

local _, ns = ...
local Places = ns.Places

local Quests = {}
ns.Quests = Quests

Quests.state = "none"      -- none / reading / ready / missing / failed
Quests.byId = {}            -- [id] = compact quest
Quests.count = 0
Quests.unknownSeen = {}     -- quests you took that QuestieDB doesn't know

-- Quest sorts that are events, festivals, PvP or removed content.
local SKIP_SORT = {
    [-22] = true, [-364] = true, [-366] = true, [-369] = true, [-370] = true, [-374] = true, [-375] = true,
    [-376] = true, [-41] = true, [-1002] = true, [-1003] = true, [-25] = true, [-284] = true, [-365] = true,
    [-368] = true, [-344] = true, [-1] = true, [-241] = true, [-1005] = true,
}

local function HasBit(mask, bit)
    if not mask or mask == 0 or not bit then return true end
    return math.floor(mask / bit) % 2 == 1
end

local function Lib() return Places.QDB and Places.QDB() end

-- World position for a spot (cached on the spot).
local function WorldOf(s)
    if s.cont == nil then
        local c, wx, wy = Places.World(s.map, s.x, s.y)
        s.cont, s.wx, s.wy = c or false, wx, wy
    end
    return s.cont, s.wx, s.wy
end
Quests.WorldOf = WorldOf

function Quests.Distance(a, b)
    local ca, ax, ay = WorldOf(a)
    local cb, bx, by = WorldOf(b)
    if not ca or not cb then return nil end
    if ca ~= cb then return nil, false end
    local dx, dy = ax - bx, ay - by
    return math.sqrt(dx * dx + dy * dy), true
end

-- The player as a spot.
function Quests.Here()
    local map, x, y = Places.PlayerPos()
    if not map then return nil end
    return { map = map, x = x, y = y }
end

---------------------------------------------------------------------------
-- Who starts and ends a quest
---------------------------------------------------------------------------
local function EntitySpots(lib, starters, faction)
    -- starters: { npcIds, objectIds, itemIds }
    local out, names = {}, {}
    if type(starters) ~= "table" then return out, names end
    local own = faction == "Alliance" and "A" or faction == "Horde" and "H"
    for _, id in ipairs(starters[1] or {}) do
        local okF, friendly = pcall(lib.Npc.friendlyToFaction, id)
        if not own or not okF or not friendly or friendly:find(own, 1, true) then
            local okN, name = pcall(lib.Npc.name, id)
            local okS, spawns = pcall(lib.Npc.spawns, id)
            -- where you've seen them yourself beats Questie's (Classic) spot
            local spots = ns.Live.FixSpots(Places.Spots(okS and spawns), okN and name or nil)
            for _, s in ipairs(spots) do
                s.name, s.kind, s.id = okN and name or nil, "npc", id
                out[#out + 1] = s
            end
            names[#names + 1] = okN and name or nil
        end
    end
    for _, id in ipairs(starters[2] or {}) do
        local okN, name = pcall(lib.Object.name, id)
        local okS, spawns = pcall(lib.Object.spawns, id)
        for _, s in ipairs(Places.Spots(okS and spawns)) do
            s.name, s.kind, s.id = okN and name or nil, "object", id
            out[#out + 1] = s
        end
        names[#names + 1] = okN and name or nil
    end
    return out, names
end

---------------------------------------------------------------------------
-- Reading the database
---------------------------------------------------------------------------
local FIELDS = { "name", "questLevel", "requiredLevel", "requiredRaces", "requiredClasses", "startedBy", "finishedBy",
    "preQuestGroup", "preQuestSingle", "exclusiveTo", "zoneOrSort", "requiredSkill", "requiredMinRep",
    "nextQuestInChain", "breadcrumbForQuestId", "requiredMaxLevel", "specialFlags", "requiredSourceItems",
    "parentQuest" }

local function Masks(lib, rec)
    local enum = lib.Enum or {}
    local raceId = rec.raceId
    if not raceId and UnitRace then
        local _, _, id = UnitRace("player")
        raceId = id
    end
    local raceBit = enum.raceMaskById and raceId and enum.raceMaskById[raceId]
    local classBit = enum.classKeys and enum.classKeys[rec.classFile or ""]
    if not classBit and UnitClass then
        local _, _, classId = UnitClass("player")
        classBit = classId and 2 ^ (classId - 1)
    end
    return raceBit, classBit
end

function Quests.Index(onDone)
    local lib = Lib()
    if not lib or not lib.Quest then Quests.state = "missing" return end
    if Quests.state == "reading" or Quests.state == "ready" then return end
    local rec = ns.Character.GetCurrent()
    if not rec then return end
    Quests.state = "reading"
    local ok, ids = pcall(lib.Quest.GetAllIds)
    if not ok or type(ids) ~= "table" then Quests.state = "failed" return end
    local raceBit, classBit = Masks(lib, rec)
    local xpDB = lib.Support and lib.Support.Get and lib.Support.Get("QuestXP")
    xpDB = xpDB and xpDB.db or {}
    local dungeonsDB = lib.Support and lib.Support.Get and lib.Support.Get("ZoneDB")
    local dungeonAreas = {}
    for area, d in pairs(dungeonsDB and dungeonsDB.private and dungeonsDB.private.dungeons or {}) do
        dungeonAreas[area] = d[1]
        for _, alt in ipairs(d[2] or {}) do dungeonAreas[alt] = d[1] end
    end
    Quests.dungeonAreas = dungeonAreas
    Quests.dungeonEntrances = {}
    for area, d in pairs(dungeonsDB and dungeonsDB.private and dungeonsDB.private.dungeons or {}) do
        local spots = {}
        for _, loc in ipairs(d[4] or {}) do
            for _, s in ipairs(Places.Spots({ [loc[1]] = { { loc[2], loc[3] } } })) do spots[#spots + 1] = s end
        end
        Quests.dungeonEntrances[d[1]] = spots
    end
    local byId, count, i = {}, 0, 1
    local function Step()
        local stop = math.min(i + 250, #ids)
        for n = i, stop do
            local id = ids[n]
            local okV, v = pcall(lib.Quest.GetAll, id, FIELDS)
            if okV and v then
                local level, req = v[2] or 0, v[3] or 0
                local sort = v[11] or 0
                local fits = HasBit(v[4], raceBit) and HasBit(v[5], classBit) and level > 0 and level <= 63
                    and not SKIP_SORT[sort] and (not v[17] or v[17] % 4 == 0) -- specialFlags 1 repeatable, 2 event-gated
                if fits then
                    byId[id] = {
                        id = id, name = v[1], level = level, req = req, startedBy = v[6], finishedBy = v[7],
                        preGroup = v[8], preSingle = v[9], exclusive = v[10], sort = sort, skill = v[12],
                        rep = v[13], nextQ = v[14], breadcrumbFor = v[15], maxLevel = v[16], sourceItems = v[18],
                        parent = v[19], xp = xpDB[id] and xpDB[id][2] or nil,
                        dungeon = sort > 0 and dungeonAreas[sort] or nil,
                    }
                    count = count + 1
                end
            end
        end
        i = stop + 1
        if i <= #ids then
            C_Timer.After(0, function() if not ns.Try("reading quests", Step) then Quests.state = "failed" end end)
        else
            Quests.byId, Quests.count, Quests.state = byId, count, "ready"
            Quests.completed = nil
            ns.Fire("QUESTS_READY")
            if onDone then onDone() end
        end
    end
    if not ns.Try("reading quests", Step) then Quests.state = "failed" end
end

---------------------------------------------------------------------------
-- What you've done
---------------------------------------------------------------------------
function Quests.ReadCompleted()
    local done = {}
    if C_QuestLog and C_QuestLog.GetAllCompletedQuestIDs then
        local ok, list = pcall(C_QuestLog.GetAllCompletedQuestIDs)
        if ok and type(list) == "table" then for _, id in ipairs(list) do done[id] = true end end
    elseif GetQuestsCompleted then
        local t = {}
        local ok = pcall(GetQuestsCompleted, t)
        if ok then for id in pairs(t) do done[id] = true end end
    end
    Quests.completed = done
    return done
end

function Quests.IsDone(id)
    if not Quests.completed then Quests.ReadCompleted() end
    if Quests.completed[id] then return true end
    if C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted then
        local ok, v = pcall(C_QuestLog.IsQuestFlaggedCompleted, id)
        if ok and v then Quests.completed[id] = true return true end
    end
    return false
end

-- The quest log: { [id] = { id, title, level, complete, objectives = { {text, done, have, need} } } }
local logCache, logOrder, logTime = nil, nil, -10
function Quests.Log()
    local now = GetTime and GetTime() or 0
    if logCache and now - logTime < 0.5 then return logCache, logOrder end
    local log, order = Quests.ReadLog()
    logCache, logOrder, logTime = log, order, now
    return log, order
end
function Quests.ForgetLog() logCache = nil end
for _, e in ipairs({ "QUEST_LOG_UPDATE", "QUEST_ACCEPTED", "QUEST_REMOVED", "QUEST_TURNED_IN" }) do
    ns.RegisterEvent(e, function() logCache = nil end)
end

function Quests.ReadLog()
    local log, order = {}, {}
    if not (C_QuestLog and C_QuestLog.GetNumQuestLogEntries) then return log, order end
    local n = C_QuestLog.GetNumQuestLogEntries() or 0
    for i = 1, n do
        local info = C_QuestLog.GetInfo(i)
        if info and not info.isHeader and info.questID and info.questID > 0 then
            local id = info.questID
            local entry = { id = id, title = info.title, level = info.level, index = i, objectives = {} }
            local okC, complete = pcall(C_QuestLog.IsComplete, id)
            entry.complete = okC and complete or false
            if C_QuestLog.ReadyForTurnIn then
                local okR, ready = pcall(C_QuestLog.ReadyForTurnIn, id)
                if okR and ready then entry.complete = true end
            end
            local okO, objs = pcall(C_QuestLog.GetQuestObjectives, id)
            for _, o in ipairs(okO and objs or {}) do
                entry.objectives[#entry.objectives + 1] = { text = o.text, done = o.finished, have = o.numFulfilled, need = o.numRequired, type = o.type }
            end
            if #entry.objectives == 0 and not entry.complete then entry.noObjectives = true end
            log[id] = entry
            order[#order + 1] = id
            if Quests.state == "ready" and not Quests.byId[id] and not Quests.unknownSeen[id] then
                Quests.unknownSeen[id] = info.title or tostring(id)
            end
        end
    end
    return log, order
end

function Quests.LogSize()
    local max = 20
    if C_QuestLog and C_QuestLog.GetMaxNumQuestsCanAccept then
        local ok, v = pcall(C_QuestLog.GetMaxNumQuestsCanAccept)
        if ok and type(v) == "number" and v > 0 then max = v end
    end
    local count = 0
    for _ in pairs((Quests.Log())) do count = count + 1 end
    return count, max
end

---------------------------------------------------------------------------
-- XP
---------------------------------------------------------------------------
-- Classic rule: full XP up to 5 levels above the quest, then 20% less per
-- level, down to 10%. Quests without a measured value get an estimate.
function Quests.XP(q, level)
    local base = q.xp
    if not base then
        local L = q.level or 1
        base = math.floor((L <= 10 and 30 * L + 60) or (L <= 30 and 55 * L - 100) or (L <= 50 and 80 * L - 600) or (100 * L - 1500))
        if q.dungeon then base = base * 2 end -- Forever doubled dungeon quest XP
        base = base * 0.6 -- not measured: don't let a guess outweigh real numbers
    end
    local over = (level or 1) - (q.level or 1)
    local factor = over <= 5 and 1 or over == 6 and 0.8 or over == 7 and 0.6 or over == 8 and 0.4 or over == 9 and 0.2 or 0.1
    return math.floor(base * factor), q.xp ~= nil
end

-- A quest goes grey (almost no XP) this many levels below you.
function Quests.GreyBelow(level)
    if level <= 5 then return 0 end -- nothing is grey this early
    if level <= 39 then return level - math.floor(level / 10) - 5 end
    return level - math.floor(level / 5) - 1
end
function Quests.IsGrey(q, level) return (q.level or 0) <= Quests.GreyBelow(level or 1) end

---------------------------------------------------------------------------
-- Can you take it now?
---------------------------------------------------------------------------
local function AllDone(list)
    for _, id in ipairs(list or {}) do if not Quests.IsDone(id) then return false end end
    return true
end
local function AnyDone(list)
    if not list or #list == 0 then return true end
    for _, id in ipairs(list) do if Quests.IsDone(id) then return true end end
    return false
end

local function HasSkill(rec, skill)
    if not skill then return true end
    for _, prof in ipairs(rec.professions or {}) do
        if prof.skillLine == skill[1] and (prof.rank or 0) >= (skill[2] or 0) then return true end
    end
    return false
end

-- reason (string) when not, nil when you can
function Quests.WhyNot(q, rec, log, levelAhead)
    local level = (rec.level or 1) + (levelAhead or 0)
    if Quests.IsDone(q.id) then return "done" end
    if log and log[q.id] then return "in log" end
    if q.req > level then return "level" end
    if q.maxLevel and q.maxLevel > 0 and rec.level > q.maxLevel then return "too high" end
    if not AllDone(q.preGroup) then return "needs earlier quests" end
    if not AnyDone(q.preSingle) then return "needs an earlier quest" end
    for _, id in ipairs(q.exclusive or {}) do
        if Quests.IsDone(id) or (log and log[id]) then return "exclusive" end
    end
    if q.breadcrumbFor and (Quests.IsDone(q.breadcrumbFor) or (log and log[q.breadcrumbFor])) then return "breadcrumb" end
    if q.rep then return "reputation" end
    if q.sourceItems and #q.sourceItems > 0 then return "needs an item" end
    if not HasSkill(rec, q.skill) then return "profession" end
    return nil
end

-- Where a quest starts / ends (spots), filled in on first ask.
function Quests.Givers(q, rec)
    if q.giverSpots then return q.giverSpots, q.giverNames end
    local lib = Lib()
    if not lib then return {} end
    q.giverSpots, q.giverNames = EntitySpots(lib, q.startedBy, rec and rec.faction)
    return q.giverSpots, q.giverNames
end

function Quests.Finishers(q, rec)
    if q.finisherSpots then return q.finisherSpots, q.finisherNames end
    local lib = Lib()
    if not lib then return {} end
    q.finisherSpots, q.finisherNames = EntitySpots(lib, q.finishedBy, rec and rec.faction)
    return q.finisherSpots, q.finisherNames
end

-- Every quest you could pick up now, with its nearest giver spot.
function Quests.Available(rec, log)
    rec = rec or ns.Character.GetCurrent()
    local out = {}
    if Quests.state ~= "ready" or not rec then return out end
    log = log or Quests.Log()
    local level = rec.level or 1
    for _, q in pairs(Quests.byId) do
        if q.req <= level and not Quests.IsGrey(q, level) and not Quests.WhyNot(q, rec, log) then
            local spots = Quests.Givers(q, rec)
            if #spots > 0 then out[#out + 1] = q end
        end
    end
    return out
end

---------------------------------------------------------------------------
-- Objectives: where to kill, collect or use things
---------------------------------------------------------------------------
-- Invisible helpers that give quest credit; their level means nothing.
local function IsCredit(name)
    name = (name or ""):lower()
    return name:find("credit") or name:find("bunny") or name:find("trigger") or name:find("%[dnd%]")
end

local function NpcInfo(lib, id)
    local okN, name = pcall(lib.Npc.name, id)
    local okR, rank = pcall(lib.Npc.rank, id)
    local okL, minL = pcall(lib.Npc.minLevel, id)
    local okM, maxL = pcall(lib.Npc.maxLevel, id)
    if IsCredit(okN and name) then okL, okM = false, false end
    local okS, spawns = pcall(lib.Npc.spawns, id)
    local spots = ns.Live.FixSpots(Places.Spots(okS and spawns), okN and name or nil)
    return okN and name or nil, okR and rank or 0, okL and minL or nil, okM and maxL or nil, spots
end

-- { { kind, text, name, spots, minLevel, maxLevel, elite, dropRate } }
-- Forever's "Camping 101" quests: QuestieDB names a trainer to talk to, but the
-- quest log asks for a skill level. Until it's in your log we don't know the
-- number, so it gets no objective step yet.
function Quests.SkillQuest(q)
    if q.skillQuest ~= nil then return q.skillQuest end
    local lib = Lib()
    local yes = false
    if lib and lib.Quest.objectivesText then
        local ok, t = pcall(lib.Quest.objectivesText, q.id)
        local text = ok and type(t) == "table" and table.concat(t, " "):lower() or ""
        yes = text:find("proficiency in your skill", 1, true) ~= nil or text:find("raise your", 1, true) ~= nil and text:find("skill", 1, true) ~= nil
    end
    q.skillQuest = yes
    return yes
end

function Quests.Objectives(q)
    if q.objectives then return q.objectives end
    local lib = Lib()
    local list = {}
    q.objectives = list
    if not lib then return list end
    local okO, objs = pcall(lib.Quest.objectives, q.id)
    objs = okO and objs or {}
    -- the maps the quest belongs to: its zone and where its giver stands
    local homeMaps = {}
    if (q.sort or 0) > 0 then
        local m = Places.AreaToMapID(q.sort)
        if m then homeMaps[m] = true end
    end
    for _, sp in ipairs(Quests.Givers(q, ns.Character.GetCurrent()) or {}) do homeMaps[sp.map] = true end
    local rec = ns.Character.GetCurrent()
    local side = rec and (rec.faction == "Alliance" and "A" or rec.faction == "Horde" and "H")
    -- Forever uses "kill" objectives for "talk to" too (Camping 101's
    -- cooks, village elders). A friendly NPC is a chat, not a fight.
    local function Friendly(id)
        local ok, f = pcall(lib.Npc.friendlyToFaction, id)
        return ok and type(f) == "string" and side and f:find(side) ~= nil
    end
    local function AddNpc(kind, id, text, extra)
        local name, rank, minL, maxL, spots = NpcInfo(lib, id)
        -- (Forever's database marks some monsters friendly to both sides:
        -- a "slain" objective is always a fight)
        local says = (text or ""):lower()
        local fight = says:find("slain") or says:find("kill")
        if kind == "kill" and not fight and Friendly(id) then kind, minL, maxL, rank = "talk", nil, nil, 0 end
        local o = { kind = kind, text = text, name = name, spots = spots, minLevel = minL, maxLevel = maxL,
            elite = rank == 1 or rank == 2 or rank == 3, npcs = { id } }
        for k, v in pairs(extra or {}) do o[k] = v end
        list[#list + 1] = o
        return o
    end
    for _, c in ipairs(objs[1] or {}) do AddNpc("kill", c[1], c[2]) end
    for _, o in ipairs(objs[2] or {}) do
        local okN, name = pcall(lib.Object.name, o[1])
        local okS, spawns = pcall(lib.Object.spawns, o[1])
        list[#list + 1] = { kind = "use", text = o[2], name = okN and name or nil, spots = Places.Spots(okS and spawns) }
    end
    for _, it in ipairs(objs[3] or {}) do
        local itemId = it[1]
        local okN, itemName = pcall(lib.Item.name, itemId)
        local entry = { kind = "collect", text = it[2], name = okN and itemName or nil, spots = {}, item = itemId, npcs = {} }
        local okD, drops = pcall(lib.Item.npcDrops, itemId)
        drops = okD and type(drops) == "table" and drops or {}
        -- Many monsters can drop it (boar meat, spider ichor): keep the ones
        -- in the quest's own zone. A crowd spread over the world with none
        -- here is a random world drop, not a quest target.
        local candidates, local_ = {}, {}
        for n, npcId in ipairs(drops) do
            if n > 40 then break end
            local name, rank, lo, hi, spots = NpcInfo(lib, npcId)
            local c = { id = npcId, name = name, rank = rank, lo = lo, hi = hi, spots = spots }
            candidates[#candidates + 1] = c
            for _, sp in ipairs(spots) do
                if homeMaps[sp.map] then local_[#local_ + 1] = c break end
            end
        end
        local use = #local_ > 0 and local_ or candidates
        if #local_ == 0 and #drops > 15 then entry.worldDrop = true end
        -- a merchant here sells it: buy it instead of farming far away
        local okV, vendors = false, nil
        if #local_ == 0 and lib.Item.vendors then okV, vendors = pcall(lib.Item.vendors, itemId) end
        local sold = okV and type(vendors) == "table" and #vendors > 0
        if sold then use = {} end
        -- elite only if every source is (a rare elite among many drops
        -- doesn't make a quest a group quest)
        local elite, minL, maxL, easiest = #use > 0, nil, nil, nil
        for n, c in ipairs(use) do
            if n > 8 then break end
            entry.npcs[#entry.npcs + 1] = c.id
            entry.dropFrom = entry.dropFrom or c.name
            if not (c.rank == 1 or c.rank == 2 or c.rank == 3) then elite = false end
            if Friendly(c.id) then c.lo, c.hi = nil, nil end -- a friendly NPC hands it over
            minL = (c.lo and (not minL or c.lo < minL)) and c.lo or minL
            maxL = (c.hi and (not maxL or c.hi > maxL)) and c.hi or maxL
            -- several monsters drop it: you'll farm the easiest ones
            if c.hi and (not easiest or c.hi < easiest) then easiest = c.hi end
            for _, sp in ipairs(c.spots) do entry.spots[#entry.spots + 1] = sp end
        end
        local okOD, objDrops = pcall(lib.Item.objectDrops, itemId)
        for n, objId in ipairs(okOD and objDrops or {}) do
            if n > 6 then break end
            local okN2, oname = pcall(lib.Object.name, objId)
            entry.fromObject = entry.fromObject or (okN2 and oname)
            local okS, spawns = pcall(lib.Object.spawns, objId)
            for _, s in ipairs(Places.Spots(okS and spawns)) do entry.spots[#entry.spots + 1] = s end
        end
        -- also lies around as an object: no fight needed
        -- (the monsters that also drop it usually stand around those objects,
        -- so their level still counts as the danger of going there)
        if okOD and type(objDrops) == "table" and #objDrops > 0 then elite = false end
        -- sold by a merchant (malt, thread, bait): a shopping stop
        if #entry.spots == 0 and lib.Item.vendors then
            if not okV then okV, vendors = pcall(lib.Item.vendors, itemId) end
            for n, npcId in ipairs(okV and type(vendors) == "table" and vendors or {}) do
                if n > 30 then break end
                local name, _, _, _, spots = NpcInfo(lib, npcId)
                for _, sp in ipairs(spots) do
                    if homeMaps[sp.map] then
                        entry.buyFrom = entry.buyFrom or name
                        sp.name = name
                        entry.spots[#entry.spots + 1] = sp
                    end
                end
            end
            if entry.buyFrom then entry.kind = "buy" end
        end
        entry.elite, entry.minLevel, entry.maxLevel, entry.easiestLevel = elite, minL, maxL, easiest
        list[#list + 1] = entry
    end
    for _, kc in ipairs(objs[5] or {}) do
        local o = { kind = "kill", text = kc[3], spots = {}, npcs = {}, elite = #(kc[1] or {}) > 0 }
        for n, npcId in ipairs(kc[1] or {}) do
            if n > 8 then break end
            local name, rank, lo, hi, spots = NpcInfo(lib, npcId)
            if IsCredit(name) then
                -- an invisible marker: you just go there (or do what the text says)
                o.kind, lo, hi, rank, name = "explore", nil, nil, 0, kc[3]
            elseif Friendly(npcId) then o.kind, lo, hi, rank = "talk", nil, nil, 0 end
            o.name = o.name or name
            o.npcs[#o.npcs + 1] = npcId
            if not (rank == 1 or rank == 2 or rank == 3) then o.elite = false end
            o.minLevel, o.maxLevel = o.minLevel or lo, o.maxLevel or hi
            for _, s in ipairs(spots) do o.spots[#o.spots + 1] = s end
        end
        list[#list + 1] = o
    end
    local okT, trigger = pcall(lib.Quest.triggerEnd, q.id)
    if okT and type(trigger) == "table" then
        list[#list + 1] = { kind = "explore", text = trigger[1], name = trigger[1], spots = Places.Spots(trigger[2]) }
    end
    for _, o in ipairs(list) do
        if o.elite then q.elite = true end
        local top = o.easiestLevel or o.maxLevel
        if top then q.mobLevel = math.max(q.mobLevel or 0, top) end
    end
    return list
end

-- Can the route lead you through it? Every objective needs a place to go
-- (Forever's library "bring a book you found" quests have none), and a quest
-- with no objectives must be a delivery to someone else, not a donation box.
function Quests.Locatable(q, rec)
    if q.locatable ~= nil then return q.locatable end
    local objs = Quests.Objectives(q)
    local ok = true
    if #objs == 0 then
        local givers = {}
        for _, id in ipairs(q.startedBy and q.startedBy[1] or {}) do givers[id] = true end
        local other = false
        for _, id in ipairs(q.finishedBy and q.finishedBy[1] or {}) do if not givers[id] then other = true end end
        for _ in ipairs(q.finishedBy and q.finishedBy[2] or {}) do other = true end
        ok = other
    else
        for _, o in ipairs(objs) do
            if not o.spots or #o.spots == 0 or o.worldDrop then ok = false break end
        end
    end
    q.locatable = ok
    return ok
end

-- The middle of a list of spots, on their most common map; and how
-- spread out they are (yards).
function Quests.Centre(spots, near)
    if not spots or #spots == 0 then return nil end
    local maps = {}
    for _, s in ipairs(spots) do maps[s.map] = (maps[s.map] or 0) + 1 end
    local bestMap, bestN = nil, 0
    -- prefer the map you're on, if the spots are there
    local here = near and near.map
    for map, n in pairs(maps) do
        if (map == here and n >= 1 and n * 3 >= bestN) or n > bestN then bestMap, bestN = map, n end
    end
    local onMap = {}
    for _, s in ipairs(spots) do if s.map == bestMap then onMap[#onMap + 1] = s end end
    -- the densest patch: the spot with the most neighbours within 120 yards
    local best, bestCount = onMap[1], -1
    local step = math.max(1, math.floor(#onMap / 60))
    for i = 1, #onMap, step do
        local a, c = onMap[i], 0
        for j = 1, #onMap, step do
            local d = Quests.Distance(a, onMap[j])
            if d and d < 120 then c = c + 1 end
        end
        if near and near.map == a.map then
            local d = Quests.Distance(near, a)
            if d then c = c - d / 2000 end -- tie-break towards you
        end
        if c > bestCount then best, bestCount = a, c end
    end
    local patch = {}
    for _, s in ipairs(onMap) do
        local d = Quests.Distance(best, s)
        if d and d < 160 then patch[#patch + 1] = s end
    end
    return best, patch, #onMap
end

---------------------------------------------------------------------------
-- Keeping up to date
---------------------------------------------------------------------------
ns.RegisterEvent("QUEST_TURNED_IN", function(_, id)
    if id and Quests.completed then Quests.completed[id] = true end
end)
ns.On("PLAYER_READY", function()
    C_Timer.After(4, function()
        if Places.HasQuestie() then Quests.Index() else Quests.state = "missing" end
    end)
end)
ns.On("QUESTIEDB_FOUND", function()
    if Quests.state == "missing" or Quests.state == "none" then Quests.state = "none"; Quests.Index() end
end)

-- You met an NPC somewhere else than Questie says: forget the spots worked
-- out so far, so the next plan uses where you saw them.
ns.On("LIVE_UPDATED", function(kind)
    if kind ~= "npc" then return end
    for _, q in pairs(Quests.byId or {}) do
        q.giverSpots, q.giverNames, q.finisherSpots, q.finisherNames, q.objectives = nil, nil, nil, nil, nil
    end
end)
