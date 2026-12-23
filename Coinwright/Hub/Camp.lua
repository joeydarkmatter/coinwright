--[[
  Coinwright - Camping (Joey, 2026-12-21)
  Forever's camps, for the character you're playing:

    camp prompt    between fights, when you'd stop to eat or drink anyway
                   and a campfire is ready, a "Camp here" card with a
                   Build camp button (you press it) and what you have for it
    camp timer     a tile on the supply belt: how long the fire burns
                   (about 10 minutes), how long your camp buffs last, when
                   you can light a new fire (5 minute wait) and place a camp
                   object again (1 hour wait); hover it for all of them
    10 minutes     camp buffs under 10 minutes: the voice says so, again
                   once a minute (5 times at most) until you camp again
    log off        away from an inn with a Cozy Sleeping Bag: lay it out
                   before you go (it builds rested XP like an inn)

  From the guides (Warcraft Tavern): Basic Campfire needs Cooking, Flint
  and Tinder and Simple Wood. Sit 1 minute for the buffs. The camp buffs'
  names aren't in any guide, so Coinwright learns them: the buffs you get
  within 2 minutes of lighting a fire are remembered as camp buffs.
]]

local _, ns = ...
local T = ns.Theme

local Camp = { fireUntil = false }
ns.Camp = Camp

Camp.FIRE_SPELL = "Basic Campfire"
Camp.FIRE_MINUTES = 10
Camp.FLINT, Camp.WOOD = 4471, 4470
Camp.OBJECTS = { "Camp Tent", "Sleeping Bag", "Bedroll" }
local LOW = 600
local NAG_EVERY, NAG_MAX = 60, 5
-- names that are camp buffs for sure; learned ones are added in play
Camp.PATTERNS = { "campfire", "camp", "fireside", "cozy" }

local function Safe(fn, ...)
    if type(fn) ~= "function" then return nil end
    local r = { pcall(fn, ...) }
    if not r[1] then return nil end
    return unpack(r, 2, table.maxn(r))
end
local function Now() return GetTime and GetTime() or 0 end
local function InCombat() return InCombatLockdown and InCombatLockdown() and true or false end
local function Readable(v) return v ~= nil and not (issecretvalue and issecretvalue(v)) end

local function Learned()
    local p = ns.Stats.DB()
    p.campAuras = p.campAuras or {}
    return p.campAuras
end

---------------------------------------------------------------------------
-- What you have
---------------------------------------------------------------------------
function Camp.KnowsFire()
    -- by name: Forever's spell ids may differ from the old game's
    for _, sp in ipairs(ns.Bars.KnownSpells()) do
        if sp.name == Camp.FIRE_SPELL then return true end
    end
    return false
end

-- Camp objects in your bags: { name, id, bag, slot }
function Camp.Objects()
    local out = {}
    if not C_Container then return out end
    for bag = 0, 4 do
        for slot = 1, Safe(C_Container.GetContainerNumSlots, bag) or 0 do
            local info = Safe(C_Container.GetContainerItemInfo, bag, slot)
            if info and info.itemID then
                local name = Safe(C_Item.GetItemInfo, info.itemID) or info.itemName or ""
                for _, n in ipairs(Camp.OBJECTS) do
                    if name:find(n, 1, true) then out[#out + 1] = { name = name, id = info.itemID, bag = bag, slot = slot } break end
                end
            end
        end
    end
    return out
end

function Camp.HasMats()
    return (Safe(C_Item.GetItemCount, Camp.FLINT) or 0) > 0 and (Safe(C_Item.GetItemCount, Camp.WOOD) or 0) > 0
end

-- Can an item be mailed? false when its tooltip says it's bound to you, nil when unknown.
function Camp.CanMail(bag, slot)
    local TI = C_TooltipInfo
    if not TI or not TI.GetBagItem then return nil end
    local data = Safe(TI.GetBagItem, bag, slot)
    if not data or not data.lines then return nil end
    for _, line in ipairs(data.lines) do
        local t = line.leftText
        if Readable(t) and type(t) == "string" and (t:find("Soulbound", 1, true) or t:find("Binds when picked up", 1, true)) then return false end
    end
    return true
end

---------------------------------------------------------------------------
-- Timers
---------------------------------------------------------------------------
local function IsCampAura(name)
    if not name or not Readable(name) then return false end
    if Learned()[name] then return true end
    local low = name:lower()
    if low == "well fed" then return false end
    for _, p in ipairs(Camp.PATTERNS) do if low:find(p, 1, true) then return true end end
    return false
end

-- Your camp buffs: { { name, left } }, out of combat only.
function Camp.Buffs()
    local out = {}
    if InCombat() or not C_UnitAuras or not C_UnitAuras.GetAuraDataByIndex then return out end
    for i = 1, 40 do
        local a = Safe(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
        if not a then break end
        if IsCampAura(a.name) and Readable(a.expirationTime) then
            local left = (a.expirationTime or 0) > 0 and (a.expirationTime - Now()) or nil
            out[#out + 1] = { name = a.name, left = left }
        end
    end
    return out
end

-- Shortest time left on a camp buff (seconds), or nil with none (or none that ends).
function Camp.BuffLeft()
    local best
    for _, b in ipairs(Camp.Buffs()) do if b.left and (not best or b.left < best) then best = b.left end end
    return best
end

function Camp.FireLeft()
    if not Camp.fireUntil then return nil end
    local left = Camp.fireUntil - Now()
    return left > 0 and left or nil
end

-- Seconds until the fire spell is ready again (0 = ready), nil if unknown.
function Camp.FireCooldown()
    if not C_Spell or not C_Spell.GetSpellCooldown then return nil end
    local cd = Safe(C_Spell.GetSpellCooldown, Camp.FIRE_SPELL)
    if type(cd) ~= "table" or not Readable(cd.startTime) or not Readable(cd.duration) then return nil end
    if (cd.startTime or 0) == 0 or (cd.duration or 0) <= 1.5 then return 0 end
    return math.max(0, cd.startTime + cd.duration - Now())
end

-- Seconds until a camp object can be placed again, nil if you carry none.
function Camp.ObjectCooldown()
    local obj = Camp.Objects()[1]
    if not obj or not C_Container or not C_Container.GetItemCooldown then return nil end
    local start, dur = Safe(C_Container.GetItemCooldown, obj.id)
    if not Readable(start) or not Readable(dur) then return nil end
    if not start or start == 0 then return 0 end
    return math.max(0, start + dur - Now())
end

local function Mins(secs) return string.format("%d min", math.max(1, math.ceil(secs / 60))) end

-- The supply belt's camp tile, or nil when camping isn't for you yet.
function Camp.Tile()
    if not Camp.KnowsFire() and #Camp.Objects() == 0 and not Camp.BuffLeft() then return nil end
    local fire, buff = Camp.FireLeft(), Camp.BuffLeft()
    local GREEN, AMBER, GREY = { 0.56, 0.94, 0.71 }, { 1, 0.77, 0.54 }, { 0.68, 0.72, 0.76 }
    local value, colour, state
    if buff then
        value, colour = "Buffs " .. Mins(buff), buff < LOW and AMBER or GREEN
        state = buff < LOW and "amber" or "green"
    elseif fire then
        value, colour, state = "Fire " .. Mins(fire), GREEN, "green"
    else
        local cd = Camp.FireCooldown()
        if cd and cd > 0 then value, colour = "Fire in " .. Mins(cd), GREY else value, colour = "Ready", GREY end
        state = "info"
    end
    return { key = "camp", label = "Camp", value = value, colour = colour, state = state }
end

-- Every timer, in words (for hover and the report).
function Camp.Lines()
    local out = {}
    local fire = Camp.FireLeft()
    out[#out + 1] = fire and ("Campfire burns another " .. Mins(fire)) or "No campfire burning"
    for _, b in ipairs(Camp.Buffs()) do out[#out + 1] = string.format("%s: %s left", b.name, b.left and Mins(b.left) or "no end") end
    local cd = Camp.FireCooldown()
    if cd then out[#out + 1] = cd > 0 and ("New fire in " .. Mins(cd)) or "You can light a new fire now" end
    local ocd = Camp.ObjectCooldown()
    if ocd then out[#out + 1] = ocd > 0 and ("Camp object again in " .. Mins(ocd)) or "You can place your camp object now" end
    return out
end

---------------------------------------------------------------------------
-- The "Camp here" card (the Build camp button is the game's own spell
-- button: you press it, Coinwright never does)
---------------------------------------------------------------------------
function Camp.ShouldPrompt()
    if InCombat() or not Camp.KnowsFire() or not Camp.HasMats() then return false end
    if Camp.snoozeUntil and Now() < Camp.snoozeUntil then return false end
    if Camp.FireLeft() or (Camp.BuffLeft() or 0) > LOW then return false end
    local cd = Camp.FireCooldown()
    if cd and cd > 0 then return false end
    if IsResting and Safe(IsResting) then return false end -- inns and cities: rested already
    -- when you'd stop anyway: low after a fight
    return ns.Cues and ns.Cues.AfterKey() ~= nil or false
end

local function Row(c, i)
    c.rows = c.rows or {}
    local r = c.rows[i]
    if r then return r end
    r = { left = T.Text(c, 14, "body", { 0.84, 0.86, 0.89 }), right = T.Text(c, 14, "bold") }
    r.left:SetPoint("TOPLEFT", 16, -56 - (i - 1) * 20)
    r.right:SetPoint("TOPRIGHT", -16, -56 - (i - 1) * 20)
    r.right:SetJustifyH("RIGHT")
    c.rows[i] = r
    return r
end

function Camp.ShowPrompt()
    if InCombat() then return end
    local c = Camp.card
    if not c then
        c = CreateFrame("Frame", "CoinwrightCampCard", UIParent)
        c:SetSize(340, 186)
        c:SetFrameStrata("MEDIUM")
        c.bg = c:CreateTexture(nil, "BACKGROUND"); c.bg:SetAllPoints(); c.bg:SetColorTexture(0.05, 0.07, 0.09, 0.94)
        c.edge = c:CreateTexture(nil, "BORDER"); c.edge:SetPoint("TOPLEFT"); c.edge:SetPoint("BOTTOMLEFT"); c.edge:SetWidth(4)
        c.edge:SetColorTexture(1, 0.77, 0.54, 1)
        c.head = T.Text(c, 12, "bold", { 1, 0.77, 0.54 }); c.head:SetPoint("TOPLEFT", 16, -10); c.head:SetText("CAMP HERE")
        c.title = T.Text(c, 16, "bold", { 0.93, 0.95, 0.97 }); c.title:SetPoint("TOPLEFT", 16, -28); c.title:SetWidth(310)
        c.title:SetText("Good spot: you're stopping anyway")
        local ok, b = pcall(CreateFrame, "Button", "CoinwrightCampBuild", c, "SecureActionButtonTemplate, UIPanelButtonTemplate")
        if not ok or not b then b = CreateFrame("Button", "CoinwrightCampBuild", c, "SecureActionButtonTemplate") end
        b:SetSize(130, 26)
        b:SetAttribute("type", "spell")
        b:SetAttribute("spell", Camp.FIRE_SPELL)
        if b.RegisterForClicks then b:RegisterForClicks("AnyUp", "AnyDown") end
        if b.SetText then b:SetText("Build camp") end
        b:SetPoint("BOTTOMLEFT", 16, 12)
        c.build = b
        c.later = ns.Widgets.Button(c, "Not now", 90, function() Camp.snoozeUntil = Now() + 600; c:Hide() end)
        c.later:SetPoint("LEFT", b, "RIGHT", 8, 0)
        Camp.card = c
    end
    local anchor = ns.Supplies and ns.Supplies.frame
    c:ClearAllPoints()
    c:SetPoint("BOTTOMLEFT", anchor or UIParent, anchor and "TOPLEFT" or "CENTER", 0, 10)
    local rows = {
        { Camp.FIRE_SPELL, "Known", true },
        { "Flint and Tinder, Simple Wood", Camp.HasMats() and "In bags" or "Missing", Camp.HasMats() },
    }
    local obj = Camp.Objects()[1]
    rows[#rows + 1] = { "Camp object (rested XP)", obj and obj.name or "None in bags", obj ~= nil }
    rows[#rows + 1] = { "Sit 1 minute for the buffs", "", true }
    for i, row in ipairs(rows) do
        local r = Row(c, i)
        r.left:SetText(row[1]); r.right:SetText(row[2])
        r.right:SetTextColor(unpack(row[3] and { 0.56, 0.94, 0.71 } or { 1, 0.77, 0.54 }))
    end
    c:Show()
    ns.Dwarf.Say("campHere", true)
    Camp.prompted = Now()
end

function Camp.HidePrompt() if Camp.card and not InCombat() then Camp.card:Hide() end end

---------------------------------------------------------------------------
-- Before you log off: the sleeping bag
---------------------------------------------------------------------------
function Camp.LogoffCheck()
    if InCombat() or (IsResting and Safe(IsResting)) then return false end
    local bag
    for _, o in ipairs(Camp.Objects()) do if o.name:find("Sleeping Bag", 1, true) or o.name:find("Bedroll", 1, true) then bag = o break end end
    if not bag then return false end
    local c = Camp.bagCard
    if not c then
        c = CreateFrame("Frame", "CoinwrightBagCard", UIParent)
        c:SetSize(340, 120)
        c:SetPoint("CENTER", 0, 120)
        c:SetFrameStrata("DIALOG")
        c.bg = c:CreateTexture(nil, "BACKGROUND"); c.bg:SetAllPoints(); c.bg:SetColorTexture(0.05, 0.07, 0.09, 0.94)
        c.head = T.Text(c, 12, "bold", { 0.68, 0.72, 0.76 }); c.head:SetPoint("TOPLEFT", 16, -10); c.head:SetText("BEFORE YOU LOG OFF")
        c.text = T.Text(c, 15, "body", { 0.93, 0.95, 0.97 }); c.text:SetPoint("TOPLEFT", 16, -28); c.text:SetWidth(310)
        local ok, b = pcall(CreateFrame, "Button", "CoinwrightBagUse", c, "SecureActionButtonTemplate, UIPanelButtonTemplate")
        if not ok or not b then b = CreateFrame("Button", "CoinwrightBagUse", c, "SecureActionButtonTemplate") end
        b:SetSize(150, 26)
        b:SetAttribute("type", "item")
        if b.RegisterForClicks then b:RegisterForClicks("AnyUp", "AnyDown") end
        if b.SetText then b:SetText("Lay it out") end
        b:SetPoint("BOTTOMLEFT", 16, 12)
        c.use = b
        c.close = ns.Widgets.Button(c, "No thanks", 100, function() c:Hide() end)
        c.close:SetPoint("LEFT", b, "RIGHT", 8, 0)
        Camp.bagCard = c
    end
    c.use:SetAttribute("item", bag.name)
    c.text:SetText(string.format("Lay out your %s here. It builds rested XP like an inn, and you start next time right at your next step. (Laying it out stops the log-off; log off again after.)", bag.name))
    c:Show()
    ns.Dwarf.Say("sleepingBag", true)
    return true
end

---------------------------------------------------------------------------
-- Watching
---------------------------------------------------------------------------
local nag = { key = nil, n = 0, at = -999 }
function Camp.Tick()
    if InCombat() then return end
    local left = Camp.BuffLeft()
    if left and left < LOW then
        local now = Now()
        if nag.n < NAG_MAX and now - nag.at >= NAG_EVERY then
            nag.n, nag.at = nag.n + 1, now
            ns.Dwarf.Say("campLow", true)
        end
    elseif left and left >= LOW then
        nag.n = 0
    end
    if Camp.fireUntil and Now() >= Camp.fireUntil then
        Camp.fireUntil = false
        ns.Dwarf.Say("campFireOut")
    end
    if Camp.ShouldPrompt() and not (Camp.card and Camp.card:IsShown()) then Camp.ShowPrompt() end
end

function Camp.OnCast(spellID)
    if not Readable(spellID) then return end
    local name = Safe(C_Spell and C_Spell.GetSpellName, spellID)
    if not Readable(name) or type(name) ~= "string" or not name:find("Campfire", 1, true) then return end
    Camp.fireUntil = Now() + Camp.FIRE_MINUTES * 60
    nag.n = 0
    Camp.HidePrompt()
    ns.Stats.CampBuilt()
    -- learn the camp buffs: what you have 70 seconds and 2 minutes later that you didn't before
    local before = {}
    for i = 1, 40 do
        local a = C_UnitAuras and Safe(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
        if not a then break end
        if Readable(a.name) then before[a.name] = true end
    end
    local function Learn()
        if InCombat() then return end
        for i = 1, 40 do
            local a = C_UnitAuras and Safe(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
            if not a then break end
            if Readable(a.name) and not before[a.name] and a.name ~= "Well Fed" and a.name ~= "Food" and a.name ~= "Drink" then Learned()[a.name] = true end
        end
    end
    if C_Timer and C_Timer.After then C_Timer.After(70, Learn); C_Timer.After(120, Learn) end
end

ns.RegisterEvent("UNIT_SPELLCAST_SUCCEEDED", function(_, unit, _, spellID)
    if unit == "player" then ns.Try("camp", function() Camp.OnCast(spellID) end) end
end)
ns.RegisterEvent("PLAYER_CAMPING", function() ns.Try("camp", Camp.LogoffCheck) end)
ns.RegisterEvent("PLAYER_REGEN_DISABLED", function() if Camp.card then Camp.card:Hide() end if Camp.bagCard then Camp.bagCard:Hide() end end)
ns.RegisterEvent("PLAYER_REGEN_ENABLED", function()
    if C_Timer and C_Timer.After then C_Timer.After(2, function() ns.Try("camp", Camp.Tick) end) end
end)
ns.On("PLAYER_READY", function()
    if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(15, function() ns.Try("camp", Camp.Tick) end) end
end)

function Camp.Report(add)
    local names = {}
    for n in pairs(Learned()) do names[#names + 1] = n end
    add("Camp: fire known %s, flint and wood %s, objects %d; learned camp buffs: %s", tostring(Camp.KnowsFire()), tostring(Camp.HasMats()),
        #Camp.Objects(), #names > 0 and table.concat(names, ", ") or "none yet")
    add("Camp timers: %s", table.concat(Camp.Lines(), "; "))
    for _, o in ipairs(Camp.Objects()) do
        local m = Camp.CanMail(o.bag, o.slot)
        add("  %s: can be mailed to alts: %s", o.name, m == nil and "unknown" or tostring(m))
    end
end
