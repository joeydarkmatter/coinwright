--[[
  Coinwright - The supply belt and "fix it on the way" (Joey, 2026-12-21)
  A row of tiles above the action bars, between fights only:

    Food  Water  Bandages  Potions  Repair  Bag space  Rested  Well Fed  Hearth

  Green is fine, amber soon, red now. The starting lines are Joey's:
  food and water amber under 10, red under 4; repair amber under 50%,
  red under 25%; bags amber under 6 free, red under 2. Once Coinwright
  has seen an hour of your play, food, water, bandages and potions use
  your real rate instead: amber under an hour's worth, red under 20 min.

  Something red: the voice says it, and again once a minute until it's
  fixed. When a vendor or repairer is near, a card offers to add the stop
  to your route ("Add to route") or to wait ("Later", 10 minutes).
]]

local _, ns = ...
local T = ns.Theme

local Sup = { tiles = {} }
ns.Supplies = Sup

local GREEN, AMBER, RED, GREY = { 0.56, 0.94, 0.71 }, { 1, 0.77, 0.54 }, { 1, 0.54, 0.54 }, { 0.68, 0.72, 0.76 }
local NAG_EVERY, SNOOZE = 60, 600
local HEARTHSTONE = 6948

local function Safe(fn, ...)
    if type(fn) ~= "function" then return nil end
    local r = { pcall(fn, ...) }
    if not r[1] then return nil end
    return unpack(r, 2, table.maxn(r))
end
local function InCombat() return InCombatLockdown and InCombatLockdown() and true or false end
local function Now() return GetTime and GetTime() or 0 end
local function Readable(v) return v ~= nil and not (issecretvalue and issecretvalue(v)) end

function Sup.On()
    local s = ns.ActionBars.Settings()
    if s.belt == nil then s.belt = true end
    return s.belt ~= false
end

-- Joey's starting lines: { amber, red }
Sup.DEFAULTS = { food = { 10, 4 }, drink = { 10, 4 }, bandage = { 5, 2 }, health = { 3, 1 }, repair = { 50, 25 }, bags = { 6, 2 } }

-- The amber and red lines for a supply, learned from your use when known.
function Sup.Lines(kind)
    local d = Sup.DEFAULTS[kind]
    local rate = ns.Stats and ns.Stats.UseRate(kind)
    if rate and rate > 0 and (kind == "food" or kind == "drink" or kind == "bandage" or kind == "health") then
        local amber = math.max(2, math.ceil(rate))
        return amber, math.max(1, math.min(amber - 1, math.ceil(rate / 3))), true
    end
    return d[1], d[2], false
end

local function Colour(value, amber, red, lower)
    -- lower = true: small is bad (counts); the tile turns red at or under the red line
    if value < red then return RED, "red" end
    if value < amber then return AMBER, "amber" end
    return GREEN, "green"
end

local function FreeSlots()
    local free = 0
    if not C_Container or not C_Container.GetContainerNumFreeSlots then return nil end
    for bag = 0, 4 do
        local n, family = Safe(C_Container.GetContainerNumFreeSlots, bag)
        if n and (family == nil or family == 0) then free = free + n end
    end
    return free
end

local function HasAura(name)
    local UA = C_UnitAuras
    if UA and UA.GetAuraDataBySpellName then return Safe(UA.GetAuraDataBySpellName, "player", name, "HELPFUL") ~= nil end
    return false
end

local function UsesMana() return Safe(UnitPowerType, "player") == 0 end
local function FirstAid()
    for _, p in ipairs(ns.Character.ReadProfessions()) do if p.key == "First Aid" then return true end end
    return false
end

-- Every tile: { key, label, value, colour, state, say }
function Sup.Read()
    local out = {}
    local counts = ns.Stats.Counts()
    local level = Safe(UnitLevel, "player") or 1
    local function Count(kind, label, say)
        local amber, red, learned = Sup.Lines(kind)
        local n = counts[kind] or 0
        local c, st = Colour(n, amber, red)
        -- bandages and potions only nag once you've been seen using them
        if (kind == "bandage" or kind == "health") and not learned then say = nil end
        out[#out + 1] = { key = kind, label = label, value = tostring(n), colour = c, state = st, say = say,
            note = learned and "your rate" or nil }
    end
    if level >= 3 then Count("food", "Food", "lowFood") end
    if UsesMana() and level >= 5 then Count("drink", "Water", "lowWater") end
    if FirstAid() then Count("bandage", "Bandages", "lowBandages") end
    if level >= 10 then Count("health", "Potions", "lowPotions") end
    local dur = ns.Hearth.LowestDurability and ns.Hearth.LowestDurability()
    if dur then
        local pct = math.floor(dur * 100 + 0.5)
        local d = Sup.DEFAULTS.repair
        local c, st = Colour(pct, d[1], d[2])
        out[#out + 1] = { key = "repair", label = "Repair", value = pct .. "%", colour = c, state = st, say = "repairNow" }
    end
    local free = FreeSlots()
    if free then
        local d = Sup.DEFAULTS.bags
        local c, st = Colour(free, d[1], d[2])
        out[#out + 1] = { key = "bags", label = "Bag space", value = free .. " free", colour = c, state = st, say = "bagsFull" }
    end
    local p = ns.Hearth.Progress()
    if p.max and p.max > 0 and level < 60 then
        local bubbles = (p.rested or 0) / p.max * 20
        out[#out + 1] = { key = "rested", label = "Rested", value = bubbles > 0 and string.format("%.1f bubbles", bubbles) or "none",
            colour = bubbles > 0 and GREEN or GREY, state = "info" }
    end
    local fed = HasAura("Well Fed")
    out[#out + 1] = { key = "fed", label = "Well Fed", value = fed and "Up" or "Missing", colour = fed and GREEN or AMBER, state = fed and "green" or "info" }
    if ns.Camp then
        local camp = ns.Camp.Tile()
        if camp then out[#out + 1] = camp end
    end
    local start, dur2 = Safe(C_Container and C_Container.GetItemCooldown, HEARTHSTONE)
    if (Safe(C_Item.GetItemCount, HEARTHSTONE) or 0) > 0 and Readable(start) then
        local left = (start and start > 0 and dur2) and (start + dur2 - Now()) or 0
        out[#out + 1] = { key = "hearth", label = "Hearthstone", value = left > 0 and string.format("%d min", math.ceil(left / 60)) or "Ready",
            colour = left > 0 and GREY or GREEN, state = "info" }
    end
    return out
end

---------------------------------------------------------------------------
-- The belt
---------------------------------------------------------------------------
-- 1.10.0 (Joey's slim mockup): no row of tiles any more. A small chip
-- shows up beside the bar only when something runs low (amber or red) or
-- a camp is burning; green lines stay out of sight (they're in the report
-- and on hover of a chip).
local ICON = {
    food = "INV_MISC_FOOD_11", drink = "INV_DRINK_07", bandage = "INV_Misc_Bandage_15", health = "INV_Potion_51",
    repair = "INV_Hammer_20", bags = "INV_Misc_Bag_08", rested = "Spell_Nature_Sleep", fed = "INV_MISC_FOOD_11",
    camp = "Spell_Fire_Fire", hearth = "INV_Misc_Rune_01",
}
Sup.ICON = ICON

local function Chip(i)
    local t = Sup.tiles[i]
    if t then return t end
    local H = ns.Hud
    local PX = H.PX
    t = CreateFrame("Frame", nil, Sup.frame)
    t:SetSize(PX(150), PX(50))
    H.Panel(t, 0.78)
    t.icon = t:CreateTexture(nil, "ARTWORK")
    t.icon:SetSize(PX(32), PX(32))
    t.icon:SetPoint("LEFT", PX(9), 0)
    t.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    t.frame = t:CreateTexture(nil, "OVERLAY")
    t.frame:SetSize(PX(32) * 96 / 78, PX(32) * 96 / 78)
    t.frame:SetPoint("CENTER", t.icon, "CENTER")
    H.Art(t.frame, "frame")
    t.label = H.Text(t, 11, "bold", { 0.67, 0.67, 0.67 })
    t.label:SetPoint("TOPLEFT", PX(52), -PX(9))
    t.label:SetWidth(PX(92)); t.label:SetJustifyH("LEFT"); t.label:SetWordWrap(false)
    t.value = H.Text(t, 16, "bold")
    t.value:SetPoint("TOPLEFT", PX(52), -PX(24))
    t.value:SetWidth(PX(92)); t.value:SetJustifyH("LEFT"); t.value:SetWordWrap(false)
    t:EnableMouse(true)
    t:SetScript("OnEnter", function(self) Sup.Tooltip(self) end)
    t:SetScript("OnLeave", function() GameTooltip:Hide() end)
    Sup.tiles[i] = t
    return t
end

-- Which lines get a chip.
function Sup.Chips(list)
    local out = {}
    for _, item in ipairs(list or {}) do
        local running = item.key == "camp" and item.state ~= "info"
        if item.state == "amber" or item.state == "red" or running then out[#out + 1] = item end
    end
    return out
end

-- Every line (also the green ones), on hover of a chip.
function Sup.Tooltip(owner)
    GameTooltip:SetOwner(owner, "ANCHOR_TOP")
    GameTooltip:AddLine("Your supplies", 1, 0.82, 0.3)
    for _, item in ipairs(Sup.last or {}) do
        local c = item.colour or GREY
        GameTooltip:AddDoubleLine(item.label, item.value, 0.8, 0.8, 0.8, c[1], c[2], c[3])
    end
    GameTooltip:AddLine("Chips show only when something runs low or a camp is burning.", 0.6, 0.6, 0.6, true)
    GameTooltip:Show()
end

function Sup.Update()
    if not ns.db or not ns.Stats then return {} end
    local PX = ns.Hud.PX
    if not Sup.frame then
        Sup.frame = CreateFrame("Frame", "CoinwrightSupplyBelt", UIParent)
        Sup.frame:SetSize(10, PX(50))
    end
    local f = Sup.frame
    local AB = ns.ActionBars
    local anchor = AB.built and AB.rowFrame
    f:ClearAllPoints()
    if anchor then f:SetPoint("BOTTOMLEFT", anchor, "BOTTOMRIGHT", PX(40), -PX(10)) else f:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, PX(150)) end
    if InCombat() or not Sup.On() then f:Hide() return Sup.last or {} end
    local list = Sup.Read()
    local chips = Sup.Chips(list)
    for i, item in ipairs(chips) do
        local t = Chip(i)
        t.label:SetText(string.upper(item.label))
        t.value:SetText(item.value)
        t.value:SetTextColor(unpack(item.colour))
        t.icon:SetTexture("Interface\\Icons\\" .. (ICON[item.key] or "INV_Misc_QuestionMark"))
        t:ClearAllPoints()
        t:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", (i - 1) * (PX(150) + PX(10)), 0)
        t:Show()
    end
    for i = #chips + 1, #Sup.tiles do Sup.tiles[i]:Hide() end
    f:SetWidth(math.max(1, #chips * (PX(160)) - PX(10)))
    f:SetShown(#chips > 0)
    Sup.last = list
    Sup.shown = chips
    Sup.CheckRed(list)
    return list
end

function Sup.Red(list)
    local out = {}
    for _, item in ipairs(list or Sup.last or {}) do if item.state == "red" and item.say then out[#out + 1] = item end end
    return out
end

---------------------------------------------------------------------------
-- Red tiles: the voice once a minute, and the fix-it card
---------------------------------------------------------------------------
local lastNag = -999
function Sup.CheckRed(list)
    local red = Sup.Red(list)
    if #red == 0 then Sup.redKey = nil; Sup.HideCard() return end
    local key = red[1].key
    if InCombat() then return end
    local now = Now()
    if key ~= Sup.redKey or now - lastNag >= NAG_EVERY then
        Sup.redKey, lastNag = key, now
        ns.Dwarf.Say(red[1].say, true)
        Sup.nags = (Sup.nags or 0) + 1
    end
    Sup.OfferFix(red)
end

-- The stop that fixes what's red: { step, text } or nil
function Sup.FixStep(red)
    local rec = ns.Character.GetCurrent()
    if not rec then return nil end
    local need = {}
    for _, item in ipairs(red) do need[item.key] = item end
    local place, does
    if need.repair or need.bags then
        place = ns.Places.Find("repair", rec)
        does = need.repair and need.bags and "sells and repairs" or (need.repair and "repairs" or "buys your junk")
    elseif need.food or need.drink then
        place = ns.Places.Find("inn", rec) or ns.Places.Find("supplies", rec)
        does = "sells food and water"
    end
    if not place or place.source == "guess" then return nil end
    local yards = ns.Places.Measure(place)
    if not yards or yards > 1200 then return nil end
    local parts = {}
    for _, item in ipairs(red) do parts[#parts + 1] = string.format("%s %s", item.label:lower(), item.value) end
    local step = {
        id = "fixit:" .. table.concat((function() local k = {} for _, i in ipairs(red) do k[#k + 1] = i.key end return k end)(), "+"),
        kind = need.repair and "repair" or (need.bags and "sell" or "restock"), place = place,
        title = need.repair and "Repair and sell" or (need.bags and "Sell your junk" or "Buy food and water"),
        what = string.format("%s %s. Talk to them.", place.name or "The vendor", does),
        why = "Fixing it on the way is quicker than running out mid-quest.",
        how = "Open their window. Coinwright sells your junk and repairs for you when you open it (if those are on in Settings).",
        progress = function() return "" end,
        done = function()
            local now = Sup.Red(Sup.Read())
            for _, item in ipairs(now) do if need[item.key] then return false end end
            return true
        end,
    }
    local title = table.concat(parts, " and ")
    return step, string.format("%s%s", title:sub(1, 1):upper(), title:sub(2)),
        string.format("%s %s, %d yards away.", place.name or "A vendor", does, math.floor(yards + 0.5))
end

function Sup.OfferFix(red)
    if Sup.snoozeUntil and Now() < Sup.snoozeUntil then return end
    local step, title, text = Sup.FixStep(red)
    if not step then Sup.HideCard() return end
    if ns.Guide.step and ns.Guide.step.id == step.id then Sup.HideCard() return end
    Sup.ShowCard(title, text, step)
end

function Sup.ShowCard(title, text, step)
    local c = Sup.card
    if not c then
        c = CreateFrame("Frame", "CoinwrightFixCard", UIParent)
        c:SetSize(360, 128)
        c:SetFrameStrata("MEDIUM")
        c.bg = c:CreateTexture(nil, "BACKGROUND"); c.bg:SetAllPoints(); c.bg:SetColorTexture(0.05, 0.07, 0.09, 0.94)
        c.edge = c:CreateTexture(nil, "BORDER"); c.edge:SetPoint("TOPLEFT"); c.edge:SetPoint("BOTTOMLEFT"); c.edge:SetWidth(4)
        c.edge:SetColorTexture(RED[1], RED[2], RED[3], 1)
        c.head = T.Text(c, 12, "bold", RED); c.head:SetPoint("TOPLEFT", 16, -10); c.head:SetText("FIX IT ON THE WAY")
        c.title = T.Text(c, 17, "bold", { 0.93, 0.95, 0.97 }); c.title:SetPoint("TOPLEFT", 16, -28); c.title:SetWidth(330)
        c.text = T.Text(c, 14, "body", { 0.84, 0.86, 0.89 }); c.text:SetPoint("TOPLEFT", c.title, "BOTTOMLEFT", 0, -4); c.text:SetWidth(330)
        c.add = ns.Widgets.Button(c, "Add to route", 130, function()
            if c.step then ns.Guide.Go(c.step) end
            c:Hide()
        end)
        c.later = ns.Widgets.Button(c, "Later", 90, function() Sup.snoozeUntil = Now() + SNOOZE; c:Hide() end)
        c.add:SetPoint("BOTTOMLEFT", 16, 12); c.later:SetPoint("LEFT", c.add, "RIGHT", 8, 0)
        Sup.card = c
    end
    local anchor = Sup.frame
    c:ClearAllPoints()
    c:SetPoint("BOTTOMRIGHT", anchor or UIParent, "TOPRIGHT", 0, 10)
    c.title:SetText(title)
    c.text:SetText(text)
    c.step = step
    c:Show()
end

function Sup.HideCard() if Sup.card then Sup.card:Hide() end end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local queued = false
local function Soon()
    if queued then return end
    queued = true
    if C_Timer and C_Timer.After then
        C_Timer.After(1, function() queued = false; ns.Try("supply belt", Sup.Update) end)
    else
        queued = false
    end
end
for _, e in ipairs({ "BAG_UPDATE_DELAYED", "UPDATE_INVENTORY_DURABILITY", "PLAYER_UPDATE_RESTING", "PLAYER_XP_UPDATE" }) do
    ns.RegisterEvent(e, Soon)
end
ns.RegisterEvent("UNIT_AURA", function(_, unit) if unit == "player" then Soon() end end)
ns.RegisterEvent("PLAYER_REGEN_DISABLED", function() if Sup.frame then Sup.frame:Hide() end Sup.HideCard() end)
ns.RegisterEvent("PLAYER_REGEN_ENABLED", Soon)
ns.On("BARS_BUILT", Soon)
ns.On("PLAYER_READY", function()
    Soon()
    if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(20, function() if not InCombat() then ns.Try("supply belt", Sup.Update) end end) end
end)

function Sup.Report(add)
    local parts = {}
    for _, item in ipairs(Sup.last or {}) do parts[#parts + 1] = string.format("%s %s (%s)", item.label, item.value, item.state) end
    add("Supply belt %s: %s", Sup.On() and "on" or "off", #parts > 0 and table.concat(parts, ", ") or "not shown yet")
    local lines = {}
    for _, k in ipairs({ "food", "drink", "bandage", "health" }) do
        local a, r, learned = Sup.Lines(k)
        lines[#lines + 1] = string.format("%s %d/%d%s", k, a, r, learned and " learned" or "")
    end
    add("Amber/red lines: %s", table.concat(lines, ", "))
end
