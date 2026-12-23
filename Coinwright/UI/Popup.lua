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
    local f = CreateFrame("Frame", "CoinwrightPopup", UIParent, "BackdropTemplate")
    f:SetWidth(WIDTH)
    f:SetPoint("CENTER", 0, 120)
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    f:Hide()
    table.insert(UISpecialFrames, "CoinwrightPopup")

    T.Skin(f, "parchment") -- the game's parchment in a gold-trimmed frame
    -- Coinwright himself, just outside the left edge, talking as he speaks
    f.portrait = ns.Portrait.Create(f, 84)
    f.portrait:SetPoint("TOPRIGHT", f, "TOPLEFT", 10, -6)

    f.title = T.Text(f, 22, "title", C.gold)
    f.title:SetPoint("TOP", 0, -30)
    f.title:SetJustifyH("CENTER")

    -- the message scrolls when it's long, so the scroll never outgrows the screen
    f.holder = CreateFrame("Frame", nil, f)
    f.holder:SetPoint("TOP", f.title, "BOTTOM", 0, -12)
    f.holder:SetWidth(WIDTH - 70)
    f.scroll, f.child = T.ScrollArea(f.holder, WIDTH - 70)
    f.text = T.Text(f.child, 13, "body", C.ink)
    f.text:SetPoint("TOPLEFT", 0, 0)
    f.text:SetWidth(WIDTH - 90)
    f.text:SetJustifyH("CENTER")
    f.text:SetSpacing(3)

    -- always a way out, whatever the size
    f.close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    f.close:SetSize(26, 26)
    f.close:SetPoint("TOPRIGHT", -18, -14)
    f.close:SetFrameLevel((f:GetFrameLevel() or 1) + 10)
    f.close:SetScript("OnClick", function() f:Hide() end)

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
    f:SetScript("OnHide", function()
        f.onAccept, f.onCancel = nil, nil
        f.key = nil
        -- 1.10.0: the next waiting message (the bars question used to be
        -- replaced by "What's new" and never seen)
        f.opts = nil
        if Popup.replacing then return end
        local nextOpts = table.remove(Popup.queue, 1)
        if nextOpts then C_Timer.After(0.3, function() Popup.Show(nextOpts) end) end
    end)
    return f
end

Popup.queue = {}

-- opts.wait (messages Coinwright shows by itself: what's new, the keys
-- question): while another message is open it waits its turn. A message
-- you asked for comes up at once, and a waiting kind it covers comes back
-- after it. opts.key: the same message is never queued twice.
local function Queued(key)
    if not key then return false end
    for _, q in ipairs(Popup.queue) do if q.key == key then return true end end
    return false
end

function Popup.Show(opts)
    Popup.frame = Popup.frame or Create()
    local f = Popup.frame
    if f:IsShown() then
        if opts.key and f.key == opts.key then return end
        if opts.wait then
            if not Queued(opts.key) then table.insert(Popup.queue, opts.first and 1 or #Popup.queue + 1, opts) end
            return
        end
        local covered = f.opts
        if covered and covered.wait and not Queued(covered.key) then table.insert(Popup.queue, 1, covered) end
        f.opts = nil -- not re-queued again by the hide below
        Popup.replacing = true
        f:Hide()
        Popup.replacing = false
    end
    f.opts = opts
    f.key = opts.key
    f.title:SetText(opts.title or "Coinwright")
    local text = opts.text or ""
    local line = opts.dwarf and ns.Dwarf.Say(opts.dwarf, true)
    if line then
        text = "|cffd8c8a8\"" .. line .. "\"|r\n\n" .. text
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
    -- the most the message may take: what fits on your screen with the
    -- title, buttons and rollers (about 85% of the screen)
    local chrome = 30 + 34 + 12 + 28 + 34 + 30 + 60
    local maxText = math.max(80, T.ScreenHeight(0) * 0.85 - chrome)
    local textH = f.text:GetStringHeight() + 4
    local shown = math.min(textH, maxText)
    f.holder:SetHeight(shown)
    f.child:SetHeight(textH)
    f.scroll:SetVerticalScroll(0)
    if f.scroll.Update then f.scroll.Update() end
    f:SetHeight(30 + 34 + shown + 12 + 28 + 34 + 30)
    f:ClearAllPoints()
    f:SetPoint("CENTER", 0, shown < maxText and 120 or 0)
    f:Show()
    PlaySound(SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPEN or 850)
end
