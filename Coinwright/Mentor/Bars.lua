--[[
  Coinwright - Your action bars
  Arranges your bars in the recommended layout (out of combat only):
    main bar, keys 1 and up   core spells, then cooldowns, then utility
    bottom-left bar           buffs, stances, forms, then anything left over
    bottom-right bar          food, drink, potions and bandages
  The hearthstone stays in your bags. Spells marked Skip aren't placed.

  "Set up my bars" moves your buttons into that layout. A button of yours
  that's in the way (a macro, an item) is moved to a free slot on the side
  bars, never thrown away when there's room. Every change can be undone
  ("Undo" puts back the bars from before the last change), and "Reset"
  rebuilds the layout from scratch.

  It runs by itself each time you learn a spell (after the fight if you're
  in one), and keeps the consumables bar up to date as your bags change.
  Key bindings are left alone.
]]

local _, ns = ...

local Bars = {}
ns.Bars = Bars

local function Safe(fn, ...)
    if type(fn) ~= "function" then return nil end
    local r = { pcall(fn, ...) }
    if not r[1] then return nil end
    return unpack(r, 2, table.maxn(r))
end

local MAIN = { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12 } -- page 1; see Bars.MainSlots for the one you see
local LEFT = { 61, 62, 63, 64, 65, 66, 67, 68, 69, 70, 71, 72 }       -- bottom-left bar
local RIGHT = { 49, 50, 51, 52, 53, 54, 55, 56, 57, 58, 59, 60 }      -- bottom-right bar
local PARK = { 25, 26, 27, 28, 29, 30, 31, 32, 33, 34, 35, 36, 37, 38, 39, 40, 41, 42, 43, 44, 45, 46, 47, 48 }
Bars.MAIN, Bars.LEFT, Bars.RIGHT = MAIN, LEFT, RIGHT
local ALL_SLOTS = 120

-- The slots of the main bar you actually see. A warrior's stance, a
-- druid's form, a rogue's stealth (and shadowform) swap in their own main
-- bar: Battle Stance shows slots 73-84, not 1-12. Spells put in 1-12 then
-- never appear (the 1.3.0 bug).
function Bars.MainSlots()
    local offset = GetBonusBarOffset and Safe(GetBonusBarOffset) or 0
    local page = GetActionBarPage and Safe(GetActionBarPage) or 1
    local first
    if (offset or 0) > 0 and (page or 1) == 1 then
        first = (6 + offset - 1) * 12 -- NUM_ACTIONBAR_PAGES (6) + offset
    else
        first = ((page or 1) - 1) * 12
    end
    local out = {}
    for i = 1, 12 do out[i] = first + i end
    return out, offset or 0
end

-- The button frame that shows a slot (for the glow), if the game has one.
function Bars.ButtonFor(slot)
    -- Coinwright's own bars, when they've taken over
    local AB = ns.ActionBars
    if AB and AB.built then return AB.ButtonFor(slot) end
    local main = Bars.MainSlots()
    for i, s in ipairs(main) do if s == slot then return _G["ActionButton" .. i], "main bar", i end end
    if slot >= 61 and slot <= 72 then return _G["MultiBarBottomLeftButton" .. (slot - 60)], "bottom-left bar", slot - 60 end
    if slot >= 49 and slot <= 60 then return _G["MultiBarBottomRightButton" .. (slot - 48)], "bottom-right bar", slot - 48 end
    if slot >= 25 and slot <= 36 then return _G["MultiBarRightButton" .. (slot - 24)], "right bar", slot - 24 end
    if slot >= 37 and slot <= 48 then return _G["MultiBarLeftButton" .. (slot - 36)], "second right bar", slot - 36 end
    return nil, "bar", slot
end

-- "main bar, key 3" / "bottom-left bar, button 2"
function Bars.Where(slot)
    local _, bar, n = Bars.ButtonFor(slot)
    if (bar == "core" or bar == "job bar") and ns.ActionBars then
        return "key " .. ns.ActionBars.ShortKey(ns.ActionBars.KeyFor(n))
    end
    if bar == "main bar" then
        local key = ({ [10] = "0", [11] = "-", [12] = "=" })[n] or tostring(n)
        return "main bar, key " .. key
    end
    return bar .. ", button " .. n
end

-- A gold pulse around the slot for a few seconds, so you see where it went.
local glows = {}
function Bars.Glow(slot)
    local button = Bars.ButtonFor(slot)
    if not button or not button.IsVisible or not button:IsVisible() then return end
    local g = glows[button]
    if not g then
        g = CreateFrame("Frame", nil, button)
        g:SetPoint("TOPLEFT", -6, 6)
        g:SetPoint("BOTTOMRIGHT", 6, -6)
        g:SetFrameLevel((button:GetFrameLevel() or 1) + 5)
        g.tex = g:CreateTexture(nil, "OVERLAY")
        g.tex:SetAllPoints()
        g.tex:SetTexture("Interface\\Buttons\\CheckButtonHilight")
        g.tex:SetBlendMode("ADD")
        g.tex:SetVertexColor(1, 0.85, 0.2)
        glows[button] = g
    end
    g.left = 8
    g:Show()
    g:SetScript("OnUpdate", function(self, elapsed)
        self.left = self.left - elapsed
        self.tex:SetAlpha(0.55 + 0.45 * math.sin(self.left * 6))
        if self.left <= 0 then self:Hide(); self:SetScript("OnUpdate", nil) end
    end)
end


local function InCombat() return InCombatLockdown and InCombatLockdown() end
local function Settings() return ns.db.settings end

local IGNORE = { ["Attack"] = true, ["Auto Attack"] = true, ["Revive Battle Pets"] = true, ["Summon Random Favorite Mount"] = true,
    -- tracking lives on the minimap, not on your bars
    ["Find Treasure"] = true, ["Find Minerals"] = true, ["Find Herbs"] = true, ["Track Beasts"] = true, ["Track Humanoids"] = true,
    ["Find Fish"] = true, ["Sense Undead"] = true, ["Sense Demons"] = true }

---------------------------------------------------------------------------
-- What you have
---------------------------------------------------------------------------
-- Every active (not passive) spell in your spellbook, in spellbook order.
function Bars.KnownSpells()
    local out = {}
    local SB = C_SpellBook
    if SB and SB.GetNumSpellBookSkillLines then
        local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0
        for line = 1, Safe(SB.GetNumSpellBookSkillLines) or 0 do
            local info = Safe(SB.GetSpellBookSkillLineInfo, line)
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

local function UsesMana()
    local t = UnitPowerType and Safe(UnitPowerType, "player")
    return t == nil or t == 0
end

local function ItemSpellName(id)
    local fn = (C_Item and C_Item.GetItemSpell) or GetItemSpell
    return fn and Safe(fn, id) or nil
end

-- What a consumable is for, or nil. classID 0 = consumable.
function Bars.ConsumableKind(id, name)
    local _, _, _, _, _, classID, subID = Safe(C_Item.GetItemInfoInstant, id)
    if classID ~= 0 then return nil end
    name = (name or ""):lower()
    if subID == 7 or name:find("bandage") then return "bandage" end
    if subID == 5 then
        local spell = (ItemSpellName(id) or ""):lower()
        if spell == "drink" then return "drink" end
        return "food"
    end
    if subID == 1 then
        if name:find("mana") then return "mana" end
        if name:find("heal") or name:find("health") then return "health" end
        return "potion"
    end
    if subID == 2 or subID == 3 then return "elixir" end
    if subID == 4 then return "scroll" end
    return nil
end

Bars.CONSUMABLE_ORDER = { "food", "drink", "health", "mana", "bandage", "potion", "elixir", "scroll" }

-- The best of each kind in your bags: highest level you can use, then most.
function Bars.Consumables()
    local best = {}
    if not C_Container then return {} end
    local level = UnitLevel and Safe(UnitLevel, "player") or 60
    local mana = UsesMana()
    for bag = 0, 4 do
        for slot = 1, Safe(C_Container.GetContainerNumSlots, bag) or 0 do
            local info = Safe(C_Container.GetContainerItemInfo, bag, slot)
            if info and info.itemID then
                local name, _, _, ilvl, req = Safe(C_Item.GetItemInfo, info.itemID)
                local kind = Bars.ConsumableKind(info.itemID, name or info.itemName)
                if kind and (mana or (kind ~= "drink" and kind ~= "mana")) and (req or 0) <= (level or 60) then
                    local score = (req or 0) * 1000 + (ilvl or 0)
                    local cur = best[kind]
                    if not cur or score > cur.score or (score == cur.score and (info.stackCount or 1) > cur.count) then
                        best[kind] = { kind = "item", id = info.itemID, name = name, score = score, count = info.stackCount or 1, use = kind }
                    end
                end
            end
        end
    end
    local out = {}
    for _, kind in ipairs(Bars.CONSUMABLE_ORDER) do
        if best[kind] then out[#out + 1] = best[kind] end
    end
    return out
end

---------------------------------------------------------------------------
-- The recommended layout: slot -> { kind = "spell"/"item", id, name }
---------------------------------------------------------------------------
function Bars.Layout(rec)
    rec = rec or ns.Character.GetCurrent()
    local byKind = { core = {}, cooldown = {}, utility = {}, buff = {} }
    local skipped = {}
    for _, sp in ipairs(Bars.KnownSpells()) do
        local verdict, _, kind = ns.Mentor.Advice(sp.name, rec)
        if IGNORE[sp.name or ""] then -- leave these where the game put them
        elseif verdict == "skip" then skipped[#skipped + 1] = sp.name
        elseif byKind[kind or ""] then
            table.insert(byKind[kind], { kind = "spell", id = sp.id, name = sp.name, spell = sp })
        end
    end
    local layout, overflow = {}, {}
    local MAIN = Bars.MainSlots()
    if ns.ActionBars and ns.ActionBars.Keymap() == "one" then
        return Bars.JobLayout(rec, byKind, skipped)
    end
    local i = 1
    for _, kind in ipairs({ "core", "cooldown", "utility" }) do
        for _, want in ipairs(byKind[kind]) do
            if MAIN[i] then layout[MAIN[i]] = want; i = i + 1 else overflow[#overflow + 1] = want end
        end
    end
    local j = 1
    for _, list in ipairs({ byKind.buff, overflow }) do
        for _, want in ipairs(list) do
            if LEFT[j] then layout[LEFT[j]] = want; j = j + 1 end
        end
    end
    for k, want in ipairs(Bars.Consumables()) do
        if RIGHT[k] then layout[RIGHT[k]] = want end
    end
    return layout, skipped
end

-- One keymap (Data/Jobs.lua): the same job on the same key for every character.
-- 1-4 the top four of your rotation, then opener, area, big hit, interrupt,
-- escape, defend, bandage, eat or drink. Everything else goes to the buff
-- bar (left), consumables to the supply bar (right).
function Bars.JobLayout(rec, byKind, skipped)
    rec = rec or ns.Character.GetCurrent() or {}
    local J = ns.JobData
    local known, byName = {}, {}
    for _, kind in ipairs({ "core", "cooldown", "utility", "buff" }) do
        for _, want in ipairs(byKind[kind]) do known[want.name] = want; byName[want.name] = kind end
    end
    local MAIN = Bars.MainSlots()
    local layout, used = {}, {}
    local function Take(name)
        local w = known[name]
        if w and not used[name] then used[name] = true return w end
    end
    -- 1-4: the rotation's normal order
    local set = ns.Rotation and ns.Rotation.Set(rec)
    local order = set and set.normal or {}
    local n = 0
    local opener = {}
    for _, name in ipairs(((J.spells[rec.classFile or ""] or {}).opener) or {}) do opener[name] = true end
    for _, name in ipairs(order) do
        if n < 4 and not opener[name] then
            local w = Take(name)
            if w then n = n + 1; layout[MAIN[n]] = w end
        end
    end
    -- fill any of 1-4 still empty with your other core spells, keeping
    -- the spells a job key wants (Shield Bash belongs on R, not on 4)
    local jobs = J.spells[rec.classFile or ""] or {}
    local forJob = {}
    for i = 5, 10 do for _, name in ipairs(jobs[J.ORDER[i]] or {}) do forJob[name] = true end end
    for _, w in ipairs(byKind.core) do
        if n < 4 and not used[w.name] and not opener[w.name] and not forJob[w.name] then used[w.name] = true; n = n + 1; layout[MAIN[n]] = w end
    end
    for i = 5, 10 do
        local job = J.ORDER[i]
        for _, name in ipairs(jobs[job] or {}) do
            local w = Take(name)
            if w then layout[MAIN[i]] = w break end
        end
    end
    -- still room in 1-4: any core spell no job took
    for _, w in ipairs(byKind.core) do
        if n < 4 and not used[w.name] and not opener[w.name] then used[w.name] = true; n = n + 1; layout[MAIN[n]] = w end
    end
    -- T bandage, G eat or drink
    local mana = UsesMana()
    for _, c in ipairs(Bars.Consumables()) do
        if c.use == "bandage" and not layout[MAIN[11]] then layout[MAIN[11]] = c end
        if ((mana and c.use == "drink") or (not mana and c.use == "food")) and not layout[MAIN[12]] then layout[MAIN[12]] = c end
    end
    if not layout[MAIN[12]] then
        for _, c in ipairs(Bars.Consumables()) do if (c.use == "food" or c.use == "drink") and not layout[MAIN[12]] then layout[MAIN[12]] = c end end
    end
    -- the rest: buffs first, then what's left, on the buff bar
    local j = 1
    for _, kind in ipairs({ "buff", "core", "cooldown", "utility" }) do
        for _, w in ipairs(byKind[kind]) do
            if not used[w.name] and LEFT[j] then used[w.name] = true; layout[LEFT[j]] = w; j = j + 1 end
        end
    end
    for k, want in ipairs(Bars.Consumables()) do
        if RIGHT[k] then layout[RIGHT[k]] = want end
    end
    return layout, skipped
end

---------------------------------------------------------------------------
-- Moving buttons
---------------------------------------------------------------------------
local function Current(slot)
    if not Safe(HasAction, slot) then return nil end
    local kind, id = Safe(GetActionInfo, slot)
    return kind, id
end

-- Forever can answer GetActionInfo with "spell" and no id (seen in a
-- 1.3.1 report), so spells are also matched by the game's own spell
-- search and by icon.
local function SpellIcon(id)
    if C_Spell and C_Spell.GetSpellTexture then return Safe(C_Spell.GetSpellTexture, id) end
end
local function SpellSlots(id)
    local fn = C_ActionBar and C_ActionBar.FindSpellActionButtons
    local list = fn and Safe(fn, id)
    local set = {}
    for _, s in ipairs(type(list) == "table" and list or {}) do set[s] = true end
    return set
end
local function Same(slot, want)
    local kind, id = Current(slot)
    if kind == want.kind and id == want.id then return true end
    if want.kind ~= "spell" or (kind ~= nil and kind ~= "spell") then return false end
    if SpellSlots(want.id)[slot] then return true end
    if kind == "spell" and id == nil then
        local icon = GetActionTexture and Safe(GetActionTexture, slot)
        return icon ~= nil and icon == SpellIcon(want.id)
    end
    return false
end
Bars.Same = Same

-- Where it already sits: the normal bars and the main bar you see, never
-- another stance's or form's bar (that would empty it).
local function FindOnBars(want)
    local slots = {}
    for slot = 1, 72 do slots[#slots + 1] = slot end
    for _, slot in ipairs(Bars.MainSlots()) do if slot > 72 then slots[#slots + 1] = slot end end
    for _, slot in ipairs(slots) do
        if Safe(HasAction, slot) and Same(slot, want) then return slot end
    end
end

Bars.FindOnBars = FindOnBars

-- Every visible slot (normal bars and the main bar you see) holding a spell.
function Bars.SlotsFor(spellID)
    local slots = {}
    for slot = 1, 72 do slots[#slots + 1] = slot end
    for _, slot in ipairs(Bars.MainSlots()) do if slot > 72 then slots[#slots + 1] = slot end end
    local main = {}
    for _, s in ipairs(Bars.MainSlots()) do main[s] = true end
    local out = {}
    local want = { kind = "spell", id = spellID }
    for _, slot in ipairs(slots) do
        -- slots 1-24 only show when they are the main bar's page
        local visible = slot >= 25 or main[slot]
        if visible and Safe(HasAction, slot) and Same(slot, want) then out[#out + 1] = slot end
    end
    return out
end

local function Holding() return Safe(GetCursorInfo) ~= nil end

local function PickupSpell(sp)
    if C_Spell and C_Spell.PickupSpell then Safe(C_Spell.PickupSpell, sp.id) end
    if Holding() then return true end
    if sp.index and C_SpellBook and C_SpellBook.PickupSpellBookItem then
        Safe(C_SpellBook.PickupSpellBookItem, sp.index, sp.bank)
        if Holding() then return true end
    end
    if PickupSpell then Safe(PickupSpell, sp.id) end
    return Holding()
end

-- Puts a thing (spell, item, macro) on the cursor.
local function PickupThing(want)
    if want.kind == "spell" then return PickupSpell(want.spell or { id = want.id }) end
    if want.kind == "item" then
        local fn = (C_Item and C_Item.PickupItem) or PickupItem
        Safe(fn, want.id)
    elseif want.kind == "macro" then
        Safe(PickupMacro, want.id)
    end
    return Holding()
end

-- Whatever is on the cursor goes to a free slot on the side bars.
local function Park(avoid)
    if not Holding() then return true end
    for _, slot in ipairs(PARK) do
        if not avoid[slot] and not Safe(HasAction, slot) then
            Safe(PlaceAction, slot)
            if not Holding() then return true end
        end
    end
    ClearCursor()
    return false
end

-- Every slot as it is now, to undo with.
function Bars.Snapshot()
    local snap = {}
    for slot = 1, ALL_SLOTS do
        local kind, id = Current(slot)
        if kind then snap[slot] = { kind = kind, id = id } end
    end
    return snap
end

local function SaveUndo(snap)
    local rec = ns.Character.GetCurrent()
    if rec then rec.barsUndo = { slots = snap, at = time() } end
end

function Bars.CanUndo()
    local rec = ns.Character.GetCurrent()
    return rec and rec.barsUndo ~= nil
end

-- Puts `layout` on the bars. Returns how many slots changed and how many
-- buttons had nowhere to go. reset: empty the managed bars first.
local trace = {}
local function Apply(layout, reset)
    local MAIN = Bars.MainSlots()
    if Holding() then ClearCursor() end
    local changed, lost = 0, 0
    trace = {}
    Bars.trace = trace
    local moved = {} -- { name, slot } for the report and the glow
    local avoid = {}
    for slot in pairs(layout) do avoid[slot] = true end
    if reset then
        for _, list in ipairs({ MAIN, LEFT, RIGHT }) do
            for _, slot in ipairs(list) do
                local want = layout[slot]
                if Safe(HasAction, slot) and not (want and Same(slot, want)) then
                    Safe(PickupAction, slot)
                    if not Park(avoid) then lost = lost + 1 end
                    changed = changed + 1
                end
            end
        end
    end
    local order = {}
    for _, list in ipairs({ MAIN, LEFT, RIGHT }) do
        for _, slot in ipairs(list) do if layout[slot] then order[#order + 1] = slot end end
    end
    for _, slot in ipairs(order) do
        local want = layout[slot]
        if not Same(slot, want) then
            local src = FindOnBars(want)
            if src then
                Safe(PickupAction, src)
                Safe(PlaceAction, slot)
                if Holding() then Safe(PlaceAction, src) end -- swap: what was here goes where it came from
            elseif PickupThing(want) then
                Safe(PlaceAction, slot)
                if Holding() and not Park(avoid) then lost = lost + 1 end
            else
                trace[#trace + 1] = string.format("slot %d: couldn't pick up %s", slot, tostring(want.name))
            end
            if Holding() then ClearCursor() end
            local k, i = Safe(GetActionInfo, slot)
            trace[#trace + 1] = string.format("slot %d: %s %s -> now %s %s, has action %s, same %s", slot, src and ("moved from " .. src) or "placed",
                tostring(want.name), tostring(k), tostring(i), tostring(Safe(HasAction, slot)), tostring(Same(slot, want)))
            changed = changed + 1
            if Same(slot, want) then moved[#moved + 1] = { name = want.name, slot = slot, kind = want.kind } end
        end
    end
    return changed, lost, moved
end

local function Report(changed, lost, auto, moved)
    if changed == 0 then
        if not auto then ns.Print("Your bars already match the recommended layout.") end
        return
    end
    -- say exactly where each one went, and make those slots glow
    local lines = {}
    for _, m in ipairs(moved or {}) do
        if m.kind == "spell" and m.name then lines[#lines + 1] = m.name .. ": " .. Bars.Where(m.slot) end
        Bars.Glow(m.slot)
    end
    if #lines > 0 then ns.Print("Where your spells are now: " .. table.concat(lines, ";  ") .. ".") end
    if ns.ActionBars and ns.ActionBars.Keymap() == "one" and ns.ActionBars.built then
        ns.Print(string.format("%s your bars: your top four on 1-4, then 5 opener, Q area, E big hit, R interrupt, F escape, C defend, T bandage, G eat or drink. Buffs and supplies sit in the column at the right edge. Don't like it? /cw bars undo.",
            auto and "Updated" or "Arranged"))
    elseif ns.ActionBars and ns.ActionBars.built then
        ns.Print(string.format("%s your bars: core spells from key 1, then cooldowns and utility; buffs, food, drink, potions and bandages in the column at the right edge. Don't like it? /cw bars undo.",
            auto and "Updated" or "Arranged"))
    else
        ns.Print(string.format("%s your bars: core spells from key 1, then cooldowns and utility; buffs on the bottom-left bar; food, drink, potions and bandages on the bottom-right bar. Don't like it? Undo on the Mentor page, or /cw bars undo.",
            auto and "Updated" or "Arranged"))
    end
    if lost > 0 then
        ns.Print(string.format("%d of your buttons had no free slot to move to. Undo brings them back.", lost))
    end
    local bar = _G.MultiBarBottomRight
    if not (ns.ActionBars and ns.ActionBars.built) and bar and bar.IsShown and not bar:IsShown() then
        ns.Print("Your bottom-right bar is switched off, so the consumables can't be seen: turn it on in Edit Mode (Esc > Edit Mode > Action Bar 3).")
    end
end

-- The button: arrange everything into the recommended layout.
function Bars.Setup(auto)
    -- 1.10.0: with Coinwright's bars on, nothing moves by itself until you
    -- have picked your keys (1.9.0 arranged the old way before you were asked)
    local AB = ns.ActionBars
    if auto and AB and AB.On() and not AB.Keymap() then return 0 end
    if InCombat() then
        if auto then Bars.pending = true else ns.Print("Not in combat: I'll arrange your bars once the fight is over.") Bars.pending = true end
        return 0
    end
    local snap = Bars.Snapshot()
    local layout = Bars.Layout()
    local changed, lost, moved = Apply(layout, false)
    if changed > 0 then SaveUndo(snap) end
    Report(changed, lost, auto, moved)
    ns.Fire("BARS_CHANGED")
    return changed
end

-- Reset to defaults: empty the three bars and build the layout fresh.
function Bars.Reset()
    if InCombat() then ns.Print("Not in combat: reset your bars once the fight is over.") return 0 end
    local snap = Bars.Snapshot()
    local changed, lost, moved = Apply(Bars.Layout(), true)
    if changed > 0 then SaveUndo(snap) end
    Report(changed, lost, false, moved)
    ns.Fire("BARS_CHANGED")
    return changed
end

-- Undo: the bars exactly as they were before the last change.
function Bars.Undo()
    if InCombat() then ns.Print("Not in combat: undo once the fight is over.") return false end
    local rec = ns.Character.GetCurrent()
    local undo = rec and rec.barsUndo
    if not undo then ns.Print("Nothing to undo yet.") return false end
    if Holding() then ClearCursor() end
    local missing = 0
    for slot = 1, ALL_SLOTS do
        local want = undo.slots[slot]
        local kind, id = Current(slot)
        if not want and kind then
            Safe(PickupAction, slot); ClearCursor()
        elseif want and (kind ~= want.kind or id ~= want.id) then
            local src = FindOnBars(want)
            if src then
                Safe(PickupAction, src)
                Safe(PlaceAction, slot)
                if Holding() then Safe(PlaceAction, src) end
            elseif PickupThing(want) then
                Safe(PlaceAction, slot)
            else
                missing = missing + 1
            end
            if Holding() then ClearCursor() end
        end
    end
    rec.barsUndo = nil
    ns.Print("Your bars are back the way they were." .. (missing > 0 and string.format(" %d button%s couldn't be put back (mounts, pets or equipment sets): drag them back by hand.", missing, missing == 1 and "" or "s") or ""))
    ns.Fire("BARS_CHANGED")
    return true
end

---------------------------------------------------------------------------
-- Running by itself
---------------------------------------------------------------------------
local function AutoOn() return ns.db and Settings().autoBars ~= false end

local queued
local function Queue()
    if not AutoOn() or queued then return end
    queued = true
    C_Timer.After(1, function()
        queued = false
        Bars.Setup(true)
    end)
end

-- A new spell: arrange (after the fight if need be).
for _, e in ipairs({ "LEARNED_SPELL_IN_SKILL_LINE", "LEARNED_SPELL_IN_TAB" }) do
    ns.RegisterEvent(e, function() if ns.ready then Queue() end end)
end
-- A new stance or form shows another main bar: arrange that one too.
ns.RegisterEvent("UPDATE_BONUS_ACTIONBAR", function() if ns.ready then Queue() end end)
ns.RegisterEvent("PLAYER_REGEN_ENABLED", function()
    if Bars.pending then Bars.pending = false; Queue() end
end)

-- The consumables bar follows your bags (quietly, out of combat).
local bagQueued
ns.RegisterEvent("BAG_UPDATE_DELAYED", function()
    if not AutoOn() or bagQueued or not ns.ready then return end
    bagQueued = true
    C_Timer.After(2, function()
        bagQueued = false
        if ns.ActionBars and ns.ActionBars.On() and not ns.ActionBars.Keymap() then return end -- wait for your keys
        if InCombat() then Bars.pending = true return end
        local layout, wanted = Bars.Layout(), {}
        local differs = false
        for _, slot in ipairs(RIGHT) do
            wanted[slot] = layout[slot]
            if layout[slot] and not Same(slot, layout[slot]) then differs = true end
        end
        if differs then Apply(wanted, false) end
    end)
end)
