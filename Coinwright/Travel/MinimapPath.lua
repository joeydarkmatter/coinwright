--[[
  Coinwright - Minimap guidance
  While the arrow is guiding you, the minimap shows:
    - a bright marker on where you're heading (held at the edge when far)
    - a dotted path through the farming loop's patches
    - a soft golden glow over each farming patch
  Pure drawing on top of the minimap; nothing is clicked or moved for you.
]]

local _, ns = ...
local T = ns.Theme
local Places = ns.Places

local MP = {}
ns.MinimapPath = MP

-- How many yards the minimap shows across, by zoom level (0 = widest).
local OUTDOOR = { [0] = 466.67, 400, 333.33, 266.67, 200, 133.33 }
local INDOOR = { [0] = 300, 240, 180, 120, 80, 50 }
local PATCH_YARDS = 45   -- radius of a highlighted farming patch
local DOT_EVERY = 18     -- yards between path dots
local MAX_DOTS = 160

local layer, dots, glows, target
local used = { dots = 0, glows = 0 }

local function Create()
    layer = CreateFrame("Frame", nil, Minimap)
    layer:SetAllPoints()
    layer:SetFrameStrata(Minimap:GetFrameStrata() or "LOW")
    layer:SetFrameLevel((Minimap:GetFrameLevel() or 1) + 20)
    dots, glows = {}, {}
    target = layer:CreateTexture(nil, "OVERLAY", nil, 7)
    target:SetTexture(T.media .. "Arrow")
    target:SetSize(16, 16)
    target:Hide()
    local elapsed = 0
    ns.SafeScript(layer, "OnUpdate", "minimap path", function(_, dt)
        elapsed = elapsed + dt
        if elapsed < 0.1 then return end
        elapsed = 0
        MP.Draw()
    end)
end

local function Dot(i)
    local d = dots[i]
    if not d then
        d = layer:CreateTexture(nil, "OVERLAY", nil, 5)
        d:SetTexture(T.media .. "Dot")
        d:SetSize(6, 6)
        dots[i] = d
    end
    return d
end

local function PlaceDot(x, y, size, r, g, b)
    used.dots = used.dots + 1
    local d = Dot(used.dots)
    d:SetSize(size, size)
    d:SetVertexColor(r or 1, g or 1, b or 1)
    d:ClearAllPoints()
    d:SetPoint("CENTER", Minimap, "CENTER", x, y)
    d:Show()
end

local function GlowTex(i)
    local g = glows[i]
    if not g then
        g = layer:CreateTexture(nil, "ARTWORK", nil, 1)
        g:SetTexture(T.media .. "Glow")
        g:SetBlendMode("ADD")
        glows[i] = g
    end
    return g
end

local function HideAll()
    for _, d in ipairs(dots or {}) do d:Hide() end
    for _, g in ipairs(glows or {}) do g:Hide() end
    if target then target:Hide() end
end

-- Yards across and pixels per yard right now.
local function Scale()
    local zoom = Minimap.GetZoom and Minimap:GetZoom() or 0
    local indoors = IsIndoors and IsIndoors()
    local yards = (indoors and INDOOR or OUTDOOR)[zoom] or 466.67
    local px = Minimap:GetWidth() or 140
    return px / yards, px / 2
end

local function Rotation()
    local rotating = GetCVar and GetCVar("rotateMinimap") == "1"
    if not rotating then return 0 end
    local facing = GetPlayerFacing and GetPlayerFacing()
    return (facing and ns.IsReadable(facing)) and facing or 0
end

-- World offset (north, west yards) -> minimap pixels (right, up).
local function ToMinimap(dn, dw, ppy, rot)
    local x, y = -dw * ppy, dn * ppy
    if rot ~= 0 then
        local c, s = math.cos(rot), math.sin(rot)
        x, y = x * c - y * s, x * s + y * c
    end
    return x, y
end

function MP.Draw()
    local dest = ns.Navigator.dest
    if not dest or not Minimap:IsShown() then HideAll() return end
    local pmap, px, py = Places.PlayerPos()
    local pc, pn, pw = Places.World(pmap, px, py)
    if not pc then HideAll() return end
    local ppy, radius = Scale()
    local rot = Rotation()
    used.dots, used.glows = 0, 0

    -- world points of the loop (or just the destination)
    local points = {}
    for _, p in ipairs(ns.Navigator.loop or { dest }) do
        local c, n, w = Places.World(p.map, p.x, p.y)
        if c == pc then points[#points + 1] = { n = n, w = w, p = p } end
    end

    -- glows on farming patches
    if ns.Navigator.loop then
        for _, pt in ipairs(points) do
            local x, y = ToMinimap(pt.n - pn, pt.w - pw, ppy, rot)
            local size = PATCH_YARDS * 2 * ppy
            if math.sqrt(x * x + y * y) + size / 4 < radius then
                used.glows = used.glows + 1
                local g = GlowTex(used.glows)
                g:SetSize(size, size)
                g:ClearAllPoints()
                g:SetPoint("CENTER", Minimap, "CENTER", x, y)
                g:SetAlpha(pt.p == dest and 0.9 or 0.5)
                g:Show()
            end
        end
        -- dotted path round the loop
        for i = 1, #points do
            local a, b = points[i], points[i % #points + 1]
            local dn, dw = b.n - a.n, b.w - a.w
            local len = math.sqrt(dn * dn + dw * dw)
            local steps = math.floor(len / DOT_EVERY)
            for s = 1, steps do
                if used.dots >= MAX_DOTS then break end
                local t = s / (steps + 1)
                local x, y = ToMinimap(a.n + dn * t - pn, a.w + dw * t - pw, ppy, rot)
                if math.sqrt(x * x + y * y) < radius - 3 then PlaceDot(x, y, 5, 1, 0.95, 0.7) end
            end
        end
    end
    -- the trail from you to where you're heading, like a dotted road: along
    -- the roads you've walked (bends and all) to the end of this leg
    local trail = ns.Navigator.TrailPoints and ns.Navigator.TrailPoints() or {}
    if #trail == 0 then
        local tc, tn, tw = Places.World(dest.map, dest.x, dest.y)
        if tc then trail = { { cont = tc, n = tn, w = tw } } end
    end
    local step = math.max(DOT_EVERY * 0.6, 8 / ppy) -- at least 8 pixels apart
    local an, aw = pn, pw
    local carry = 0
    local outside = false
    for i, pt in ipairs(trail) do
        if pt.cont ~= pc or outside then break end
        local dn, dw = pt.n - an, pt.w - aw
        local len = math.sqrt(dn * dn + dw * dw)
        local t = carry
        while t + step <= len do
            t = t + step
            if used.dots >= MAX_DOTS then break end
            local x, y = ToMinimap(an + dn * t / len - pn, aw + dw * t / len - pw, ppy, rot)
            if math.sqrt(x * x + y * y) > radius - 6 then outside = true break end
            -- the road part is gold, the last straight bit white
            if i < #trail then PlaceDot(x, y, 6, 1, 0.85, 0.35) else PlaceDot(x, y, 6, 1, 1, 1) end
        end
        carry = t - len
        an, aw = pt.n, pt.w
    end
    for i = used.dots + 1, #dots do dots[i]:Hide() end
    for i = used.glows + 1, #glows do glows[i]:Hide() end

    -- the marker for where you're heading (this leg's end), held at the rim when far away
    local last = trail[#trail]
    local c, n, w
    if last then c, n, w = last.cont, last.n, last.w else c, n, w = Places.World(dest.map, dest.x, dest.y) end
    if c == pc then
        local x, y = ToMinimap(n - pn, w - pw, ppy, rot)
        local dist = math.sqrt(x * x + y * y)
        local edge = radius - 8
        if dist > edge then x, y = x / dist * edge, y / dist * edge end
        target:ClearAllPoints()
        target:SetPoint("CENTER", Minimap, "CENTER", x, y)
        target:SetRotation(math.atan2(-x, y)) -- point outwards, towards the spot
        target:SetVertexColor(dist > edge and 1 or 0.6, 1, dist > edge and 1 or 0.6)
        target:Show()
    else
        target:Hide()
    end
end

ns.On("TRAVEL_CHANGED", function()
    if not Minimap then return end
    if not layer then Create() end
    if ns.Navigator.dest then layer:Show() else HideAll() end
end)
