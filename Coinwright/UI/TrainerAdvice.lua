--[[
  Coinwright - Trainer advice panel
  A parchment list beside the class trainer window: every skill the
  trainer offers, marked Train / Later / Skip for your spec with a one-line
  reason. Skip and Later are greyed, never hidden, so you can still buy
  them yourself in the trainer window.
]]

local _, ns = ...
local T = ns.Theme
local C = T.colors

local A = {}
ns.TrainerAdvice = A

local WIDTH = 300
local COLORS = { train = C.green, later = { 0.55, 0.40, 0.10 }, skip = { 0.45, 0.42, 0.38 } }

local function Build()
    if A.frame then return A.frame end
    local f = CreateFrame("Frame", "CoinwrightTrainerAdvice", UIParent)
    f:SetSize(WIDTH, math.min(420, T.ScreenHeight(80)))
    f:SetClampedToScreen(true)
    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetSize(24, 24)
    close:SetPoint("TOPRIGHT", 0, 0)
    close:SetScript("OnClick", function() f:Hide() end)
    f:SetFrameStrata("DIALOG")
    f:EnableMouse(true)
    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(unpack(C.parchment))
    f.title = T.Text(f, 15, "title", C.gold)
    f.title:SetPoint("TOPLEFT", 12, -10)
    f.title:SetText("Coinwright's advice")
    f.sub = T.Text(f, 10, "body", C.inkSoft)
    f.sub:SetPoint("TOPLEFT", 12, -30)
    f.sub:SetWidth(WIDTH - 24)
    local holder = CreateFrame("Frame", nil, f)
    holder:SetPoint("TOPLEFT", 8, -56)
    holder:SetPoint("BOTTOMRIGHT", -8, 44)
    f.scroll, f.child = T.ScrollArea(holder, WIDTH - 20)
    f.lines = {}
    f.bars = ns.Widgets.Button(f, "Set up my bars", 150, function() if ns.Bars then ns.Bars.Setup() end end)
    f.bars:SetPoint("BOTTOMLEFT", 10, 10)
    f.bars:SetHeight(24)
    A.frame = f
    return f
end

function A.Refresh()
    local f = A.frame
    if not f or not f:IsShown() then return end
    local rec = ns.Character.GetCurrent()
    if not rec then return end
    local spec = ns.Profile.Get(rec).spec or "?"
    f.sub:SetText(string.format("For %s %s. Change the spec on the Profile page.", spec, rec.className or ""))
    for _, fs in ipairs(f.lines) do fs:Hide() end
    local list = ns.Mentor.ReadTrainer() or {}
    local order = { train = 1, later = 2, skip = 3 }
    local rows = {}
    for _, s in ipairs(list) do
        if not s.used then
            local v, why, _, unknown = ns.Mentor.Advice(s.n, rec)
            rows[#rows + 1] = { s = s, v = v, why = why, unknown = unknown }
        end
    end
    table.sort(rows, function(a, b)
        if a.s.ok ~= b.s.ok then return a.s.ok end
        if order[a.v] ~= order[b.v] then return order[a.v] < order[b.v] end
        return (a.s.lvl or 0) < (b.s.lvl or 0)
    end)
    local y, n = -2, 0
    for _, r in ipairs(rows) do
        n = n + 1
        local fs = f.lines[n]
        if not fs then
            fs = T.Text(f.child, 11, "body", C.ink)
            fs:SetWidth(WIDTH - 42)
            f.lines[n] = fs
        end
        local when = r.s.ok and "" or string.format(" (level %d)", r.s.lvl or 0)
        fs:SetText(string.format("|cff%s%s|r  %s%s\n%s", r.v == "train" and "1e5a10" or r.v == "later" and "8c6619" or "736b61",
            ns.Mentor.VERDICT_TEXT[r.v], ns.Mentor.Describe(r.s), when, r.why))
        local col = (r.v ~= "train" or not r.s.ok) and COLORS.skip or C.ink
        fs:SetTextColor(unpack(col))
        fs:SetAlpha(r.v == "skip" and 0.7 or 1)
        fs:ClearAllPoints()
        fs:SetPoint("TOPLEFT", 4, y)
        fs:Show()
        y = y - fs:GetStringHeight() - 6
    end
    if n == 0 then
        n = 1
        local fs = f.lines[1] or T.Text(f.child, 11, "body", C.inkSoft)
        f.lines[1] = fs
        fs:SetWidth(WIDTH - 42)
        fs:SetText("Nothing left to learn here.")
        fs:ClearAllPoints(); fs:SetPoint("TOPLEFT", 4, y); fs:Show()
        y = y - 20
    end
    f.child:SetHeight(-y + 10)
end

function A.Show()
    if not ns.db or ns.db.settings.trainerAdvice == false then return end
    local f = Build()
    local host = _G.ClassTrainerFrame
    f:ClearAllPoints()
    if host and host.IsShown and host:IsShown() then
        f:SetParent(host)
        f:SetPoint("TOPLEFT", host, "TOPRIGHT", 4, 0)
    else
        f:SetParent(UIParent)
        f:SetPoint("LEFT", UIParent, "CENTER", 200, 0)
    end
    f:SetFrameStrata("DIALOG")
    f:Show()
    A.Refresh()
end

function A.Hide() if A.frame then A.frame:Hide() end end
