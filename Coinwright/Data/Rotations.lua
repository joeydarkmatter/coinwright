--[[
  Coinwright - rotation presets (Joey, 2026-12-20)
  Fixed priority orders for leveling, picked from your target before the
  pull and locked for the whole fight. Each list is in priority order; the
  first four spells you know and have on your bars get the numbers:
    1 Gold    highest priority
    2 Purple  highest when Gold is on cooldown or unavailable
    3 Blue    next
    4 Green   next
  Spells you haven't learned yet are skipped, so the same list works from
  level 1 to 60. These are Coinwright's leveling picks from the common
  class guides; they are not live combat advice.
  Presets: normal, elite, caster (interrupt first), group (several enemies),
  fleeing (humanoids that run at low health: slow them first).
]]

local _, ns = ...

local R = {}
ns.RotationData = R

R.COLORS = {
    { 1.00, 0.82, 0.10, "Gold" },
    { 0.78, 0.40, 1.00, "Purple" },
    { 0.30, 0.62, 1.00, "Blue" },
    { 0.25, 0.92, 0.25, "Green" },
}
R.SHOWN = 4

R.PRESET_NAMES = { normal = "one normal enemy", elite = "an elite", caster = "a caster", group = "several enemies", fleeing = "one that runs away" }

-- [class][spec or role key][preset] = { spell names in priority order }
R.sets = {
    WARRIOR = {
        Arms = {
            normal = { "Charge", "Mortal Strike", "Overpower", "Rend", "Heroic Strike" },
            elite = { "Charge", "Mortal Strike", "Demoralizing Shout", "Overpower", "Rend", "Heroic Strike" },
            caster = { "Charge", "Pummel", "Shield Bash", "Mortal Strike", "Rend", "Heroic Strike" },
            group = { "Sweeping Strikes", "Thunder Clap", "Demoralizing Shout", "Cleave", "Whirlwind", "Heroic Strike" },
            fleeing = { "Charge", "Hamstring", "Mortal Strike", "Rend", "Heroic Strike" },
        },
        Fury = {
            normal = { "Charge", "Bloodthirst", "Whirlwind", "Rend", "Heroic Strike" },
            elite = { "Charge", "Bloodthirst", "Demoralizing Shout", "Whirlwind", "Rend", "Heroic Strike" },
            caster = { "Charge", "Pummel", "Shield Bash", "Bloodthirst", "Rend", "Heroic Strike" },
            group = { "Whirlwind", "Thunder Clap", "Demoralizing Shout", "Cleave", "Heroic Strike" },
            fleeing = { "Charge", "Hamstring", "Bloodthirst", "Rend", "Heroic Strike" },
        },
        Protection = { -- tank: threat first
            normal = { "Shield Slam", "Revenge", "Sunder Armor", "Heroic Strike", "Rend" },
            elite = { "Shield Block", "Shield Slam", "Revenge", "Sunder Armor", "Demoralizing Shout" },
            caster = { "Shield Bash", "Shield Slam", "Revenge", "Sunder Armor", "Heroic Strike" },
            group = { "Thunder Clap", "Demoralizing Shout", "Cleave", "Revenge", "Sunder Armor" },
            fleeing = { "Hamstring", "Shield Slam", "Revenge", "Sunder Armor", "Heroic Strike" },
        },
    },
    PRIEST = {
        Shadow = {
            normal = { "Shadow Word: Pain", "Mind Blast", "Mind Flay", "Smite", "Shoot" },
            elite = { "Power Word: Shield", "Shadow Word: Pain", "Mind Blast", "Mind Flay", "Smite" },
            caster = { "Silence", "Shadow Word: Pain", "Mind Blast", "Mind Flay", "Smite" },
            group = { "Power Word: Shield", "Psychic Scream", "Holy Nova", "Shadow Word: Pain", "Mind Blast" },
            fleeing = { "Mind Blast", "Shadow Word: Pain", "Mind Flay", "Smite", "Shoot" },
        },
        healer = { -- in a group as the healer: which heal
            normal = { "Power Word: Shield", "Renew", "Flash Heal", "Heal", "Lesser Heal" },
            elite = { "Power Word: Shield", "Renew", "Heal", "Flash Heal", "Lesser Heal" },
            caster = { "Power Word: Shield", "Renew", "Flash Heal", "Heal", "Lesser Heal" },
            group = { "Prayer of Healing", "Renew", "Power Word: Shield", "Flash Heal", "Heal" },
            fleeing = { "Power Word: Shield", "Renew", "Flash Heal", "Heal", "Lesser Heal" },
        },
    },
    MAGE = {
        Frost = {
            normal = { "Frostbolt", "Fire Blast", "Frost Nova", "Arcane Missiles", "Fireball" },
            elite = { "Frostbolt", "Frost Nova", "Fire Blast", "Cone of Cold", "Arcane Missiles" },
            caster = { "Counterspell", "Frostbolt", "Fire Blast", "Frost Nova", "Fireball" },
            group = { "Frost Nova", "Blizzard", "Cone of Cold", "Arcane Explosion", "Flamestrike" },
            fleeing = { "Frostbolt", "Fire Blast", "Frost Nova", "Arcane Missiles", "Fireball" },
        },
        Fire = {
            normal = { "Fireball", "Fire Blast", "Scorch", "Frost Nova", "Frostbolt" },
            elite = { "Fireball", "Frost Nova", "Fire Blast", "Scorch", "Frostbolt" },
            caster = { "Counterspell", "Fireball", "Fire Blast", "Scorch", "Frost Nova" },
            group = { "Frost Nova", "Flamestrike", "Blast Wave", "Arcane Explosion", "Blizzard" },
            fleeing = { "Frostbolt", "Fire Blast", "Fireball", "Frost Nova", "Scorch" },
        },
        Arcane = {
            normal = { "Arcane Missiles", "Fire Blast", "Frostbolt", "Frost Nova", "Fireball" },
            elite = { "Arcane Power", "Arcane Missiles", "Frost Nova", "Fire Blast", "Frostbolt" },
            caster = { "Counterspell", "Arcane Missiles", "Fire Blast", "Frostbolt", "Fireball" },
            group = { "Frost Nova", "Arcane Explosion", "Blizzard", "Cone of Cold", "Flamestrike" },
            fleeing = { "Frostbolt", "Fire Blast", "Arcane Missiles", "Frost Nova", "Fireball" },
        },
    },
}
-- Discipline and Holy priests level as damage dealers when alone.
R.sets.PRIEST.Discipline = R.sets.PRIEST.Shadow
R.sets.PRIEST.Holy = R.sets.PRIEST.Shadow

-- 1.9.0: the other six classes (Joey: gems for every class). Same rules:
-- the first four you know and have on your bars get the gems.
R.sets.PALADIN = {
    Retribution = {
        normal = { "Seal of Command", "Seal of Righteousness", "Judgement", "Crusader Strike", "Exorcism", "Hammer of Wrath" },
        elite = { "Seal of the Crusader", "Judgement", "Seal of Righteousness", "Exorcism", "Hammer of Justice" },
        caster = { "Hammer of Justice", "Seal of Righteousness", "Judgement", "Exorcism" },
        group = { "Consecration", "Holy Wrath", "Seal of Righteousness", "Judgement" },
        fleeing = { "Hammer of Justice", "Judgement", "Seal of Righteousness", "Exorcism" },
    },
    Protection = { -- tank: threat first
        normal = { "Holy Shield", "Seal of Righteousness", "Judgement", "Consecration", "Avenger's Shield" },
        elite = { "Holy Shield", "Seal of Righteousness", "Judgement", "Consecration", "Hammer of Justice" },
        caster = { "Hammer of Justice", "Holy Shield", "Seal of Righteousness", "Judgement" },
        group = { "Consecration", "Holy Shield", "Seal of Righteousness", "Judgement", "Holy Wrath" },
        fleeing = { "Hammer of Justice", "Judgement", "Seal of Righteousness", "Holy Shield" },
    },
    healer = {
        normal = { "Flash of Light", "Holy Light", "Holy Shock", "Divine Favor" },
        elite = { "Holy Light", "Flash of Light", "Holy Shock", "Blessing of Protection" },
        caster = { "Flash of Light", "Holy Light", "Holy Shock", "Cleanse" },
        group = { "Flash of Light", "Holy Light", "Holy Shock", "Divine Favor" },
        fleeing = { "Flash of Light", "Holy Light", "Holy Shock", "Divine Favor" },
    },
}
R.sets.PALADIN.Holy = R.sets.PALADIN.Retribution -- levels as damage when alone

local HUNTER_RANGED = {
    normal = { "Hunter's Mark", "Serpent Sting", "Arcane Shot", "Auto Shot", "Raptor Strike" },
    elite = { "Hunter's Mark", "Serpent Sting", "Arcane Shot", "Concussive Shot", "Multi-Shot" },
    caster = { "Scatter Shot", "Hunter's Mark", "Serpent Sting", "Arcane Shot" },
    group = { "Multi-Shot", "Volley", "Explosive Trap", "Arcane Shot" },
    fleeing = { "Concussive Shot", "Wing Clip", "Serpent Sting", "Arcane Shot" },
}
R.sets.HUNTER = {
    ["Beast Mastery"] = HUNTER_RANGED,
    Marksmanship = { normal = { "Hunter's Mark", "Aimed Shot", "Serpent Sting", "Arcane Shot", "Auto Shot" },
        elite = { "Hunter's Mark", "Aimed Shot", "Serpent Sting", "Arcane Shot", "Concussive Shot" },
        caster = HUNTER_RANGED.caster, group = HUNTER_RANGED.group, fleeing = HUNTER_RANGED.fleeing },
    Survival = { normal = { "Hunter's Mark", "Serpent Sting", "Raptor Strike", "Mongoose Bite", "Arcane Shot" },
        elite = { "Hunter's Mark", "Serpent Sting", "Mongoose Bite", "Raptor Strike", "Wing Clip" },
        caster = HUNTER_RANGED.caster, group = HUNTER_RANGED.group, fleeing = HUNTER_RANGED.fleeing },
}

R.sets.ROGUE = {
    Combat = {
        normal = { "Sinister Strike", "Slice and Dice", "Eviscerate", "Riposte", "Backstab" },
        elite = { "Sinister Strike", "Slice and Dice", "Adrenaline Rush", "Eviscerate", "Kidney Shot" },
        caster = { "Kick", "Sinister Strike", "Eviscerate", "Gouge" },
        group = { "Blade Flurry", "Sinister Strike", "Slice and Dice", "Eviscerate" },
        fleeing = { "Sinister Strike", "Kidney Shot", "Eviscerate", "Gouge" },
    },
    Assassination = {
        normal = { "Cheap Shot", "Sinister Strike", "Eviscerate", "Rupture", "Slice and Dice" },
        elite = { "Cheap Shot", "Sinister Strike", "Slice and Dice", "Rupture", "Cold Blood" },
        caster = { "Kick", "Sinister Strike", "Eviscerate", "Gouge" },
        group = { "Sinister Strike", "Slice and Dice", "Eviscerate", "Evasion" },
        fleeing = { "Sinister Strike", "Kidney Shot", "Eviscerate", "Gouge" },
    },
    Subtlety = {
        normal = { "Ambush", "Hemorrhage", "Sinister Strike", "Eviscerate", "Slice and Dice" },
        elite = { "Ambush", "Hemorrhage", "Slice and Dice", "Eviscerate", "Kidney Shot" },
        caster = { "Kick", "Hemorrhage", "Sinister Strike", "Eviscerate" },
        group = { "Hemorrhage", "Sinister Strike", "Slice and Dice", "Evasion" },
        fleeing = { "Hemorrhage", "Kidney Shot", "Eviscerate", "Gouge" },
    },
}

R.sets.SHAMAN = {
    Elemental = {
        normal = { "Lightning Bolt", "Flame Shock", "Earth Shock", "Searing Totem" },
        elite = { "Searing Totem", "Flame Shock", "Lightning Bolt", "Earth Shock" },
        caster = { "Earth Shock", "Lightning Bolt", "Flame Shock", "Searing Totem" },
        group = { "Chain Lightning", "Magma Totem", "Fire Nova Totem", "Earth Shock" },
        fleeing = { "Frost Shock", "Earthbind Totem", "Lightning Bolt", "Earth Shock" },
    },
    Enhancement = {
        normal = { "Stormstrike", "Earth Shock", "Flame Shock", "Searing Totem", "Lightning Bolt" },
        elite = { "Stormstrike", "Searing Totem", "Flame Shock", "Earth Shock", "Lightning Bolt" },
        caster = { "Earth Shock", "Stormstrike", "Flame Shock", "Searing Totem" },
        group = { "Magma Totem", "Fire Nova Totem", "Stormstrike", "Earth Shock" },
        fleeing = { "Frost Shock", "Earthbind Totem", "Stormstrike", "Earth Shock" },
    },
    healer = {
        normal = { "Lesser Healing Wave", "Healing Wave", "Chain Heal", "Healing Stream Totem" },
        elite = { "Healing Wave", "Lesser Healing Wave", "Chain Heal", "Healing Stream Totem" },
        caster = { "Lesser Healing Wave", "Healing Wave", "Chain Heal", "Purge" },
        group = { "Chain Heal", "Healing Stream Totem", "Lesser Healing Wave", "Healing Wave" },
        fleeing = { "Lesser Healing Wave", "Healing Wave", "Chain Heal", "Healing Stream Totem" },
    },
}
R.sets.SHAMAN.Restoration = R.sets.SHAMAN.Elemental -- levels as damage when alone

local WARLOCK_DOTS = {
    normal = { "Corruption", "Curse of Agony", "Immolate", "Drain Life", "Shadow Bolt" },
    elite = { "Curse of Agony", "Corruption", "Immolate", "Siphon Life", "Drain Life" },
    caster = { "Death Coil", "Curse of Tongues", "Corruption", "Shadow Bolt" },
    group = { "Howl of Terror", "Fear", "Rain of Fire", "Hellfire", "Corruption" },
    fleeing = { "Curse of Exhaustion", "Corruption", "Shadow Bolt", "Drain Life" },
}
R.sets.WARLOCK = {
    Affliction = WARLOCK_DOTS,
    Demonology = WARLOCK_DOTS,
    Destruction = { normal = { "Immolate", "Shadow Bolt", "Conflagrate", "Corruption", "Shadowburn" },
        elite = { "Immolate", "Curse of Agony", "Conflagrate", "Shadow Bolt", "Shadowburn" },
        caster = WARLOCK_DOTS.caster, group = WARLOCK_DOTS.group, fleeing = WARLOCK_DOTS.fleeing },
}

R.sets.DRUID = {
    Balance = {
        normal = { "Moonfire", "Wrath", "Starfire", "Insect Swarm", "Entangling Roots" },
        elite = { "Faerie Fire", "Moonfire", "Insect Swarm", "Starfire", "Wrath" },
        caster = { "Bash", "Moonfire", "Wrath", "Starfire" },
        group = { "Hurricane", "Moonfire", "Starfire", "Wrath" },
        fleeing = { "Entangling Roots", "Moonfire", "Wrath", "Starfire" },
    },
    Feral = { -- cat form
        normal = { "Claw", "Rake", "Rip", "Ferocious Bite", "Shred" },
        elite = { "Faerie Fire (Feral)", "Rake", "Claw", "Rip", "Tiger's Fury" },
        caster = { "Feral Charge", "Bash", "Claw", "Rip" },
        group = { "Swipe", "Demoralizing Roar", "Maul", "Claw" },
        fleeing = { "Feral Charge", "Claw", "Rake", "Rip" },
    },
    tank = { -- bear form, as the tank in a group
        normal = { "Maul", "Swipe", "Demoralizing Roar", "Growl" },
        elite = { "Demoralizing Roar", "Maul", "Swipe", "Frenzied Regeneration" },
        caster = { "Bash", "Feral Charge", "Maul", "Swipe" },
        group = { "Swipe", "Demoralizing Roar", "Maul", "Challenging Roar" },
        fleeing = { "Feral Charge", "Maul", "Swipe", "Growl" },
    },
    healer = {
        normal = { "Rejuvenation", "Regrowth", "Healing Touch", "Swiftmend" },
        elite = { "Rejuvenation", "Healing Touch", "Regrowth", "Swiftmend" },
        caster = { "Rejuvenation", "Regrowth", "Healing Touch", "Abolish Poison" },
        group = { "Tranquility", "Rejuvenation", "Regrowth", "Healing Touch" },
        fleeing = { "Rejuvenation", "Regrowth", "Healing Touch", "Swiftmend" },
    },
}
R.sets.DRUID.Restoration = R.sets.DRUID.Balance -- levels as damage when alone
