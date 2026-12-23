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
    local function Version(name)
        local f = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
        if not f then return "?" end
        local ok, v = pcall(f, name, "Version")
        return ok and v or "?"
    end
    local n = 0
    for _ in pairs(questie.areaMap or {}) do n = n + 1 end
    return string.format("Questie %s (%s), QuestieDB %s (%s), GetLibQuestieDB %s, contract %s, %d areas mapped, Dun Morogh area 1 -> map %s%s",
        Loaded("Questie"), tostring(Version("Questie")), Loaded("QuestieDB"), tostring(Version("QuestieDB")),
        type(GetLibQuestieDB) == "function" and "found" or "missing", tostring(questie.contract or "none"),
        n, tostring(questie.areaMap and questie.areaMap[1] or "?"),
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
            if okTitle and type(title) == "string" and title:find("Weapon Master", 1, true) then
                local v = lib.Npc.GetAll(id, { "name", "friendlyToFaction", "spawns" })
                if v then
                    questie.kinds.weapon = questie.kinds.weapon or {}
                    for _, s in ipairs(Spots(v[3])) do
                        s.name, s.title, s.side = v[1], title, v[2]
                        table.insert(questie.kinds.weapon, s)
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
local nodeCache, emptyAt = {}, {}
-- Object ids by name. QuestieDB's own IdsByName is used when it has one;
-- older QuestieDB releases don't, so we read every object's name once
-- ourselves (about 7,500 objects, a fraction of a second).
local objectNames
local nodeWhy = {}
Places.nodeWhy = nodeWhy
local function ObjectIds(lib, name)
    if lib.Object.IdsByName then
        local ok, ids = pcall(lib.Object.IdsByName, name)
        if ok then return type(ids) == "table" and ids or {}, "questie" end
        nodeWhy.error = tostring(ids)
    end
    if not objectNames and lib.Object.GetAllIds and lib.Object.name then
        local ok, all = pcall(lib.Object.GetAllIds)
        if ok and type(all) == "table" and #all > 0 then
            local index = {}
            for _, id in ipairs(all) do
                local okN, n = pcall(lib.Object.name, id)
                if okN and type(n) == "string" then
                    index[n] = index[n] or {}
                    table.insert(index[n], id)
                end
            end
            objectNames = index
            nodeWhy.ownIndex = #all
        end
    end
    return objectNames and objectNames[name] or {}, "own"
end
Places.ObjectIds = function(name)
    local lib = QDB()
    if not lib or not lib.Object then return {} end
    return (ObjectIds(lib, name))
end

-- Where QuestieDB says these herbs or ores grow on one map. An empty answer
-- is never kept, so a call made while QuestieDB is still starting up is
-- simply asked again later.
-- The Questie addon keeps its own copy of the database. In 1.6.0's report,
-- QuestieDB (the library) gave no spawns at all for the big node objects
-- (Copper Vein 1731 has 90 in Dun Morogh offline), so Questie's own copy
-- is asked too, as a second opinion.
local function QuestieAddonSpawns(id)
    local QL = _G.QuestieLoader
    if type(QL) ~= "table" or not QL.ImportModule then return nil, "no QuestieLoader" end
    local ok, db = pcall(QL.ImportModule, QL, "QuestieDB")
    if not ok or type(db) ~= "table" or not db.QueryObjectSingle then return nil, "no QuestieDB module" end
    local ok2, spawns = pcall(db.QueryObjectSingle, id, "spawns")
    if not ok2 then return nil, "error: " .. tostring(spawns) end
    if type(spawns) ~= "table" then return nil, "no spawns" end
    return spawns
end
Places.QuestieAddonSpawns = QuestieAddonSpawns

function Places.NodeSpots(nodes, map)
    local lib = QDB()
    local key = table.concat(nodes, "|") .. ":" .. tostring(map)
    if not lib or not lib.Object or not lib.Object.spawns then nodeWhy[key] = "QuestieDB not ready" return {} end
    if nodeCache[key] then return nodeCache[key] end
    local now = GetTime and GetTime() or 0
    if emptyAt[key] and now - emptyAt[key] < 30 then return {} end
    local out, byName, ids, total = {}, {}, 0, 0
    local areaMap = AreaToMap()
    local raw, unmapped = {}, 0
    local want = Places.MapName(map)
    local perId, fromAddon = {}, 0
    for _, node in ipairs(nodes) do
        for _, id in ipairs(ObjectIds(lib, node)) do
            ids = ids + 1
            local okS, spawns = pcall(lib.Object.spawns, id)
            local n = 0
            if okS and type(spawns) == "table" then for _, l in pairs(spawns) do if type(l) == "table" then n = n + #l end end end
            -- nothing from the library: ask the Questie addon's own copy
            local note = okS and (type(spawns) == "table" and tostring(n) or "none") or ("error " .. tostring(spawns))
            if n == 0 then
                local alt, why = QuestieAddonSpawns(id)
                local m = 0
                if alt then for _, l in pairs(alt) do if type(l) == "table" then m = m + #l end end end
                if m > 0 then okS, spawns, fromAddon = true, alt, fromAddon + m end
                note = note .. string.format(", Questie addon %s", alt and tostring(m) or tostring(why))
            end
            if #perId < 8 then perId[#perId + 1] = string.format("%s=%s", tostring(id), note) end
            if okS and type(spawns) == "table" then
                for area, list in pairs(spawns) do
                    if type(list) == "table" then
                        raw[area] = (raw[area] or 0) + #list
                        if not (areaMap[area] or Data.maps[area]) then unmapped = unmapped + #list end
                    end
                end
            end
            for _, s in ipairs(Spots(okS and spawns)) do
                total = total + 1
                if s.map == map then out[#out + 1] = s
                elseif want and s.map and Places.MapName(s.map) == want then byName[#byName + 1] = s end
            end
        end
    end
    -- the same zone under another map number (the game has old and new ones)
    local how = ""
    if #out == 0 and #byName > 0 then
        for _, s in ipairs(byName) do out[#out + 1] = { map = map, x = s.x, y = s.y } end
        how = string.format(" (found under map %s, same zone name)", tostring(byName[1].map))
    end
    local areas = {}
    for area, n in pairs(raw) do areas[#areas + 1] = { area = area, n = n } end
    table.sort(areas, function(x, y) return x.n > y.n end)
    local parts = {}
    for i = 1, math.min(5, #areas) do
        local a = areas[i]
        parts[#parts + 1] = string.format("area %s->map %s: %d", tostring(a.area), tostring(areaMap[a.area] or (Data.maps[a.area] and a.area) or "none"), a.n)
    end
    nodeWhy[key] = string.format("%s on map %s: %d objects, %d spawns (%d in areas with no map, %d from the Questie addon's copy), %d here%s. Biggest: %s. Per object: %s",
        table.concat(nodes, "/"), tostring(map), ids, total + unmapped, unmapped, fromAddon, #out, how, table.concat(parts, "; "), table.concat(perId, ", "))
    if #out > 0 then nodeCache[key] = out else emptyAt[key] = now end
    return out
end

function Places.NodeWhy(nodes, map)
    local key = table.concat(nodes, "|") .. ":" .. tostring(map)
    if nodeCache[key] then return string.format("%d spots from Questie", #nodeCache[key]) end
    return nodeWhy[key] or "not asked yet"
end

-- Beasts you can skin, from QuestieDB's monsters: hostile animals with
-- plenty of spawns (named NPCs, mounts and vendors are left out).
local BEAST_WORDS = { "boar", "wolf", "worg", "coyote", "cat", "lion", "lynx", "leopard", "panther", "tiger", "saber",
    "bear", "grizzly", "stag", "raptor", "strider", "kodo", "hyena", "crocolisk", "gorilla", "prowler", "stalker",
    "yeti", "devilsaur", "chimaera", "basilisk", "hippogryph", "thunder lizard", "threshadon", "duskbat", "darkhound", "mastiff" }
local NOT_BEAST = { "quilboar", "shaman", "riding", "swift", "spectral", "spirit", "ghost", "skeletal", "mystic",
    "geomancer", "warrior", "brave", "runner", "seer", "mystic", "thornweaver", "trapper", "hunter", "pup" }
local beastIndex
local function BeastIndex(lib)
    if beastIndex then return beastIndex end
    local ok, ids = pcall(lib.Npc.GetAllIds)
    if not ok or type(ids) ~= "table" or #ids == 0 then return nil end
    local list = {}
    for _, id in ipairs(ids) do
        local okN, name = pcall(lib.Npc.name, id)
        local low = okN and type(name) == "string" and name:lower()
        if low then
            local hit = false
            for _, w in ipairs(BEAST_WORDS) do if low:find(w, 1, true) then hit = true break end end
            if hit then for _, w in ipairs(NOT_BEAST) do if low:find(w, 1, true) then hit = false break end end end
            if hit then
                local okT, sub = pcall(lib.Npc.subName, id)
                if not (okT and type(sub) == "string" and sub ~= "") then
                    local okS, spawns = pcall(lib.Npc.spawns, id)
                    local spots = Spots(okS and spawns)
                    if #spots >= 5 then
                        local okF, friendly = pcall(lib.Npc.friendlyToFaction, id)
                        local okL, minL = pcall(lib.Npc.minLevel, id)
                        list[#list + 1] = { id = id, name = name, spots = spots, side = okF and friendly or nil, min = okL and minL or 1 }
                    end
                end
            end
        end
    end
    beastIndex = list
    return list
end

-- { {map, x, y, name}, ... } of beasts to skin on one map, up to maxLevel.
function Places.BeastSpots(map, maxLevel, faction)
    local lib = QDB()
    if not lib or not lib.Npc or not lib.Npc.GetAllIds then return {} end
    local list = BeastIndex(lib)
    local own = Side(faction)
    local out = {}
    for _, b in ipairs(list or {}) do
        local friendly = own and type(b.side) == "string" and b.side ~= "" and b.side:find(own, 1, true)
        if not friendly and (b.min or 1) <= (maxLevel or 60) then
            for _, s in ipairs(b.spots) do
                if s.map == map then out[#out + 1] = { map = map, x = s.x, y = s.y, name = b.name } end
            end
        end
    end
    nodeWhy["beasts:" .. tostring(map)] = string.format("beasts on map %s up to level %d: %d spots", tostring(map), maxLevel or 60, #out)
    return out
end

-- Ordinary hostile monsters (rank 0, no title, 5+ spawn points) with their
-- levels, read once from QuestieDB: where to farm random world drops.
local mobIndex
local function MobIndex(lib)
    if mobIndex then return mobIndex end
    local ok, ids = pcall(lib.Npc.GetAllIds)
    if not ok or type(ids) ~= "table" or #ids == 0 then return nil end
    local list = {}
    for _, id in ipairs(ids) do
        local okR, rank = pcall(lib.Npc.rank, id)
        local okT, sub = pcall(lib.Npc.subName, id)
        if (not okR or (rank or 0) == 0) and not (okT and type(sub) == "string" and sub ~= "") then
            local okL, minL = pcall(lib.Npc.minLevel, id)
            local okM, maxL = pcall(lib.Npc.maxLevel, id)
            minL = okL and tonumber(minL) or nil
            if minL and minL > 0 then
                local okS, spawns = pcall(lib.Npc.spawns, id)
                local spots = Spots(okS and spawns)
                if #spots >= 5 then
                    local okN, name = pcall(lib.Npc.name, id)
                    local okF, friendly = pcall(lib.Npc.friendlyToFaction, id)
                    list[#list + 1] = { id = id, name = okN and name or "monsters", spots = spots, side = okF and friendly or nil,
                        min = minL, max = okM and tonumber(maxL) or minL }
                end
            end
        end
    end
    mobIndex = list
    return list
end

-- Forget the monster index (the test reads a different library).
function Places.ResetMobIndex() mobIndex = nil end

-- The nearest camp of ordinary monsters between levels lo and hi that you
-- can fight: { map, x, y, name, min, max, loop }, or nil. okMap(map) may
-- turn a map down (another faction's land, another race's starting zone).
function Places.MobSpot(lo, hi, rec, okMap)
    local lib = QDB()
    if not lib or not lib.Npc or not lib.Npc.GetAllIds then return nil end
    local list = MobIndex(lib)
    if not list then return nil end
    local own = Side(rec and rec.faction)
    local pmap, px, py = Places.PlayerPos()
    local pc, pwx, pwy
    if pmap then pc, pwx, pwy = Places.World(pmap, px, py) end
    local best, bestD
    for _, m in ipairs(list) do
        -- anything marked friendly to your side is left out. Forever's data marks a few
        -- hostile monsters "AH" too (Rockjaw Trogg): losing those camps is the safe mistake
        local friendly = own and type(m.side) == "string" and m.side ~= "" and m.side:find(own, 1, true)
        if not friendly and m.min <= hi and (m.max or m.min) >= lo then
            for _, sp in ipairs(m.spots) do
                if not okMap or okMap(sp.map) then
                    local d
                    if pc then
                        local c, wx, wy = Places.World(sp.map, sp.x, sp.y)
                        if c == pc then d = math.sqrt((wx - pwx) ^ 2 + (wy - pwy) ^ 2) else d = 1e7 end
                    else
                        d = (sp.map == pmap) and 0 or 1e6
                    end
                    -- monsters above your level are riskier: a bit further counts as nearer
                    local over = (m.min or 1) - ((rec and rec.level) or 60)
                    if over > 0 then d = d + over * 300 end
                    -- the zone you're in beats crossing into the next one
                    if pmap and sp.map ~= pmap then d = d + 200 end
                    if not bestD or d < bestD then best, bestD = { m = m, sp = sp }, d end
                end
            end
        end
    end
    if not best then return nil end
    local m, sp = best.m, best.sp
    -- a loop through the camp: the spawn points of the same monster nearby
    local loop = {}
    for _, o in ipairs(m.spots) do
        if o.map == sp.map and math.abs(o.x - sp.x) < 0.06 and math.abs(o.y - sp.y) < 0.06 and #loop < 6 then
            loop[#loop + 1] = { map = o.map, x = o.x, y = o.y, name = m.name }
        end
    end
    return { map = sp.map, x = sp.x, y = sp.y, name = m.name, min = m.min, max = m.max or m.min, loop = #loop >= 2 and loop or nil, source = "questie" }
end

-- Mailboxes and forges are objects in QuestieDB; read them once, when first asked.
local OBJECT_KINDS = { mailbox = { "Mailbox" }, forge = { "Forge" } }
local function QuestieObjects(kind)
    if questie.kinds[kind] then return questie.kinds[kind] end
    local lib = QDB()
    local names = OBJECT_KINDS[kind]
    if not lib or not names or not lib.Object then return nil end
    local list = {}
    for _, name in ipairs(names) do
        for _, id in ipairs(ObjectIds(lib, name)) do
            local okS, spawns = pcall(lib.Object.spawns, id)
            for _, s in ipairs(Spots(okS and spawns)) do
                s.name, s.title = name, name
                list[#list + 1] = s
            end
        end
    end
    if #list > 0 then questie.kinds[kind] = list end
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

-- The nearest of some named NPCs (names = { [name] = true }) from Questie's
-- list of this kind, or where you met them. Nil when none is known.
function Places.FindNamed(names, rec, title)
    rec = rec or ns.Character.GetCurrent() or {}
    local list = {}
    for _, p in ipairs(questie.kinds.weapon or {}) do
        if names[p.name] then list[#list + 1] = p end
    end
    for name in pairs(names) do
        local seen = ns.Live and ns.Live.Npc and ns.Live.Npc(name)
        if seen then list[#list + 1] = { map = seen.map, x = seen.x, y = seen.y, name = name, title = title, source = "seen" } end
    end
    local best = Nearest(list, rec.faction)
    if not best then return nil end
    return { map = best.map, x = best.x, y = best.y, name = best.name, title = best.title or title, source = best.source or "questie" }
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
    -- one on the map you're standing in (a city, say) beats walking out of it
    local pmap = Places.PlayerPos()
    if q and learned and pmap and q.map == pmap and learned.map ~= pmap and qDist and learnedDist and qDist <= learnedDist then
        qMuchNearer = true
    end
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
    -- below level 20 nobody sails to another continent to gather: keep to yours
    if level < 20 then
        local function Here(list)
            local out = {}
            for _, p in ipairs(list) do
                local _, same = Places.Measure(p)
                if same ~= false then out[#out + 1] = p end
            end
            return out
        end
        safe, risky = Here(safe), Here(risky)
    end
    local pool = #safe > 0 and safe or risky
    local best, bestRate
    for _, p in ipairs(pool) do
        local rate = ns.Learn and ns.Learn.Rate(prof, p.map)
        if rate and (not bestRate or rate > bestRate) then best, bestRate = p, rate end
    end
    -- QuestieDB knows where the nodes grow: the zone with the most of them,
    -- counting a long trip against it
    -- GatherMate2 counts too, so the zone with the most known spots wins
    local GMod = ns.GatherMate
    local gmOn = GMod and GMod.Available() and (prof == "Mining" or prof == "Herbalism")
    if not best and (Places.HasQuestie() or gmOn) and prof ~= "Skinning" and prof ~= "Fishing" then
        local bestScore
        for _, p in ipairs(pool) do
            local n = #Places.NodeSpots(tier.nodes, p.map) + (gmOn and #GMod.Spots(prof, tier.nodes, p.map) or 0)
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
