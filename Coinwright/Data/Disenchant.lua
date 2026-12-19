--[[
  Coinwright - Disenchanting table
  What a green (uncommon) or blue (rare) weapon or armour piece usually
  gives when disenchanted, by item level. Based on classic World of
  Warcraft odds; WoW: Forever may differ, so advice built on this says
  "about". Each result: { itemID, chance (0-1), average count }.
]]

local _, ns = ...

local DE = {}
ns.DisenchantData = DE

local STRANGE, SOUL, VISION, DREAM, ILLUSION = 10940, 11083, 11137, 11176, 16204
local LESSER_MAGIC, GREATER_MAGIC = 10938, 10939
local LESSER_ASTRAL, GREATER_ASTRAL = 10998, 11082
local LESSER_MYSTIC, GREATER_MYSTIC = 11134, 11135
local LESSER_NETHER, GREATER_NETHER = 11174, 11175
local LESSER_ETERNAL, GREATER_ETERNAL = 16202, 16203
local SMALL_GLIMMER, LARGE_GLIMMER = 10978, 11084
local SMALL_GLOW, LARGE_GLOW = 11138, 11139
local SMALL_RADIANT, LARGE_RADIANT = 11177, 11178
local SMALL_BRILLIANT, LARGE_BRILLIANT = 14343, 14344

-- Uncommon (green) armour: mostly dust. { max item level, dust, dustCount, essence, essenceCount, shard }
local UNCOMMON = {
    { 15, STRANGE, 1.5, LESSER_MAGIC, 1.5, nil },
    { 20, STRANGE, 2.5, GREATER_MAGIC, 1.5, SMALL_GLIMMER },
    { 25, STRANGE, 5, LESSER_ASTRAL, 1.5, SMALL_GLIMMER },
    { 30, SOUL, 1.5, GREATER_ASTRAL, 1.5, LARGE_GLIMMER },
    { 35, SOUL, 3.5, LESSER_MYSTIC, 1.5, SMALL_GLOW },
    { 40, VISION, 1.5, GREATER_MYSTIC, 1.5, LARGE_GLOW },
    { 45, VISION, 3.5, LESSER_NETHER, 1.5, SMALL_RADIANT },
    { 50, DREAM, 1.5, GREATER_NETHER, 1.5, LARGE_RADIANT },
    { 55, DREAM, 3.5, LESSER_ETERNAL, 1.5, SMALL_BRILLIANT },
    { 60, ILLUSION, 1.5, GREATER_ETERNAL, 1.5, LARGE_BRILLIANT },
    { 999, ILLUSION, 3.5, GREATER_ETERNAL, 2.5, LARGE_BRILLIANT },
}

-- Rare (blue) items give a shard.
local RARE = {
    { 25, SMALL_GLIMMER }, { 30, LARGE_GLIMMER }, { 35, SMALL_GLOW }, { 40, LARGE_GLOW },
    { 45, SMALL_RADIANT }, { 50, LARGE_RADIANT }, { 55, SMALL_BRILLIANT }, { 999, LARGE_BRILLIANT },
}

-- Returns a list of { itemID, chance, count } or nil if it cannot be disenchanted.
-- isWeapon: weapons give mostly essence instead of dust.
function DE.GetOutcomes(quality, itemLevel, isWeapon)
    if not quality or not itemLevel or itemLevel < 5 then return nil end
    if quality == 2 then
        for _, row in ipairs(UNCOMMON) do
            if itemLevel <= row[1] then
                local dustChance, essenceChance = 0.75, 0.20
                if isWeapon then dustChance, essenceChance = 0.20, 0.75 end
                local list = {
                    { row[2], dustChance, row[3] },
                    { row[4], essenceChance, row[5] },
                }
                if row[6] then table.insert(list, { row[6], 0.05, 1 }) end
                return list
            end
        end
    elseif quality == 3 then
        for _, row in ipairs(RARE) do
            if itemLevel <= row[1] then return { { row[2], 1, 1 } } end
        end
    end
end
