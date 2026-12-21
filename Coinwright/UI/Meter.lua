--[[
  Coinwright - The meter (Joey, 2026-12-21: always on screen)
  A small dark strip in your class colour:

    METER   11,400 XP/h   2g 15s/h   Level 17 in 26 min   Gold on target

  XP and gold per hour count the whole session (since you logged in).
  "Gold on target" is the gold target for your level (Wayfinder/Gold.lua);
  below it, the strip says how far behind you are. Drag it anywhere;
  /cw meter hides or shows it. Hover for the session card.
]]

local _, ns = ...
local T = ns.Theme

local Meter = {}
ns.Meter = Meter

local function Settings()
    local s = ns.db.settings
    s.meter = s.meter or {}
    if s.meter.shown == nil then s.meter.shown = true end
    return s.meter
end

local function Short(copper)
    copper = math.floor(copper or 0)
    local g, s = math.floor(copper / 10000), math.floor(copper / 100) % 100
    if g > 0 then return string.format("%dg %02ds", g, s) end
    return string.format("%ds %02dc", s, copper % 100)
end
Meter.Short = Short

-- The words on the strip, as a list of { text, r, g, b }.
function Meter.Parts()
    local out = {}
    local s = ns.Stats.Session()
    local p = ns.Hearth.Progress()
    out[#out + 1] = { s.xpPerHour and (ns.Thousands(s.xpPerHour) .. " XP/h") or "XP/h after 5 min", 0.93, 0.95, 0.97 }
    out[#out + 1] = { s.goldPerHour and (Short(s.goldPerHour) .. "/h") or ("+" .. Short(s.earned)), 0.95, 0.76, 0.31 }
    local rec = ns.Character.GetCurrent()
    if p.minutesToNext and rec then
        out[#out + 1] = { string.format("Level %d in %d min", (rec.level or 1) + 1, math.floor(p.minutesToNext + 0.5)), 0.79, 0.82, 0.85 }
    end
    local st = ns.GoldPlan and ns.GoldPlan.Status(rec)
    if st and st.target and st.target > 0 then
        if st.ratio >= 0.9 then
            out[#out + 1] = { "Gold on target", 0.56, 0.94, 0.71 }
        else
            out[#out + 1] = { string.format("Gold %d%% of target", math.floor(st.ratio * 100)), 1, 0.77, 0.54 }
        end
    end
    return out
end

local function Create()
    local f = CreateFrame("Frame", "CoinwrightMeter", UIParent)
    f:SetSize(520, 34)
    f:SetFrameStrata("LOW")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, rel, x, y = self:GetPoint()
        Settings().pos = { point, rel, x, y }
    end)
    local pos = Settings().pos
    if pos then f:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4]) else f:SetPoint("TOP", UIParent, "TOP", 0, -8) end
    ns.Hud.Panel(f) -- the same dark panel as the route's side panel (1.10.0)
    f.edge = f:CreateTexture(nil, "BORDER")
    f.edge:SetPoint("BOTTOMLEFT", 8, 0); f.edge:SetPoint("BOTTOMRIGHT", -8, 0); f.edge:SetHeight(1)
    f.label = T.Text(f, 12, "bold", { 0.68, 0.72, 0.76 })
    f.label:SetPoint("LEFT", 12, 0)
    f.label:SetText("METER")
    f.parts = {}
    f:SetScript("OnEnter", function(self) Meter.Tooltip(self) end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return f
end

function Meter.Update()
    if not ns.db then return end
    local f = Meter.frame
    if not Settings().shown then if f then f:Hide() end return end
    -- 1.10.0: while the route's side panel is up, your pace is in it
    local side = ns.Navigator and ns.Navigator.frame and ns.Navigator.frame.side
    if side and side:IsShown() then if f then f:Hide() end return end
    f = f or Create()
    Meter.frame = f
    local r, g, b = ns.Portrait.ClassColor()
    f.edge:SetColorTexture(r, g, b, 1)
    local x = 12 + (f.label:GetStringWidth() or 50) + 16
    local parts = Meter.Parts()
    for i, part in ipairs(parts) do
        local fs = f.parts[i]
        if not fs then
            fs = T.Text(f, 15, "bold")
            fs:SetWordWrap(false)
            f.parts[i] = fs
        end
        fs:SetText(part[1])
        fs:SetTextColor(part[2], part[3], part[4])
        fs:ClearAllPoints()
        fs:SetPoint("LEFT", x, 0)
        fs:Show()
        x = x + (fs:GetStringWidth() or 100) + 18
    end
    for i = #parts + 1, #f.parts do f.parts[i]:Hide() end
    f:SetWidth(math.max(200, x))
    f:Show()
    Meter.last = parts
end

-- The session card, on hover.
function Meter.Tooltip(owner)
    local s = ns.Stats.Session()
    GameTooltip:SetOwner(owner, "ANCHOR_BOTTOM")
    GameTooltip:AddLine(string.format("This session: %d min", math.floor(s.minutes)), 1, 0.82, 0.3)
    GameTooltip:AddDoubleLine("XP gained", ns.Thousands(s.xp), 0.8, 0.8, 0.8, 1, 1, 1)
    GameTooltip:AddDoubleLine("Gold earned", ns.FormatMoney(s.earned), 0.8, 0.8, 0.8, 1, 1, 1)
    for _, src in ipairs({ { "quests", "From quests" }, { "loot", "Loot and pick-ups" }, { "vendor", "Sold to vendors" }, { "mail", "Mail and Auction House" } }) do
        local v = s.by[src[1]] or 0
        if v > 0 then GameTooltip:AddDoubleLine("   " .. src[2], ns.FormatMoney(v), 0.7, 0.7, 0.7, 1, 1, 1) end
    end
    GameTooltip:AddDoubleLine("Gold spent", ns.FormatMoney(s.spent), 0.8, 0.8, 0.8, 1, 1, 1)
    local rec = ns.Character.GetCurrent()
    local xpU, goldU = ns.Stats.Usual(rec and rec.level)
    if xpU then GameTooltip:AddDoubleLine("Your usual at this level", string.format("%s XP/h, %s/h", ns.Thousands(xpU), Short(goldU)), 0.8, 0.8, 0.8, 0.56, 0.94, 0.71) end
    local st = ns.GoldPlan and ns.GoldPlan.Status(rec)
    if st then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Gold target: " .. ns.GoldPlan.Line(st), 1, 1, 1)
        for _, l in ipairs(ns.GoldPlan.Breakdown(st)) do GameTooltip:AddLine("   " .. l, 0.8, 0.8, 0.8, true) end
    end
    GameTooltip:AddLine("Drag to move. /cw meter hides it.", 0.6, 0.6, 0.6)
    GameTooltip:Show()
end

function Meter.Toggle()
    local s = Settings()
    s.shown = not s.shown
    Meter.Update()
    ns.Print(s.shown and "Meter on." or "Meter hidden. /cw meter shows it again.")
end

ns.On("PLAYER_READY", function()
    Meter.Update()
    if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(5, function() ns.Try("meter", Meter.Update) end) end
end)
ns.RegisterEvent("PLAYER_MONEY", function() ns.Try("meter", Meter.Update) end)
