--[[
  Coinwright - The step box and travel arrow
  A dark card in your class colour with the next step, an arrow that
  points the way to a place, the distance and your pace. It can follow a route of
  several stops (visit every trainer, one after another), and also drops
  the game's own map pin on the spot.

    ns.Navigator.Start(place)          -- place = { map, x, y, name, note }
    ns.Navigator.StartRoute({ p1, p2 }) -- visits them nearest-first
    ns.Navigator.Stop()
]]

local _, ns = ...
local T = ns.Theme
local C = T.colors
local Places = ns.Places

local Nav = { route = {} }
ns.Navigator = Nav

local ARRIVE_YARDS = 12
local UPDATE_EVERY = 0.05

local function Settings()
    ns.db.settings.travel = ns.db.settings.travel or {}
    local s = ns.db.settings.travel
    if s.pin == nil then s.pin = true end
    return s
end

---------------------------------------------------------------------------
-- Words
---------------------------------------------------------------------------
local COMPASS = { "north", "north-west", "west", "south-west", "south", "south-east", "east", "north-east" }
local function CompassWord(bearing)
    local step = math.floor(((bearing % (2 * math.pi)) / (2 * math.pi)) * 8 + 0.5) % 8
    return COMPASS[step + 1]
end

local function RelativeWord(angle)
    local a = (angle + math.pi) % (2 * math.pi) - math.pi -- -pi..pi, + is left
    local d = math.abs(a)
    if d < 0.35 then return "straight ahead" end
    if d > 2.6 then return "behind you" end
    if a > 0 then return d < 1.3 and "ahead, to the left" or "to your left" end
    return d < 1.3 and "ahead, to the right" or "to your right"
end

local function YardsText(y)
    if y >= 1000 then return string.format("%.1fk yards", y / 1000) end
    return string.format("%d yards", math.floor(y + 0.5))
end

local function TimeText(yards)
    local mounted = IsMounted and IsMounted()
    local speed = mounted and 11.2 or 7
    local secs = yards / speed
    local how = mounted and "mounted" or "on foot"
    if secs < 60 then return string.format("under a minute %s", how) end
    return string.format("about %d min %s", math.floor(secs / 60 + 0.5), how)
end

---------------------------------------------------------------------------
-- The arrow window
---------------------------------------------------------------------------
local function SavePosition(f)
    local point, _, rel, x, y = f:GetPoint()
    Settings().arrowPos = { point, rel, x, y }
end

local W = 380 -- the step box width
local function Edge(f, size)
    local out = {}
    for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
        local t = f:CreateTexture(nil, "BORDER")
        t:SetColorTexture(1, 1, 1, 1)
        if side == "TOP" or side == "BOTTOM" then
            t:SetPoint(side .. "LEFT"); t:SetPoint(side .. "RIGHT"); t:SetHeight(size)
        else
            t:SetPoint("TOP" .. side); t:SetPoint("BOTTOM" .. side); t:SetWidth(size)
        end
        out[#out + 1] = t
    end
    return out
end

-- The step box (Joey, 2026-12-21): dark and clean, in your class colour,
-- floating on screen, showing only the next step: what, why and how, the
-- arrow, and your pace.
local function Create()
    local f = CreateFrame("Frame", "CoinwrightArrow", UIParent)
    f:SetSize(W, 160)
    f:SetFrameStrata("MEDIUM")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); SavePosition(self) end)
    local pos = Settings().arrowPos
    if pos then f:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4]) else f:SetPoint("TOP", 0, -140) end
    f:Hide()

    f.bg = f:CreateTexture(nil, "BACKGROUND")
    f.bg:SetAllPoints()
    f.bg:SetColorTexture(0.05, 0.07, 0.09, 0.92)
    f.edges = Edge(f, 2)

    f.header = T.Text(f, 12, "bold", { 0.68, 0.72, 0.76 })
    f.header:SetPoint("TOPLEFT", 14, -10)
    f.header:SetWidth(W - 60)
    f.header:SetWordWrap(false)
    f.bar = CreateFrame("StatusBar", nil, f)
    f.bar:SetPoint("TOPLEFT", 14, -28)
    f.bar:SetPoint("TOPRIGHT", -14, -28)
    f.bar:SetHeight(6)
    f.bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    f.bar:SetMinMaxValues(0, 1)
    f.barBg = f.bar:CreateTexture(nil, "BACKGROUND")
    f.barBg:SetAllPoints()
    f.barBg:SetColorTexture(0.10, 0.13, 0.16, 1)

    f.ring = f:CreateTexture(nil, "ARTWORK", nil, 1)
    f.ring:SetTexture(T.media .. "Ring")
    f.ring:SetSize(64, 64)
    f.ring:SetPoint("TOPLEFT", 10, -40)
    if f.ring.SetDesaturated then f.ring:SetDesaturated(true) end
    f.ring:SetVertexColor(0.35, 0.38, 0.42)
    f.arrow = f:CreateTexture(nil, "ARTWORK", nil, 2)
    f.arrow:SetTexture(T.media .. "Arrow")
    f.arrow:SetSize(48, 48)
    f.arrow:SetPoint("CENTER", f.ring, "CENTER")
    if f.arrow.SetDesaturated then f.arrow:SetDesaturated(true) end
    f.north = T.Text(f, 12, "bold", { 1, 1, 1 })
    f.north:SetPoint("BOTTOM", f.ring, "TOP", 0, -10)
    f.north:SetText("N")
    f.north:Hide()

    f.title = T.Text(f, 18, "bold", { 0.93, 0.95, 0.97 })
    f.title:SetPoint("TOPLEFT", f.ring, "TOPRIGHT", 8, -4)
    f.title:SetWidth(W - 100)
    if f.title.SetMaxLines then f.title:SetMaxLines(2) end
    f.info = T.Text(f, 14, "body", { 0.80, 0.84, 0.88 })
    f.info:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -4)
    f.info:SetWidth(W - 100)
    f.info:SetSpacing(2)
    -- the step: what, progress, why and how
    f.stepBg = f:CreateTexture(nil, "BACKGROUND", nil, 1) -- kept for older code; the box itself is the background
    f.stepBg:SetColorTexture(0, 0, 0, 0)
    f.stepText = T.Text(f, 15, "body", { 0.93, 0.95, 0.97 })
    f.stepText:SetPoint("TOPLEFT", 14, -112)
    f.stepText:SetWidth(W - 28)
    if f.stepText.SetMaxLines then f.stepText:SetMaxLines(14) end -- the full text is on hover
    f.stepText:SetSpacing(3)
    f.pace = T.Text(f, 13, "bold", { 0.68, 0.72, 0.76 })
    f.pace:SetWidth(W - 28)
    f.pace:SetWordWrap(true)
    -- the speaking badge sits in the top-right corner
    f.portrait = ns.Portrait.Create(f, 40)
    f.portrait:SetPoint("TOPRIGHT", f, "TOPLEFT", -6, 0)
    f.portrait.wanted = false -- shown with the step box only
    local function Small(text, width, onClick)
        local b = ns.Widgets.Button(f, text, width, onClick)
        b:SetHeight(26)
        T.SetFont(b.label, "bold", 13)
        return b
    end
    f.skip = Small("Skip step", 100, function()
        local step = Nav.guideStep
        if step and step.choices then ns.Guide.Choose(step.choiceKey, step.choices[1].value) else ns.Guide.Skip() end
    end)
    f.plan = Small("Why this order?", 130, function()
        local step = Nav.guideStep
        if step and step.choices then ns.Guide.Choose(step.choiceKey, step.choices[2].value) else Nav.ExplainOrder() end
    end)
    f.map = Small("Map", 70, function() Nav.ShowOnMap() end)
    -- the one-click action for a step: open the profession, craft one
    f.action = ns.Widgets.Button(f, "Craft", 200, function() ns.Crafting.Click(Nav.guideStep) ; C_Timer.After(0.3, Nav.Layout) end)
    f.action:SetHeight(26)
    T.SetFont(f.action.label, "bold", 14)
    f.action:Hide()

    for _, fs in ipairs({ f.north, f.title, f.info, f.stepText }) do
        fs:SetShadowOffset(1, -1)
        fs:SetShadowColor(0, 0, 0, 0.9)
    end

    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetSize(24, 24)
    close:SetPoint("TOPRIGHT", 0, 0)
    close:SetScript("OnClick", function()
        if ns.Guide.IsRunning() then ns.Guide.Stop(true); ns.Dwarf.Say("travelStop", true) else Nav.Stop(true) end
    end)

    f:SetScript("OnEnter", function(self)
        local step = Nav.guideStep
        if step then
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:AddLine(step.title, 1, 0.82, 0.3)
            GameTooltip:AddLine(step.what, 1, 1, 1, true)
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine("Why: " .. (step.why or ""), 0.9, 0.9, 0.9, true)
            GameTooltip:AddLine("How: " .. (step.how or ""), 0.9, 0.9, 0.9, true)
            GameTooltip:AddLine("Drag to move. The X stops the guide.", 0.6, 0.6, 0.6)
            GameTooltip:Show()
            return
        end
        if not Nav.dest then return end
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine(Nav.dest.title or Nav.dest.name or "", 1, 0.82, 0.3)
        GameTooltip:AddLine(Places.MapName(Nav.dest.map), 1, 1, 1)
        if Nav.dest.note then GameTooltip:AddLine(Nav.dest.note, 0.9, 0.9, 0.9, true) end
        if #Nav.route > 0 then GameTooltip:AddLine(string.format("%d more stop%s after this.", #Nav.route, #Nav.route == 1 and "" or "s"), 0.6, 0.8, 1) end
        GameTooltip:AddLine("Drag to move. The X stops guiding.", 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)

    local elapsed = 0
    ns.SafeScript(f, "OnUpdate", "travel arrow", function(_, dt)
        elapsed = elapsed + (dt or UPDATE_EVERY)
        if elapsed < UPDATE_EVERY then return end
        elapsed = 0
        Nav.Update()
    end)
    return f
end

-- Where the step is, on the world map.
function Nav.ShowOnMap()
    local d = Nav.dest or (Nav.guideStep and Nav.guideStep.place)
    if not d or not d.map then return end
    if OpenWorldMap then pcall(OpenWorldMap, d.map) elseif ToggleWorldMap then pcall(ToggleWorldMap) end
end

-- "Why this order?": the step's reason and how the route picks steps.
function Nav.ExplainOrder()
    local step = Nav.guideStep
    if not step then return end
    ns.Print("|cffffd966" .. (step.title or "This step") .. ":|r " .. (step.why or ""))
    ns.Print("The route goes nearest first, does quests that share a place together, and puts the most XP per minute first. Errands near you (repair, food, flight paths) go before the next quest; far ones wait.")
end

-- Your pace, for the bottom of the step box.
function Nav.PaceText()
    if not ns.Stats then return "" end
    local p = ns.Stats.Pace()
    local parts = {}
    if p.perHour then parts[#parts + 1] = string.format("%s XP/h", ns.Thousands(p.perHour)) end
    if p.ahead then
        local m = math.floor(math.abs(p.ahead) + 0.5)
        if m >= 1 then parts[#parts + 1] = string.format(p.ahead > 0 and "|cff8ef0b5%d min ahead|r" or "|cffffc58a%d min behind|r", m) end
    end
    local rec = ns.Character.GetCurrent()
    if p.minutesToNext and rec then parts[#parts + 1] = string.format("level %d in %d min", (rec.level or 1) + 1, math.floor(p.minutesToNext + 0.5)) end
    if p.rested and p.rested > 0 and p.max and p.max > 0 then parts[#parts + 1] = string.format("rested %.1f bubbles", p.rested / p.max * 20) end
    if #parts == 0 then return "Pace shows after 5 minutes of play." end
    return "PACE  " .. table.concat(parts, "  ·  ")
end

-- "6/10" or "6 / 10" in a progress line: how far along, 0-1
local function Fraction(text)
    local a, b = (text or ""):match("(%d+)%s*/%s*(%d+)")
    a, b = tonumber(a), tonumber(b)
    if a and b and b > 0 then return math.min(1, a / b) end
end
Nav.Fraction = Fraction

---------------------------------------------------------------------------
-- The game's own map pin
---------------------------------------------------------------------------
local function SetPin(place)
    if not Settings().pin or not C_Map or not C_Map.SetUserWaypoint or not UiMapPoint then return end
    local ok, can = pcall(C_Map.CanSetUserWaypointOnMap, place.map)
    if ok and can == false then return end
    local okPoint, point = pcall(UiMapPoint.CreateFromCoordinates, place.map, place.x, place.y)
    if not okPoint or not point then return end
    if pcall(C_Map.SetUserWaypoint, point) then
        Nav.pinSet = true
        local function Track()
            if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
                pcall(C_SuperTrack.SetSuperTrackedUserWaypoint, true)
            end
        end
        Track()
        C_Timer.After(0.1, Track) -- Forever sometimes ignores the first ask
    end
end

local function ClearPin()
    if Nav.pinSet and C_Map and C_Map.ClearUserWaypoint then pcall(C_Map.ClearUserWaypoint) end
    Nav.pinSet = false
end

---------------------------------------------------------------------------
-- Guiding
---------------------------------------------------------------------------
-- The guide's step text and the frame's height.
function Nav.Layout()
    local f, step = Nav.frame, Nav.guideStep
    if not f then return end
    local r, g, b = ns.Portrait.ClassColor()
    for _, e in ipairs(f.edges) do e:SetVertexColor(r, g, b, 1) end
    f.bar:SetStatusBarColor(r, g, b)
    f.arrow:SetVertexColor(r, g, b)
    local leg = Nav.CurrentLeg()
    local multi = Nav.legs and #Nav.legs > 1
    local show = step ~= nil or multi
    f.portrait:SetShown(show and ns.db.settings.dwarf.portrait ~= false)
    f.skip:SetShown(step ~= nil)
    f.plan:SetShown(step ~= nil)
    f.map:SetShown(Nav.dest ~= nil or (step and step.place) and true or false)
    local label, enabled = ns.Crafting.ButtonFor(step)
    f.action:SetShown(label ~= nil)
    if label then
        f.action.label:SetText(label)
        if f.action.SetEnabled then f.action:SetEnabled(enabled) end
        f.action:SetAlpha(enabled and 1 or 0.6)
    end
    -- header: where, and how long this kind of step usually takes you
    local where = (step and step.place and Places.MapName(step.place.map)) or (Nav.dest and Places.MapName(Nav.dest.map)) or ""
    local mins = step and ns.Stats and ns.Stats.StepMinutes(step.kind)
    f.header:SetText(string.upper((step and "Next step" or "Travel") .. (where ~= "" and ("  ·  " .. where) or "")
        .. (mins and string.format("  ·  about %d min", math.max(1, math.floor(mins + 0.5))) or "")))
    local progress = step and step.progress and step.progress() or ""
    local frac = Fraction(progress)
    f.bar:SetShown(frac ~= nil)
    if frac then f.bar:SetValue(frac) end

    local lines = {}
    if step then lines[#lines + 1] = step.what end
    if progress ~= "" then lines[#lines + 1] = string.format("|cff%02x%02x%02x%s|r", r * 255, g * 255, b * 255, progress) end
    if leg and (multi or leg.kind ~= "walk") then
        lines[#lines + 1] = string.format("|cffffd966Leg %d of %d:|r %s", Nav.leg or 1, #Nav.legs, leg.text)
    end
    local look = leg and leg.look
    if not look and step then look = step.look end
    local dest = Nav.dest
    if not look and dest and dest.source ~= "guess" and dest.name and dest.title and dest.name ~= dest.title then
        look = string.format("%s, with <%s> under the name", dest.name, dest.title)
    end
    if not look and dest and dest.source == "guess" then
        look = "Lost? Ask any city guard: they'll mark the spot on your map"
    end
    if look then lines[#lines + 1] = "|cff9fd4ffLook for:|r " .. look end
    if Nav.wp and Nav.wpIndex and Nav.wp[Nav.wpIndex] then
        lines[#lines + 1] = "|cff9fd4ffFollowing a road you've walked before.|r"
    end
    if step and step.why and step.why ~= "" then lines[#lines + 1] = "|cffaeb7c2Why:|r " .. step.why end
    if step and step.how and step.how ~= "" then lines[#lines + 1] = "|cffaeb7c2How:|r " .. step.how end
    local result = ns.Crafting.RecentResult()
    if result then lines[#lines + 1] = result end
    f.stepText:SetText(table.concat(lines, "\n"))
    f.stepText:SetShown(#lines > 0)
    f.skip.label:SetText(step and step.choices and step.choices[1].label or "Skip step")
    f.plan.label:SetText(step and step.choices and step.choices[2].label or "Why this order?")

    -- buttons under the text, then the pace line
    local top = 112 + ((#lines > 0) and (f.stepText:GetStringHeight() + 10) or 0)
    f.action:ClearAllPoints()
    if label then f.action:SetPoint("TOPLEFT", 14, -top); top = top + 32 end
    f.map:ClearAllPoints(); f.skip:ClearAllPoints(); f.plan:ClearAllPoints()
    local x = 14
    for _, btn in ipairs({ f.map, f.skip, f.plan }) do
        if btn:IsShown() then
            btn:SetPoint("TOPLEFT", x, -top)
            x = x + (btn:GetWidth() or 90) + 8
        end
    end
    if x > 14 then top = top + 34 end
    f.pace:ClearAllPoints()
    f.pace:SetPoint("TOPLEFT", 14, -top)
    f.pace:SetText(Nav.PaceText())
    f.pace:SetShown(step ~= nil)
    if step then top = top + f.pace:GetStringHeight() + 6 end
    f:SetHeight(math.max(112, top + 8))
end

---------------------------------------------------------------------------
-- Legs of the trip and roads along them
---------------------------------------------------------------------------
function Nav.CurrentLeg() return Nav.legs and Nav.legs[Nav.leg or 1] end

-- How far and which way to a target: a place {map, x, y} or a world point {cont, n, w}.
local function MeasureTarget(t)
    if not t then return nil end
    if not t.n then return Places.Measure(t) end
    local pmap, px, py = Places.PlayerPos()
    local pc, pn, pw = Places.World(pmap, px, py)
    if not pc then return nil end
    if pc ~= t.cont then return nil, false, nil, t.cont end
    local dn, dw = t.n - pn, t.w - pw
    return math.sqrt(dn * dn + dw * dw), true, math.atan2(dw, dn), pc
end
Nav.MeasureTarget = MeasureTarget

-- A road you've walked from here to the leg's end, if there is one.
function Nav.FindRoad()
    Nav.wp, Nav.wpIndex, Nav.lastRoad = nil, nil, GetTime()
    local leg = Nav.CurrentLeg()
    if not leg or leg.kind ~= "walk" or not ns.Roads then return end
    local pmap, px, py = Places.PlayerPos()
    local pc, pn, pw = Places.World(pmap, px, py)
    local tc, tn, tw = Places.World(leg.place.map, leg.place.x, leg.place.y)
    if not pc or pc ~= tc then return end
    local points = ns.Roads.Path(pc, pn, pw, tn, tw)
    if not points then return end
    for _, p in ipairs(points) do p.cont = pc end
    points[#points] = nil -- the last point is the leg's own end
    if #points == 0 then return end
    Nav.wp, Nav.wpIndex = points, 1
end

local function SetLegs(legs)
    Nav.legs, Nav.leg, Nav.flying = legs, 1, false
    Nav.FindRoad()
    local leg = Nav.CurrentLeg()
    if leg and leg.place and leg.place.map then
        ClearPin()
        SetPin(leg.kind == "walk" and leg.place or Nav.dest)
    end
end

function Nav.Replan()
    if not Nav.dest then return end
    if Nav.lastPlan and GetTime() - Nav.lastPlan < 2 then return end
    Nav.lastPlan = GetTime()
    local opts = { learnFlight = Nav.loop ~= nil or (Nav.guideStep and Nav.guideStep.kind == "gather") }
    -- the next patch of a farming loop is close: just walk
    local d = Places.Measure(Nav.dest)
    if Nav.loop and d and d < 900 then
        SetLegs({ { kind = "walk", place = Nav.dest, text = "Head to " .. (Nav.dest.title or "the next spot"), index = 1, of = 1 } })
    else
        SetLegs(ns.Route.Plan(Nav.dest, opts))
        local first = Nav.CurrentLeg()
        if first and first.kind == "hearth" then ns.Dwarf.Say("legHearth") end
    end
    Nav.Layout()
    ns.Fire("TRAVEL_CHANGED")
end

function Nav.NextLeg()
    if not Nav.legs or (Nav.leg or 1) >= #Nav.legs then return false end
    Nav.leg = Nav.leg + 1
    Nav.flying = false
    PlaySound(SOUNDKIT and SOUNDKIT.IG_QUEST_LIST_SELECT or 856)
    local leg = Nav.CurrentLeg()
    if leg then
        ns.Print("Next: " .. leg.text .. ".")
        local nextLeg = Nav.legs[Nav.leg + 1]
        local voice = (nextLeg and nextLeg.kind == "fly" and "legFly") or (nextLeg and nextLeg.kind == "boat" and "legBoat") or "legNext"
        ns.Dwarf.Say(voice)
    end
    Nav.FindRoad()
    ClearPin()
    SetPin(leg.kind == "walk" and leg.place or Nav.dest)
    Nav.Layout()
    ns.Fire("TRAVEL_CHANGED")
    return true
end

-- The spot the arrow points at right now: the next road waypoint, or the leg's end.
function Nav.Target()
    local leg = Nav.CurrentLeg()
    if not leg then return Nav.dest end
    if leg.kind == "walk" and Nav.wp and Nav.wp[Nav.wpIndex] then return Nav.wp[Nav.wpIndex] end
    if leg.kind == "fly" then return leg.from end
    if leg.kind == "boat" then return leg.dep end
    return leg.place
end

-- The world points the minimap trail runs through, from the arrow's target on.
function Nav.TrailPoints()
    local out = {}
    local leg = Nav.CurrentLeg()
    if not leg then return out end
    if leg.kind == "walk" and Nav.wp then
        for i = Nav.wpIndex or 1, #Nav.wp do out[#out + 1] = Nav.wp[i] end
    end
    local t = leg.kind == "fly" and leg.from or leg.kind == "boat" and leg.dep or leg.place
    if t and t.map then
        local c, n, w = Places.World(t.map, t.x, t.y)
        if c then out[#out + 1] = { cont = c, n = n, w = w } end
    end
    return out
end

---------------------------------------------------------------------------
-- Every frame or so
---------------------------------------------------------------------------
local function Point(f, yards, bearing, label)
    f.arrow:Show()
    local facing = GetPlayerFacing and GetPlayerFacing()
    local where
    if facing and ns.IsReadable(facing) then
        local angle = bearing - facing
        f.arrow:SetRotation(angle)
        f.north:Hide()
        where = RelativeWord(angle)
    else
        -- can't tell which way you face: act as a compass with north up
        f.arrow:SetRotation(bearing)
        f.north:Show()
        where = "to the " .. CompassWord(bearing)
    end
    local close = yards < 60
    f.arrow:SetVertexColor(close and 0.75 or 1, 1, close and 0.6 or 1)
    f.info:SetText(string.format("%s, %s\n%s%s", YardsText(yards), where, TimeText(yards), label and ("  ·  " .. label) or ""))
end

local function Still(f, text)
    f.arrow:Hide()
    f.north:Hide()
    f.info:SetText(text)
end

function Nav.Update()
    local f, dest = Nav.frame, Nav.dest
    if not f or Nav.updating then return end
    if not dest then
        f.arrow:Hide()
        f.ring:SetAlpha(0.5)
        f.north:Hide()
        f.info:SetText(Nav.guideStep and "No travel needed for this step." or "")
        return
    end
    f.ring:SetAlpha(1)
    if not Nav.legs then Nav.Replan() end
    local leg = Nav.CurrentLeg()
    local last = not Nav.legs or (Nav.leg or 1) >= #Nav.legs

    if leg and leg.kind == "far" then
        Still(f, leg.text)
        if not Nav.toldFar then Nav.toldFar = true; ns.Dwarf.Print("travelFar") end
        return
    end
    if leg and leg.kind == "fly" then
        local onTaxi = UnitOnTaxi and UnitOnTaxi("player")
        if onTaxi then
            Nav.flying = true
            Still(f, "In flight to " .. (leg.to or "your stop") .. ".\nSit back; I'll take over when you land.")
            return
        end
        if Nav.flying then Nav.flying = false; Nav.lastPlan = nil; Nav.Replan() return end
        local d = MeasureTarget(leg.from)
        if d and d > 120 then Nav.Replan() return end -- wandered off without flying
    elseif leg and leg.kind == "boat" then
        local _, same, _, cont = Places.Measure(leg.place)
        if same then Nav.lastPlan = nil; Nav.Replan() return end -- you've crossed
        local d = MeasureTarget(leg.dep)
        if not d and cont then Still(f, "On board. Get off at " .. (leg.place.name or "the far dock") .. ".") return end
    elseif leg and leg.kind == "hearth" then
        local d = MeasureTarget(leg.place)
        if d and d < 400 then Nav.lastPlan = nil; Nav.Replan() return end
        local casting = UnitCastingInfo and UnitCastingInfo("player")
        Still(f, casting and "Hearthing... stand still." or ("Use your Hearthstone now.\nIt takes you to " .. (leg.bind or "your inn") .. "."))
        return
    end

    local target = Nav.Target()
    local yards, same, bearing, cont = MeasureTarget(target)
    if same == false then
        Still(f, "It's in " .. Places.ContinentName(cont) .. ".\nTake a boat or zeppelin across.")
        if not Nav.toldFar then Nav.toldFar = true; ns.Dwarf.Print("travelFar") end
        return
    end
    if not yards then
        Still(f, "I can't see the map from here.\nStep outside and I'll point the way.")
        return
    end
    -- along a remembered road: on to the next bend when you reach one
    if leg and leg.kind == "walk" and Nav.wp and target == Nav.wp[Nav.wpIndex] then
        if yards < 18 then
            Nav.wpIndex = Nav.wpIndex + 1
            if not Nav.wp[Nav.wpIndex] then Nav.wp = nil end
            return
        elseif yards > 90 and GetTime() - (Nav.lastRoad or 0) > 4 then
            Nav.FindRoad() -- you left the road: find a new way
            return
        end
    end
    local label = Nav.guideStep and (dest.title or dest.name) or nil
    if Nav.wp and target == Nav.wp[Nav.wpIndex] then
        local endYards = MeasureTarget(leg.place)
        Point(f, yards, bearing, endYards and (YardsText(endYards) .. " to go") or label)
    else
        Point(f, yards, bearing, label)
    end

    local radius = (leg and leg.radius) or (Nav.loop and 30 or ARRIVE_YARDS)
    if Nav.arrived then
        if yards > radius + 30 then Nav.arrived = false end -- wandered off again
        f.info:SetText("You're here!" .. (label and ("  ·  " .. label) or ""))
        f.arrow:Hide()
    elseif yards <= radius and target == Nav.Target() and not (Nav.wp and Nav.wp[Nav.wpIndex]) then
        if leg and not last and (leg.kind == "walk") then
            if leg.learnFlight then ns.Print("Talk to the flight master here to learn " .. leg.learnFlight .. ".") end
            Nav.NextLeg()
        elseif leg and leg.kind == "fly" then
            f.info:SetText("Talk to the flight master.\nPick " .. (leg.to or "your stop") .. " on the map.")
            f.arrow:Hide()
        elseif leg and leg.kind == "boat" then
            f.info:SetText("Wait here for " .. (leg.name or "the boat") .. ".\nWalk on board when it docks.")
            f.arrow:Hide()
        else
            Nav.Arrive()
        end
    end
end

function Nav.Arrive()
    local dest = Nav.dest
    if Nav.loop then
        -- farming loop: on to the next patch, round and round (skipping
        -- any patch you're already standing in)
        for _ = 1, #Nav.loop do
            Nav.loopIndex = Nav.loopIndex % #Nav.loop + 1
            local d = Places.Measure(Nav.loop[Nav.loopIndex])
            if not d or d > 40 then break end
        end
        PlaySound(SOUNDKIT and SOUNDKIT.IG_QUEST_LIST_SELECT or 856)
        Nav.updating = true -- Go must not arrive again inside this call
        Nav.Go(Nav.loop[Nav.loopIndex], true)
        Nav.updating = false
        return
    end
    if Nav.guideStep then
        -- at a trainer or the Auction House: stay until the step is done
        Nav.arrived = true
        ns.Dwarf.Print("travelArrived", true)
        if dest and dest.note and dest.source == "guess" then ns.Print(dest.note) end
        return
    end
    ns.Dwarf.Print("travelArrived", true)
    if dest and dest.note and dest.source == "guess" then ns.Print(dest.note) end
    PlaySound(SOUNDKIT and SOUNDKIT.UI_QUEST_ROLLING_FORWARD_01 or 8959)
    if #Nav.route > 0 then
        local nextStop = table.remove(Nav.route, 1)
        Nav.dest = nil
        C_Timer.After(2, function() Nav.Go(nextStop) end)
    else
        Nav.Stop()
    end
end

function Nav.Go(place, keepLoop)
    Nav.frame = Nav.frame or Create()
    if not keepLoop then Nav.loop = nil end
    Nav.dest = place
    Nav.toldFar = false
    Nav.arrived = false
    Nav.legs = nil
    Nav.lastPlan = nil
    ClearPin()
    SetPin(place)
    local label = place.title or place.name or "?"
    if place.title and place.name and place.title ~= place.name then label = place.name .. ", " .. place.title end
    Nav.frame.title:SetText(Nav.guideStep and Nav.guideStep.title or label)
    Nav.frame:Show()
    Nav.Replan()
    Settings().dest = { map = place.map, x = place.x, y = place.y, name = place.name, title = place.title, note = place.note }
    Nav.Update()
    ns.Fire("TRAVEL_CHANGED")
end

function Nav.Start(place)
    if not place or not place.map then return end
    if Nav.guideStep then ns.Guide.Stop(true) end
    Nav.route = {}
    ns.Dwarf.Say("travelStart", true)
    Nav.Go(place)
end

-- Visits every place, always going to the nearest one next.
function Nav.StartRoute(places)
    local left = {}
    for _, p in ipairs(places) do if p and p.map then left[#left + 1] = p end end
    if #left == 0 then return end
    if Nav.guideStep then ns.Guide.Stop(true) end
    local ordered = {}
    local _, px, py = Places.PlayerPos()
    local pmap = Places.PlayerPos()
    local cur = pmap and { map = pmap, x = px, y = py }
    while #left > 0 do
        local bestI, bestD = 1, math.huge
        if cur then
            local cc, cx, cy = Places.World(cur.map, cur.x, cur.y)
            for i, p in ipairs(left) do
                local tc, tx, ty = Places.World(p.map, p.x, p.y)
                local d = (cc and tc and cc == tc) and math.sqrt((tx - cx) ^ 2 + (ty - cy) ^ 2) or 1e9
                if d < bestD then bestI, bestD = i, d end
            end
        end
        cur = table.remove(left, bestI)
        ordered[#ordered + 1] = cur
    end
    ns.Dwarf.Say("travelRoute", true)
    local first = table.remove(ordered, 1)
    Nav.route = ordered
    Nav.Go(first)
end

-- A farming loop: start at the nearest patch and keep going round.
function Nav.StartLoop(points)
    if not points or #points == 0 then return end
    Nav.route = {}
    local best, bestD = 1, math.huge
    for i, p in ipairs(points) do
        local d = Places.Measure(p)
        if d and d < bestD then best, bestD = i, d end
    end
    Nav.loop, Nav.loopIndex = points, best
    Nav.Go(points[best], true)
end

-- A guide step with nowhere to go (craft from your bags, open a window).
function Nav.ShowStepOnly()
    Nav.frame = Nav.frame or Create()
    Nav.loop, Nav.dest, Nav.route = nil, nil, {}
    Nav.legs, Nav.wp = nil, nil
    ClearPin()
    Nav.frame.title:SetText(Nav.guideStep and Nav.guideStep.title or "")
    Nav.frame:Show()
    Nav.Layout()
    Nav.Update()
end

function Nav.Stop(byHand)
    Nav.dest = nil
    Nav.legs, Nav.wp = nil, nil
    Nav.loop = nil
    Nav.arrived = false
    Nav.route = {}
    ClearPin()
    if Nav.frame then Nav.frame:Hide() end
    if ns.db then Settings().dest = nil end
    if byHand then ns.Dwarf.Say("travelStop", true) end
    ns.Fire("TRAVEL_CHANGED")
end

function Nav.IsGuiding() return Nav.dest ~= nil end

-- Pick up where you left off after a reload or relog (the guide resumes itself).
ns.On("PLAYER_READY", function()
    local d = ns.db and Settings().dest
    local guiding = ns.db and ns.db.settings.guide and ns.db.settings.guide.running
    if d and d.map and not guiding then C_Timer.After(3, function() Nav.Go(d) end) end
end)

-- Keep the step's progress line fresh.
ns.On("GUIDE_CHANGED", function() if Nav.frame and Nav.frame:IsShown() then Nav.Layout() end end)
ns.On("CHARACTER_UPDATED", function() if Nav.guideStep and Nav.frame then Nav.Layout() end end)
