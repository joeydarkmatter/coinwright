--[[
  Coinwright - The HUD art (1.10.0, Joey: "as good or better than the
  default game textures")
  Everything here is the game's own interface art, read straight from the
  game's files with SetTexture and a texture coordinate box, so nothing
  needs to ship. Only the travel arrow and the four order gems are
  Coinwright's own (Media\HudArrow, Media\Gem1-4, tools/make_hud_art.py).

    Hud.PX(n)                 n screen pixels in UI units (sizes match the
                              mockup on any UI scale)
    Hud.Art(tex, "frame")     puts a named piece of game art on a texture
    Hud.Panel(frame, alpha)   the dark panel: solid base, the damage
                              meter's panel art, a thin rim and a warm top line
    Hud.Bar(parent, w, h)     a StatusBar in the cooldown manager's silver frame
    Hud.Rule(parent, w, h)    the quest tracker's gold rule
    Hud.ProcGlow(button)      the game's gold proc flipbook (30 frames)
    Hud.Text(parent, px, weight, color)
]]

local _, ns = ...
local T = ns.Theme

local Hud = {}
ns.Hud = Hud

Hud.MEDIA = "Interface\\AddOns\\Coinwright\\Media\\"

-- name = { file, file width, file height, left, top, right, bottom } (pixels)
local ART = {
    frame    = { "Interface\\HUD\\UIActionBar2x", 512, 2048, 358, 440, 454, 536 }, -- button frame (hole 78 of 96)
    slot     = { "Interface\\HUD\\UIActionBar2x", 512, 2048, 362, 334, 456, 428 }, -- empty slot
    hover    = { "Interface\\HUD\\UIActionBar2x", 512, 2048, 360, 744, 446, 830 }, -- mouse-over
    checked  = { "Interface\\HUD\\UIActionBar2x", 512, 2048, 360, 880, 455, 970 }, -- gold: on / checked
    yellow   = { "Interface\\HUD\\UIActionBar2x", 512, 2048, 360, 546, 454, 640 },
    barframe = { "Interface\\HUD\\UICooldownManager2x", 512, 256, 174, 2, 434, 32 },
    barfill  = { "Interface\\HUD\\UICooldownManager2x", 512, 256, 176, 41, 421, 58 },
    rage     = { "Interface\\HUD\\UIUnitFrame2x", 2048, 1024, 1160, 528, 1396, 545 },
    panel    = { "Interface\\HUD\\UIDamageMeters2x", 1024, 512, 4, 4, 268, 260 },
    rule     = { "Interface\\QUESTFRAME\\ObjectiveTracker", 512, 512, 14, 22, 278, 44 },
    glow     = { "Interface\\QUESTFRAME\\ObjectiveTracker", 512, 512, 40, 180, 270, 210 },
}
Hud.ART = ART

-- The proc loop: 5 columns by 6 rows of 100 px cells, from (1279, 2), 101 px apart.
local FX = "Interface\\HUD\\UIActionBarFXx2"
local FX_SIZE, FX_X, FX_Y, FX_CELL, FX_PITCH, FX_COLS, FX_FRAMES = 2048, 1279, 2, 100, 101, 5, 30
Hud.FX_FRAMES = FX_FRAMES

function Hud.Coords(name)
    local a = ART[name]
    return a[4] / a[2], a[6] / a[2], a[5] / a[3], a[7] / a[3]
end

function Hud.Art(tex, name)
    local a = ART[name]
    if not a or not tex then return tex end
    tex:SetTexture(a[1])
    tex:SetTexCoord(Hud.Coords(name))
    return tex
end

-- Screen pixels to UI units: the mockup was drawn on a 1080p screen, so
-- n means n pixels there, and the same share of the screen anywhere else.
function Hud.PX(n)
    local h = UIParent and UIParent.GetHeight and UIParent:GetHeight()
    if type(h) ~= "number" or h <= 0 then h = 768 end
    return n * h / 1080
end

function Hud.Text(parent, px, weight, color, layer)
    local fs = parent:CreateFontString(nil, layer or "OVERLAY")
    T.SetFont(fs, weight or "bold", Hud.PX(px), "OUTLINE")
    fs:SetShadowOffset(1, -1)
    fs:SetShadowColor(0, 0, 0, 0.8)
    if color then fs:SetTextColor(color[1], color[2], color[3], color[4] or 1) end
    return fs
end

-- The dark panel (Joey: dark, easy to read).
function Hud.Panel(f, alpha)
    alpha = alpha or 0.88
    local base = f:CreateTexture(nil, "BACKGROUND", nil, -8)
    base:SetAllPoints()
    base:SetColorTexture(10 / 255, 11 / 255, 14 / 255, alpha)
    local art = f:CreateTexture(nil, "BACKGROUND", nil, -7)
    art:SetAllPoints()
    Hud.Art(art, "panel")
    art:SetAlpha(0.5)
    local rim = {}
    for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
        local t = f:CreateTexture(nil, "BORDER", nil, -1)
        t:SetColorTexture(1, 1, 1, 0.13)
        if side == "TOP" or side == "BOTTOM" then
            t:SetPoint(side .. "LEFT"); t:SetPoint(side .. "RIGHT"); t:SetHeight(1)
        else
            t:SetPoint("TOP" .. side); t:SetPoint("BOTTOM" .. side); t:SetWidth(1)
        end
        rim[#rim + 1] = t
    end
    local top = f:CreateTexture(nil, "BORDER")
    top:SetPoint("TOPLEFT", 6, -1); top:SetPoint("TOPRIGHT", -6, -1); top:SetHeight(1)
    top:SetColorTexture(1, 0.9, 0.67, 0.24)
    f.cwPanel = { base = base, art = art, rim = rim, top = top }
    return f
end

-- A thin bar in the cooldown manager's silver frame. The fill is the
-- game's plain status bar texture, coloured (gold by default).
function Hud.Bar(parent, w, h, r, g, b)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetSize(w, h)
    local frame = holder:CreateTexture(nil, "OVERLAY")
    frame:SetAllPoints()
    Hud.Art(frame, "barframe")
    local bar = CreateFrame("StatusBar", nil, holder)
    local inset = math.max(1, h * 0.25)
    bar:SetPoint("TOPLEFT", inset * 1.3, -inset)
    bar:SetPoint("BOTTOMRIGHT", -inset * 1.3, inset)
    bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    bar:SetStatusBarColor(r or 1, g or 0.77, b or 0.27)
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(0)
    local back = bar:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints()
    back:SetColorTexture(0, 0, 0, 0.6)
    bar:SetFrameLevel(holder:GetFrameLevel())
    holder.bar, holder.frame, holder.back = bar, frame, back
    return holder
end

-- The quest tracker's gold rule under a heading.
function Hud.Rule(parent, w, h)
    local t = parent:CreateTexture(nil, "ARTWORK")
    t:SetSize(w, h)
    Hud.Art(t, "rule")
    return t
end

-- The game's gold proc glow: a 30-frame flipbook around a button.
function Hud.ProcGlow(button, size)
    local f = CreateFrame("Frame", nil, button)
    f:SetSize(size * 1.62, size * 1.62)
    f:SetPoint("CENTER", button, "CENTER")
    f:SetFrameLevel((button:GetFrameLevel() or 1) + 6)
    f.tex = f:CreateTexture(nil, "OVERLAY")
    f.tex:SetAllPoints()
    f.tex:SetTexture(FX)
    f.tex:SetBlendMode("ADD")
    f.soft = f:CreateTexture(nil, "ARTWORK")
    f.soft:SetPoint("TOPLEFT", -size * 0.08, size * 0.08)
    f.soft:SetPoint("BOTTOMRIGHT", size * 0.08, -size * 0.08)
    f.soft:SetTexture(FX)
    f.soft:SetBlendMode("ADD")
    f.soft:SetAlpha(0.45)
    f.frame, f.t = 0, 0
    function f.SetFrame(self, n)
        local col, row = n % FX_COLS, math.floor(n / FX_COLS)
        local x, y = FX_X + col * FX_PITCH, FX_Y + row * FX_PITCH
        local l, r, t, b = x / FX_SIZE, (x + FX_CELL) / FX_SIZE, y / FX_SIZE, (y + FX_CELL) / FX_SIZE
        self.tex:SetTexCoord(l, r, t, b)
        self.soft:SetTexCoord(l, r, t, b)
        self.frame = n
    end
    f:SetFrame(0)
    f:SetScript("OnUpdate", function(self, dt)
        if self.still then return end
        self.t = self.t + (dt or 0.033)
        if self.t < 1 / 30 then return end
        self.t = 0
        self:SetFrame((self.frame + 1) % FX_FRAMES)
    end)
    f:Hide()
    return f
end

-- A small round-cornered game button with a glyph (? and skip on the panel).
function Hud.GlyphButton(parent, size, glyph, onClick, tip)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(size, size)
    local slot = b:CreateTexture(nil, "BACKGROUND"); slot:SetAllPoints(); Hud.Art(slot, "slot")
    local frame = b:CreateTexture(nil, "BORDER"); frame:SetAllPoints(); Hud.Art(frame, "frame")
    local hover = b:CreateTexture(nil, "HIGHLIGHT"); hover:SetAllPoints(); Hud.Art(hover, "hover")
    b.label = Hud.Text(b, size * 0.5, "bold", { 1, 0.86, 0.55 })
    b.label:SetPoint("CENTER", 0, 1)
    b.label:SetText(glyph)
    b:SetScript("OnClick", onClick)
    if tip then
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(tip, 1, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    return b
end
