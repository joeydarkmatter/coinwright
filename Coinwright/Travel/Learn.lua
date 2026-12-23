--[[
  Coinwright - Learning from how you play
  Nothing to set up: Coinwright watches what you already do and gets
  smarter. Saved in CoinwrightDB.learn, shared by all your characters.

    nodes[prof][map]  = { {x, y, n}, ... }  where you've gathered, and how often
    farm[prof][map]   = { g = gathers, s = seconds farming there }
    crafts[recipeID]  = { c = crafts, p = skill points they gave }
]]

local _, ns = ...

local Learn = {}
ns.Learn = Learn

local Data = ns.PlaceData
local MERGE = 0.02 * 0.02   -- spots closer than 2% of the map are one patch

local function DB()
    ns.db.learn = ns.db.learn or {}
    local l = ns.db.learn
    l.nodes, l.farm, l.crafts = l.nodes or {}, l.farm or {}, l.crafts or {}
    return l
end

---------------------------------------------------------------------------
-- Where you gather
---------------------------------------------------------------------------
function Learn.RecordGather(prof)
    local map, x, y = ns.Places.PlayerPos()
    if not map then return end
    local db = DB()
    db.nodes[prof] = db.nodes[prof] or {}
    local list = db.nodes[prof][map] or {}
    db.nodes[prof][map] = list
    local found
    for _, p in ipairs(list) do
        local dx, dy = p[1] - x, p[2] - y
        if dx * dx + dy * dy < MERGE then found = p break end
    end
    if found then
        found[3] = (found[3] or 1) + 1
        found[1] = found[1] + (x - found[1]) / found[3] -- drift towards the middle of the patch
        found[2] = found[2] + (y - found[2]) / found[3]
    elseif #list < 200 then
        list[#list + 1] = { x, y, 1 }
    end
    db.farm[prof] = db.farm[prof] or {}
    local stats = db.farm[prof][map] or { g = 0, s = 0 }
    db.farm[prof][map] = stats
    stats.g = stats.g + 1
    ns.Fire("LEARNED", "gather", prof, map)
end

function Learn.Spots(prof, map)
    local db = DB()
    return db.nodes[prof] and db.nodes[prof][map] or {}
end

-- Nodes per hour you've managed in a zone, once there's enough to judge.
function Learn.Rate(prof, map)
    local stats = DB().farm[prof] and DB().farm[prof][map]
    if not stats or stats.s < 600 or stats.g < 5 then return nil end
    return stats.g / (stats.s / 3600)
end

-- Called every few seconds while the guide has you farming a zone.
function Learn.AddFarmTime(prof, map, seconds)
    local db = DB()
    db.farm[prof] = db.farm[prof] or {}
    local stats = db.farm[prof][map] or { g = 0, s = 0 }
    db.farm[prof][map] = stats
    stats.s = stats.s + seconds
end

---------------------------------------------------------------------------
-- What crafting actually teaches you
---------------------------------------------------------------------------
local lastCraft -- { recipeID, skillLine, rank before }

local function RankOf(skillLine)
    local rec = ns.Character.GetCurrent()
    for _, prof in ipairs(rec and rec.professions or {}) do
        if prof.skillLine == skillLine then return prof.rank end
    end
end

local function FindRecipe(spellID)
    local rec = ns.Character.GetCurrent()
    for skillLine, book in pairs(rec and rec.recipes or {}) do
        if book[spellID] then return skillLine, book[spellID] end
    end
end

-- Skill points per craft you've really seen for a recipe (nil = unknown).
function Learn.PointsPerCraft(recipeID)
    local c = DB().crafts[recipeID]
    if not c or c.c < 3 then return nil end
    return c.p / c.c
end

---------------------------------------------------------------------------
-- Listening
---------------------------------------------------------------------------
ns.RegisterEvent("UNIT_SPELLCAST_SUCCEEDED", function(_, unit, _, spellID)
    if unit ~= "player" or not ns.IsReadable(spellID) or not ns.db then return end
    local prof = Data.gatherSpells[spellID]
    if not prof and C_Spell and C_Spell.GetSpellName then
        local ok, name = pcall(C_Spell.GetSpellName, spellID)
        prof = ok and name and Data.gatherSpellNames[name]
    end
    if prof then
        Learn.RecordGather(prof)
        return
    end
    local skillLine = FindRecipe(spellID)
    if skillLine then
        local db = DB()
        local c = db.crafts[spellID] or { c = 0, p = 0 }
        db.crafts[spellID] = c
        c.c = c.c + 1
        lastCraft = { id = spellID, skillLine = skillLine, rank = RankOf(skillLine) }
        ns.Fire("LEARNED", "craft", spellID)
    end
end)

-- A skill point after a craft is credited to that recipe.
ns.On("CHARACTER_UPDATED", function(key)
    if not lastCraft or key ~= ns.currentKey then return end
    local now = RankOf(lastCraft.skillLine)
    if now and lastCraft.rank and now > lastCraft.rank then
        local c = DB().crafts[lastCraft.id]
        if c then c.p = c.p + (now - lastCraft.rank) end
        lastCraft.rank = now
    end
end)

-- For the report: every remembered vein and herb patch, per zone.
function Learn.Report(Add)
    local db = DB()
    local any = false
    for prof, maps in pairs(db.nodes) do
        for map, list in pairs(maps) do
            any = true
            local gathered = 0
            for _, p in ipairs(list) do gathered = gathered + (p[3] or 1) end
            local loop, source = ns.Guide.FarmLoop(prof, map, { nodes = {} })
            Add("%s in %s (map %s): %d spots, gathered %d times, arrow %s", prof, tostring(ns.Places.MapName(map)), tostring(map),
                #list, gathered, (source ~= "unknown" and loop[1]) and ("on, " .. #loop .. " stops") or "not yet")
            for i = 1, math.min(#list, 12) do
                local p = list[i]
                Add("   %.1f, %.1f x%d", p[1] * 100, p[2] * 100, p[3] or 1)
            end
            if #list > 12 then Add("   ... and %d more", #list - 12) end
        end
    end
    if not any then Add("None yet. Every vein you mine and herb you pick is remembered here.") end
    local tr = {}
    for prof, name in pairs(ns.Guide.TRACKING or {}) do tr[#tr + 1] = name .. (ns.Guide.TrackingOn(prof) and " on" or " off") end
    table.sort(tr)
    Add("Minimap tracking: %s", table.concat(tr, ", "))
end

-- How much Coinwright has learned, in plain words.
function Learn.Summary()
    local db = DB()
    local patches, zones, crafts = 0, 0, 0
    for _, maps in pairs(db.nodes) do
        for _, list in pairs(maps) do patches = patches + #list; zones = zones + 1 end
    end
    for _ in pairs(db.crafts) do crafts = crafts + 1 end
    return patches, zones, crafts
end
