--[[
  Coinwright - Parchment pop-up
  A small scroll in the middle of the screen with a message and one or two
  buttons. Escape closes it (same as the cancel button).

    ns.Popup.Show({
        title = "A Word of Caution",
        text = "...",
        accept = "Sell anyway", onAccept = function() ... end,
        cancel = "Cancel", onCancel = fn,      -- omit for a single OK button (Escape closes without either)
    })
]]

local _, ns = ...
local T = ns.Theme
local C = T.colors

local Popup = {}
ns.Popup = Popup

local WIDTH = 400

local function Create()
    local f = CreateFrame("Frame", "CoinwrightPopup", UIParent)
    f:SetWidth(WIDTH)
    f:SetPoint("CENTER", 0, 120)
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    f:Hide()
    table.insert(UISpecialFrames, "CoinwrightPopup")

    local shade = f:CreateTexture(nil, "BACKGROUND", nil, -8)
    shade:SetTexture(T.media .. "Shadow")
    shade:SetPoint("TOPLEFT", -30, 26)
    shade:SetPoint("BOTTOMRIGHT", 30, -36)
    local base = f:CreateTexture(nil, "BACKGROUND", nil, -7)
    base:SetPoint("TOPLEFT", 16, -4)
    base:SetPoint("BOTTOMRIGHT", -16, 4)
    base:SetColorTexture(unpack(C.parchment))
    local paper = f:CreateTexture(nil, "BACKGROUND", nil, -6)
    paper:SetAllPoints()
    paper:SetTexture(T.media .. "Parchment")
    for _, point in ipairs({ "TOP", "BOTTOM" }) do
        local roller = f:CreateTexture(nil, "ARTWORK", nil, 2)
        roller:SetTexture(T.media .. "Roller")
        roller:SetSize(WIDTH + 60, 60)
        roller:SetPoint("CENTER", f, point, 0, 0)
    end
    local seal = f:CreateTexture(nil, "ARTWORK", nil, 3)
    seal:SetTexture(T.media .. "WaxSeal")
    seal:SetSize(46, 46)
    seal:SetPoint("CENTER", f, "TOPLEFT", 40, -40)

    f.title = T.Text(f, 22, "title", C.gold)
    f.title:SetPoint("TOP", 0, -30)
    f.title:SetJustifyH("CENTER")

    f.text = T.Text(f, 13, "body", C.ink)
    f.text:SetPoint("TOP", f.title, "BOTTOM", 0, -12)
    f.text:SetWidth(WIDTH - 80)
    f.text:SetJustifyH("CENTER")
    f.text:SetSpacing(3)

    f.accept = ns.Widgets.Button(f, "OK", 150, function()
        local fn = f.onAccept
        f:Hide()
        if fn then fn() end
    end)
    f.cancel = ns.Widgets.Button(f, "Cancel", 150, function()
        local fn = f.onCancel
        f:Hide()
        if fn then fn() end
    end)
    f:SetScript("OnHide", function() f.onAccept, f.onCancel = nil, nil end)
    return f
end

function Popup.Show(opts)
    Popup.frame = Popup.frame or Create()
    local f = Popup.frame
    f.title:SetText(opts.title or "Coinwright")
    local text = opts.text or ""
    local line = opts.dwarf and ns.Dwarf.Say(opts.dwarf, true)
    if line then
        text = "|cff5a3a14\"" .. line .. "\"|r\n\n" .. text
    end
    f.text:SetText(text)
    f.onAccept = opts.onAccept
    f.onCancel = opts.onCancel
    f.accept.label:SetText(opts.accept or "OK")
    f.accept:ClearAllPoints()
    f.cancel:ClearAllPoints()
    if opts.cancel then
        f.cancel.label:SetText(opts.cancel)
        f.accept:SetPoint("BOTTOMRIGHT", f, "BOTTOM", -6, 34)
        f.cancel:SetPoint("BOTTOMLEFT", f, "BOTTOM", 6, 34)
        f.cancel:Show()
    else
        f.accept:SetPoint("BOTTOM", f, "BOTTOM", 0, 34)
        f.cancel:Hide()
    end
    f:SetHeight(30 + 34 + f.text:GetStringHeight() + 12 + 28 + 34 + 30)
    f:Show()
    PlaySound(SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPEN or 850)
end
