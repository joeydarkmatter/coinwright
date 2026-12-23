--[[
  Coinwright - Where to farm a material
  For any crafting material, finds where in the world you can get it:
    1. Data/Materials.lua: herbs, ore, leather and cloth, with zones and
       what they look like.
    2. QuestieDB (when installed): the exact monsters that drop it and the
       nodes that hold it, with their spots, for anything at all.
  Picks spots on your side of the war and safe for your level.

  Returns a source: { how = "gather"|"loot"|"vendor"|"unknown", prof,
    map, zoneName, spots = { {map, x, y}, ... }, look, levels, danger, who }
]]

local _, ns = ...

local Sources = {}
ns.Sources = Sources

local Data, Mats = ns.PlaceData, ns.MaterialData
local cache = {}

local function Side(rec) return rec.faction == "Alliance" and "A" or rec.faction == "Horde" and "H" or nil end
local function Enemy(rec) return rec.faction == "Alliance" and "H" or rec.faction == "Horde" and "A" or nil end

local function ZoneAllowed(rec, map)
    local info = Data.maps[map]
    return not info or info.side ~= Enemy(rec)
end

local function ZoneSafe(rec, map)
    local lv = Data.levels[map]
    return not lv or lv[1] <= (rec.level or 1) + 3
end

-- Of several maps (each with a list of spots), the best one for you.
local function BestMap(rec, byMap)
    local best, bestScore
    for map, spots in pairs(byMap) do
        if ZoneAllowed(rec, map) then
            local score = #spots
            if not ZoneSafe(rec, map) then score = score / 10 end
            local d = ns.Places.Measure({ map = map, x = 0.5, y = 0.5 })
            if d then score = score / (1 + d / 3000) else score = score / 4 end -- nearer is better
            if not bestScore or score > bestScore then best, bestScore = map, score end
        end
    end
    return best
end

local function Lib() return ns.Places.HasQuestie() and ns.Places.questie.lib or nil end

-- Monsters that drop the item, from QuestieDB.
local function MobSource(rec, itemID)
    local lib = Lib()
    if not lib or not lib.Item or not lib.Item.npcDrops then return nil end
    local ok, npcs = pcall(lib.Item.npcDrops, itemID)
    if not ok or type(npcs) ~= "table" or #npcs == 0 then return nil end
    local level = rec.level or 1
    local own = Side(rec)
    local byMap, names = {}, {}
    for i = 1, math.min(#npcs, 300) do
        local v = lib.Npc.GetAll(npcs[i], { "name", "minLevel", "maxLevel", "friendlyToFaction", "spawns" })
        if v then
            local name, minL, maxL, friendly, spawns = v[1], v[2] or 1, v[3] or v[2] or 1, v[4], v[5]
            local hostile = not friendly or friendly == "" or (own and not friendly:find(own, 1, true))
            if hostile and minL <= level + 3 and maxL >= level - 12 then
                for area, list in pairs(spawns or {}) do
                    local map = ns.Places.AreaToMapID(area)
                    if map and type(list) == "table" then
                        byMap[map] = byMap[map] or {}
                        names[map] = names[map] or {}
                        names[map][name] = string.format("%s (level %d%s)", name, minL, maxL ~= minL and ("-" .. maxL) or "")
                        for _, c in ipairs(list) do
                            if c[1] and c[1] >= 0 then table.insert(byMap[map], { map = map, x = c[1] / 100, y = c[2] / 100 }) end
                        end
                    end
                end
            end
        end
    end
    local map = BestMap(rec, byMap)
    if not map then return nil end
    local who = {}
    for _, label in pairs(names[map]) do who[#who + 1] = label; if #who >= 3 then break end end
    return { how = "loot", map = map, spots = byMap[map], who = who,
        look = "kill " .. table.concat(who, ", ") .. " and loot them" }
end

-- Nodes or chests that hold the item, from QuestieDB.
local function NodeSource(rec, itemID)
    local lib = Lib()
    if not lib or not lib.Item or not lib.Item.objectDrops then return nil end
    local ok, objects = pcall(lib.Item.objectDrops, itemID)
    if not ok or type(objects) ~= "table" or #objects == 0 then return nil end
    local byMap, nodeName = {}, nil
    for i = 1, math.min(#objects, 50) do
        local okS, spawns = pcall(lib.Object.spawns, objects[i])
        local okN, name = pcall(lib.Object.name, objects[i])
        nodeName = nodeName or (okN and name)
        for area, list in pairs(okS and spawns or {}) do
            local map = ns.Places.AreaToMapID(area)
            if map and type(list) == "table" then
                byMap[map] = byMap[map] or {}
                for _, c in ipairs(list) do
                    if c[1] and c[1] >= 0 then table.insert(byMap[map], { map = map, x = c[1] / 100, y = c[2] / 100 }) end
                end
            end
        end
    end
    local map = BestMap(rec, byMap)
    if not map then return nil end
    return { how = "gather", map = map, spots = byMap[map], node = nodeName }
end

local function VendorOnly(itemID, name)
    if Mats.vendor[name] then return true end
    local lib = Lib()
    if lib and lib.Item and lib.Item.vendors then
        local okV, vendors = pcall(lib.Item.vendors, itemID)
        local okN, npcs = pcall(lib.Item.npcDrops, itemID)
        local okO, objs = pcall(lib.Item.objectDrops, itemID)
        local hasVendor = okV and type(vendors) == "table" and #vendors > 0
        local dropped = (okN and type(npcs) == "table" and #npcs > 0) or (okO and type(objs) == "table" and #objs > 0)
        return hasVendor and not dropped
    end
    return false
end

-- Where to farm one material. knows(prof) says if you have a profession.
-- The answer always says where in the world it comes from when we know;
-- if you'd need a profession you don't have, missingProf names it (the
-- guide then offers to teach it, or explains why it can't).
function Sources.Find(itemID, name, rec, knows)
    name = Mats.Name(itemID, name)
    local mat = name and Mats.items[name]
    local key = tostring(name) .. ":" .. (rec.level or 0) .. ":" .. (rec.faction or "")
        .. ":" .. tostring(mat and mat.prof and knows(mat.prof) or false)
    if cache[key] then return cache[key] end
    local result
    if VendorOnly(itemID, name) then
        result = { how = "vendor", reason = "it's only sold by vendors; nobody drops it" }
    elseif mat and mat.how == "smelt" then
        result = { how = "smelt", ore = mat.ore, also = mat.also, per = mat.per, make = mat.make }
    elseif mat then
        -- a material we know: best zone from our list, exact spots from QuestieDB
        local byMap = {}
        for _, map in ipairs(mat.zones) do byMap[map] = {} end
        local id = itemID and itemID > 0 and itemID or nil
        local exact
        if id and mat.how == "gather" and mat.prof ~= "Skinning" then exact = NodeSource(rec, id)
        elseif id and mat.how ~= "fish" then exact = MobSource(rec, id) end
        if exact then
            result = exact
            result.how, result.prof = mat.how, mat.prof
            result.look = mat.look .. (exact.who and ("; for example " .. table.concat(exact.who, ", ")) or "")
        else
            result = { how = mat.how, prof = mat.prof, map = BestMap(rec, byMap), spots = {}, look = mat.look }
        end
        result.node = result.node or mat.node
        if mat.prof and not knows(mat.prof) then
            result.missingProf = mat.prof
            -- monsters that drop it are a way round a missing profession
            local mobs = id and mat.how ~= "loot" and MobSource(rec, id)
            if mobs then result.mobs = mobs end
        end
    else
        -- not in our list: who drops it, or which node holds it?
        local id = itemID and itemID > 0 and itemID or nil
        local mobs = id and MobSource(rec, id)
        local nodes = not mobs and id and NodeSource(rec, id)
        result = mobs or nodes or { how = "unknown",
            reason = ns.Places.HasQuestie() and "nobody in the world drops it, as far as QuestieDB knows"
                or "it's not in my materials list, and without the QuestieDB addon I can't look up who drops it" }
    end
    if result.map then
        result.zoneName = ns.Places.MapName(result.map)
        result.levels = Data.levels[result.map]
        result.danger = not ZoneSafe(rec, result.map)
    end
    if Mats.NameKnown(name) then cache[key] = result end -- don't remember answers about unloaded items
    result.name = name
    return result
end

function Sources.ClearCache() cache = {} end
ns.On("PLACES_UPDATED", Sources.ClearCache)
