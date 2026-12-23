--[[
  Coinwright - Specs, stat weights and what each class can wear
  Starting stat weights per spec, written by Coinwright for leveling and
  early dungeons (not copied from any site). How they were decided:
    - The main stat of the spec is worth 1.
    - Stamina matters more while leveling than in raids (you fight alone).
    - A melee weapon's damage per second decides most of your damage while
      leveling, so weapon DPS is weighted heavily for melee and hunters.
    - Crit and hit are per 1% (Forever shows them as percent), worth about
      as much as 10-14 points of the main stat.
    - Spell power is worth about 1 point of intellect for casters.
  You can change any weight on the Profile page; the route and the
  tooltips use your numbers from then on.

  Stat keys: the words the game uses in C_Item.GetItemStats, matched by
  part (CRIT matches ITEM_MOD_CRIT_RATING_SHORT and ITEM_MOD_CRIT_SHORT).
]]

local _, ns = ...

local S = {}
ns.SpecData = S

S.statNames = {
    STRENGTH = "Strength", AGILITY = "Agility", STAMINA = "Stamina", INTELLECT = "Intellect",
    SPIRIT = "Spirit", ATTACK_POWER = "Attack power", SPELL_POWER = "Spell power",
    HEALING = "Healing", CRIT = "Critical strike", HIT = "Hit", HASTE = "Haste",
    MANA_REGEN = "Mana per 5 sec", DEFENSE = "Defense", DODGE = "Dodge", PARRY = "Parry",
    BLOCK = "Block", ARMOR = "Armor", DPS = "Weapon damage per second",
}
-- in this order the game's keys are tested (longer, more specific first)
S.statOrder = { "RANGED_ATTACK_POWER", "ATTACK_POWER", "SPELL_HEALING", "HEALING", "SPELL_POWER", "SPELL_DAMAGE",
    "DAMAGE_PER_SECOND", "MANA_REGEN", "STRENGTH", "AGILITY", "STAMINA", "INTELLECT", "SPIRIT", "CRIT", "HIT",
    "HASTE", "DEFENSE", "DODGE", "PARRY", "BLOCK", "RESISTANCE0" }
S.statAlias = { RANGED_ATTACK_POWER = "ATTACK_POWER", SPELL_HEALING = "HEALING", SPELL_DAMAGE = "SPELL_POWER",
    DAMAGE_PER_SECOND = "DPS", RESISTANCE0 = "ARMOR" }

local function W(t) return t end
local MELEE_STR = W({ STRENGTH = 1, AGILITY = 0.6, STAMINA = 0.5, ATTACK_POWER = 0.5, CRIT = 12, HIT = 10, DPS = 5, ARMOR = 0.01 })
local MELEE_AGI = W({ AGILITY = 1, STRENGTH = 0.5, STAMINA = 0.5, ATTACK_POWER = 0.5, CRIT = 13, HIT = 12, DPS = 5, ARMOR = 0.01 })
local TANK = W({ STAMINA = 1, DEFENSE = 1.5, DODGE = 12, PARRY = 11, BLOCK = 4, STRENGTH = 0.6, AGILITY = 0.6, ARMOR = 0.05, HIT = 6, DPS = 2 })
local CASTER = W({ INTELLECT = 1, SPELL_POWER = 1, STAMINA = 0.5, SPIRIT = 0.6, CRIT = 10, HIT = 10, HASTE = 8, MANA_REGEN = 2, ARMOR = 0.005 })
local HEALER = W({ INTELLECT = 1, HEALING = 0.6, SPELL_POWER = 0.8, SPIRIT = 0.7, MANA_REGEN = 2.5, STAMINA = 0.4, CRIT = 8, HASTE = 7 })

local function Copy(t, changes)
    local out = {}
    for k, v in pairs(t) do out[k] = v end
    for k, v in pairs(changes or {}) do out[k] = v end
    return out
end

-- Each class's three trees, in the game's tab order, with role and weights.
S.classes = {
    WARRIOR = { { "Arms", "damage", MELEE_STR }, { "Fury", "damage", MELEE_STR }, { "Protection", "tank", TANK } },
    PALADIN = { { "Holy", "healer", HEALER }, { "Protection", "tank", Copy(TANK, { INTELLECT = 0.4, SPELL_POWER = 0.4 }) },
        { "Retribution", "damage", Copy(MELEE_STR, { INTELLECT = 0.3, SPELL_POWER = 0.3 }) } },
    HUNTER = { { "Beast Mastery", "damage", Copy(MELEE_AGI, { DPS = 3, INTELLECT = 0.3, STRENGTH = 0.1 }) },
        { "Marksmanship", "damage", Copy(MELEE_AGI, { DPS = 3, INTELLECT = 0.3, STRENGTH = 0.1 }) },
        { "Survival", "damage", Copy(MELEE_AGI, { DPS = 3, INTELLECT = 0.3, STRENGTH = 0.1 }) } },
    ROGUE = { { "Assassination", "damage", MELEE_AGI }, { "Combat", "damage", MELEE_AGI }, { "Subtlety", "damage", MELEE_AGI } },
    PRIEST = { { "Discipline", "healer", HEALER }, { "Holy", "healer", HEALER }, { "Shadow", "damage", Copy(CASTER, { SPIRIT = 0.8 }) } },
    SHAMAN = { { "Elemental", "damage", CASTER },
        { "Enhancement", "damage", Copy(MELEE_STR, { AGILITY = 0.8, INTELLECT = 0.3 }) },
        { "Restoration", "healer", HEALER } },
    MAGE = { { "Arcane", "damage", CASTER }, { "Fire", "damage", CASTER }, { "Frost", "damage", CASTER } },
    WARLOCK = { { "Affliction", "damage", Copy(CASTER, { STAMINA = 0.8 }) }, { "Demonology", "damage", Copy(CASTER, { STAMINA = 0.9 }) },
        { "Destruction", "damage", CASTER } },
    DRUID = { { "Balance", "damage", CASTER }, { "Feral", "damage", Copy(MELEE_AGI, { STRENGTH = 1, DPS = 0 }) },
        { "Restoration", "healer", HEALER } },
}

-- Armor (item class 4) subclasses: 1 cloth, 2 leather, 3 mail, 4 plate,
-- 6 shield, 7 libram, 8 idol, 9 totem; 0 = rings, necks, trinkets, cloaks.
-- { subclass = level you can wear it from }
S.armor = {
    WARRIOR = { [0] = 1, [1] = 1, [2] = 1, [3] = 1, [4] = 40, [6] = 1 },
    PALADIN = { [0] = 1, [1] = 1, [2] = 1, [3] = 1, [4] = 40, [6] = 1, [7] = 1 },
    HUNTER = { [0] = 1, [1] = 1, [2] = 1, [3] = 40 },
    ROGUE = { [0] = 1, [1] = 1, [2] = 1 },
    PRIEST = { [0] = 1, [1] = 1 },
    SHAMAN = { [0] = 1, [1] = 1, [2] = 1, [3] = 40, [6] = 1, [9] = 1 },
    MAGE = { [0] = 1, [1] = 1 },
    WARLOCK = { [0] = 1, [1] = 1 },
    DRUID = { [0] = 1, [1] = 1, [2] = 1, [8] = 1 },
}
-- The armor type each class should prefer once it can (a small bonus).
S.bestArmor = { WARRIOR = 4, PALADIN = 4, HUNTER = 3, SHAMAN = 3, ROGUE = 2, DRUID = 2, PRIEST = 1, MAGE = 1, WARLOCK = 1 }

-- Weapon (item class 2) subclasses each class can learn to use:
-- 0 axe, 1 two-hand axe, 2 bow, 3 gun, 4 mace, 5 two-hand mace, 6 polearm,
-- 7 sword, 8 two-hand sword, 10 staff, 13 fist, 15 dagger, 16 thrown,
-- 18 crossbow, 19 wand.
S.weapons = {
    WARRIOR = { 0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 13, 15, 16, 18 },
    PALADIN = { 0, 1, 4, 5, 6, 7, 8 },
    HUNTER = { 0, 1, 2, 3, 6, 7, 8, 10, 13, 15, 16, 18 },
    ROGUE = { 2, 3, 4, 7, 13, 15, 16, 18 },
    PRIEST = { 4, 10, 15, 19 },
    SHAMAN = { 0, 1, 4, 5, 10, 13, 15 },
    MAGE = { 7, 10, 15, 19 },
    WARLOCK = { 7, 10, 15, 19 },
    DRUID = { 4, 5, 10, 13, 15 },
}

-- Weapon skills (WoW: Forever, from Wowhead's Forever weapon trainer guide,
-- 2026-12-20). Skills are trained at a weapon master from level 10
-- (Polearms from 20). Subclass -> { name, skill spell id }.
S.weaponSkill = {
    [0] = { "One-Handed Axes", 196 }, [1] = { "Two-Handed Axes", 197 }, [2] = { "Bows", 264 }, [3] = { "Guns", 266 },
    [4] = { "One-Handed Maces", 198 }, [5] = { "Two-Handed Maces", 199 }, [6] = { "Polearms", 200 },
    [7] = { "One-Handed Swords", 201 }, [8] = { "Two-Handed Swords", 202 }, [10] = { "Staves", 227 },
    [13] = { "Fist Weapons", 15590 }, [15] = { "Daggers", 1180 }, [16] = { "Thrown", 2567 },
    [18] = { "Crossbows", 5011 }, [19] = { "Wands", 5009 },
}
S.weaponTrainLevel = { [6] = 20 } -- everything else: 10
-- What each class and race knows from the start (the rest it can use is trained).
S.weaponStart = {
    WARRIOR = { Human = { 0, 4, 7 }, Dwarf = { 0, 4, 1 }, NightElf = { 15, 4, 7 }, Gnome = { 15, 4, 7 }, Orc = { 0, 7, 1 },
        Scourge = { 0, 7, 8 }, Tauren = { 0, 4, 5 }, Troll = { 16, 15, 0 } },
    PALADIN = { any = { 4, 5 } },
    HUNTER = { Dwarf = { 3, 0 }, NightElf = { 2, 15 }, Orc = { 2, 0 }, Tauren = { 3, 0 }, Troll = { 2, 0 } },
    ROGUE = { any = { 16, 15 } },
    PRIEST = { any = { 19, 4 } },
    SHAMAN = { any = { 4, 10 } },
    MAGE = { any = { 19, 10 } },
    WARLOCK = { any = { 19, 15 } },
    DRUID = { NightElf = { 15, 10 }, Tauren = { 4, 10 }, any = { 10 } },
}
-- Weapon masters and what they teach (Wowhead Forever). Their places come
-- from Questie; what they really teach is read when you open their window.
S.weaponMasters = {
    { "Ilyenia Moonfire", "Alliance", { 2, 15, 13, 10, 16 } },
    { "Bixi Wobblebonk", "Alliance", { 18, 15, 16 } },
    { "Buliwyf Stonehand", "Alliance", { 13, 3, 0, 1, 4, 5 } },
    { "Woo Ping", "Alliance", { 18, 15, 7, 6, 10, 8 } },
    { "Hanashi", "Horde", { 2, 0, 10, 16, 1 } },
    { "Sayoc", "Horde", { 2, 15, 13, 0, 10, 16, 1 } },
    { "Ansekhwa", "Horde", { 3, 4, 10, 5 } },
    { "Archibald", "Horde", { 18, 15, 7, 6, 8 } },
}

function S.Specs(classFile) return S.classes[classFile or ""] or {} end

function S.Find(classFile, specName)
    for i, spec in ipairs(S.Specs(classFile)) do
        if spec[1] == specName then return spec, i end
    end
end

-- Stat key from the game -> our short key (nil if we don't weigh it).
function S.KeyFor(gameKey)
    if type(gameKey) ~= "string" then return nil end
    for _, part in ipairs(S.statOrder) do
        if gameKey:find(part, 1, true) then return S.statAlias[part] or part end
    end
end
