--[[
  Coinwright - Leveling data
  Facts gathered from WoW: Forever community guides (December 2026).
  Class tuning changes on Tuesdays, so treat builds as a starting point.
  Refresh this file on patch day (see the patch-day plan).
]]

local _, ns = ...

local D = {}
ns.LevelingData = D

D.asOf = "December 2026"
D.maxLevel = 60

-- XP needed to go from level L to L+1 (Forever uses the classic curve:
-- 4,084,700 XP in all from 1 to 60).
D.xp = {
    400, 900, 1400, 2100, 2800, 3600, 4500, 5400, 6500, 7600,
    8800, 10100, 11400, 12900, 14400, 16000, 17700, 19400, 21300, 23200,
    25200, 27300, 29400, 31700, 34000, 36400, 38900, 41400, 44300, 47400,
    50800, 54500, 58600, 62800, 67100, 71600, 76100, 80800, 85700, 90700,
    95800, 101000, 106300, 111800, 117500, 123200, 129100, 135100, 141200, 147500,
    153900, 160400, 167100, 173900, 180800, 187900, 195000, 202300, 209800,
}

-- Total XP earned to reach `level` (level 1 = 0).
function D.TotalTo(level)
    local sum = 0
    for i = 1, math.min((level or 1) - 1, #D.xp) do sum = sum + D.xp[i] end
    return sum
end

D.talentLevel = 10   -- first talent point (9 with the Legacy perk "Talented")
D.dualSpec = { level = 40, cost = 500000 } -- 50 gold at your class trainer

-- Recommended specs per class: { spec, points (tree 1/2/3) }.
-- Leveling, raid and PvP picks from community build guides.
D.builds = {
    WARRIOR = { leveling = { "Arms", "31/20/0", "or Protection 5/15/31 for dungeons" },
                raid = { { "Fury (damage)", "17/34/0" }, { "Protection (tank)", "4/15/32" } },
                pvp = { "Arms", "34/17/0" } },
    PALADIN = { leveling = { "Retribution", "14/5/32" },
                raid = { { "Holy (healer)", "31/7/13" }, { "Protection (tank)", "0/35/16" }, { "Retribution (damage)", "12/8/31" } },
                pvp = { "Holy", "24/27/0" } },
    HUNTER  = { leveling = { "Beast Mastery", "33/18/0" },
                raid = { { "Beast Mastery", "31/20/0" }, { "Marksmanship", "5/41/5" }, { "Survival", "5/13/33" } },
                pvp = { "Survival", "0/21/30" } },
    ROGUE   = { leveling = { "Combat", "14/37/0" },
                raid = { { "Assassination", "31/19/1" }, { "Combat", "16/35/0" } },
                pvp = { "Subtlety", "5/17/29" } },
    PRIEST  = { leveling = { "Shadow", "17/0/34" },
                raid = { { "Discipline (healer)", "31/20/0" }, { "Shadow (damage)", "14/3/34" } },
                pvp = { "Discipline", "33/0/18" } },
    SHAMAN  = { leveling = { "Enhancement", "0/43/8" },
                raid = { { "Restoration (healer)", "0/10/41" }, { "Elemental (damage)", "32/8/11" } },
                pvp = { "Elemental", "31/20/0" } },
    MAGE    = { leveling = { "Frost", "10/0/41" },
                raid = { { "Arcane", "32/16/3" }, { "Fire", "16/32/3" } },
                pvp = { "Frost", "17/0/34" } },
    WARLOCK = { leveling = { "Affliction", "37/14/0" },
                raid = { { "Affliction", "35/11/5" }, { "Demonology", "2/31/18" }, { "Destruction", "7/11/33" } },
                pvp = { "Destruction", "0/10/41" } },
    DRUID   = { leveling = { "Feral", "0/38/13" },
                raid = { { "Restoration (healer)", "11/0/40" }, { "Feral (tank)", "0/41/10" } },
                pvp = { "Feral", "0/30/21" } },
}

-- Dungeons by level. Levels are the range where the quests and loot fit;
-- the new Forever dungeons are marked new. side: "Alliance"/"Horde" when
-- the entrance sits deep in one faction's land.
D.dungeons = {
    { name = "Ragefire Chasm", zone = "Orgrimmar", min = 13, max = 18, side = "Horde" },
    { name = "Hall of Thanes", zone = "Ironforge", min = 13, max = 20, side = "Alliance", new = true },
    { name = "Ruins of Lordaeron", zone = "Undercity", min = 15, max = 22, side = "Horde", new = true },
    { name = "The Deadmines", zone = "Westfall", min = 17, max = 26, side = "Alliance" },
    { name = "Wailing Caverns", zone = "The Barrens", min = 17, max = 24 },
    { name = "Shadowfang Keep", zone = "Silverpine Forest", min = 22, max = 30 },
    { name = "Blackfathom Deeps", zone = "Ashenvale", min = 24, max = 32 },
    { name = "The Stockade", zone = "Stormwind", min = 24, max = 32, side = "Alliance" },
    { name = "Excavation Site", zone = "Wetlands", min = 26, max = 33, new = true },
    { name = "City of Dalaran", zone = "Alterac Mountains", min = 28, max = 35, new = true },
    { name = "Gnomeregan", zone = "Dun Morogh", min = 29, max = 38 },
    { name = "Razorfen Kraul", zone = "The Barrens", min = 29, max = 38 },
    { name = "Scarlet Monastery", zone = "Tirisfal Glades", min = 30, max = 45 },
    { name = "The Drowned City", zone = "Stranglethorn Vale", min = 35, max = 42, new = true },
    { name = "Razorfen Downs", zone = "The Barrens", min = 37, max = 46 },
    { name = "Krol'dok Stronghold", zone = "The Riverglades", min = 40, max = 47, new = true },
    { name = "Uldaman", zone = "Badlands", min = 41, max = 51 },
    { name = "Zul'Farrak", zone = "Tanaris", min = 44, max = 54 },
    { name = "Maraudon", zone = "Desolace", min = 46, max = 55 },
    { name = "Alcaz Prison", zone = "Dustwallow Marsh", min = 48, max = 55, new = true },
    { name = "Sunken Temple", zone = "Swamp of Sorrows", min = 50, max = 56 },
    { name = "Blackrock Depths", zone = "Searing Gorge", min = 52, max = 60 },
    { name = "Blackmaw Hold", zone = "Azshara", min = 55, max = 60, new = true },
    { name = "Lower Blackrock Spire", zone = "Burning Steppes", min = 55, max = 60 },
    { name = "Dire Maul", zone = "Feralas", min = 56, max = 60 },
    { name = "Shaper's Terrace", zone = "Un'Goro Crater", min = 58, max = 60, new = true },
    { name = "Stratholme", zone = "Eastern Plaguelands", min = 58, max = 60 },
    { name = "Scholomance", zone = "Western Plaguelands", min = 58, max = 60 },
}
D.dungeonEntriesPerHour = 5

-- Dungeons that fit a level now (and don't send you through enemy land
-- unless there's nothing else).
function D.DungeonsFor(level, faction)
    local fits = {}
    for _, d in ipairs(D.dungeons) do
        if level >= d.min - 1 and level <= d.max then
            table.insert(fits, d)
        end
    end
    table.sort(fits, function(a, b)
        local aOwn = not a.side or a.side == faction
        local bOwn = not b.side or b.side == faction
        if aOwn ~= bOwn then return aOwn end
        return a.min > b.min
    end)
    return fits
end
