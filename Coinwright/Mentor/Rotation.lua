--[[
  Coinwright - rotation numbers on your action buttons (Joey, 2026-12-20)
  Big coloured numbers (1 Gold, 2 Purple, 3 Blue, 4 Green) on the buttons
  to press, in priority order. The preset comes from your target before the
  fight (normal, elite, caster, several enemies, one that runs away) and is
  LOCKED from the pull until the fight ends: nothing changes mid-fight, so
  this is never live combat advice.
  Role: your spec, or the Group Finder's role in a group, or the one you set
  on the Profile page. A small button by the action bar switches between
  Coinwright's pick and the plain default order.
]]

local _, ns = ...
local R = ns.RotationData
local S = ns.SpecData

local Rot = {}
ns.Rotation = Rot

local function Safe(fn, ...)
    if type(fn) ~= "function" then return nil end
    local r = { pcall(fn, ...) }
    if not r[1] then return nil end
    for i = 2, #r do
        if issecretvalue and issecretvalue(r[i]) then return nil, "secret" end
    end
    return unpack(r, 2, table.maxn(r))
end

local function Settings() return ns.db and ns.db.settings or {} end

-- What the game told us last time we read the target (for the report).
Rot.last = {}

---------------------------------------------------------------------------
-- Role and the set of presets
---------------------------------------------------------------------------
local function SpecRole(classFile, spec)
    for _, s in ipairs(S.Specs(classFile)) do if s[1] == spec then return s[2] end end
    return "damage"
end

-- Returns role ("damage", "tank", "healer") and where it came from.
function Rot.Role(rec)
    rec = rec or ns.Character.GetCurrent() or {}
    local p = ns.Profile and ns.Profile.Get(rec) or {}
    if p.rotationRole and p.rotationRole ~= "auto" then return p.rotationRole, "you" end
    local inGroup = IsInGroup and Safe(IsInGroup)
    if inGroup then
        local r = Safe(UnitGroupRolesAssigned, "player")
        local map = { TANK = "tank", HEALER = "healer", DAMAGER = "damage" }
        if map[r or ""] then return map[r], "group" end
    end
    local role = SpecRole(rec.classFile, p.spec)
    -- a healer alone still has to kill things
    if role == "healer" and not inGroup then return "damage", "alone" end
    return role, "spec"
end

-- The presets for this class, spec and role, or nil when the class has none yet.
function Rot.Set(rec)
    rec = rec or ns.Character.GetCurrent() or {}
    local sets = R.sets[rec.classFile or ""]
    if not sets then return nil end
    local p = ns.Profile and ns.Profile.Get(rec) or {}
    local role = Rot.Role(rec)
    if role == "healer" and sets.healer then return sets.healer, "healer" end
    if role == "tank" then
        if sets.tank then return sets.tank, "tank" end
        for _, s in ipairs(S.Specs(rec.classFile)) do
            if s[2] == "tank" and sets[s[1]] then return sets[s[1]], s[1] end
        end
    end
    local spec = p.spec
    if spec and sets[spec] and (role ~= "damage" or SpecRole(rec.classFile, spec) ~= "tank") then return sets[spec], spec end
    -- damage with a tank or healer spec: the class's first damage spec
    for _, s in ipairs(S.Specs(rec.classFile)) do
        if s[2] == "damage" and sets[s[1]] then return sets[s[1]], s[1] end
    end
end

---------------------------------------------------------------------------
-- Reading the target (out of combat only) and the pull
---------------------------------------------------------------------------
-- Enemies fighting you right now, from the nameplates. Nil when the game
-- hides them.
function Rot.CountEnemies()
    if not (C_NamePlate and C_NamePlate.GetNamePlates) then return nil, "no nameplate API" end
    local plates = Safe(C_NamePlate.GetNamePlates)
    if type(plates) ~= "table" then return nil, "nameplates hidden" end
    local n, readable = 0, 0
    for _, plate in ipairs(plates) do
        local unit = plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit)
        if unit then
            local hostile = Safe(UnitCanAttack, "player", unit)
            local fighting = Safe(UnitAffectingCombat, unit)
            local threat = UnitThreatSituation and Safe(UnitThreatSituation, "player", unit)
            if hostile ~= nil then readable = readable + 1 end
            if hostile and (threat ~= nil or fighting) and not Safe(UnitIsDead, unit) then n = n + 1 end
        end
    end
    if #plates > 0 and readable == 0 then return nil, "nameplate units hidden" end
    return n, string.format("%d plates", #plates)
end

-- Which preset fits the target. Records what the game answered.
function Rot.PresetFor(unit, enemies)
    unit = unit or "target"
    local last = { at = time and time() or 0 }
    Rot.last = last
    local exists = Safe(UnitExists, unit)
    last.exists = exists
    if enemies and enemies >= 2 then last.why = string.format("%d enemies at the pull", enemies) return "group" end
    if not exists or not Safe(UnitCanAttack, "player", unit) then last.why = "no enemy targeted" return "normal" end
    local class = Safe(UnitClassification, unit)
    local ptype = Safe(UnitPowerType, unit)
    local pmax = Safe(UnitPowerMax, unit, 0)
    local ctype = Safe(UnitCreatureType, unit)
    last.classification, last.powerType, last.powerMax, last.creatureType = class, ptype, pmax, ctype
    last.name = Safe(UnitName, unit)
    if class == "elite" or class == "rareelite" or class == "worldboss" then last.why = "elite" return "elite" end
    if ptype == 0 and (pmax or 0) > 0 then last.why = "uses mana" return "caster" end
    if ctype == "Humanoid" then last.why = "humanoids run at low health" return "fleeing" end
    last.why = "normal"
    return "normal"
end

---------------------------------------------------------------------------
-- The spells to number
---------------------------------------------------------------------------
-- { { name, id, slots = {...}, tier }, ... } up to R.SHOWN, plus the
-- known spells not on your bars (for the report).
function Rot.Pick(rec, preset)
    local set = Rot.Set(rec)
    if not set then return {}, {} end
    if Settings().rotationMode == "default" then preset = "normal" end
    local list = set[preset] or set.normal
    local known = {}
    for _, sp in ipairs(ns.Bars.KnownSpells()) do known[sp.name] = sp.id end
    local out, notOnBars = {}, {}
    for _, name in ipairs(list) do
        local id = known[name]
        if id and #out < R.SHOWN then
            local slots = ns.Bars.SlotsFor and ns.Bars.SlotsFor(id) or {}
            if #slots > 0 then
                out[#out + 1] = { name = name, id = id, slots = slots, tier = #out + 1 }
            else
                notOnBars[#notOnBars + 1] = name
            end
        end
    end
    return out, notOnBars
end

---------------------------------------------------------------------------
-- Drawing the numbers
---------------------------------------------------------------------------
local badges = {}
local toggle -- the small switch by the action bar (below)
local function Badge(button)
    local b = badges[button]
    if b then return b end
    b = CreateFrame("Frame", nil, button)
    b:SetAllPoints(button)
    b:SetFrameLevel((button:GetFrameLevel() or 1) + 8)
    b.text = b:CreateFontString(nil, "OVERLAY")
    if button.cwSkin then
        -- Coinwright's bars: a gem in the top-right corner
        local size = button.cwBig and 26 or 20
        b.gem = b:CreateTexture(nil, "ARTWORK")
        b.gem:SetSize(size, size)
        b.gem:SetPoint("CENTER", b, "TOPRIGHT", -3, -3)
        b.gem:SetTexture("Interface\\Buttons\\WHITE8X8")
        b.gemEdge = b:CreateTexture(nil, "BORDER")
        b.gemEdge:SetSize(size + 4, size + 4)
        b.gemEdge:SetPoint("CENTER", b.gem, "CENTER")
        b.gemEdge:SetColorTexture(0.05, 0.07, 0.09, 1)
        ns.Theme.SetFont(b.text, "bold", button.cwBig and 18 or 14, "")
        b.text:SetPoint("CENTER", b.gem, "CENTER", 0, 0)
        b.text:SetTextColor(0.04, 0.05, 0.07)
    else
        ns.Theme.SetFont(b.text, "bold", 26, "THICKOUTLINE")
        b.text:SetPoint("CENTER", b, "TOP", 0, -12)
        b.text:SetShadowOffset(2, -2)
        b.text:SetShadowColor(0, 0, 0, 1)
    end
    badges[button] = b
    return b
end

Rot.state = { preset = "normal", locked = false, shown = {} }

function Rot.Clear()
    for _, b in pairs(badges) do b:Hide() end
    Rot.state.shown = {}
    if toggle and ns.db and Settings().rotationNumbers == false then toggle:Hide() end
end

function Rot.Draw()
    Rot.Clear()
    if toggle then toggle:SetShown(ns.db and Settings().rotationNumbers ~= false) end
    if not ns.db or Settings().rotationNumbers == false then return end
    local rec = ns.Character.GetCurrent()
    if not rec then return end
    local picks = Rot.Pick(rec, Rot.state.preset)
    for _, p in ipairs(picks) do
        local c = R.COLORS[p.tier]
        for _, slot in ipairs(p.slots) do
            local button = ns.Bars.ButtonFor(slot)
            if button and button.IsVisible and button:IsVisible() then
                local b = Badge(button)
                b.text:SetText(tostring(p.tier))
                if b.gem then b.gem:SetVertexColor(c[1], c[2], c[3]) else b.text:SetTextColor(c[1], c[2], c[3]) end
                b:Show()
                Rot.state.shown[#Rot.state.shown + 1] = { name = p.name, tier = p.tier, slot = slot }
            end
        end
    end
end

-- Out of combat: follow your target. At the pull: count, pick, lock.
function Rot.Update()
    if Rot.state.locked then Rot.Draw() return end -- same preset, bars may have moved
    Rot.state.preset = Rot.PresetFor("target")
    Rot.Draw()
    ns.Fire("ROTATION_CHANGED")
end

function Rot.Pull()
    local n, how = Rot.CountEnemies()
    Rot.lastCount, Rot.lastCountHow = n, how
    Rot.state.preset = Rot.PresetFor("target", n)
    Rot.state.locked = true
    Rot.Draw()
    ns.Fire("ROTATION_CHANGED")
end

function Rot.Unlock()
    Rot.state.locked = false
    Rot.Update()
end

ns.RegisterEvent("PLAYER_TARGET_CHANGED", function() if not Rot.state.locked then ns.Try("rotation", Rot.Update) end end)
ns.RegisterEvent("PLAYER_REGEN_DISABLED", function()
    -- enemies join within a moment of the pull; then the numbers are fixed
    Rot.state.locked = true
    if C_Timer and C_Timer.After then
        C_Timer.After(0.4, function() ns.Try("rotation", Rot.Pull) end)
    else
        ns.Try("rotation", Rot.Pull)
    end
end)
ns.RegisterEvent("PLAYER_REGEN_ENABLED", function() ns.Try("rotation", Rot.Unlock) end)
for _, e in ipairs({ "ACTIONBAR_SLOT_CHANGED", "UPDATE_BONUS_ACTIONBAR", "ACTIONBAR_PAGE_CHANGED", "SPELLS_CHANGED", "GROUP_ROSTER_UPDATE", "PLAYER_ROLES_ASSIGNED" }) do
    ns.RegisterEvent(e, function()
        if Rot.queued then return end
        Rot.queued = true
        C_Timer.After(0.3, function() Rot.queued = false; ns.Try("rotation", Rot.Update) end)
    end)
end
ns.On("PLAYER_READY", function() C_Timer.After(2, function() ns.Try("rotation", Rot.Update); ns.Try("rotation", Rot.ShowToggle) end) end)
ns.On("PROFILE_CHANGED", function() ns.Try("rotation", Rot.Update) end)

---------------------------------------------------------------------------
-- The small switch at the side of the action bar
---------------------------------------------------------------------------
function Rot.ToggleText()
    return Settings().rotationMode == "default" and "Order: default" or "Order: Coinwright"
end

function Rot.SetMode(mode)
    Settings().rotationMode = mode
    if toggle then toggle.label:SetText(Rot.ToggleText()) end
    Rot.Draw()
    ns.Fire("ROTATION_CHANGED")
end

function Rot.ShowToggle()
    if toggle or Settings().rotationNumbers == false then return end
    local AB = ns.ActionBars
    local host = (AB and AB.built and AB.coreFrame) or _G.MainActionBar or _G.MainMenuBar or _G.ActionButton1
    if not host then return end
    toggle = ns.Widgets.Button(UIParent, Rot.ToggleText(), 150, function()
        Rot.SetMode(Settings().rotationMode == "default" and "auto" or "default")
    end)
    toggle:SetHeight(24)
    toggle:SetPoint("RIGHT", host, "LEFT", -24, 0)
    toggle:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Rotation numbers", 0.83, 0.63, 0.09)
        GameTooltip:AddLine("Coinwright: the numbers follow your target (an elite, a caster, several enemies, one that runs away), and stay fixed for the whole fight.", 1, 1, 1, true)
        GameTooltip:AddLine("Default: always the normal order.", 1, 1, 1, true)
        GameTooltip:AddLine("Click to switch. Turn the numbers off in Settings or with /cw rotation off.", 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    toggle:SetScript("OnLeave", function() GameTooltip:Hide() end)
    toggle:Show()
end

---------------------------------------------------------------------------
-- Report
---------------------------------------------------------------------------
function Rot.Report(add)
    local rec = ns.Character.GetCurrent()
    if not rec then return end
    local set, key = Rot.Set(rec)
    local role, from = Rot.Role(rec)
    add("Role %s (from %s), presets: %s, mode %s, numbers %s", role, from, set and key or "none yet for your class",
        Settings().rotationMode or "auto", Settings().rotationNumbers == false and "off" or "on")
    local st = Rot.state
    add("Preset now: %s (%s)%s", st.preset, Rot.last.why or "?", st.locked and ", locked for the fight" or "")
    local l = Rot.last
    add("Target as the game told addons: name %s, classification %s, power type %s, max power %s, creature type %s",
        tostring(l.name), tostring(l.classification), tostring(l.powerType), tostring(l.powerMax), tostring(l.creatureType))
    add("Enemies counted at the last pull: %s (%s)", tostring(Rot.lastCount), tostring(Rot.lastCountHow or "no pull yet"))
    local picks, missing = Rot.Pick(rec, st.preset)
    local parts = {}
    for _, p in ipairs(picks) do parts[#parts + 1] = string.format("%d %s (slot %s)", p.tier, p.name, table.concat(p.slots, "/")) end
    add("Numbered: %s", #parts > 0 and table.concat(parts, ", ") or "nothing")
    if #missing > 0 then add("Known but not on your bars: %s", table.concat(missing, ", ")) end
end

-- Coinwright's bars were built: the gems move onto them, the switch beside the core cluster.
ns.On("BARS_BUILT", function()
    ns.Try("rotation", function()
        Rot.Update()
        local AB = ns.ActionBars
        if toggle and AB and AB.coreFrame then
            toggle:ClearAllPoints()
            toggle:SetPoint("RIGHT", AB.coreFrame, "LEFT", -24, 0)
        end
    end)
end)
