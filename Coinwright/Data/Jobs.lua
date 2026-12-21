--[[
  Coinwright - jobs for the one keymap, buffs to check before a pull,
  and the procs Coinwright calls out (Joey, 2026-12-21)

  One keymap: the same job sits on the same key for every character.
    1-4  your top four, in rotation order (the gems)
    5    opener        Q  area (AoE)     E  big hit / cooldown
    R    interrupt     F  escape         C  defensive
    T    bandage       G  eat or drink
  Each job lists spells in preference order; the first one you know wins.
  A spell already used for an earlier key is skipped.

  Buffs: checked only out of combat (Forever hides auras in a fight).
  Procs: only spells the game itself lights up; no calls from your health,
  rage, mana, cooldowns or the target's health (Joey's approved rules).
]]

local _, ns = ...

local J = {}
ns.JobData = J

J.KEYS = { "1", "2", "3", "4", "5", "Q", "E", "R", "F", "C", "T", "G" }
J.ORDER = { "core1", "core2", "core3", "core4", "opener", "aoe", "big", "interrupt", "escape", "defensive", "bandage", "food" }
J.LABELS = { core1 = "1st", core2 = "2nd", core3 = "3rd", core4 = "4th", opener = "Opener", aoe = "AoE", big = "Big hit",
    interrupt = "Interrupt", escape = "Escape", defensive = "Defend", bandage = "Bandage", food = "Eat/drink" }

J.spells = {
    WARRIOR = {
        opener = { "Charge", "Intercept", "Throw", "Shoot Bow", "Shoot Gun" },
        aoe = { "Thunder Clap", "Whirlwind", "Cleave", "Demoralizing Shout" },
        big = { "Death Wish", "Recklessness", "Sweeping Strikes", "Bloodrage" },
        interrupt = { "Pummel", "Shield Bash" },
        escape = { "Intimidating Shout", "Hamstring", "Piercing Howl" },
        defensive = { "Shield Wall", "Last Stand", "Shield Block", "Retaliation", "Berserker Rage" },
    },
    PALADIN = {
        opener = { "Judgement", "Exorcism" },
        aoe = { "Consecration", "Holy Wrath" },
        big = { "Divine Favor", "Holy Shock", "Repentance" },
        interrupt = { "Hammer of Justice" },
        escape = { "Blessing of Freedom", "Divine Shield" },
        defensive = { "Divine Protection", "Lay on Hands", "Blessing of Protection", "Holy Light" },
    },
    HUNTER = {
        opener = { "Hunter's Mark", "Serpent Sting", "Concussive Shot" },
        aoe = { "Multi-Shot", "Volley", "Explosive Trap" },
        big = { "Rapid Fire", "Bestial Wrath", "Aimed Shot" },
        interrupt = { "Scatter Shot", "Intimidation", "Wyvern Sting" },
        escape = { "Disengage", "Feign Death", "Freezing Trap" },
        defensive = { "Deterrence", "Mend Pet", "Aspect of the Monkey" },
    },
    ROGUE = {
        opener = { "Cheap Shot", "Ambush", "Garrote", "Stealth" },
        aoe = { "Blade Flurry" },
        big = { "Adrenaline Rush", "Cold Blood", "Blade Flurry" },
        interrupt = { "Kick", "Gouge", "Kidney Shot" },
        escape = { "Sprint", "Vanish", "Blind" },
        defensive = { "Evasion", "Feint" },
    },
    PRIEST = {
        opener = { "Holy Fire", "Mind Blast", "Smite" },
        aoe = { "Holy Nova" },
        big = { "Inner Focus", "Power Infusion" },
        interrupt = { "Silence", "Psychic Scream" },
        escape = { "Psychic Scream", "Fade" },
        defensive = { "Power Word: Shield", "Desperate Prayer", "Renew", "Lesser Heal" },
    },
    SHAMAN = {
        opener = { "Lightning Bolt", "Earth Shock" },
        aoe = { "Chain Lightning", "Magma Totem", "Fire Nova Totem" },
        big = { "Stormstrike", "Elemental Mastery", "Nature's Swiftness" },
        interrupt = { "Earth Shock" },
        escape = { "Frost Shock", "Earthbind Totem", "Ghost Wolf" },
        defensive = { "Healing Wave", "Lesser Healing Wave", "Stoneskin Totem" },
    },
    MAGE = {
        opener = { "Frostbolt", "Fireball", "Pyroblast" },
        aoe = { "Arcane Explosion", "Blizzard", "Flamestrike", "Cone of Cold" },
        big = { "Arcane Power", "Combustion", "Presence of Mind", "Cold Snap" },
        interrupt = { "Counterspell" },
        escape = { "Frost Nova", "Blink", "Polymorph" },
        defensive = { "Ice Barrier", "Mana Shield", "Ice Block" },
    },
    WARLOCK = {
        opener = { "Immolate", "Shadow Bolt", "Curse of Agony" },
        aoe = { "Rain of Fire", "Hellfire" },
        big = { "Conflagrate", "Shadowburn", "Amplify Curse" },
        interrupt = { "Death Coil" },
        escape = { "Fear", "Howl of Terror", "Death Coil" },
        defensive = { "Drain Life", "Health Funnel", "Sacrifice" },
    },
    DRUID = {
        opener = { "Pounce", "Ravage", "Moonfire", "Wrath" },
        aoe = { "Swipe", "Hurricane", "Demoralizing Roar" },
        big = { "Tiger's Fury", "Nature's Swiftness", "Innervate" },
        interrupt = { "Bash", "Feral Charge" },
        escape = { "Entangling Roots", "Dash", "Cower" },
        defensive = { "Barkskin", "Frenzied Regeneration", "Regrowth", "Healing Touch" },
    },
}

-- Buffs to have before a pull. any: one of these names counts as having it.
-- weapon: a temporary weapon buff (poison, shaman weapon spells) instead of an aura.
J.buffs = {
    WARRIOR = { { any = { "Battle Shout" }, say = "buffBattleShout", label = "Battle Shout" } },
    PRIEST = {
        { any = { "Power Word: Fortitude", "Prayer of Fortitude" }, say = "buffFortitude", label = "Fortitude" },
        { any = { "Inner Fire" }, say = "buffInnerFire", label = "Inner Fire" },
    },
    MAGE = {
        { any = { "Arcane Intellect", "Arcane Brilliance" }, say = "buffIntellect", label = "Arcane Intellect" },
        { any = { "Frost Armor", "Ice Armor", "Mage Armor", "Molten Armor" }, say = "buffArmor", label = "Armor spell" },
    },
    WARLOCK = { { any = { "Demon Skin", "Demon Armor" }, say = "buffDemonSkin", label = "Demon armor" } },
    DRUID = {
        { any = { "Mark of the Wild", "Gift of the Wild" }, say = "buffMark", label = "Mark of the Wild" },
        { any = { "Thorns" }, say = "buffThorns", label = "Thorns" },
    },
    SHAMAN = {
        { any = { "Lightning Shield" }, say = "buffShield", label = "Lightning Shield" },
        { weapon = { "Rockbiter Weapon", "Flametongue Weapon", "Frostbrand Weapon", "Windfury Weapon" }, say = "buffWeapon", label = "Weapon buff" },
    },
    PALADIN = {
        { any = { "Blessing of Might", "Blessing of Wisdom", "Blessing of Kings", "Blessing of Sanctuary", "Greater Blessing of Might",
            "Greater Blessing of Wisdom", "Greater Blessing of Kings" }, say = "buffBlessing", label = "Blessing" },
    },
    HUNTER = { { any = { "Aspect of the Hawk", "Aspect of the Monkey", "Aspect of the Wild" }, say = "buffAspect", label = "Aspect" } },
    ROGUE = { { weapon = { "Instant Poison", "Deadly Poison", "Crippling Poison", "Mind-numbing Poison", "Wound Poison" }, say = "buffPoison", label = "Poison" } },
}

-- Supplies to check before a pull: { what, label, low, say, when }
J.supplies = {
    { kind = "bandage", label = "Bandages", low = 3, say = "lowBandages", when = "firstaid" },
    { kind = "drink", label = "Water", low = 4, say = "lowWater", when = "mana" },
    { kind = "ammo", label = "Ammo", low = 200, say = "lowAmmo", when = "HUNTER" },
    { kind = "shard", label = "Soul Shards", low = 2, say = "lowShards", when = "WARLOCK" },
}

-- Procs the game lights up that Coinwright calls out. Spell name -> voice key.
J.procs = {
    ["Overpower"] = "procOverpower", ["Revenge"] = "procRevenge", ["Riposte"] = "procRiposte",
    ["Mongoose Bite"] = "procMongoose", ["Counterattack"] = "procCounterattack", ["Shadow Bolt"] = "procShadowTrance",
}
-- Classes with combo points: "Five points!" at five.
J.combo = { ROGUE = true, DRUID = true }
