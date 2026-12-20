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
function Sources.Find(itemID, name, rec, knows)
    local key = itemID .. ":" .. (rec.level or 0) .. ":" .. (rec.faction or "")
    if cache[key] then return cache[key] end
    local result
    if VendorOnly(itemID, name) then
        result = { how = "vendor" }
    else
        local mat = Mats.items[name]
        if mat and mat.how == "smelt" then
            result = { how = "smelt", ore = mat.ore, per = mat.per }
        elseif mat and (mat.how == "loot" or knows(mat.prof)) then
            -- known material you can farm: best zone from our list, exact spots from QuestieDB
            local byMap = {}
            for _, map in ipairs(mat.zones) do byMap[map] = {} end
            local exact = (mat.how == "gather" and mat.prof ~= "Skinning") and NodeSource(rec, itemID)
                or (mat.how ~= "gather" or mat.prof == "Skinning") and MobSource(rec, itemID) or nil
            if exact then
                result = exact
                result.how, result.prof = mat.how, mat.prof
                result.look = mat.look .. (exact.who and ("; for example " .. table.concat(exact.who, ", ")) or "")
            else
                local map = BestMap(rec, byMap)
                result = { how = mat.how, prof = mat.prof, map = map, spots = {}, look = mat.look }
            end
        else
            -- not in our list, or it needs a profession you don't have: who drops it?
            local mobs = MobSource(rec, itemID)
            if mobs then
                result = mobs
            elseif mat and mat.prof then
                result = { how = "needprof", prof = mat.prof }
            else
                local nodes = NodeSource(rec, itemID)
                result = nodes or { how = "unknown" }
            end
        end
    end
    if result.map then
        result.zoneName = ns.Places.MapName(result.map)
        result.levels = Data.levels[result.map]
        result.danger = not ZoneSafe(rec, result.map)
    end
    cache[key] = result
    return result
end

function Sources.ClearCache() cache = {} end
ns.On("PLACES_UPDATED", Sources.ClearCache)
