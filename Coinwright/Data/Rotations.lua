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
