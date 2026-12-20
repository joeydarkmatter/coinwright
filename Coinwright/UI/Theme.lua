--[[
  Coinwright - Theme
  Colours, fonts and small building blocks for the old-scroll look.
  Change a colour here and the whole journal follows.
]]

local _, ns = ...

local T = {}
ns.Theme = T

T.media = "Interface\\AddOns\\Coinwright\\Media\\"

-- High contrast on purpose (easy for dyslexic and tired eyes): near-black
-- text on a plain light cream page, headings in dark brown, no busy
-- texture behind words.
T.colors = {
    parchment = { 0.97, 0.94, 0.86 },
    ink       = { 0.07, 0.05, 0.03 },
    inkSoft   = { 0.13, 0.10, 0.06 },
    gold      = { 0.36, 0.18, 0.02 },
    goldBar   = { 0.80, 0.60, 0.15 },
    green     = { 0.16, 0.40, 0.10 },
    red       = { 0.55, 0.12, 0.08 },
    highlight = { 0.55, 0.36, 0.12 },
    tabText   = { 1.00, 0.82, 0.10 }, -- gold text on the game's red buttons and the leather rail
    tabHover  = { 1.00, 1.00, 1.00 },
    tabActive = { 1.00, 0.82, 0.30 },
}

-- Bundled free fonts (SIL Open Font License, see Media\Fonts), picked to
-- be easy to read with dyslexia: Lexend (made for reading fluency) by
-- default, Atkinson Hyperlegible (made for low vision) as the other choice.
-- No decorative lettering anywhere. If the game can't load a font, its
-- own plain font stands in.
T.fontSets = {
    lexend = { title = "Lexend-SemiBold", body = "Lexend-Regular", bold = "Lexend-SemiBold", name = "Lexend" },
    atkinson = { title = "Atkinson-Bold", body = "Atkinson-Regular", bold = "Atkinson-Bold", name = "Atkinson" },
}
T.fallback = { title = "Fonts\\FRIZQT__.TTF", body = "Fonts\\FRIZQT__.TTF", bold = "Fonts\\FRIZQT__.TTF" }
T.fonts = {}
function T.ApplyFontSet()
    local id = ns.db and ns.db.settings and ns.db.settings.fontSet or "lexend"
    local set = T.fontSets[id] or T.fontSets.lexend
    for _, kind in ipairs({ "title", "body", "bold" }) do
        T.fonts[kind] = T.media .. "Fonts\\" .. set[kind] .. ".ttf"
    end
end
T.ApplyFontSet()
ns.On("DB_READY", function()
    local s = ns.db.settings
    -- 1.2.1: the text got bigger; older saved sizes start again at the new default
    if (s.textVersion or 0) < 2 then s.textScale = nil; s.textVersion = 2 end
    T.ApplyFontSet()
end)

T.DEFAULT_SCALE = 1.3
T.MIN_SCALE, T.MAX_SCALE = 1.0, 1.8

-- Text size from Settings (100% to 180%; 130% by default).
function T.Scale()
    local s = ns.db and ns.db.settings and ns.db.settings.textScale
    return s or T.DEFAULT_SCALE
end

-- Sets a font string's font in Coinwright style, at the chosen text size.
local made = setmetatable({}, { __mode = "k" })
function T.SetFont(fs, kind, size, flags)
    kind = kind or "body"
    flags = flags or (made[fs] and made[fs][3]) or ""
    local base = math.max(12, size or 12) -- nothing smaller than 12 (before the text size)
    size = math.floor(base * T.Scale() + 0.5)
    local ok = fs:SetFont(T.fonts[kind] or T.fonts.body, size, flags)
    if not ok then ok = fs:SetFont(T.fallback[kind] or T.fallback.body, size, flags) end
    if not ok then fs:SetFontObject("GameFontNormal") end
    if fs.SetSpacing then fs:SetSpacing(math.floor(size * 0.3 + 0.5)) end -- roomy lines
    made[fs] = { kind, base, flags }
end

-- Keeps a label's dark outline (for text over the game world).
function T.Outline(fs)
    local info = made[fs]
    if info then T.SetFont(fs, info[1], info[2], "OUTLINE") end
end

-- After the text size changes: every label made with T.Text follows.
function T.Rescale()
    T.ApplyFontSet()
    for fs, info in pairs(made) do T.SetFont(fs, info[1], info[2], info[3]) end
end

-- Creates a text label in the journal style.
-- kind: "title" (engraved), "bold" or "body"
function T.Text(parent, size, kind, color, layer)
    local fs = parent:CreateFontString(nil, layer or "OVERLAY")
    T.SetFont(fs, kind, size)
    fs:SetTextColor(unpack(color or T.colors.ink))
    fs:SetShadowOffset(0, 0)
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(true)
    return fs
end

-- The game's own art (built into the client): parchment, gold-trimmed
-- dialog borders and dark stone. A plain colour sits underneath, so a
-- texture a future patch removes leaves a clean panel, never a hole.
T.art = {
    parchment = "Interface\\AchievementFrame\\UI-Achievement-Parchment-Horizontal",
    goldBorder = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border",
    border = "Interface\\DialogFrame\\UI-DialogBox-Border",
    stone = "Interface\\FrameGeneral\\UI-Background-Rock",
}

-- Dresses a frame: "parchment" (pages, pop-ups) or "leather" (side rail).
function T.Skin(frame, kind)
    local base = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
    base:SetPoint("TOPLEFT", 4, -4)
    base:SetPoint("BOTTOMRIGHT", -4, 4)
    local art = frame:CreateTexture(nil, "BACKGROUND", nil, -7)
    art:SetPoint("TOPLEFT", 4, -4)
    art:SetPoint("BOTTOMRIGHT", -4, 4)
    if kind == "leather" then
        base:SetColorTexture(0.24, 0.14, 0.07, 1)
        if art:SetTexture(T.art.stone, "REPEAT", "REPEAT") ~= false then
            art:SetHorizTile(true); art:SetVertTile(true)
            art:SetVertexColor(0.55, 0.36, 0.22, 0.55)
        end
    else
        base:SetColorTexture(unpack(T.colors.parchment))
        -- the page stays plain and even (no texture, no shading) so words stand out
        art:Hide()
    end
    if frame.SetBackdrop then
        frame:SetBackdrop({ edgeFile = T.art.goldBorder, edgeSize = 24, insets = { left = 4, right = 4, top = 4, bottom = 4 } })
    end
    frame.skinBase, frame.skinArt = base, art
    return base, art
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

-- The usable screen size (UI units), with a margin left free.
function T.ScreenHeight(margin)
    local h = UIParent and UIParent.GetHeight and UIParent:GetHeight() or 768
    if not h or h <= 0 then h = 768 end
    return h - (margin or 0)
end
function T.ScreenWidth(margin)
    local w = UIParent and UIParent.GetWidth and UIParent:GetWidth() or 1024
    if not w or w <= 0 then w = 1024 end
    return w - (margin or 0)
end

-- Shrinks a fixed-size window (scale) so it always fits on the screen,
-- close button included. height/width: the window's full drawn size.
function T.FitScale(frame, width, height)
    local s = math.min(1, T.ScreenHeight(40) / height, T.ScreenWidth(40) / width)
    frame:SetScale(math.max(0.5, s))
    return s
end

-- A scrolling area: mouse wheel, plus a scroll bar with up and down
-- buttons on the right that shows itself whenever the content is taller
-- than the area. Returns scroll frame and the child frame you put content
-- on (set its height when done).
function T.ScrollArea(parent, width)
    local scroll = CreateFrame("ScrollFrame", nil, parent)
    scroll:SetPoint("TOPLEFT")
    scroll:SetPoint("BOTTOMRIGHT", -14, 0)
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(width - 14, 1)
    scroll:SetScrollChild(child)
    scroll:EnableMouseWheel(true)

    local bar = CreateFrame("Slider", nil, parent)
    bar:SetPoint("TOPRIGHT", 0, -14)
    bar:SetPoint("BOTTOMRIGHT", 0, 14)
    bar:SetWidth(12)
    bar:SetOrientation("VERTICAL")
    bar:SetMinMaxValues(0, 0)
    bar:SetValueStep(1)
    local track = bar:CreateTexture(nil, "BACKGROUND")
    track:SetAllPoints()
    track:SetColorTexture(T.colors.ink[1], T.colors.ink[2], T.colors.ink[3], 0.18)
    local thumb = bar:CreateTexture(nil, "OVERLAY")
    thumb:SetColorTexture(T.colors.ink[1], T.colors.ink[2], T.colors.ink[3], 0.7)
    thumb:SetSize(12, 30)
    bar:SetThumbTexture(thumb)
    local function MaxScroll() return math.max(0, child:GetHeight() - scroll:GetHeight()) end
    local syncing = false
    local function SetScroll(v)
        v = math.min(MaxScroll(), math.max(0, v))
        scroll:SetVerticalScroll(v)
        syncing = true
        bar:SetValue(v)
        syncing = false
    end
    bar:SetScript("OnValueChanged", function(_, v) if not syncing then scroll:SetVerticalScroll(v) end end)
    local function Arrow(point, rel, y, label, delta)
        local b = CreateFrame("Button", nil, parent)
        b:SetSize(12, 12)
        b:SetPoint(point, bar, rel, 0, y)
        b.text = T.Text(b, 10, "body", T.colors.ink)
        b.text:SetPoint("CENTER")
        b.text:SetText(label)
        b:SetScript("OnClick", function() SetScroll(scroll:GetVerticalScroll() + delta) end)
        return b
    end
    bar.up = Arrow("BOTTOM", "TOP", -1, "^", -40)
    bar.down = Arrow("TOP", "BOTTOM", 1, "v", 40)
    local function Update()
        local max = MaxScroll()
        bar:SetMinMaxValues(0, max)
        local show = max > 1
        bar:SetShown(show); bar.up:SetShown(show); bar.down:SetShown(show)
        if scroll:GetVerticalScroll() > max then SetScroll(max) end
    end
    child:SetScript("OnSizeChanged", Update)
    scroll:SetScript("OnSizeChanged", Update)
    scroll:SetScript("OnMouseWheel", function(self, delta) SetScroll(self:GetVerticalScroll() - delta * 40) end)
    scroll.bar, scroll.Update, scroll.SetScroll = bar, Update, SetScroll
    Update()
    return scroll, child
end
