--[[
  Coinwright - Theme
  Colours, fonts and small building blocks for the old-scroll look.
  Change a colour here and the whole journal follows.
]]

local _, ns = ...

local T = {}
ns.Theme = T

T.media = "Interface\\AddOns\\Coinwright\\Media\\"

T.colors = {
    parchment = { 0.88, 0.79, 0.60 },
    ink       = { 0.23, 0.14, 0.06 },
    inkSoft   = { 0.40, 0.28, 0.15 },
    gold      = { 0.62, 0.42, 0.05 },
    goldBar   = { 0.80, 0.60, 0.15 },
    green     = { 0.16, 0.40, 0.10 },
    red       = { 0.55, 0.12, 0.08 },
    highlight = { 0.55, 0.36, 0.12 },
    tabText   = { 0.86, 0.76, 0.58 }, -- parchment-coloured text on leather tabs
    tabHover  = { 1.00, 0.92, 0.70 },
    tabActive = { 1.00, 0.82, 0.30 },
}

-- Morpheus is the game's own medieval quest-title font.
T.fonts = {
    title = "Fonts\\MORPHEUS.TTF",
    body  = "Fonts\\FRIZQT__.TTF",
}

-- Creates a text label in the journal style.
-- kind: "title" (medieval) or "body"
function T.Text(parent, size, kind, color, layer)
    local fs = parent:CreateFontString(nil, layer or "OVERLAY")
    local ok = fs:SetFont(kind == "title" and T.fonts.title or T.fonts.body, size or 12, "")
    if not ok then fs:SetFontObject("GameFontNormal") end
    fs:SetTextColor(unpack(color or T.colors.ink))
    fs:SetShadowOffset(0, 0)
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(true)
    return fs
end

-- An inked divider line with a small gold diamond in the middle.
function T.Divider(parent, width)
    local tex = parent:CreateTexture(nil, "ARTWORK")
    tex:SetTexture(T.media .. "Divider")
    tex:SetSize(width or 300, 20)
    return tex
end

-- Section heading plus divider. Returns the heading and the divider so
-- the caller can anchor things below it.
function T.Heading(parent, text, width)
    local fs = T.Text(parent, 17, "title", T.colors.gold)
    fs:SetText(text)
    local line = T.Divider(parent, width)
    line:SetPoint("TOPLEFT", fs, "BOTTOMLEFT", -4, 2)
    return fs, line
end

-- A skill bar drawn in ink and gold.
function T.SkillBar(parent, width, height)
    local bar = CreateFrame("StatusBar", nil, parent)
    bar:SetSize(width, height or 10)
    bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    bar:SetStatusBarColor(unpack(T.colors.goldBar))
    bar:SetMinMaxValues(0, 1)

    local bg = bar:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(T.colors.ink[1], T.colors.ink[2], T.colors.ink[3], 0.25)

    -- thin ink frame
    local function Edge(p1, p2, w, h)
        local e = bar:CreateTexture(nil, "OVERLAY")
        e:SetColorTexture(T.colors.ink[1], T.colors.ink[2], T.colors.ink[3], 0.8)
        e:SetPoint(p1)
        e:SetPoint(p2)
        if w then e:SetWidth(w) end
        if h then e:SetHeight(h) end
    end
    Edge("TOPLEFT", "TOPRIGHT", nil, 1)
    Edge("BOTTOMLEFT", "BOTTOMRIGHT", nil, 1)
    Edge("TOPLEFT", "BOTTOMLEFT", 1, nil)
    Edge("TOPRIGHT", "BOTTOMRIGHT", 1, nil)

    bar.value = T.Text(bar, 10, "body", T.colors.ink)
    bar.value:SetPoint("CENTER", 0, 0)
    bar.value:SetJustifyH("CENTER")
    return bar
end

-- A scrolling area driven by the mouse wheel. Returns scroll frame and
-- the child frame you put content on (set its height when done).
function T.ScrollArea(parent, width)
    local scroll = CreateFrame("ScrollFrame", nil, parent)
    scroll:SetAllPoints()
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(width, 1)
    scroll:SetScrollChild(child)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        local maxScroll = math.max(0, child:GetHeight() - self:GetHeight())
        local value = self:GetVerticalScroll() - delta * 40
        self:SetVerticalScroll(math.min(maxScroll, math.max(0, value)))
    end)
    return scroll, child
end
