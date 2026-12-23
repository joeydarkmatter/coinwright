--[[
  Coinwright - Minimap button
  A coin on the edge of the minimap. Left-click opens the journal (or
  resumes a paused guide; Shift-click then opens the journal),
  right-click opens the Roster, drag it to move it around the minimap.
  Also hooks into the game's Addon Compartment menu if present.
]]

local ADDON_NAME, ns = ...

local Minimap_ = _G.Minimap
local MinimapButton = {}
ns.MinimapButton = MinimapButton

local function UpdatePosition(button)
    local angle = math.rad(ns.db.settings.minimap.angle or 215)
    local radius = (Minimap_:GetWidth() / 2) + 5
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap_, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

local function OnDragUpdate(button)
    local mx, my = Minimap_:GetCenter()
    local cx, cy = GetCursorPosition()
    local scale = Minimap_:GetEffectiveScale()
    cx, cy = cx / scale, cy / scale
    ns.db.settings.minimap.angle = math.deg(math.atan2(cy - my, cx - mx)) % 360
    UpdatePosition(button)
end

local function ShowTooltip(owner)
    GameTooltip:SetOwner(owner, "ANCHOR_LEFT")
    GameTooltip:SetText("Coinwright", 0.83, 0.63, 0.09)
    local rec = ns.Character.GetCurrent()
    if rec then
        GameTooltip:AddLine(string.format("%s, level %d", rec.name or "?", rec.level or 0), 1, 1, 1)
        for _, prof in ipairs(rec.professions or {}) do
            GameTooltip:AddDoubleLine(prof.name, string.format("%d / %d", prof.rank or 0, prof.maxRank or 0), 0.9, 0.9, 0.9, 1, 1, 1)
        end
    end
    GameTooltip:AddLine(" ")
    local paused = ns.Guide and ns.Guide.Paused()
    if paused then
        GameTooltip:AddLine("Guide paused at: " .. (paused.title or "?"), 1, 0.82, 0.1, true)
        GameTooltip:AddLine("Left-click: resume the guide", 0.6, 0.8, 1)
        GameTooltip:AddLine("Shift-click: open the journal", 0.6, 0.8, 1)
    else
        GameTooltip:AddLine("Left-click: open the journal", 0.6, 0.8, 1)
    end
    GameTooltip:AddLine("Right-click: open the Roster", 0.6, 0.8, 1)
    GameTooltip:AddLine("Drag: move this button", 0.6, 0.8, 1)
    GameTooltip:Show()
end

function MinimapButton.Create()
    if MinimapButton.button or not Minimap_ then return end

    local b = CreateFrame("Button", "CoinwrightMinimapButton", Minimap_)
    b:SetSize(31, 31)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(8)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")
    b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local bg = b:CreateTexture(nil, "BACKGROUND")
    bg:SetSize(20, 20)
    bg:SetPoint("CENTER")
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")

    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetSize(18, 18)
    icon:SetPoint("CENTER")
    icon:SetTexture("Interface\\Icons\\INV_Misc_Coin_02")
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    local border = b:CreateTexture(nil, "OVERLAY")
    border:SetSize(52, 52)
    border:SetPoint("TOPLEFT")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

    b:SetScript("OnClick", function(_, mouse)
        if mouse == "RightButton" then
            ns.Journal.Toggle("roster")
        elseif ns.Guide.Paused() and not (IsShiftKeyDown and IsShiftKeyDown()) then
            ns.Guide.Resume()
        else
            ns.Journal.Toggle()
        end
    end)
    b:SetScript("OnDragStart", function(self) self:SetScript("OnUpdate", OnDragUpdate) end)
    b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    b:SetScript("OnEnter", ShowTooltip)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)

    MinimapButton.button = b
    UpdatePosition(b)
    MinimapButton.UpdateVisibility()
end

function MinimapButton.UpdateVisibility()
    local b = MinimapButton.button
    if not b then return end
    b:SetShown(not ns.db.settings.minimap.hide)
end

function MinimapButton.Toggle()
    ns.db.settings.minimap.hide = not ns.db.settings.minimap.hide
    MinimapButton.UpdateVisibility()
    return not ns.db.settings.minimap.hide
end

ns.On("PLAYER_READY", MinimapButton.Create)

-- Addon Compartment (the small menu by the minimap in newer clients)
function Coinwright_OnAddonCompartmentClick(_, mouse)
    if mouse == "RightButton" then
        ns.Journal.Toggle("roster")
    else
        ns.Journal.Toggle()
    end
end

function Coinwright_OnAddonCompartmentEnter(_, frame)
    ShowTooltip(frame or UIParent)
end

function Coinwright_OnAddonCompartmentLeave()
    GameTooltip:Hide()
end
