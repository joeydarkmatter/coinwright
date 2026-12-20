--[[
  Coinwright - Leveling zones
  Level ranges of every zone, and which zones each faction's leveling
  guides send you to per level bracket. Cross-checked between several
  community guides (bytetavern, wowforeverleveling, gamingcy, December 2026).
  Ranges above 30 were not in the beta, so the guides mark them as best
  guesses. Refresh on patch day.

  The route uses this as a nudge, not a script: quest hubs in a zone that
  fits your level (and is on your faction's usual path) score higher, and
  zones far below or above your level score lower.
]]

local _, ns = ...

local Z = {}
ns.ZoneData = Z

Z.asOf = "December 2026"

-- name = { min, max, side = "Alliance"/"Horde"/nil (contested), new = Forever zone }
Z.zones = {
    -- Eastern Kingdoms
    ["Dun Morogh"] = { 1, 10, side = "Alliance" },
    ["Elwynn Forest"] = { 1, 10, side = "Alliance" },
    ["Tirisfal Glades"] = { 1, 10, side = "Horde" },
    ["Loch Modan"] = { 10, 20, side = "Alliance" },
    ["Westfall"] = { 10, 20, side = "Alliance" },
    ["Silverpine Forest"] = { 10, 20, side = "Horde" },
    ["Redridge Mountains"] = { 15, 25 },
    ["Duskwood"] = { 18, 30 },
    ["Wetlands"] = { 20, 30 },
    ["Hillsbrad Foothills"] = { 20, 35 },
    ["Alterac Mountains"] = { 30, 40 },
    ["Arathi Highlands"] = { 30, 40 },
    ["Stranglethorn Vale"] = { 30, 45 },
    ["The Riverglades"] = { 35, 45, new = true },
    ["Riverglades"] = { 35, 45, new = true },
    ["Badlands"] = { 35, 45 },
    ["Swamp of Sorrows"] = { 35, 45 },
    ["The Hinterlands"] = { 40, 50 },
    ["Searing Gorge"] = { 45, 50 },
    ["Blasted Lands"] = { 45, 55 },
    ["Burning Steppes"] = { 50, 58 },
    ["Western Plaguelands"] = { 51, 58 },
    ["Eastern Plaguelands"] = { 53, 60 },
    ["Deadwind Pass"] = { 55, 60 },
    -- Kalimdor
    ["Durotar"] = { 1, 10, side = "Horde" },
    ["Mulgore"] = { 1, 10, side = "Horde" },
    ["Teldrassil"] = { 1, 10, side = "Alliance" },
    ["Darkshore"] = { 10, 20, side = "Alliance" },
    ["The Barrens"] = { 10, 25, side = "Horde" },
    ["Stonetalon Mountains"] = { 15, 27 },
    ["Ashenvale"] = { 18, 30 },
    ["Thousand Needles"] = { 25, 35 },
    ["Desolace"] = { 30, 40 },
    ["Shen'dralas"] = { 38, 45, new = true },
    ["Dustwallow Marsh"] = { 35, 45 },
    ["Feralas"] = { 40, 50 },
    ["Tanaris"] = { 40, 50 },
    ["Azshara"] = { 45, 55 },
    ["Un'Goro Crater"] = { 48, 55 },
    ["Felwood"] = { 48, 55 },
    ["Winterspring"] = { 53, 60 },
    ["Moonglade"] = { 55, 60 },
    ["Silithus"] = { 55, 60 },
    ["Mount Hyjal"] = { 55, 60, new = true },
    ["Hyjal"] = { 55, 60, new = true },
    -- elsewhere
    ["Zephras Isle"] = { 1, 12, new = true },
}

Z.cities = { ["Stormwind City"] = true, ["Ironforge"] = true, ["Darnassus"] = true, ["Orgrimmar"] = true,
    ["Undercity"] = true, ["Thunder Bluff"] = true }

-- The zones each faction's guides use, per bracket (first = most used).
Z.path = {
    Alliance = {
        { 1, 12, { "Elwynn Forest", "Dun Morogh", "Teldrassil", "Zephras Isle" } },
        { 12, 20, { "Westfall", "Loch Modan", "Darkshore", "Redridge Mountains" } },
        { 20, 30, { "Redridge Mountains", "Duskwood", "Wetlands", "Ashenvale", "Stonetalon Mountains" } },
        { 30, 40, { "Hillsbrad Foothills", "Stranglethorn Vale", "Desolace", "Arathi Highlands", "Dustwallow Marsh", "The Riverglades" } },
        { 40, 50, { "Badlands", "Tanaris", "Feralas", "The Hinterlands", "Shen'dralas" } },
        { 50, 60, { "Searing Gorge", "Felwood", "Un'Goro Crater", "Winterspring", "Western Plaguelands", "Silithus", "Mount Hyjal" } },
    },
    Horde = {
        { 1, 12, { "Durotar", "Mulgore", "Tirisfal Glades", "Zephras Isle" } },
        { 12, 20, { "Silverpine Forest", "The Barrens", "Hillsbrad Foothills" } },
        { 20, 30, { "Hillsbrad Foothills", "Stonetalon Mountains", "Ashenvale", "Thousand Needles" } },
        { 30, 40, { "Stranglethorn Vale", "Desolace", "Arathi Highlands", "Dustwallow Marsh", "The Riverglades" } },
        { 40, 50, { "Badlands", "Tanaris", "Feralas", "The Hinterlands", "Shen'dralas" } },
        { 50, 60, { "Felwood", "Un'Goro Crater", "Azshara", "Eastern Plaguelands", "Silithus", "Mount Hyjal" } },
    },
}

-- Each race's starting zone. Below level 12 another race's starting zone
-- is a long, risky trip for quests your own zone also has.
Z.home = { Dwarf = "Dun Morogh", Gnome = "Dun Morogh", Human = "Elwynn Forest", NightElf = "Teldrassil",
    Orc = "Durotar", Troll = "Durotar", Tauren = "Mulgore", Scourge = "Tirisfal Glades", Undead = "Tirisfal Glades",
    Skyborne = "Zephras Isle" }
Z.starters = { ["Dun Morogh"] = true, ["Elwynn Forest"] = true, ["Teldrassil"] = true, ["Durotar"] = true,
    ["Mulgore"] = true, ["Tirisfal Glades"] = true, ["Zephras Isle"] = true }

-- How well a zone fits you: 1 = perfect, 0.5 = so-so, 0.2 = wrong level.
function Z.Fit(zoneName, level, faction, raceFile)
    local fit = Z.FitZone(zoneName, level, faction)
    local home = raceFile and Z.home[raceFile]
    if home and level < 12 and Z.starters[zoneName or ""] and zoneName ~= home then fit = fit * 0.4 end
    return fit
end

function Z.FitZone(zoneName, level, faction)
    local z = zoneName and Z.zones[zoneName]
    if Z.cities[zoneName or ""] then return 0.5 end -- cities hold class and profession quests, rarely a leveling hub
    if not z then return 0.6 end -- a zone we don't know: a small push away
    if z.side and faction and z.side ~= faction then return 0.1 end
    local fit
    if level >= z[1] and level <= z[2] then fit = 1
    elseif level < z[1] then fit = level >= z[1] - 2 and 0.6 or 0.2
    else fit = level <= z[2] + 3 and 0.6 or 0.3 end
    for _, bracket in ipairs(Z.path[faction] or {}) do
        if level >= bracket[1] and level <= bracket[2] then
            for _, name in ipairs(bracket[3]) do
                if name == zoneName then return math.min(1, fit + 0.15) end
            end
        end
    end
    return fit
end
