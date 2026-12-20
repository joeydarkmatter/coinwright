--[[
  Coinwright - Chapter IV: Finding places
  Works out where your trainers, trade-supplies vendors and farming spots
  are, and how far away they are.

  Sources, best first:
    learned  - spots of trainers and merchants you've talked to (saved in
               CoinwrightDB.places, shared by all your characters)
    questie  - the QuestieDB addon, if installed (exact NPC spots)
    guess    - Data/Places.lua: the right city or zone
]]

local _, ns = ...

local Places = {}
ns.Places = Places

local Data = ns.PlaceData

local CLASS_NAMES = {
    warrior = "WARRIOR", paladin = "PALADIN", hunter = "HUNTER", rogue = "ROGUE", priest = "PRIEST",
    shaman = "SHAMAN", mage = "MAGE", warlock = "WARLOCK", druid = "DRUID",
}
local CONTINENTS = { [0] = "the Eastern Kingdoms", [1] = "Kalimdor" }

---------------------------------------------------------------------------
-- Map helpers
---------------------------------------------------------------------------
local function Readable(...)
    for i = 1, select("#", ...) do
        if not ns.IsReadable((select(i, ...))) then return false end
    end
    return true
end

local function XY(pos)
    if not pos then return nil end
    if pos.GetXY then return pos:GetXY() end
    return pos.x, pos.y
end

-- The player's map and spot on it (nil indoors, in dungeons, or if hidden).
function Places.PlayerPos()
    if not C_Map or not C_Map.GetBestMapForUnit then return nil end
    local ok, map = pcall(C_Map.GetBestMapForUnit, "player")
    if not ok or not map or not Readable(map) then return nil end
    local ok2, pos = pcall(C_Map.GetPlayerMapPosition, map, "player")
    if not ok2 or not pos then return nil end
    local x, y = XY(pos)
    if not x or not Readable(x, y) or (x == 0 and y == 0) then return nil end
    return map, x, y
end

-- A map spot in world yards: continent, north (x), west (y).
function Places.World(map, x, y)
    if not (C_Map and C_Map.GetWorldPosFromMapPos and map and x) then return nil end
    local vec = CreateVector2D and CreateVector2D(x, y) or { x = x, y = y }
    local ok, cont, world = pcall(C_Map.GetWorldPosFromMapPos, map, vec)
    if not ok or not world then return nil end
    local wx, wy = XY(world)
    if not wx or not Readable(cont, wx, wy) then return nil end
    return cont, wx, wy
end

function Places.ContinentName(cont) return CONTINENTS[cont] or "another land" end

function Places.MapName(map)
    if C_Map and C_Map.GetMapInfo then
        local ok, info = pcall(C_Map.GetMapInfo, map)
        if ok and info and info.name then return info.name end
    end
    return Data.maps[map] and Data.maps[map].name or ("map " .. tostring(map))
end

-- From the player to a place: yards (nil if unknown), same continent?,
-- and the world bearing (radians, 0 = north, counter-clockwise).
function Places.Measure(place)
    local pmap, px, py = Places.PlayerPos()
    if not pmap then return nil end
    local pc, pwx, pwy = Places.World(pmap, px, py)
    local tc, twx, twy = Places.World(place.map, place.x, place.y)
    if not pc or not tc then return nil end
    if pc ~= tc then return nil, false, nil, tc end
    local dx, dy = twx - pwx, twy - pwy
    return math.sqrt(dx * dx + dy * dy), true, math.atan2(dy, dx), tc
end

local function Side(faction) return faction == "Alliance" and "A" or faction == "Horde" and "H" or nil end
local function Enemy(faction) return faction == "Alliance" and "H" or faction == "Horde" and "A" or nil end

---------------------------------------------------------------------------
-- What kind of place an NPC title is
---------------------------------------------------------------------------
-- Returns a kind key: "class:WARRIOR", "prof:Mining", "riding" or "supplies".
function Places.KindFromTitle(title, isTrainer)
    if not title or title == "" then return nil end
    local t = title:lower()
    if t:find("trade suppl") or t:find("trade good") then return "supplies" end
    if t:find("auctioneer") then return "auction" end
    if t == "banker" or t:find("^bank") then return "bank" end
    if t:find("flight master") or t:find("wind rider master") or t:find("gryphon master")
        or t:find("hippogryph master") or t:find("bat handler") or t:find("flight path") then return "flight" end
    if t:find("innkeeper") then return "inn" end
    if not isTrainer and not t:find("trainer") and not t:find("instructor") then return nil end
    if t:find("riding") or t:find("instructor") or t:find("kennel") or t:find("pilot") or t:find("mount") then
        return "riding"
    end
    for word, file in pairs(CLASS_NAMES) do
        if t:find(word) then return "class:" .. file end
    end
    -- the player's own (maybe translated) class name
    local rec = ns.Character.GetCurrent()
    if rec and rec.className and rec.classFile and t:find(rec.className:lower(), 1, true) then
        return "class:" .. rec.classFile
    end
    for prof, words in pairs(Data.professionWords) do
        for _, w in ipairs(words) do
            if t:find(w, 1, true) then return "prof:" .. prof end
        end
    end
end

---------------------------------------------------------------------------
-- 1. Places you've been
---------------------------------------------------------------------------
local function Learned() ns.db.places = ns.db.places or {}; return ns.db.places end

function Places.Learn(kind, name, title)
    local map, x, y = Places.PlayerPos()
    if not kind or not map then return end
    local rec = ns.Character.GetCurrent() or {}
    local list = Learned()[kind] or {}
    Learned()[kind] = list
    for _, p in ipairs(list) do
        if p.name == name and p.map == map then
            p.x, p.y, p.t = x, y, time()
            if kind == "inn" and GetSubZoneText and not p.sub then
                local ok, sub = pcall(GetSubZoneText)
                if ok and type(sub) == "string" and sub ~= "" then p.sub = sub end
            end
            return p
        end
    end
    local p = { name = name, title = title, map = map, x = x, y = y, side = Side(rec.faction), t = time() }
    -- an inn remembers its own name ("Thunderbrew Distillery"): it's what the Hearthstone says
    if kind == "inn" and GetSubZoneText then
        local ok, sub = pcall(GetSubZoneText)
        if ok and type(sub) == "string" and sub ~= "" then p.sub = sub end
    end
    table.insert(list, p)
    ns.Fire("PLACES_UPDATED")
    return p
end

local function NpcTitle()
    if C_TooltipInfo and C_TooltipInfo.GetUnit then
        local ok, data = pcall(C_TooltipInfo.GetUnit, "npc")
        if ok and data and data.lines then
            for i = 2, math.min(#data.lines, 3) do
                local text = data.lines[i].leftText
                if text and ns.IsReadable(text) and not text:find("^Level") then
                    return (text:gsub("^<", ""):gsub(">$", ""))
                end
            end
        end
    end
end

ns.RegisterEvent("TRAINER_SHOW", function()
    local name = UnitName("npc")
    local title = NpcTitle()
    local kind = Places.KindFromTitle(title, true)
    if not kind and IsTradeskillTrainer and IsTradeskillTrainer() and GetTrainerServiceSkillLine then
        local ok, skill = pcall(GetTrainerServiceSkillLine, 1)
        local info = ok and ns.ProfessionData.FindByName(skill)
        if info then kind = "prof:" .. info.key end
    end
    if kind then Places.Learn(kind, name, title) end
    local rec = ns.Character.GetCurrent()
    if rec and kind and kind:find("^class:") then rec.classTrainedAt = rec.level end
    local profKey = rec and kind and kind:match("^prof:(.+)$")
    if profKey then
        for _, p in ipairs(rec.professions or {}) do
            if (p.key or p.name) == profKey then
                rec.profTrainerSeen = rec.profTrainerSeen or {}
                rec.profTrainerSeen[profKey] = p.rank or 0
                ns.Fire("PLACES_UPDATED")
            end
        end
    end
end)

ns.On("AH_OPENED", function()
    Places.Learn("auction", UnitName("npc") or "Auctioneer", "Auctioneer")
end)

-- Flight masters, inns and mailboxes: learned the moment you use them.
ns.RegisterEvent("TAXIMAP_OPENED", function()
    Places.Learn("flight", UnitName("npc") or "Flight master", NpcTitle() or "Flight Master")
end)
ns.RegisterEvent("GOSSIP_SHOW", function()
    local title = NpcTitle()
    if Places.KindFromTitle(title, false) == "inn" then Places.Learn("inn", UnitName("npc"), title) end
end)
ns.RegisterEvent("HEARTHSTONE_BOUND", function()
    local title = NpcTitle()
    Places.Learn("inn", UnitName("npc") or "Innkeeper", title or "Innkeeper")
end)
ns.RegisterEvent("MAIL_SHOW", function()
    Places.Learn("mailbox", "Mailbox", "Mailbox")
end)

ns.RegisterEvent("MERCHANT_SHOW", function()
    local title = NpcTitle()
    if Places.KindFromTitle(title, false) == "supplies" then
        Places.Learn("supplies", UnitName("npc"), title)
    end
end)

---------------------------------------------------------------------------
-- 2. QuestieDB (optional)
---------------------------------------------------------------------------
local questie = { state = "none", kinds = {} }
Places.questie = questie

-- Questie's own contract is 6; every call Coinwright makes exists there,
-- so ask for 6 (newer QuestieDB releases still serve it). Asking for a
-- newer contract than the installed QuestieDB has is refused.
local CONTRACTS = { 6, 5 }
local function QDB()
    if questie.lib then return questie.lib end
    local now = GetTime and GetTime() or 0
    if questie.triedAt and now - questie.triedAt < 30 then return nil end
    questie.triedAt = now
    if type(GetLibQuestieDB) == "function" then
        for _, contract in ipairs(CONTRACTS) do
            local ok, lib, message = pcall(GetLibQuestieDB, contract, ns.ADDON_NAME)
            if ok and lib then
                questie.lib, questie.contract, questie.why = lib, contract, nil
                return lib
            end
            questie.why = ok and (message or "refused") or tostring(lib)
        end
    elseif type(LibQuestieDB) == "table" and LibQuestieDB.Quest then
        questie.lib, questie.contract, questie.why = LibQuestieDB, "global", nil -- an older QuestieDB
        return questie.lib
    else
        questie.why = "QuestieDB isn't loaded (GetLibQuestieDB missing)"
    end
    return nil
end

-- For the feedback report: is Questie there, and why can't we read it?
function Places.QuestieDiagnosis()
    local function Loaded(name)
        local f = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
        if not f then return "?" end
        local ok, loaded = pcall(f, name)
        return ok and (loaded and "loaded" or "not loaded") or "?"
    end
    return string.format("Questie %s, QuestieDB %s, GetLibQuestieDB %s, contract %s%s", Loaded("Questie"), Loaded("QuestieDB"),
        type(GetLibQuestieDB) == "function" and "found" or "missing", tostring(questie.contract or "none"),
        questie.why and (", problem: " .. questie.why) or "")
end

-- Questie (or QuestieDB) loading after us: look again.
ns.RegisterEvent("ADDON_LOADED", function(_, name)
    if name == "Questie" or name == "QuestieDB" then
        questie.triedAt = nil
        if not questie.lib and QDB() then ns.Fire("QUESTIEDB_FOUND") end
    end
end)

function Places.HasQuestie() return QDB() ~= nil end
Places.QDB = QDB

local function AreaToMap()
    if questie.areaMap then return questie.areaMap end
    local lib = QDB()
    local zones = lib and lib.Support and lib.Support.Get and lib.Support.Get("ZoneDB")
    local map = {}
    for _, field in ipairs({ "areaIdToUiMapId", "areaIdToUiMapIdOverride" }) do
        local src = zones and zones.private and zones.private[field]
        local t = src
        if type(src) == "string" then
            local fn = loadstring(src)
            local ok, r = pcall(fn or function() end)
            t = ok and r or nil
        end
        if type(t) == "table" then for k, v in pairs(t) do map[k] = v end end
    end
    questie.areaMap = map
    return map
end

function Places.AreaToMapID(area)
    local map = AreaToMap()[area]
    if map then return map end
    if Data.maps[area] then return area end
end

-- Turns QuestieDB spawns ({[areaId] = {{x, y}}}, 0-100) into our spots.
local function Spots(spawns, out)
    out = out or {}
    if type(spawns) ~= "table" then return out end
    local areaMap = AreaToMap()
    for area, list in pairs(spawns) do
        local map = areaMap[area] or (Data.maps[area] and area)
        if map and type(list) == "table" then
            for _, c in ipairs(list) do
                if c[1] and c[1] >= 0 then out[#out + 1] = { map = map, x = c[1] / 100, y = c[2] / 100 } end
            end
        end
    end
    return out
end

Places.Spots = Spots

-- Reads every trainer and trade-supplies vendor from QuestieDB, a few
-- hundred per frame so the game never stutters.
function Places.IndexQuestie()
    local lib = QDB()
    if not lib or questie.state ~= "none" then return end
    questie.state = "reading"
    local ok, ids = pcall(lib.Npc.GetAllIds)
    if not ok or type(ids) ~= "table" then questie.state = "failed" return end
    local flags = lib.Enum and lib.Enum.npcFlags or {}
    local TRAINER, VENDOR, REPAIR = flags.TRAINER or 16, flags.VENDOR or 4, flags.REPAIR or 4096
    local band = bit and bit.band or function(a, b) return (math.floor(a / b) % 2) * b end
    local i = 1
    local function Step()
        local stop = math.min(i + 400, #ids)
        for n = i, stop do
            local id = ids[n]
            local okTitle, title = pcall(lib.Npc.subName, id)
            local okF, npcFlags = pcall(lib.Npc.npcFlags, id)
            npcFlags = okF and npcFlags or 0
            if band(npcFlags, REPAIR) ~= 0 then
                local v = lib.Npc.GetAll(id, { "name", "friendlyToFaction", "spawns" })
                if v then
                    local list = questie.kinds.repair or {}
                    questie.kinds.repair = list
                    for _, s in ipairs(Spots(v[3])) do
                        s.name, s.title, s.side = v[1], okTitle and title or "Repairs", v[2]
                        list[#list + 1] = s
                    end
                end
            end
            if okTitle and title then
                local isTrainer = band(npcFlags, TRAINER) ~= 0
                local kind = Places.KindFromTitle(title, isTrainer)
                if kind and (isTrainer or kind == "auction" or kind == "bank" or kind == "flight" or kind == "inn"
                    or (kind == "supplies" and band(npcFlags, VENDOR) ~= 0)) then
                    local v = lib.Npc.GetAll(id, { "name", "friendlyToFaction", "spawns" })
                    if v then
                        local list = questie.kinds[kind] or {}
                        questie.kinds[kind] = list
                        for _, s in ipairs(Spots(v[3])) do
                            s.name, s.title, s.side = v[1], title, v[2]
                            list[#list + 1] = s
                        end
                    end
                end
            end
        end
        i = stop + 1
        if i <= #ids then
            C_Timer.After(0, function()
                if not ns.Try("reading QuestieDB", Step) then questie.state = "failed" end
            end)
        else
            questie.state = "ready"
            ns.Fire("PLACES_UPDATED")
        end
    end
    if not ns.Try("reading QuestieDB", Step) then questie.state = "failed" end
end

-- Read the trainers, innkeepers, flight masters and vendors as soon as
-- QuestieDB is there (1.5.1 and before only did it when the Travels page
-- was opened, so trainers were guessed at a capital).
local function AutoIndex() C_Timer.After(4, function() ns.Try("reading QuestieDB", Places.IndexQuestie) end) end
ns.On("PLAYER_READY", AutoIndex)
ns.On("QUESTIEDB_FOUND", AutoIndex)
ns.On("PLACES_UPDATED", function() if ns.Guide and ns.Guide.Invalidate then ns.Guide.Invalidate() end end)

-- Gathering nodes from QuestieDB objects: every spot of these nodes on a map.
local nodeCache = {}
function Places.NodeSpots(nodes, map)
    local lib = QDB()
    if not lib or not lib.Object or not lib.Object.IdsByName then return {} end
    local key = table.concat(nodes, "|") .. ":" .. tostring(map)
    if nodeCache[key] then return nodeCache[key] end
    local out = {}
    nodeCache[key] = out
    for _, node in ipairs(nodes) do
        local ok, ids = pcall(lib.Object.IdsByName, node)
        for _, id in ipairs(ok and ids or {}) do
            local okS, spawns = pcall(lib.Object.spawns, id)
            for _, s in ipairs(Spots(okS and spawns)) do
                if s.map == map then out[#out + 1] = s end
            end
        end
    end
    return out
end

-- Mailboxes and forges are objects in QuestieDB; read them once, when first asked.
local OBJECT_KINDS = { mailbox = { "Mailbox" }, forge = { "Forge" } }
local function QuestieObjects(kind)
    if questie.kinds[kind] then return questie.kinds[kind] end
    local lib = QDB()
    local names = OBJECT_KINDS[kind]
    if not lib or not names or not lib.Object or not lib.Object.IdsByName then return nil end
    local list = {}
    for _, name in ipairs(names) do
        local ok, ids = pcall(lib.Object.IdsByName, name)
        for _, id in ipairs(ok and ids or {}) do
            local okS, spawns = pcall(lib.Object.spawns, id)
            for _, s in ipairs(Spots(okS and spawns)) do
                s.name, s.title = name, name
                list[#list + 1] = s
            end
        end
    end
    questie.kinds[kind] = list
    return list
end

---------------------------------------------------------------------------
-- Choosing the best spot
---------------------------------------------------------------------------
local function Nearest(list, faction)
    local own = Side(faction)
    local best, bestDist, fallback
    for _, p in ipairs(list or {}) do
        local friendly = not own or not p.side or p.side == "" or p.side:find(own, 1, true) ~= nil
        if friendly then
            local d, same = Places.Measure(p)
            if d and same and (not bestDist or d < bestDist) then
                best, bestDist = p, d
            end
            fallback = fallback or p
        end
    end
    return best or fallback, bestDist
end

local function CityGuess(map, what)
    local c = Data.cityCentre[map] or { 0.5, 0.5 }
    return { map = map, x = c[1], y = c[2], source = "guess",
        name = Places.MapName(map), note = "Ask a city guard for the " .. what .. "." }
end

local function NearestCity(cities, faction, what)
    local allowed = {}
    for _, map in ipairs(cities or {}) do
        for _, own in ipairs(Data.capitals[faction] or {}) do
            if own == map then allowed[#allowed + 1] = CityGuess(map, what) end
        end
    end
    if #allowed == 0 then return nil end
    return (Nearest(allowed, faction))
end

-- The nearest friendly NPC that sells one of these items (QuestieDB), as a place.
function Places.VendorFor(itemIDs, rec)
    local lib = QDB()
    if not lib or not lib.Item or not lib.Item.vendors then return nil end
    rec = rec or ns.Character.GetCurrent() or {}
    local list = {}
    for _, item in ipairs(itemIDs) do
        local ok, npcs = pcall(lib.Item.vendors, item)
        for _, npc in ipairs(ok and type(npcs) == "table" and npcs or {}) do
            local okV, v = pcall(lib.Npc.GetAll, npc, { "name", "friendlyToFaction", "spawns", "subName" })
            if okV and v then
                for _, sp in ipairs(Spots(v[3])) do
                    sp.name, sp.side, sp.title, sp.item = v[1], v[2], v[4], item
                    list[#list + 1] = sp
                end
            end
        end
    end
    local best = Nearest(list, rec.faction)
    if best then return setmetatable({ source = "questie" }, { __index = best }) end
end

-- Returns a place { map, x, y, name, title, source, note } for a kind.
function Places.Find(kind, rec)
    rec = rec or ns.Character.GetCurrent() or {}
    local faction = rec.faction
    -- a spot you've visited wins, unless only QuestieDB knows one on this continent
    local learned, learnedDist = Nearest(Learned()[kind], faction)
    local q, qDist
    if OBJECT_KINDS[kind] then
        local list = QuestieObjects(kind)
        if list then q, qDist = Nearest(list, faction) end
    elseif questie.state == "ready" then
        q, qDist = Nearest(questie.kinds[kind], faction)
    end
    local qMuchNearer = q and qDist and learnedDist and qDist + 300 < learnedDist
    if learned and (learnedDist or not qDist) and not qMuchNearer then
        return setmetatable({ source = "learned" }, { __index = learned })
    end
    if q then return setmetatable({ source = "questie" }, { __index = q }) end

    local race = rec.raceFile or rec.race
    local home = Data.homeCity[race or ""] or (Data.capitals[faction] or {})[1]
    local kindName, value = kind:match("^(%a+):?(.*)$")
    if kindName == "class" then
        -- under level 10 your trainer is in your starting area, not the capital
        if (rec.level or 1) < 10 then return nil end
        for _, map in ipairs(Data.classCities[value] or {}) do
            if map == home then return CityGuess(home, (rec.className or "class") .. " trainer") end
        end
        return NearestCity(Data.classCities[value], faction, (rec.className or "class") .. " trainer")
    elseif kindName == "prof" then
        local guess = home and CityGuess(home, value .. " trainer")
        return guess or NearestCity(Data.capitals[faction], faction, value .. " trainer")
    elseif kindName == "riding" then
        local r = Data.riding[race or ""]
        if r then
            return { map = r.map, x = r.x, y = r.y, source = "guess", name = r.where,
                note = "The riding trainer is roughly here; look for the mounts." }
        end
        return home and CityGuess(home, "riding trainer")
    elseif kindName == "supplies" then
        return home and CityGuess(home, "trade supplies vendor")
    elseif kindName == "auction" then
        return home and CityGuess(home, "Auction House")
    elseif kindName == "bank" then
        return home and CityGuess(home, "bank")
    elseif kindName == "inn" or kindName == "mailbox" or kindName == "forge" then
        local words = { inn = "inn", mailbox = "nearest mailbox", forge = "forge" }
        return home and CityGuess(home, words[kindName])
    end
end

-- The best farming spot for a gathering profession at this skill.
-- Safe zones (monsters no more than 3 levels above you) come first; among
-- them, the zone where YOU gathered fastest wins once Coinwright has seen
-- ten minutes of farming there, otherwise the nearest one.
-- Returns place, tier ({min, max, nodes, zones}).
function Places.FarmSpot(prof, rank, rec)
    rec = rec or ns.Character.GetCurrent() or {}
    local tiers = Data.farming[prof]
    if not tiers then return nil end
    local tier = tiers[#tiers]
    for _, t in ipairs(tiers) do
        if (rank or 0) < t.max then tier = t break end
    end
    local enemy = Enemy(rec.faction)
    local level = rec.level or 1
    local safe, risky = {}, {}
    for _, map in ipairs(tier.zones) do
        local info = Data.maps[map]
        if not info or info.side ~= enemy then
            local lv = Data.levels[map]
            local place = { map = map, x = 0.5, y = 0.5, name = Places.MapName(map), source = "guess",
                levels = lv, note = "Ride a loop around the zone and watch your minimap." }
            if not lv or lv[1] <= level + 3 then safe[#safe + 1] = place else risky[#risky + 1] = place end
        end
    end
    local pool = #safe > 0 and safe or risky
    local best, bestRate
    for _, p in ipairs(pool) do
        local rate = ns.Learn and ns.Learn.Rate(prof, p.map)
        if rate and (not bestRate or rate > bestRate) then best, bestRate = p, rate end
    end
    -- QuestieDB knows where the nodes grow: the zone with the most of them,
    -- counting a long trip against it
    if not best and Places.HasQuestie() and prof ~= "Skinning" and prof ~= "Fishing" then
        local bestScore
        for _, p in ipairs(pool) do
            local n = #Places.NodeSpots(tier.nodes, p.map)
            local d, same = Places.Measure(p)
            local score = n / (1 + (d or 3000) / 1500) * (same == false and 0.3 or 1)
            p.nodeCount = n
            if n > 0 and (not bestScore or score > bestScore) then best, bestScore = p, score end
        end
    end
    if not best then best = Nearest(pool, rec.faction) end
    if best then
        best.danger = #safe == 0
        best.rate = bestRate
    end
    return best, tier
end

-- For a farming spot: the busiest patch of nodes (needs QuestieDB).
function Places.RefineFarmSpot(place, tier)
    if not place or not Places.HasQuestie() then return place end
    local spots = Places.NodeSpots(tier.nodes, place.map)
    if #spots < 3 then return place end
    local best, bestCount = spots[1], -1
    for _, a in ipairs(spots) do
        local count = 0
        for _, b in ipairs(spots) do
            local dx, dy = a.x - b.x, a.y - b.y
            if dx * dx + dy * dy < 0.01 then count = count + 1 end -- within ~10% of the map
        end
        if count > bestCount then best, bestCount = a, count end
    end
    return { map = place.map, x = best.x, y = best.y, name = place.name, source = "questie",
        note = string.format("A patch with %d known spots nearby. Circle around it.", bestCount) }
end

function Places.LearnedCount()
    local n = 0
    for _, list in pairs(Learned()) do n = n + #list end
    return n
end
