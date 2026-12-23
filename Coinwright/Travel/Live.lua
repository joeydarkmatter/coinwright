--[[
  Coinwright - Live positions from the game itself

  Questie's Forever data is mostly a copy of Classic, so anything Forever
  moved sits at its old spot there. Two live sources fix that as you play:

    1. Every NPC you talk to (quests, gossip, vendors, trainers, flight
       masters...) is remembered where you actually stood. A remembered
       spot beats Questie's for that NPC.
    2. The quest markers the game draws on your map (C_QuestLog). When a
       quest is ready to hand in, the game's marker beats Questie's.

  Saved in CoinwrightDB.live, shared by all your characters:
    npcs[name]   = { map, x, y, t = time seen, n = times seen }
    quests[id]   = { map, x, y, t, complete, how = "map" | "waypoint" }
]]

local _, ns = ...

local Live = {}
ns.Live = Live

Live.version = 0          -- goes up whenever a remembered spot changes
Live.api = {}             -- which game functions answered (for the report)
Live.lastRead = nil       -- { map, count, at }

local MOVED = 0.01 * 0.01 -- 1% of the map counts as the same spot

local function DB()
    ns.db.live = ns.db.live or {}
    local l = ns.db.live
    l.npcs, l.quests = l.npcs or {}, l.quests or {}
    return l
end
Live.DB = DB

local function Readable(v) return v ~= nil and (not ns.IsReadable or ns.IsReadable(v)) end

---------------------------------------------------------------------------
-- 1. NPCs you talk to
---------------------------------------------------------------------------
function Live.RememberNpc(name)
    if not ns.db or not Readable(name) or type(name) ~= "string" or name == "" then return end
    local map, x, y = ns.Places.PlayerPos()
    if not map then return end
    local db = DB()
    local old = db.npcs[name]
    if old and old.map == map then
        local dx, dy = old.x - x, old.y - y
        old.t, old.n = time(), (old.n or 1) + 1
        if dx * dx + dy * dy < MOVED then return end
    end
    db.npcs[name] = { map = map, x = x, y = y, t = time(), n = old and (old.n or 1) or 1 }
    Live.version = Live.version + 1
    ns.Fire("LIVE_UPDATED", "npc", name)
end

-- Where you saw this NPC, or nil.
function Live.Npc(name)
    if not ns.db or type(name) ~= "string" then return nil end
    return DB().npcs[name]
end

local function TalkedTo()
    if not UnitName then return end
    local ok, name = pcall(UnitName, "npc")
    if ok then Live.RememberNpc(name) end
end
for _, e in ipairs({ "GOSSIP_SHOW", "QUEST_DETAIL", "QUEST_GREETING", "QUEST_PROGRESS", "QUEST_COMPLETE",
    "MERCHANT_SHOW", "TRAINER_SHOW", "TAXIMAP_OPENED", "BANKFRAME_OPENED", "AUCTION_HOUSE_SHOW" }) do
    ns.RegisterEvent(e, function() ns.Try("live npc", TalkedTo) end)
end

-- Questie spots for one NPC, with what you've seen yourself taking over.
-- Only for NPCs Questie places in one or two spots (a named person, not a
-- pack of wolves), so a remembered spot can't hide the others.
function Live.FixSpots(spots, name)
    local seen = Live.Npc(name)
    if not seen or #spots > 2 then return spots, false end
    local s = { map = seen.map, x = seen.x, y = seen.y, source = "seen" }
    for k, v in pairs(spots[1] or {}) do if s[k] == nil then s[k] = v end end
    s.map, s.x, s.y, s.source = seen.map, seen.x, seen.y, "seen"
    return { s }, true
end

---------------------------------------------------------------------------
-- 2. The game's quest markers
---------------------------------------------------------------------------
local function Call(name, fn, ...)
    if type(fn) ~= "function" then Live.api[name] = "missing" return nil end
    local ok, a, b, c = pcall(fn, ...)
    if not ok then Live.api[name] = "error: " .. tostring(a) return nil end
    Live.api[name] = Live.api[name] == "answered" and "answered" or ((a ~= nil) and "answered" or "no answer")
    return a, b, c
end

local function Complete(id)
    if not (C_QuestLog and C_QuestLog.IsComplete) then return false end
    local ok, v = pcall(C_QuestLog.IsComplete, id)
    return ok and v or false
end

local function Store(id, map, x, y, how)
    if not (Readable(id) and Readable(map) and Readable(x) and Readable(y)) then return end
    if type(x) ~= "number" or type(y) ~= "number" or x <= 0 or y <= 0 then return end
    if x > 1 then x, y = x / 100, y / 100 end
    local db = DB()
    local old = db.quests[id]
    local complete = Complete(id)
    if old and old.map == map and old.complete == complete then
        local dx, dy = old.x - x, old.y - y
        if dx * dx + dy * dy < MOVED then old.t = time() return end
    end
    db.quests[id] = { map = map, x = x, y = y, t = time(), complete = complete, how = how }
    Live.version = Live.version + 1
end

-- Reads the markers the game has for your quests. Cheap; called on quest
-- and zone events and by the guide's regular check.
function Live.ReadMarkers()
    if not ns.db or not C_QuestLog then return end
    local map = ns.Places.PlayerPos()
    local count = 0
    if map then
        local list = Call("GetQuestsOnMap", C_QuestLog.GetQuestsOnMap, map)
        for _, q in ipairs(type(list) == "table" and list or {}) do
            if q.questID then Store(q.questID, map, q.x, q.y, "map") count = count + 1 end
        end
    end
    -- the next waypoint for each quest in your log (can be on another map)
    local log = ns.Quests and ns.Quests.Log and select(1, ns.Quests.Log()) or {}
    for id in pairs(log) do
        local wmap, wx, wy = Call("GetNextWaypoint", C_QuestLog.GetNextWaypoint, id)
        if wmap and wx then Store(id, wmap, wx, wy, "waypoint") count = count + 1 end
    end
    Live.lastRead = { map = map, count = count, at = time() }
end

-- The game's marker for a quest, or nil.
function Live.Quest(id)
    if not ns.db then return nil end
    local q = DB().quests[id]
    if q and q.complete ~= Complete(id) then return nil end -- from before it was finished
    return q
end

local pending = false
local function Soon()
    if pending or not (C_Timer and C_Timer.After) then return end
    pending = true
    C_Timer.After(1, function()
        pending = false
        local before = Live.version
        ns.Try("quest markers", Live.ReadMarkers)
        if Live.version ~= before then ns.Fire("LIVE_UPDATED", "quests") end
    end)
end
for _, e in ipairs({ "QUEST_LOG_UPDATE", "QUEST_ACCEPTED", "QUEST_POI_UPDATE", "ZONE_CHANGED_NEW_AREA",
    "ZONE_CHANGED", "PLAYER_ENTERING_WORLD", "SUPER_TRACKING_CHANGED" }) do
    ns.RegisterEvent(e, Soon)
end

---------------------------------------------------------------------------
-- The report
---------------------------------------------------------------------------
function Live.Report(add)
    local db = ns.db and DB() or { npcs = {}, quests = {} }
    local apis = {}
    for _, n in ipairs({ "GetQuestsOnMap", "GetNextWaypoint" }) do
        local exists = C_QuestLog and type(C_QuestLog[n]) == "function"
        apis[#apis + 1] = string.format("%s %s", n, Live.api[n] or (exists and "not asked yet" or "missing"))
    end
    add("Game quest markers: %s", table.concat(apis, ", "))
    local r = Live.lastRead
    add("Last read: %s", r and string.format("map %s, %d markers, %d seconds ago", tostring(r.map), r.count, time() - r.at) or "never")
    local nq, nn = 0, 0
    for _ in pairs(db.quests) do nq = nq + 1 end
    for _ in pairs(db.npcs) do nn = nn + 1 end
    add("Remembered: %d quest markers, %d NPCs you talked to", nq, nn)
    return db
end

-- Yards between two spots, or nil (different continents).
local function Yards(a, b)
    local ca, ax, ay = ns.Places.World(a.map, a.x, a.y)
    local cb, bx, by = ns.Places.World(b.map, b.x, b.y)
    if not ca or ca ~= cb then return nil end
    return math.floor(math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2) + 0.5)
end
Live.Yards = Yards

-- Questie's nearest spot for an NPC name, to compare with what you saw.
local function QuestieSpot(name, near)
    local lib = ns.Places.QDB()
    if not lib or not lib.Npc or not lib.Npc.IdsByName then return nil end
    local ok, ids = pcall(lib.Npc.IdsByName, name)
    local best, bestD
    for _, id in ipairs(ok and ids or {}) do
        local okS, spawns = pcall(lib.Npc.spawns, id)
        for _, sp in ipairs(ns.Places.Spots(okS and spawns)) do
            local d = Yards(near, sp)
            if d and (not bestD or d < bestD) then best, bestD = sp, d end
        end
    end
    return best, bestD
end

local function Where(p) return string.format("%s %.1f %.1f", ns.Places.MapName(p.map) or tostring(p.map), p.x * 100, p.y * 100) end

-- Full section for the feedback report: what the game said, next to Questie.
function Live.FullReport(add)
    local db = Live.Report(add)
    -- NPCs, newest first
    local list = {}
    for name, p in pairs(db.npcs) do list[#list + 1] = { name = name, p = p } end
    table.sort(list, function(a, b) return (a.p.t or 0) > (b.p.t or 0) end)
    for i = 1, math.min(12, #list) do
        local e = list[i]
        local q, d = QuestieSpot(e.name, e.p)
        add("  NPC %s: you saw them at %s; Questie %s", e.name, Where(e.p),
            q and string.format("%s (%d yards apart)", Where(q), d) or "has no spot near there")
    end
    -- markers for the quests in your log
    local log = ns.Quests and ns.Quests.Log and select(1, ns.Quests.Log()) or {}
    for id, entry in pairs(log) do
        local m = db.quests[id]
        if m then
            local q = ns.Quests.byId and ns.Quests.byId[id]
            local spots = q and (m.complete and ns.Quests.Finishers(q) or nil)
            local cmp = ""
            if spots and spots[1] then
                local best, bestD
                for _, sp in ipairs(spots) do
                    local d = Yards(m, sp)
                    if d and (not bestD or d < bestD) then best, bestD = sp, d end
                end
                cmp = best and string.format("; Questie's turn-in %s (%d yards apart)", Where(best), bestD) or "; Questie's turn-in is elsewhere"
            end
            add("  Quest %s: game marker at %s (%s, %s)%s", entry.title or tostring(id), Where(m), m.how or "?",
                m.complete and "ready to hand in" or "in progress", cmp)
        end
    end
end

ns.On("PLAYER_READY", function() Soon() end)
ns.On("LIVE_UPDATED", function() if ns.Guide and ns.Guide.Invalidate then ns.Guide.Invalidate() end end)
