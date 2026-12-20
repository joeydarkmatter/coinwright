--[[
  Coinwright - Chapter IV: The travel arrow
  A small gilded compass that points the way to a place, with the
  distance and Coinwright's running commentary. It can follow a route of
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

local function Create()
    local f = CreateFrame("Frame", "CoinwrightArrow", UIParent)
    f:SetSize(210, 132)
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

    local shade = f:CreateTexture(nil, "BACKGROUND", nil, -8)
    shade:SetTexture(T.media .. "Shadow")
    shade:SetPoint("TOPLEFT", -14, 12)
    shade:SetPoint("BOTTOMRIGHT", 14, -16)
    local base = f:CreateTexture(nil, "BACKGROUND", nil, -7)
    base:SetAllPoints()
    base:SetColorTexture(unpack(C.parchment))
    local paper = f:CreateTexture(nil, "BACKGROUND", nil, -6)
    paper:SetAllPoints()
    paper:SetTexture(T.media .. "Parchment")
    paper:SetTexCoord(0.1, 0.5, 0.1, 0.35)

    f.ring = f:CreateTexture(nil, "ARTWORK", nil, 1)
    f.ring:SetTexture(T.media .. "Ring")
    f.ring:SetSize(76, 76)
    f.ring:SetPoint("TOP", 0, -4)
    f.arrow = f:CreateTexture(nil, "ARTWORK", nil, 2)
    f.arrow:SetTexture(T.media .. "Arrow")
    f.arrow:SetSize(56, 56)
    f.arrow:SetPoint("CENTER", f.ring, "CENTER")
    f.north = T.Text(f, 10, "title", C.inkSoft)
    f.north:SetPoint("BOTTOM", f.ring, "TOP", 0, -10)
    f.north:SetText("N")
    f.north:Hide()

    f.title = T.Text(f, 13, "title", C.ink)
    f.title:SetPoint("TOP", f.ring, "BOTTOM", 0, 0)
    f.title:SetWidth(196)
    f.title:SetJustifyH("CENTER")
    f.title:SetWordWrap(false)
    f.info = T.Text(f, 11, "body", C.inkSoft)
    f.info:SetPoint("TOP", f.title, "BOTTOM", 0, -2)
    f.info:SetWidth(196)
    f.info:SetJustifyH("CENTER")
    f.info:SetSpacing(2)

    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetSize(24, 24)
    close:SetPoint("TOPRIGHT", 2, 2)
    close:SetScript("OnClick", function() Nav.Stop(true) end)

    f:SetScript("OnEnter", function(self)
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
    f:SetScript("OnUpdate", function(_, dt)
        elapsed = elapsed + dt
        if elapsed < UPDATE_EVERY then return end
        elapsed = 0
        Nav.Update()
    end)
    return f
end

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
function Nav.Update()
    local f, dest = Nav.frame, Nav.dest
    if not f or not dest then return end
    local yards, same, bearing, cont = Places.Measure(dest)
    if same == false then
        f.arrow:Hide()
        f.north:Hide()
        f.info:SetText("It's in " .. Places.ContinentName(cont) .. ".\nTake a boat or zeppelin across.")
        if not Nav.toldFar then
            Nav.toldFar = true
            ns.Dwarf.Print("travelFar")
        end
        return
    end
    if not yards then
        f.arrow:Hide()
        f.north:Hide()
        f.info:SetText("I can't see the map from here.\nStep outside and I'll point the way.")
        return
    end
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
    f.info:SetText(string.format("%s, %s\n%s", YardsText(yards), where, TimeText(yards)))

    if yards <= ARRIVE_YARDS then Nav.Arrive() end
end

function Nav.Arrive()
    local dest = Nav.dest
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

function Nav.Go(place)
    Nav.frame = Nav.frame or Create()
    Nav.dest = place
    Nav.toldFar = false
    ClearPin()
    SetPin(place)
    local label = place.title or place.name or "?"
    if place.title and place.name and place.title ~= place.name then label = place.name .. ", " .. place.title end
    Nav.frame.title:SetText(label)
    Nav.frame:Show()
    Settings().dest = { map = place.map, x = place.x, y = place.y, name = place.name, title = place.title, note = place.note }
    Nav.Update()
    ns.Fire("TRAVEL_CHANGED")
end

function Nav.Start(place)
    if not place or not place.map then return end
    Nav.route = {}
    ns.Dwarf.Say("travelStart", true)
    Nav.Go(place)
end

-- Visits every place, always going to the nearest one next.
function Nav.StartRoute(places)
    local left = {}
    for _, p in ipairs(places) do if p and p.map then left[#left + 1] = p end end
    if #left == 0 then return end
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

function Nav.Stop(byHand)
    Nav.dest = nil
    Nav.route = {}
    ClearPin()
    if Nav.frame then Nav.frame:Hide() end
    if ns.db then Settings().dest = nil end
    if byHand then ns.Dwarf.Say("travelStop", true) end
    ns.Fire("TRAVEL_CHANGED")
end

function Nav.IsGuiding() return Nav.dest ~= nil end

-- Pick up where you left off after a reload or relog.
ns.On("PLAYER_READY", function()
    local d = ns.db and Settings().dest
    if d and d.map then C_Timer.After(3, function() Nav.Go(d) end) end
end)
