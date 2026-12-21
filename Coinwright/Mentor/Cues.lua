--[[
  Coinwright - Cues (Joey, 2026-12-21: spoken plus visual, repeated as
  needed, "raid leader energy")

    proc call       the game lights a spell (Overpower, Revenge...): a ring
                    on its button, a big card under the core cluster and
                    voice E calling it every 3 seconds while it stays lit
    five points     rogues and druids: "Five points!" until you spend them
    before you pull out of combat, a ribbon of chips for missing buffs and
                    low supplies; she says it when you target an enemy, and
                    again once a minute until it's fixed
    after the kill  low mana or health after a fight: "Drink up" / "Eat" /
                    "Bandage", every 10 seconds until you sit down, then
                    "Ready" when you're topped up

  "Paint, don't read": in a fight Coinwright reads nothing it isn't
  allowed to. Procs come from the game's own glow event; health, mana and
  auras are only read out of combat. Coinwright never presses anything.
]]

local _, ns = ...

local Cues = { state = {} }
ns.Cues = Cues

local PROC_EVERY, PROC_MAX = 3, 4
local COMBO_EVERY, COMBO_MAX = 3, 3
local RIBBON_EVERY = 60
local AFTER_EVERY, AFTER_MAX = 10, 6
local MANA_LOW, HEALTH_LOW, TOPPED = 0.40, 0.50, 0.85

local function Safe(fn, ...)
    if type(fn) ~= "function" then return nil end
    local r = { pcall(fn, ...) }
    if not r[1] then return nil end
    return unpack(r, 2, table.maxn(r))
end
local function Secret(v) return issecretvalue and issecretvalue(v) end
local function InCombat() return InCombatLockdown and InCombatLockdown() and true or false end
local function After(d, fn) if C_Timer and C_Timer.After then C_Timer.After(d, fn) end end
local function Now() return GetTime and GetTime() or 0 end

function Cues.On()
    local s = ns.ActionBars.Settings()
    if s.cues == nil then s.cues = true end
    return s.cues ~= false
end

local function Class() local _, c = UnitClass("player"); return c or "" end

-- Voice and card. The card text is short and big; the voice is the line.
local function Call(key, card)
    if not Cues.On() then return end
    if ns.Dwarf then ns.Dwarf.Say(key, true) end
    if card then Cues.ShowCard(card) end
end

---------------------------------------------------------------------------
-- A repeater: says a line now and every few seconds while still() holds
---------------------------------------------------------------------------
local tokens = {}
function Cues.Repeat(id, every, max, key, card, still)
    local token = {}
    tokens[id] = token
    local n = 0
    local function Step()
        if tokens[id] ~= token then return end
        if n >= max or not still() then tokens[id] = nil; return end
        n = n + 1
        Call(key, card)
        After(every, Step)
    end
    Step()
    Cues.state[id] = n
end
function Cues.Stop(id) tokens[id] = nil end
function Cues.Running(id) return tokens[id] ~= nil end

---------------------------------------------------------------------------
-- The call card (under the core cluster) and the ribbon (above it)
---------------------------------------------------------------------------
local function Frames()
    if Cues.card then return end
    local anchor = ns.ActionBars.coreFrame or UIParent
    local r, g, b = ns.ActionBars.ClassColor()

    -- the call card: above the pill, over the bar (1.10.0)
    local card = CreateFrame("Frame", "CoinwrightCallCard", UIParent)
    card:SetSize(ns.Hud.PX(340), ns.Hud.PX(46))
    card:SetPoint("BOTTOM", anchor, "TOP", 0, ns.Hud.PX(96))
    card:SetFrameStrata("HIGH")
    local glow = card:CreateTexture(nil, "BACKGROUND", nil, -8)
    glow:SetPoint("TOPLEFT", -ns.Hud.PX(40), ns.Hud.PX(4)); glow:SetPoint("BOTTOMRIGHT", ns.Hud.PX(40), -ns.Hud.PX(4))
    ns.Hud.Art(glow, "glow")
    ns.Hud.Panel(card, 0.82)
    local edge = card:CreateTexture(nil, "BORDER")
    edge:SetPoint("TOPLEFT"); edge:SetPoint("BOTTOMLEFT"); edge:SetWidth(3)
    edge:SetColorTexture(r, g, b, 1)
    card.edge = edge
    card.text = card:CreateFontString(nil, "OVERLAY")
    ns.Theme.SetFont(card.text, "bold", ns.Hud.PX(20), "OUTLINE")
    card.text:SetPoint("LEFT", 16, 0); card.text:SetPoint("RIGHT", -10, 0)
    card.text:SetJustifyH("CENTER")
    card.text:SetTextColor(1, 1, 1)
    card.hideAt = false
    card:SetScript("OnUpdate", function(self)
        if self.hideAt and Now() >= self.hideAt then self.hideAt = false; self:Hide() end
    end)
    card:Hide()
    Cues.card = card

    -- the "before you pull" pill (1.10.0): one dark pill over the bar with
    -- the quest tracker's gold glow behind it, the icon of what's missing,
    -- and its name ("+1 more" when there are several)
    local H = ns.Hud
    local PX = H.PX
    local ribbon = CreateFrame("Frame", "CoinwrightRibbon", UIParent)
    ribbon:SetSize(PX(350), PX(40))
    ribbon:SetPoint("BOTTOM", anchor, "TOP", 0, PX(46))
    ribbon.glow = ribbon:CreateTexture(nil, "BACKGROUND", nil, -8)
    ribbon.glow:SetPoint("TOPLEFT", -PX(40), PX(2))
    ribbon.glow:SetPoint("BOTTOMRIGHT", PX(40), -PX(2))
    H.Art(ribbon.glow, "glow")
    ribbon.glow:SetAlpha(0.6)
    H.Panel(ribbon, 0.7)
    ribbon.icon = ribbon:CreateTexture(nil, "ARTWORK")
    ribbon.icon:SetSize(PX(28), PX(28))
    ribbon.icon:SetPoint("LEFT", PX(8), 0)
    ribbon.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    ribbon.frame = ribbon:CreateTexture(nil, "OVERLAY")
    ribbon.frame:SetSize(PX(28) * 96 / 78, PX(28) * 96 / 78)
    ribbon.frame:SetPoint("CENTER", ribbon.icon, "CENTER")
    H.Art(ribbon.frame, "frame")
    ribbon.title = H.Text(ribbon, 12, "bold", { 1, 0.82, 0 })
    ribbon.title:SetPoint("LEFT", PX(48), 0)
    ribbon.title:SetText("BEFORE YOU PULL")
    ribbon.what = H.Text(ribbon, 16, "bold", { 1, 1, 1 })
    ribbon.what:SetPoint("LEFT", ribbon.title, "RIGHT", PX(12), 0)
    ribbon.why = H.Text(ribbon, 13, "body", { 1, 0.59, 0.47 })
    ribbon.why:SetPoint("LEFT", ribbon.what, "RIGHT", PX(8), 0)
    ribbon.chips = {}
    ribbon:Hide()
    Cues.ribbon = ribbon
end

function Cues.ShowCard(text, seconds)
    Frames()
    local c = Cues.card
    local r, g, b = ns.ActionBars.ClassColor()
    c.edge:SetColorTexture(r, g, b, 1)
    c.text:SetText(text)
    c.hideAt = Now() + (seconds or 3.5)
    c:Show()
end

---------------------------------------------------------------------------
-- Procs and five points
---------------------------------------------------------------------------
local function KeyText(rung)
    for _, b in ipairs(rung or {}) do
        local t = b.cwKey and Safe(b.cwKey.GetText, b.cwKey)
        if type(t) == "string" and t ~= "" then return t end
    end
end

function Cues.Proc(spellID)
    if spellID == nil or Secret(spellID) then return end
    local name = Safe(C_Spell and C_Spell.GetSpellName, spellID)
    if name == nil or Secret(name) then return end
    local key = ns.JobData.procs[name]
    local rung = ns.ActionBars.Lit()[spellID]
    -- other lit spells are only called when they sit on your bars
    if not key then
        if not rung or #rung == 0 then return end
        key = "procGeneric"
    end
    local where = KeyText(rung)
    local card = string.upper(name) .. (where and ("  -  press " .. where) or "")
    Cues.Repeat("proc" .. spellID, PROC_EVERY, PROC_MAX, key, card, function()
        return ns.ActionBars.Lit()[spellID] ~= nil
    end)
end

function Cues.ProcOut(spellID)
    if spellID == nil or Secret(spellID) then return end
    Cues.Stop("proc" .. spellID)
end

function Cues.Combo()
    local cp = ns.ActionBars.combo
    if not ns.JobData.combo[Class()] or cp == nil then return end
    if cp >= 5 then
        if not Cues.Running("combo") then
            Cues.Repeat("combo", COMBO_EVERY, COMBO_MAX, "comboFive", "FIVE POINTS  -  FINISHER", function()
                local now = ns.ActionBars.combo
                return now ~= nil and now >= 5
            end)
        end
    else
        Cues.Stop("combo")
    end
end

---------------------------------------------------------------------------
-- Before you pull: missing buffs and low supplies (out of combat only)
---------------------------------------------------------------------------
local function HasAura(name)
    local UA = C_UnitAuras
    if UA and UA.GetAuraDataBySpellName then
        local a = Safe(UA.GetAuraDataBySpellName, "player", name, "HELPFUL")
        if a ~= nil then return true end
    end
    if AuraUtil and AuraUtil.FindAuraByName then
        return Safe(AuraUtil.FindAuraByName, name, "player", "HELPFUL") ~= nil
    end
    return false
end

local function BagItems()
    local out = {}
    if not C_Container then return out end
    for bag = 0, 4 do
        for slot = 1, Safe(C_Container.GetContainerNumSlots, bag) or 0 do
            local info = Safe(C_Container.GetContainerItemInfo, bag, slot)
            if info and info.itemID then
                local name = Safe(C_Item.GetItemInfo, info.itemID) or info.itemName or ""
                out[#out + 1] = { id = info.itemID, name = name, count = info.stackCount or 1 }
            end
        end
    end
    return out
end

local function Known()
    local set = {}
    for _, sp in ipairs(ns.Bars.KnownSpells()) do if sp.name then set[sp.name] = true end end
    return set
end

local function HasFirstAid()
    for _, p in ipairs(ns.Character.ReadProfessions()) do
        if p.key == "First Aid" then return true end
    end
    return false
end

local function UsesMana()
    local t = Safe(UnitPowerType, "player")
    return t == 0
end

local function AmmoCount()
    local slot = Safe(GetInventorySlotInfo, "AMMOSLOT")
    if not slot then return nil end
    return Safe(GetInventoryItemCount, "player", slot)
end

-- What's missing now: a list of { label, say, kind }
function Cues.Missing()
    local out = {}
    if InCombat() then return out end
    local class = Class()
    local known = Known()
    local bags = BagItems()
    for _, buff in ipairs(ns.JobData.buffs[class] or {}) do
        if buff.any then
            local can, has, spell = false, false, nil
            for _, n in ipairs(buff.any) do
                if known[n] then can = true; spell = spell or n end
                if HasAura(n) then has = true end
            end
            if can and not has then out[#out + 1] = { label = buff.label, say = buff.say, kind = "buff", spell = spell } end
        elseif buff.weapon then
            local can = false
            for _, n in ipairs(buff.weapon) do
                if known[n] then can = true end
                for _, it in ipairs(bags) do if it.name:find(n, 1, true) then can = true end end
            end
            local hasMain = Safe(GetWeaponEnchantInfo)
            if can and not hasMain then out[#out + 1] = { label = buff.label, say = buff.say, kind = "buff" } end
        end
    end
    local level = Safe(UnitLevel, "player") or 1
    local belt = ns.Supplies and ns.Supplies.On()
    for _, sup in ipairs(ns.JobData.supplies) do
        local count
        if belt and (sup.kind == "bandage" or sup.kind == "drink") then sup = { when = "belt" } end -- the supply belt shows these
        if sup.when == "firstaid" and HasFirstAid() then
            count = 0
            for _, it in ipairs(bags) do if ns.Bars.ConsumableKind(it.id, it.name) == "bandage" then count = count + it.count end end
        elseif sup.when == "mana" and UsesMana() and level >= 5 then
            count = 0
            for _, it in ipairs(bags) do if ns.Bars.ConsumableKind(it.id, it.name) == "drink" then count = count + it.count end end
        elseif sup.when == "HUNTER" and class == "HUNTER" then
            count = AmmoCount()
        elseif sup.when == "WARLOCK" and class == "WARLOCK" and known["Drain Soul"] then
            count = Safe(C_Item.GetItemCount, 6265) or 0
        end
        if count ~= nil and not Secret(count) and count < sup.low then
            out[#out + 1] = { label = sup.label .. " " .. count, say = sup.say, kind = "supply",
                icon = (sup.when == "firstaid" and "bandage") or (sup.when == "mana" and "drink") or (sup.when == "HUNTER" and "ammo") or "shard" }
        end
    end
    return out
end

local SUPPLY_ICON = { bandage = "INV_Misc_Bandage_15", drink = "INV_DRINK_07", ammo = "INV_Ammo_Arrow_02", shard = "INV_Misc_Gem_Amethyst_02" }

function Cues.UpdateRibbon()
    Frames()
    local rb = Cues.ribbon
    if InCombat() or not Cues.On() then rb:Hide(); return {} end
    local missing = Cues.Missing()
    Cues.missing = missing
    local first = missing[1]
    if first then
        local icon = first.spell and C_Spell and C_Spell.GetSpellTexture and Safe(C_Spell.GetSpellTexture, first.spell)
        if type(icon) ~= "number" and type(icon) ~= "string" then
            icon = "Interface\\Icons\\" .. (SUPPLY_ICON[first.icon or ""] or (first.kind == "buff" and "Ability_Warrior_BattleShout") or "INV_Misc_QuestionMark")
        end
        rb.icon:SetTexture(icon)
        rb.what:SetText(first.label)
        rb.why:SetText((first.kind == "buff" and "missing" or "low") .. (#missing > 1 and string.format("  +%d more", #missing - 1) or ""))
        local w = ns.Hud.PX(48 + 12 + 16) + (Safe(rb.title.GetStringWidth, rb.title) or 120) + (Safe(rb.what.GetStringWidth, rb.what) or 100) + (Safe(rb.why.GetStringWidth, rb.why) or 60) + ns.Hud.PX(8)
        if type(w) == "number" then rb:SetWidth(math.max(ns.Hud.PX(300), w)) end
    end
    rb:SetShown(first ~= nil)
    return missing
end

-- Say the first missing thing, then once a minute until it's all fixed.
function Cues.NagPull()
    if InCombat() or Cues.Running("pull") then return end
    local first = Cues.UpdateRibbon()[1]
    if not first then return end
    local key = first.say
    Cues.Repeat("pull", RIBBON_EVERY, 30, key, nil, function()
        if InCombat() then return false end
        local m = Cues.UpdateRibbon()
        if not m[1] then return false end
        key = m[1].say
        return true
    end)
end

---------------------------------------------------------------------------
-- After the kill: drink, eat or bandage, then "ready"
---------------------------------------------------------------------------
local function Fraction(cur, max)
    if Secret(cur) or Secret(max) or type(cur) ~= "number" or type(max) ~= "number" or max == 0 then return nil end
    return cur / max
end

function Cues.Levels()
    local hp = Fraction(Safe(UnitHealth, "player"), Safe(UnitHealthMax, "player"))
    local mana = UsesMana() and Fraction(Safe(UnitPower, "player", 0), Safe(UnitPowerMax, "player", 0)) or nil
    return hp, mana
end

local function Sitting()
    for _, n in ipairs({ "Food", "Drink", "Refreshment", "Food & Drink", "First Aid" }) do
        if HasAura(n) then return true end
    end
    return false
end

-- Which line fits now, or nil when you're fine.
function Cues.AfterKey()
    local hp, mana = Cues.Levels()
    local have = {}
    for _, it in ipairs(BagItems()) do
        local k = ns.Bars.ConsumableKind(it.id, it.name)
        if k then have[k] = true end
    end
    if mana and mana < MANA_LOW then
        return have.drink and "afterDrink" or "afterRest", have.drink and "DRINK UP" or "REST UP"
    end
    if hp and hp < HEALTH_LOW then
        if have.food then return "afterEat", "EAT UP" end
        if have.bandage and HasFirstAid() then return "afterBandage", "BANDAGE UP" end
        return "afterRest", "REST UP"
    end
    return nil
end

local function ToppedUp()
    local hp, mana = Cues.Levels()
    return (hp == nil or hp >= TOPPED) and (mana == nil or mana >= TOPPED)
end

function Cues.AfterKill()
    if not Cues.On() then return end
    local key, card = Cues.AfterKey()
    if not key then return end
    Cues.waitingReady = true
    Cues.Repeat("after", AFTER_EVERY, AFTER_MAX, key, card, function()
        return not InCombat() and not Sitting() and not ToppedUp()
    end)
end

-- Checked every few seconds out of combat: "ready" once you're topped up.
function Cues.CheckReady()
    if not Cues.waitingReady or InCombat() then return end
    if ToppedUp() then
        Cues.waitingReady = false
        Cues.Stop("after")
        Call("readyPull", "READY  -  PULL")
    end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
ns.On("PROC_LIT", function(id) ns.Try("cues", function() Cues.Proc(id) end) end)
ns.On("PROC_OUT", function(id) ns.Try("cues", function() Cues.ProcOut(id) end) end)
ns.RegisterEvent("UNIT_POWER_FREQUENT", function(_, unit)
    if unit == "player" then ns.Try("cues", Cues.Combo) end
end)
ns.RegisterEvent("PLAYER_REGEN_DISABLED", function()
    Cues.Stop("pull"); Cues.Stop("after"); Cues.waitingReady = false
    if Cues.ribbon then Cues.ribbon:Hide() end
end)
ns.RegisterEvent("PLAYER_REGEN_ENABLED", function()
    Cues.Stop("combo")
    -- give the game a moment to unlock health and mana
    After(1, function() ns.Try("cues", function() Cues.AfterKill(); Cues.UpdateRibbon() end) end)
end)
ns.RegisterEvent("PLAYER_TARGET_CHANGED", function()
    if InCombat() or not Cues.On() then return end
    local hostile = Safe(UnitCanAttack, "player", "target") and not Safe(UnitIsDead, "target")
    if hostile then ns.Try("cues", Cues.NagPull) end
end)
local pendingRibbon = false
local function SoonRibbon()
    if pendingRibbon or InCombat() then return end
    pendingRibbon = true
    After(0.5, function() pendingRibbon = false; ns.Try("cues", Cues.UpdateRibbon) end)
end
ns.RegisterEvent("UNIT_AURA", function(_, unit) if unit == "player" then SoonRibbon(); ns.Try("cues", Cues.CheckReady) end end)
ns.RegisterEvent("BAG_UPDATE_DELAYED", SoonRibbon)
ns.RegisterEvent("UNIT_HEALTH", function(_, unit) if unit == "player" then ns.Try("cues", Cues.CheckReady) end end)
ns.On("BARS_BUILT", function()
    if Cues.card then
        Cues.card:ClearAllPoints(); Cues.card:SetPoint("BOTTOM", ns.ActionBars.coreFrame, "TOP", 0, ns.Hud.PX(96))
        Cues.ribbon:ClearAllPoints(); Cues.ribbon:SetPoint("BOTTOM", ns.ActionBars.coreFrame, "TOP", 0, ns.Hud.PX(46))
    end
    After(2, function() ns.Try("cues", Cues.UpdateRibbon) end)
end)

function Cues.Report(add)
    add("Cues %s; missing before a pull: %s", Cues.On() and "on" or "off", (function()
        local t = {}
        for _, m in ipairs(Cues.missing or {}) do t[#t + 1] = m.label end
        return #t > 0 and table.concat(t, ", ") or "nothing"
    end)())
    local hp, mana = Cues.Levels()
    add("Health read out of combat: %s; mana: %s", hp and string.format("%d%%", hp * 100) or "not readable",
        mana and string.format("%d%%", mana * 100) or "none or not readable")
end
