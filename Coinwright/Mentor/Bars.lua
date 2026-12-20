--[[
  Coinwright - "Set up my bars"
  One click (out of combat only) puts the spells you know onto your action
  bars in a sensible layout:
    main bar keys 1-4   your core spells (what you press every fight)
    main bar keys 5-8   cooldowns
    main bar keys 9-=   utility: interrupts, slows, escapes
    bottom-left bar     buffs, stances, forms and self-care
  It never moves or removes a button you already placed: a spell that's
  already on a bar stays where it is, and only empty slots are filled.
  Spells marked Skip for your spec aren't placed.
]]

local _, ns = ...

local Bars = {}
ns.Bars = Bars

-- action slot ranges for each kind (main bar 1-12, bottom-left 61-72)
Bars.zones = {
    core = { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12 },
    cooldown = { 5, 6, 7, 8, 9, 10, 11, 12 },
    utility = { 9, 10, 11, 12, 61, 62, 63, 64, 65, 66, 67, 68, 69, 70, 71, 72 },
    buff = { 61, 62, 63, 64, 65, 66, 67, 68, 69, 70, 71, 72 },
}
Bars.order = { "core", "cooldown", "utility", "buff" }

local function Safe(fn, ...)
    if type(fn) ~= "function" then return nil end
    local r = { pcall(fn, ...) }
    if not r[1] then return nil end
    return unpack(r, 2, table.maxn(r))
end

local IGNORE = { ["Attack"] = true, ["Auto Attack"] = true, ["Revive Battle Pets"] = true, ["Summon Random Favorite Mount"] = true }

-- Every active (not passive) spell in your spellbook: { name, id }
function Bars.KnownSpells()
    local out = {}
    local SB = C_SpellBook
    if SB and SB.GetNumSpellBookSkillLines then
        local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0
        for line = 1, Safe(SB.GetNumSpellBookSkillLines) or 0 do
            local info = Safe(SB.GetSpellBookSkillLineInfo, line)
            -- the general tab (line 1) holds racials and auto attack; keep it, skip off-spec tabs
            if info and not info.offSpecID then
                for i = info.itemIndexOffset + 1, info.itemIndexOffset + info.numSpellBookItems do
                    local item = Safe(SB.GetSpellBookItemInfo, i, bank)
                    local isSpell = item and (item.itemType == (Enum.SpellBookItemType and Enum.SpellBookItemType.Spell) or item.itemType == 1)
                    if item and isSpell and not item.isPassive and item.spellID then
                        out[#out + 1] = { name = item.name, id = item.spellID, index = i, bank = bank }
                    end
                end
            end
        end
    end
    return out
end

-- spell IDs already on any bar, and which slots are taken
local function ReadBars()
    local onBars, taken = {}, {}
    for slot = 1, 180 do
        if Safe(HasAction, slot) then
            taken[slot] = true
            local kind, id = Safe(GetActionInfo, slot)
            if kind == "spell" and id then onBars[id] = slot end
        end
    end
    return onBars, taken
end

local function Pickup(spell)
    if C_Spell and C_Spell.PickupSpell and Safe(C_Spell.PickupSpell, spell.id) ~= false then
        if Safe(GetCursorInfo) then return true end
    end
    if C_SpellBook and C_SpellBook.PickupSpellBookItem then
        Safe(C_SpellBook.PickupSpellBookItem, spell.index, spell.bank)
        if Safe(GetCursorInfo) then return true end
    end
    if PickupSpell then Safe(PickupSpell, spell.id) end
    return Safe(GetCursorInfo) ~= nil
end

-- Works out the plan without touching anything: { {spell, slot, kind} }
function Bars.Plan(rec)
    rec = rec or ns.Character.GetCurrent()
    local onBars, taken = ReadBars()
    local plan, skipped = {}, {}
    local byKind = { core = {}, cooldown = {}, utility = {}, buff = {} }
    for _, sp in ipairs(Bars.KnownSpells()) do
        local verdict, _, kind = ns.Mentor.Advice(sp.name, rec)
        if IGNORE[sp.name or ""] then -- leave these where the game put them
        elseif verdict == "skip" then skipped[#skipped + 1] = sp.name
        elseif not onBars[sp.id] and byKind[kind or ""] then
            table.insert(byKind[kind], sp)
        end
    end
    for _, kind in ipairs(Bars.order) do
        for _, sp in ipairs(byKind[kind]) do
            for _, slot in ipairs(Bars.zones[kind]) do
                if not taken[slot] then
                    taken[slot] = true
                    plan[#plan + 1] = { spell = sp, slot = slot, kind = kind }
                    break
                end
            end
        end
    end
    return plan, skipped
end

function Bars.Setup()
    if InCombatLockdown and InCombatLockdown() then
        ns.Print("Not in combat: set up your bars once the fight is over.")
        return 0
    end
    if Safe(GetCursorInfo) then ClearCursor() end
    local plan, skipped = Bars.Plan()
    local placed, failed = 0, 0
    for _, p in ipairs(plan) do
        if Pickup(p.spell) then
            Safe(PlaceAction, p.slot)
            placed = placed + 1
        else
            failed = failed + 1
        end
        if Safe(GetCursorInfo) then ClearCursor() end
    end
    if placed > 0 then
        ns.Print(string.format("Placed %d spell%s: core on keys 1-4, cooldowns on 5-8, utility on 9 and up, buffs on the bottom-left bar. Nothing you placed was moved.",
            placed, placed == 1 and "" or "s"))
    elseif #plan == 0 then
        ns.Print("Your bars already hold every spell worth having (or there's no empty slot left in the right place).")
    end
    if failed > 0 then ns.Print(string.format("%d spell%s couldn't be picked up; drag them from your spellbook.", failed, failed == 1 and "" or "s")) end
    return placed
end
