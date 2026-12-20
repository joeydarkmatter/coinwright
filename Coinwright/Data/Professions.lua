--[[
  Coinwright - Profession reference data
  Skill line ids, gathering vs crafting, rank caps and good pairings.
  Rank and level rules follow classic World of Warcraft; WoW: Forever may
  change them, so they are kept here in one place for easy updates.
]]

local _, ns = ...

local P = {}
ns.ProfessionData = P

local ICONS = "Interface\\Icons\\"

-- kind: "primary" (max two) or "secondary"
-- role: "gathering", "crafting" or "service"
P.bySkillLine = {
    [171] = { key = "Alchemy",        kind = "primary",   role = "crafting",  icon = ICONS .. "Trade_Alchemy" },
    [164] = { key = "Blacksmithing",  kind = "primary",   role = "crafting",  icon = ICONS .. "Trade_BlackSmithing" },
    [333] = { key = "Enchanting",     kind = "primary",   role = "crafting",  icon = ICONS .. "Trade_Engraving" },
    [202] = { key = "Engineering",    kind = "primary",   role = "crafting",  icon = ICONS .. "Trade_Engineering" },
    [182] = { key = "Herbalism",      kind = "primary",   role = "gathering", icon = ICONS .. "Spell_Nature_NatureTouchGrow" },
    [165] = { key = "Leatherworking", kind = "primary",   role = "crafting",  icon = ICONS .. "Trade_LeatherWorking" },
    [186] = { key = "Mining",         kind = "primary",   role = "gathering", icon = ICONS .. "Trade_Mining" },
    [393] = { key = "Skinning",       kind = "primary",   role = "gathering", icon = ICONS .. "INV_Misc_Pelt_Wolf_01" },
    [197] = { key = "Tailoring",      kind = "primary",   role = "crafting",  icon = ICONS .. "Trade_Tailoring" },
    [755] = { key = "Jewelcrafting",  kind = "primary",   role = "crafting",  icon = ICONS .. "INV_Misc_Gem_01" },
    [773] = { key = "Inscription",    kind = "primary",   role = "crafting",  icon = ICONS .. "INV_Inscription_Tradeskill01" },
    [185] = { key = "Cooking",        kind = "secondary", role = "crafting",  icon = ICONS .. "INV_Misc_Food_15" },
    [129] = { key = "First Aid",      kind = "secondary", role = "crafting",  icon = ICONS .. "Spell_Holy_SealOfSacrifice" },
    [356] = { key = "Fishing",        kind = "secondary", role = "gathering", icon = ICONS .. "Trade_Fishing" },
    [794] = { key = "Archaeology",    kind = "secondary", role = "gathering", icon = ICONS .. "Trade_Archaeology" },
}

-- English name -> skill line (used by the older skill-list API)
P.byName = {}
for id, info in pairs(P.bySkillLine) do
    info.id = id
    P.byName[info.key:lower()] = id
end

function P.Get(skillLine)
    return skillLine and P.bySkillLine[skillLine]
end

function P.FindByName(name)
    if not name then return nil end
    local id = P.byName[name:lower()]
    return id and P.bySkillLine[id]
end

-- Training ranks (classic rules)
P.ranks = {
    { title = "Apprentice", cap = 75,  skill = 0,   level = 5 },
    { title = "Journeyman", cap = 150, skill = 50,  level = 10 },
    { title = "Expert",     cap = 225, skill = 125, level = 20 },
    { title = "Artisan",    cap = 300, skill = 200, level = 35 },
}

-- Returns the index and title of the rank a skill cap belongs to.
function P.GetRank(maxRank)
    maxRank = maxRank or 0
    for i, r in ipairs(P.ranks) do
        if maxRank <= r.cap then return i, r.title end
    end
    return #P.ranks + 1, "Master"
end

-- Plain-language advice about the next training rank.
-- Returns text and a state: "ready", "waiting", "working" or "done".
function P.GetTrainingHint(rank, maxRank, level)
    rank, maxRank, level = rank or 0, maxRank or 0, level or 1
    local index = P.GetRank(maxRank)
    local nextRank = P.ranks[index + 1]
    if not nextRank then
        if rank >= maxRank then
            return "Mastered! You have reached the highest rank we know of.", "done"
        end
        return string.format("Highest rank learned. %d points to go.", maxRank - rank), "working"
    end
    if rank >= nextRank.skill and level >= nextRank.level then
        return string.format("Ready to train %s! Visit your trainer.", nextRank.title), "ready"
    elseif rank >= nextRank.skill then
        return string.format("%s unlocks at character level %d.", nextRank.title, nextRank.level), "waiting"
    end
    return string.format("Reach skill %d to train %s (level %d).", nextRank.skill, nextRank.title, nextRank.level), "working"
end

-- Which gathering profession feeds which craft.
P.partners = {
    Alchemy        = { "Herbalism" },
    Blacksmithing  = { "Mining" },
    Engineering    = { "Mining" },
    Jewelcrafting  = { "Mining" },
    Leatherworking = { "Skinning" },
    Inscription    = { "Herbalism" },
    Tailoring      = { "Enchanting" },
    Enchanting     = { "Tailoring" },
}
