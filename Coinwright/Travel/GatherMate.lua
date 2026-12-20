--[[
  Coinwright - Reading GatherMate2's veins and herbs
  Joey installs GatherMate2 and GatherMate2_Data himself. GatherMate2 keeps
  its nodes in the open (GatherMate2.gmdbs), so Coinwright reads them while
  you play for its arrows, loops and detours. Nothing is copied into
  Coinwright's own files: turn GatherMate2 off and its spots are gone.

    gmdbs["Mining" | "Herb Gathering"][uiMapID] = { [coord] = nodeID }
    GatherMate2:DecodeLoc(coord) -> x, y (0-1)
    GatherMate2:GetIDForNode(type, name) -> nodeID; Forever's variants
    (Poor Copper Vein, Wilted Peacebloom) share the base node's id.
]]

local _, ns = ...

local GM = {}
ns.GatherMate = GM

local TYPES = { Mining = "Mining", Herbalism = "Herb Gathering" }
GM.TYPES = TYPES

local cache, cacheAt = {}, {}
local CACHE_SECONDS = 30

local function Addon()
    local g = _G.GatherMate2
    if type(g) ~= "table" or type(g.gmdbs) ~= "table" then return nil end
    return g
end

function GM.Available() return Addon() ~= nil end

-- Turned off, missing, or loaded: for the one-line note on a step.
function GM.State()
    if Addon() then return "on" end
    local loaded = C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("GatherMate2")
    if loaded then return "loading" end
    local exists = false
    if C_AddOns and C_AddOns.DoesAddOnExist then
        local ok, yes = pcall(C_AddOns.DoesAddOnExist, "GatherMate2")
        exists = ok and yes and true or false
    end
    return exists and "off" or "missing"
end

-- The node ids for a list of node names ("Copper Vein").
local function Ids(g, gtype, nodes)
    local set, any = {}, false
    for _, name in ipairs(nodes or {}) do
        local ok, id = pcall(g.GetIDForNode, g, gtype, name)
        if ok and id then set[id] = true any = true end
    end
    return set, any
end

-- Every spot GatherMate2 knows for these nodes on this map: { {x, y, name}, ... }.
-- With no node names, every node of the profession on the map.
function GM.Spots(prof, nodes, map)
    local g = Addon()
    local gtype = TYPES[prof or ""]
    if not g or not gtype or not map then return {} end
    local key = gtype .. ":" .. tostring(map) .. ":" .. table.concat(nodes or {}, "|")
    local now = GetTime and GetTime() or 0
    if cache[key] and now - (cacheAt[key] or 0) < CACHE_SECONDS then return cache[key] end
    local out = {}
    local okDb, db = pcall(function() return g.gmdbs[gtype] and g.gmdbs[gtype][map] end)
    if okDb and type(db) == "table" then
        local all = not nodes or #nodes == 0
        local want, known = Ids(g, gtype, nodes)
        if not all and not known then db = {} end -- names GatherMate2 doesn't know: nothing
        for coord, id in pairs(db) do
            if type(coord) == "number" and (all or want[id]) then
                local okL, x, y = pcall(g.DecodeLoc, g, coord)
                if okL and x and y and x > 0 and y > 0 then
                    local okN, name = pcall(g.GetNameForNode, g, gtype, id)
                    out[#out + 1] = { x = x, y = y, name = okN and name or nil }
                end
            end
        end
    end
    cache[key], cacheAt[key] = out, now
    return out
end

function GM.Reset() cache, cacheAt = {}, {} end

-- The one line for a step when GatherMate2 isn't there to help.
function GM.MissingText()
    local state = GM.State()
    if state == "on" then return nil end
    if state == "off" then return "Turn on GatherMate2 and GatherMate2_Data (AddOns button on the character screen) for more spots." end
    return "Install GatherMate2 and GatherMate2_Data through CurseForge for more spots."
end

-- For the report: what GatherMate2 answers, per profession, here and in the farm zones.
function GM.Report(Add)
    local state = GM.State()
    Add("GatherMate2: %s", state)
    if state ~= "on" then return end
    local maps, seen = {}, {}
    local pmap = ns.Places.PlayerPos()
    if pmap then maps[#maps + 1] = pmap; seen[pmap] = true end
    for _, prof in ipairs({ "Mining", "Herbalism" }) do
        for _, tier in ipairs(ns.PlaceData.farming[prof] or {}) do
            for _, m in ipairs(tier.zones or {}) do if not seen[m] then maps[#maps + 1] = m; seen[m] = true end end
        end
    end
    for _, map in ipairs(maps) do
        local parts = {}
        for _, prof in ipairs({ "Mining", "Herbalism" }) do
            local byName = {}
            for _, s in ipairs(GM.Spots(prof, nil, map)) do byName[s.name or "?"] = (byName[s.name or "?"] or 0) + 1 end
            local names = {}
            for name, n in pairs(byName) do names[#names + 1] = string.format("%s %d", name, n) end
            table.sort(names)
            if #names > 0 then parts[#parts + 1] = table.concat(names, ", ") end
        end
        Add("  %s (map %s): %s", tostring(ns.Places.MapName(map)), tostring(map), #parts > 0 and table.concat(parts, "; ") or "nothing")
    end
end
