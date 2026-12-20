--[[
  Coinwright - Gold goal data
  The big purchases every character saves for. Prices are the figures
  WoW: Forever guides agreed on in December 2026 (Blizzard has not
  published an official price list). Change them here if a patch moves
  them; costs are in copper (1 gold = 10000).
]]

local _, ns = ...

local G = 10000

ns.GoalData = {
    -- Built-in milestones, in the order a character meets them.
    milestones = {
        {
            id = "respec", name = "Talent respec", level = 10, cost = 5 * G, discount = false,
            note = "The first reset is 1g, then the price climbs each time and slowly drops back.",
        },
        {
            id = "riding40", name = "Riding (level 40)", level = 40, cost = 100 * G,
            note = "Apprentice Riding from your own race's riding trainer. Your first mount comes free.",
            spells = { 33388 },
        },
        {
            id = "dualspec", name = "Dual spec (level 40)", level = 40, cost = 50 * G, discount = false,
            note = "Bought from your class trainer. Keeps a second set of talents, for example one to level with and one for dungeons.",
        },
        {
            id = "riding60", name = "Fast riding (level 60)", level = 60, cost = 1000 * G,
            note = "Journeyman Riding, 100% speed. The big one: start saving early.",
            spells = { 33391 },
        },
        {
            id = "epic", name = "Epic mount", level = 60, cost = 200 * G,
            note = "Guides disagree on whether your first epic mount comes free with fast riding. If the trainer gives you one, mark this Done.",
        },
    },

    -- Being Honored with your race's home city takes 10% off riding.
    HONORED_DISCOUNT = 0.9,
    HONORED = 6, -- standing id for Honored

    -- Race (as UnitRace's second return) -> home city faction ID.
    homeFaction = {
        Human = 72, Dwarf = 47, Gnome = 54, NightElf = 69,
        Orc = 76, Troll = 530, Tauren = 81, Scourge = 68, Undead = 68,
    },
}
