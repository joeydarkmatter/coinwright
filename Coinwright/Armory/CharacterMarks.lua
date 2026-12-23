--[[
  Coinwright - Marks on the game's own Character window (C key)
  The same marks as the Gear page, on the game's own slot buttons: a green
  tick for the best Coinwright can find at your level, a gold arrow when
  something better is out there, red for an empty slot. Hovering a slot
  adds Coinwright's lines to the game's tooltip. A small "Check my gear"
  button sits under the window.

  Only overlays are added: the game's buttons keep working as always.
]]

local _, ns = ...

local Marks = {}
ns.CharacterMarks = Marks

Marks.BUTTONS = {
    [1] = "CharacterHeadSlot", [2] = "CharacterNeckSlot", [3] = "CharacterShoulderSlot", [15] = "CharacterBackSlot",
    [5] = "CharacterChestSlot", [9] = "CharacterWristSlot", [10] = "CharacterHandsSlot", [6] = "CharacterWaistSlot",
    [7] = "CharacterLegsSlot", [8] = "CharacterFeetSlot", [11] = "CharacterFinger0Slot", [12] = "CharacterFinger1Slot",
    [13] = "CharacterTrinket0Slot", [14] = "CharacterTrinket1Slot", [16] = "CharacterMainHandSlot",
    [17] = "CharacterSecondaryHandSlot", [18] = "CharacterRangedSlot",
}
local ICONS = {
    best = "Interface\\RaidFrame\\ReadyCheck-Ready",
    upgrade = "Interface\\PetBattles\\BattleBar-AbilityBadge-Strong",
    empty = "Interface\\RaidFrame\\ReadyCheck-NotReady",
}

local function On() return not ns.db or ns.db.settings.characterMarks ~= false end

local function Mark(button)
    if type(button.cwGearMark) == "table" then return button.cwGearMark end
    local t = button:CreateTexture(nil, "OVERLAY", nil, 7)
    t:SetSize(16, 16)
    t:SetPoint("TOPRIGHT", 3, 3)
    button.cwGearMark = t
    return t
end

function Marks.Update()
    if not ns.db or not ns.BiS then return end
    local rec = ns.Character.GetCurrent()
    for slot, name in pairs(Marks.BUTTONS) do
        local b = _G[name]
        if b and b.CreateTexture then
            local t = Mark(b)
            local icon = On() and rec and rec.bis and ICONS[ns.BiS.SlotStatus(slot, rec)]
            if icon then t:SetTexture(icon); t:Show() else t:Hide() end
        end
    end
end

local hooked = false
function Marks.Hook()
    if hooked then return end
    local any = false
    for slot, name in pairs(Marks.BUTTONS) do
        local b = _G[name]
        if b and b.HookScript then
            any = true
            b:HookScript("OnEnter", function(self)
                if not On() or not ns.GearPage or not GameTooltip:IsOwned(self) then return end
                for _, l in ipairs(ns.GearPage.SlotLines(slot)) do GameTooltip:AddLine(l[1], l[2], l[3], l[4], true) end
                GameTooltip:Show()
            end)
        end
    end
    if not any then return end
    hooked = true
    local frame = _G.PaperDollFrame or _G.CharacterFrame
    if frame and frame.HookScript then frame:HookScript("OnShow", function() ns.Try("character marks", Marks.Update) end) end
    if _G.CharacterFrame and ns.Widgets then
        local b = ns.Widgets.Button(_G.CharacterFrame, "Coinwright: check my gear", 220, function() ns.BiS.Check() end)
        b:SetPoint("TOPLEFT", _G.CharacterFrame, "BOTTOMLEFT", 4, -2)
        Marks.button = b
    end
    Marks.Update()
end

ns.On("PLAYER_READY", function() ns.Try("character marks", Marks.Hook) end)
ns.RegisterEvent("ADDON_LOADED", function(_, name)
    if type(name) == "string" and name:find("^Blizzard_") then ns.Try("character marks", Marks.Hook) end
end)
ns.On("BIS_UPDATED", function() ns.Try("character marks", Marks.Update) end)
ns.RegisterEvent("PLAYER_EQUIPMENT_CHANGED", function() C_Timer.After(0.5, function() ns.Try("character marks", Marks.Update) end) end)
