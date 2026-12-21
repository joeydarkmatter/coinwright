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
    Settings().hudPos = { point, rel, x, y }
end

-- 1.10.0 (Joey's slim mockup): two parts.
--   the arrow HUD   top centre, no box: the gold arrow, the yards, one line
--                   with the step and its count, and a thin bar
--   the side panel  left side, dark, always up (also in fights): the next
--                   step, where, time, quest, your pace, and ? and skip
local KIND_ICON = {
    objective = "INV_Sword_04", kill = "INV_Sword_04", collect = "INV_Misc_Bag_08", use = "INV_Misc_Bag_08",
    pickup = "INV_Misc_Note_01", quest = "INV_Misc_Note_01", turnin = "Achievement_Quests_Completed_08",
    train = "INV_Misc_Book_09", learn = "INV_Misc_Book_09", gather = "Trade_Herbalism", detour = "Trade_Herbalism",
    smelt = "Trade_Mining", craft = "Trade_BlackSmithing", read = "Trade_BlackSmithing",
    buy = "INV_Misc_Coin_01", vendor = "INV_Misc_Coin_01", tool = "INV_Misc_Coin_01", sell = "INV_Misc_Coin_01", auction = "INV_Misc_Coin_01",
    restock = "INV_Misc_Food_15", repair = "Trade_BlackSmithing", mail = "INV_Misc_Note_01", bank = "INV_Misc_Bag_10",
    hearth = "INV_Misc_Rune_01", flight = "Ability_Rogue_Sprint", explore = "INV_Misc_Map_01", named = "INV_Misc_Map_01",
    dungeon = "Ability_MeleeDamage", group = "Ability_MeleeDamage", alt = "INV_Misc_Note_01",
}
local KIND_WORD = {
    pickup = "PICK UP", quest = "PICK UP", turnin = "HAND IN", train = "TRAIN", learn = "LEARN", gather = "GATHER",
    detour = "GATHER", smelt = "SMELT", craft = "CRAFT", read = "OPEN", buy = "BUY", vendor = "BUY", tool = "BUY",
    sell = "SELL", auction = "SELL", restock = "RESTOCK", repair = "REPAIR", mail = "MAIL", bank = "BANK",
    hearth = "HEARTH", flight = "FLY", explore = "EXPLORE", named = "TRAVEL", dungeon = "DUNGEON", group = "GROUP",
    choose = "YOUR CALL",
}
Nav.KIND_ICON, Nav.KIND_WORD = KIND_ICON, KIND_WORD

local function SidePanel(f)
    local H = ns.Hud
    local PX = H.PX
    local W = PX(300)
    local p = CreateFrame("Frame", "CoinwrightStepPanel", UIParent)
    p:SetSize(W, PX(236))
    p:SetFrameStrata("MEDIUM")
    p:SetClampedToScreen(true)
    p:SetMovable(true)
    p:EnableMouse(true)
    p:RegisterForDrag("LeftButton")
    p:SetScript("OnDragStart", p.StartMoving)
    p:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, rel, x, y = self:GetPoint()
        Settings().panelPos = { point, rel, x, y }
    end)
    local pos = Settings().panelPos
    if pos then p:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4]) else p:SetPoint("TOPLEFT", UIParent, "TOPLEFT", PX(24), -PX(300)) end
    H.Panel(p)
    p:Hide()
    p.W = W
    -- the step's kind as a small framed game icon
    local kind = CreateFrame("Frame", nil, p)
    kind:SetSize(PX(34), PX(34))
    kind:SetPoint("TOPLEFT", PX(14), -PX(14))
    kind.icon = kind:CreateTexture(nil, "ARTWORK")
    kind.icon:SetAllPoints()
    kind.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    kind.frame = kind:CreateTexture(nil, "OVERLAY")
    kind.frame:SetSize(PX(34) * 96 / 78, PX(34) * 96 / 78)
    kind.frame:SetPoint("CENTER")
    H.Art(kind.frame, "frame")
    p.kind = kind
    p.header = H.Text(p, 11, "bold", { 1, 0.82, 0 })
    p.header:SetPoint("TOPLEFT", PX(58), -PX(14))
    p.header:SetWidth(W - PX(58) - PX(84))
    p.header:SetJustifyH("LEFT")
    p.header:SetWordWrap(false)
    p.title = H.Text(p, 18, "bold", { 1, 1, 1 })
    p.title:SetPoint("TOPLEFT", PX(58), -PX(30))
    p.title:SetWidth(W - PX(58) - PX(14))
    p.title:SetJustifyH("LEFT")
    p.title:SetWordWrap(false)
    p.rule = H.Rule(p, W - PX(28), PX(12))
    p.rule:SetPoint("TOPLEFT", PX(14), -PX(58))
    -- ? why this order, » skip, × stop the guide
    p.why = H.GlyphButton(p, PX(28), "?", function()
        local step = Nav.guideStep
        if step and step.choices then ns.Guide.Choose(step.choiceKey, step.choices[2].value) else Nav.ExplainOrder() end
    end, "Why this step, and how the route picks the order")
    p.skip = H.GlyphButton(p, PX(28), "»", function()
        local step = Nav.guideStep
        if step and step.choices then ns.Guide.Choose(step.choiceKey, step.choices[1].value) else ns.Guide.Skip() end
    end, "Skip this step")
    p.stop = H.GlyphButton(p, PX(28), "×", function()
        if ns.Guide.IsRunning() then ns.Guide.Stop(true); ns.Dwarf.Say("travelStop", true) else Nav.Stop(true) end
    end, "Stop the guide (Start it again on the Route page)")
    p.stop:SetPoint("TOPRIGHT", -PX(10), -PX(10))
    p.skip:SetPoint("RIGHT", p.stop, "LEFT", -PX(4), 0)
    p.why:SetPoint("RIGHT", p.skip, "LEFT", -PX(4), 0)
    -- rows: a grey name on the left, the value on the right
    p.rows = {}
    function p.Row(i)
        local r = p.rows[i]
        if r then return r end
        r = {}
        r.key = H.Text(p, 14, "body", { 0.63, 0.63, 0.63 })
        r.key:SetJustifyH("LEFT")
        r.value = H.Text(p, 15, "bold", { 1, 1, 1 })
        r.value:SetJustifyH("RIGHT")
        r.value:SetWordWrap(false)
        r.value:SetWidth(W - PX(110))
        r.extra = H.Text(p, 12, "bold", { 0.43, 0.9, 0.47 })
        p.rows[i] = r
        return r
    end
    p.line = p:CreateTexture(nil, "ARTWORK")
    p.line:SetHeight(1)
    p.line:SetColorTexture(1, 1, 1, 0.12)
    p.detail = H.Text(p, 13, "body", { 0.85, 0.87, 0.9 })
    p.detail:SetWidth(W - PX(28))
    p.detail:SetJustifyH("LEFT")
    p.detail:SetSpacing(2)
    if p.detail.SetMaxLines then p.detail:SetMaxLines(4) end
    p:SetScript("OnEnter", function(self) Nav.Tooltip(self, "ANCHOR_RIGHT") end)
    p:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return p
end

local function Create()
    local H = ns.Hud
    local PX = H.PX
    local f = CreateFrame("Frame", "CoinwrightArrow", UIParent)
    f:SetSize(PX(420), PX(170))
    f:SetFrameStrata("MEDIUM")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnMouseDown", function(self) self.dragged = false end)
    f:SetScript("OnDragStart", function(self) self.dragged = true; self:StartMoving() end)
    f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); SavePosition(self) end)
    local pos = Settings().hudPos
    if pos then f:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4]) else f:SetPoint("TOP", UIParent, "TOP", 0, -PX(20)) end
    f:Hide()

    -- a soft dark halo so the arrow reads on snow and bright floors (no box)
    f.ring = f:CreateTexture(nil, "BACKGROUND")
    f.ring:SetTexture(T.media .. "Shadow")
    f.ring:SetSize(PX(150), PX(130))
    f.ring:SetPoint("TOP", 0, PX(8))
    f.ring:SetVertexColor(0, 0, 0, 0.45)
    f.arrow = f:CreateTexture(nil, "ARTWORK")
    f.arrow:SetTexture(H.MEDIA .. "HudArrow")
    f.arrow:SetSize(PX(84), PX(84))
    f.arrow:SetPoint("TOP", 0, 0)
    f.north = H.Text(f, 12, "bold", { 1, 1, 1 })
    f.north:SetPoint("BOTTOM", f.arrow, "TOP", 0, -PX(6))
    f.north:SetText("N")
    f.north:Hide()
    -- the yards (or a short "what now" when there's no arrow)
    f.info = H.Text(f, 16, "bold", { 0.9, 0.9, 0.9 })
    f.info:SetPoint("TOP", f.arrow, "BOTTOM", 0, -PX(4))
    f.info:SetWidth(PX(420))
    f.info:SetJustifyH("CENTER")
    if f.info.SetMaxLines then f.info:SetMaxLines(2) end
    -- one line: the step and its count
    f.title = H.Text(f, 18, "bold", { 1, 1, 1 })
    f.title:SetPoint("TOP", f.info, "BOTTOM", 0, -PX(6))
    f.title:SetWidth(PX(420))
    f.title:SetJustifyH("CENTER")
    f.title:SetWordWrap(false)
    f.barHolder = H.Bar(f, PX(200), PX(12))
    f.barHolder:SetPoint("TOP", f.title, "BOTTOM", 0, -PX(8))
    f.bar = f.barHolder.bar

    -- the side panel holds the rest
    local p = SidePanel(f)
    f.side = p
    f.header, f.stepText = p.header, p.detail
    -- a step's own buttons (a choice, Craft) go at the bottom of the panel
    local function Small(text, width, onClick)
        local b = ns.Widgets.Button(p, text, width, onClick)
        b:SetHeight(PX(26))
        T.SetFont(b.label, "bold", PX(13))
        return b
    end
    f.skip = Small("Skip step", PX(130), function()
        local step = Nav.guideStep
        if step and step.choices then ns.Guide.Choose(step.choiceKey, step.choices[1].value) else ns.Guide.Skip() end
    end)
    f.plan = Small("Why this order?", PX(130), function()
        local step = Nav.guideStep
        if step and step.choices then ns.Guide.Choose(step.choiceKey, step.choices[2].value) else Nav.ExplainOrder() end
    end)
    f.map = p.why -- the map opens with a click on the arrow
    f.action = Small("Craft", PX(272), function() ns.Crafting.Click(Nav.guideStep); C_Timer.After(0.3, Nav.Layout) end)
    f.action:Hide()
    f.skip:Hide(); f.plan:Hide()

    f:SetScript("OnMouseUp", function(_, button) if button == "LeftButton" and not f.dragged then Nav.ShowOnMap() end end)
    f:SetScript("OnEnter", function(self) Nav.Tooltip(self, "ANCHOR_BOTTOM") end)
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

-- The full step on hover (the panel and the arrow).
function Nav.Tooltip(owner, anchor)
    local step = Nav.guideStep
    GameTooltip:SetOwner(owner, anchor or "ANCHOR_BOTTOM")
    if step then
        GameTooltip:AddLine(step.title, 1, 0.82, 0.3)
        GameTooltip:AddLine(step.what, 1, 1, 1, true)
        GameTooltip:AddLine(" ")
        if step.why and step.why ~= "" then GameTooltip:AddLine("Why: " .. step.why, 0.9, 0.9, 0.9, true) end
        if step.how and step.how ~= "" then GameTooltip:AddLine("How: " .. step.how, 0.9, 0.9, 0.9, true) end
        GameTooltip:AddLine("Click the arrow for the world map. Drag either part to move it.", 0.6, 0.6, 0.6, true)
        GameTooltip:Show()
        return
    end
    if not Nav.dest then GameTooltip:Hide() return end
    GameTooltip:AddLine(Nav.dest.title or Nav.dest.name or "", 1, 0.82, 0.3)
    GameTooltip:AddLine(Places.MapName(Nav.dest.map), 1, 1, 1)
    if Nav.dest.note then GameTooltip:AddLine(Nav.dest.note, 0.9, 0.9, 0.9, true) end
    if #Nav.route > 0 then GameTooltip:AddLine(string.format("%d more stop%s after this.", #Nav.route, #Nav.route == 1 and "" or "s"), 0.6, 0.8, 1) end
    GameTooltip:AddLine("Click the arrow for the world map. Drag to move. × stops guiding.", 0.6, 0.6, 0.6, true)
    GameTooltip:Show()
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
-- The arrow's one line, and the side panel.
local function Hex(r, g, b) return string.format("%02x%02x%02x", r * 255, g * 255, b * 255) end

function Nav.Layout()
    local f, step = Nav.frame, Nav.guideStep
    if not f then return end
    local PX = ns.Hud.PX
    local p = f.side
    local leg = Nav.CurrentLeg()
    local multi = Nav.legs and #Nav.legs > 1
    local progress = step and step.progress and step.progress() or ""
    local a, b = progress:match("(%d+)%s*/%s*(%d+)")
    local frac = Fraction(progress)

    -- under the arrow: the step and its count, and a thin bar
    local dest = Nav.dest
    local name = (step and step.title) or (dest and (dest.title or dest.name)) or ""
    f.title:SetText(name .. (a and string.format("   |cffffd100%s / %s|r", a, b) or ""))
    f.barHolder:SetShown(frac ~= nil)
    if frac then f.bar:SetValue(frac) end

    -- the side panel
    p:Show()
    local kind = step and step.kind or "named"
    local icon = KIND_ICON[kind] or "INV_Misc_Map_01"
    if kind == "gather" and step and step.title and step.title:find("Vein") then icon = "Trade_Mining" end
    p.kind.icon:SetTexture("Interface\\Icons\\" .. icon)
    local word = KIND_WORD[kind]
    if not word and step and step.title then word = string.upper(step.title:match("^(%a+)") or "") end
    p.header:SetText(step and ("NEXT STEP  ·  " .. (word or "")) or "TRAVEL")
    p.title:SetText(name)
    p.why:SetShown(step ~= nil)
    p.skip:SetShown(step ~= nil)

    local rows = {}
    local where = (step and step.place and Places.MapName(step.place.map)) or (dest and Places.MapName(dest.map)) or nil
    if where and where ~= "" then rows[#rows + 1] = { "Where", where } end
    local mins = step and ns.Stats and ns.Stats.StepMinutes(step.kind)
    if mins then rows[#rows + 1] = { "Time", string.format("about %d min", math.max(1, math.floor(mins + 0.5))) } end
    if step and step.quest and step.place and step.place.title then rows[#rows + 1] = { "Quest", step.place.title } end
    if not step and #Nav.route > 0 then rows[#rows + 1] = { "Stops after this", tostring(#Nav.route) } end
    local split = #rows
    -- your pace (the meter lives here while the panel is up)
    local pace = ns.Stats and ns.Stats.Pace() or {}
    local session = ns.Stats and ns.Stats.Session() or {}
    local rec = ns.Character.GetCurrent()
    local ahead
    if pace.ahead and math.abs(pace.ahead) >= 1 then
        local m = math.floor(math.abs(pace.ahead) + 0.5)
        ahead = pace.ahead > 0 and string.format("+%d min", m) or string.format("|cffffc58a-%d min|r", m)
    end
    rows[#rows + 1] = { "XP / hour", pace.perHour and ns.Thousands(pace.perHour) or "after 5 min", ahead }
    local gph = session.goldPerHour
    rows[#rows + 1] = { "Gold / hour", gph and ns.FormatMoney(gph) or ("+" .. ns.FormatMoney(session.earned or 0)) }
    if pace.minutesToNext and rec then rows[#rows + 1] = { string.format("Level %d in", (rec.level or 1) + 1), string.format("%d min", math.floor(pace.minutesToNext + 0.5)) } end

    local W, y = p.W, PX(80)
    for i, row in ipairs(rows) do
        local r = p.Row(i)
        r.key:ClearAllPoints(); r.key:SetPoint("TOPLEFT", PX(14), -y)
        r.value:ClearAllPoints(); r.value:SetPoint("TOPRIGHT", -PX(14), -y)
        r.key:SetText(row[1]); r.value:SetText(row[2])
        r.key:Show(); r.value:Show()
        r.extra:ClearAllPoints()
        if row[3] then
            r.extra:SetPoint("RIGHT", r.value, "RIGHT", -(r.value:GetStringWidth() or PX(50)) - PX(8), 0)
            r.extra:SetText(row[3]); r.extra:Show()
        else
            r.extra:Hide()
        end
        y = y + PX(24)
        if i == split and split > 0 then
            p.line:ClearAllPoints()
            p.line:SetPoint("TOPLEFT", PX(14), -(y + PX(2)))
            p.line:SetPoint("TOPRIGHT", -PX(14), -(y + PX(2)))
            p.line:Show()
            y = y + PX(10)
        end
    end
    if split == 0 then p.line:Hide() end
    for i = #rows + 1, #p.rows do p.rows[i].key:Hide(); p.rows[i].value:Hide(); p.rows[i].extra:Hide() end

    -- the detail: the leg of the trip, what to look for, a craft result
    local lines = {}
    if leg and (multi or leg.kind ~= "walk") then
        lines[#lines + 1] = string.format("|cffffd966Leg %d of %d:|r %s", Nav.leg or 1, #Nav.legs, leg.text)
    end
    local look = leg and leg.look
    if not look and step then look = step.look end
    if not look and dest and dest.source ~= "guess" and dest.name and dest.title and dest.name ~= dest.title then
        look = string.format("%s, with <%s> under the name", dest.name, dest.title)
    end
    if not look and dest and dest.source == "guess" then
        look = "Lost? Ask any city guard: they'll mark the spot on your map"
    end
    if look and look ~= "" then lines[#lines + 1] = "|cff9fd4ffLook for:|r " .. look end
    if Nav.wp and Nav.wpIndex and Nav.wp[Nav.wpIndex] then
        lines[#lines + 1] = "|cff9fd4ffFollowing a road you've walked before.|r"
    end
    if step and not step.place and step.what and step.what ~= "" then lines[#lines + 1] = step.what end
    local result = ns.Crafting.RecentResult()
    if result then lines[#lines + 1] = result end
    p.detail:ClearAllPoints()
    p.detail:SetPoint("TOPLEFT", PX(14), -(y + PX(4)))
    p.detail:SetText(table.concat(lines, "\n"))
    p.detail:SetShown(#lines > 0)
    if #lines > 0 then y = y + PX(8) + p.detail:GetStringHeight() end

    -- a choice (two buttons) or a Craft button at the bottom
    local label, enabled = ns.Crafting.ButtonFor(step)
    f.action:SetShown(label ~= nil)
    f.action:ClearAllPoints()
    if label then
        f.action.label:SetText(label)
        if f.action.SetEnabled then f.action:SetEnabled(enabled) end
        f.action:SetAlpha(enabled and 1 or 0.6)
        f.action:SetPoint("TOPLEFT", PX(14), -(y + PX(8)))
        y = y + PX(36)
    end
    local choice = step and step.choices
    f.skip:SetShown(choice and true or false)
    f.plan:SetShown(choice and true or false)
    if choice then
        f.skip.label:SetText(step.choices[1].label)
        f.plan.label:SetText(step.choices[2].label)
        f.skip:ClearAllPoints(); f.plan:ClearAllPoints()
        f.skip:SetPoint("TOPLEFT", PX(14), -(y + PX(8)))
        f.plan:SetPoint("TOPRIGHT", -PX(14), -(y + PX(8)))
        y = y + PX(36)
    end
    p:SetHeight(y + PX(12))
    f.stepText = p.detail
    if ns.Meter and ns.Meter.Update then ns.Try("meter", ns.Meter.Update) end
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
local function ShortYards(y)
    if y >= 1000 then return string.format("%.1fk yd", y / 1000) end
    return string.format("%d yd", math.floor(y + 0.5))
end

local function Point(f, yards, bearing, label)
    f.arrow:Show()
    local facing = GetPlayerFacing and GetPlayerFacing()
    local where
    if facing and ns.IsReadable(facing) then
        local angle = bearing - facing
        f.arrow:SetRotation(angle)
        f.north:Hide()
        where = RelativeWord(angle)
        f.info:SetText(ShortYards(yards))
    else
        -- can't tell which way you face: act as a compass with north up
        f.arrow:SetRotation(bearing)
        f.north:Show()
        where = "to the " .. CompassWord(bearing)
        f.info:SetText(ShortYards(yards) .. "  ·  " .. CompassWord(bearing))
    end
    local close = yards < 60
    f.arrow:SetVertexColor(close and 0.8 or 1, 1, close and 0.7 or 1)
    -- the words, for the tooltip and the report
    Nav.lastWords = string.format("%s, %s, %s%s", YardsText(yards), where, TimeText(yards), label and ("  ·  " .. label) or "")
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
    Nav.Layout()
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
    if Nav.frame then Nav.frame:Hide(); Nav.frame.side:Hide() end
    if ns.db then Settings().dest = nil end
    if ns.Meter and ns.Meter.Update then ns.Try("meter", ns.Meter.Update) end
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
