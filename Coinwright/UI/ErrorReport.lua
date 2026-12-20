--[[
  Coinwright - Error report
  /coinwright errors opens a box with every problem Coinwright has hit,
  already selected, so you can press Ctrl+C and paste it to whoever is
  helping you. /coinwright errors clear empties the list.
]]

local _, ns = ...
local T = ns.Theme

local Report = {}
ns.ErrorReport = Report

local function Text()
    local list = (ns.db and ns.db.errors) or ns.errors
    if #list == 0 then return "No problems recorded. Lovely!" end
    local lines = { "Coinwright " .. tostring(ns.version) .. " error report", "" }
    for i, e in ipairs(list) do
        lines[#lines + 1] = string.format("#%d  %s  (version %s, seen %d time%s, %s)", i, e.where, tostring(e.version),
            e.count or 1, (e.count or 1) == 1 and "" or "s", date and date("%Y-%m-%d %H:%M", e.t or 0) or "")
        lines[#lines + 1] = e.text
        lines[#lines + 1] = ""
    end
    return table.concat(lines, "\n")
end

local function Create()
    local f = CreateFrame("Frame", "CoinwrightErrors", UIParent, "BackdropTemplate")
    f:SetSize(560, 380)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    table.insert(UISpecialFrames, "CoinwrightErrors")
    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.08, 0.06, 0.04, 0.95)
    local title = T.Text(f, 16, "title", { 1, 0.82, 0.3 })
    title:SetPoint("TOPLEFT", 14, -12)
    f.title = title
    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 0, 0)
    local scroll = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 14, -40)
    scroll:SetPoint("BOTTOMRIGHT", -32, 14)
    local box = CreateFrame("EditBox", nil, scroll)
    box:SetMultiLine(true)
    box:SetAutoFocus(true)
    box:SetFontObject("ChatFontNormal")
    box:SetWidth(500)
    box:SetScript("OnEscapePressed", function() f:Hide() end)
    scroll:SetScrollChild(box)
    f.box = box
    return f
end

-- Any text in the copy box (also used by /coinwright plan).
function Report.ShowText(heading, text)
    Report.frame = Report.frame or Create()
    local f = Report.frame
    f.title:SetText(heading)
    f.box:SetText(text)
    f:Show()
    f.box:SetFocus()
    f.box:HighlightText()
end

function Report.Show()
    Report.ShowText("Coinwright problems: press Ctrl+C to copy, then paste them to your helper", Text())
end

function Report.Clear()
    wipe(ns.errors)
    if ns.db then ns.db.errors = {} end
    ns.Print("Error list cleared.")
end
