--[[
  Coinwright - "Gear You Can Get" list
  One window listing every missing best item. Every way to get it is shown
  side by side with its cost and time (Joey: "always show me the options"),
  each with its own "This way" button. Nothing is picked for you.
    Later    - asks again at your next level
    Never    - stops asking about that item
  The window scrolls, fits on the screen and closes with its X or Escape.
]]

local _, ns = ...
local T = ns.Theme
local C = T.colors

local UI = {}
ns.AcquireUI = UI

local WIDTH = 600

local function Money(c) return ns.FormatMoney(math.floor(c or 0)) end

local frame
local function Create()
    local f = CreateFrame("Frame", "CoinwrightGearList", UIParent, "BackdropTemplate")
    f:SetWidth(WIDTH)
    f:SetPoint("CENTER", 0, 40)
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetClampedToScreen(true)
    f:Hide()
    table.insert(UISpecialFrames, "CoinwrightGearList")
    T.Skin(f, "parchment")

    f.title = T.Text(f, 22, "title", C.gold)
    f.title:SetPoint("TOP", 0, -26)
    f.title:SetJustifyH("CENTER")
    f.title:SetText("Gear You Can Get")

    f.intro = T.Text(f, 15, "body", C.ink)
    f.intro:SetPoint("TOPLEFT", 30, -60)
    f.intro:SetWidth(WIDTH - 60)
    f.intro:SetSpacing(3)

    f.close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    f.close:SetSize(26, 26)
    f.close:SetPoint("TOPRIGHT", -16, -14)
    f.close:SetFrameLevel((f:GetFrameLevel() or 1) + 10)
    f.close:SetScript("OnClick", function() f:Hide() end)

    f.holder = CreateFrame("Frame", nil, f)
    f.holder:SetPoint("TOPLEFT", 26, -110)
    f.holder:SetPoint("BOTTOMRIGHT", -26, 26)
    f.scroll, f.child = T.ScrollArea(f.holder, WIDTH - 52)
    f.rows = {}
    return f
end

local MAX_WAYS = 5
local WAY_H = 50

local function Row(f, i)
    local r = f.rows[i]
    if r then return r end
    r = CreateFrame("Frame", nil, f.child)
    r:SetWidth(WIDTH - 70)
    r.name = T.Text(r, 17, "bold", C.gold)
    r.name:SetPoint("TOPLEFT", 0, -4)
    r.name:SetWidth(WIDTH - 80)
    r.note = T.Text(r, 15, "body", C.ink)
    r.note:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -6)
    r.note:SetWidth(WIDTH - 80)
    r.note:SetSpacing(2)
    -- every way to get it, side by side, each with its own button
    r.ways = {}
    for w = 1, MAX_WAYS do
        local line = CreateFrame("Frame", nil, r)
        line:SetSize(WIDTH - 80, WAY_H)
        line:SetPoint("TOPLEFT", 0, -34 - (w - 1) * WAY_H)
        line.text = T.Text(line, 15, "body", C.ink)
        line.text:SetPoint("LEFT", 0, 0)
        line.text:SetWidth(WIDTH - 230)
        line.text:SetSpacing(2)
        line.pick = ns.Widgets.Button(line, "This way", 120, function() UI.Choose(r, "get", w) end)
        line.pick:SetPoint("RIGHT", 0, 0)
        r.ways[w] = line
    end
    r.later = ns.Widgets.Button(r, "Later", 100, function() UI.Choose(r, "later") end)
    r.never = ns.Widgets.Button(r, "Never", 100, function() UI.Choose(r, "never") end)
    r.never:SetPoint("LEFT", r.later, "RIGHT", 8, 0)
    f.rows[i] = r
    return r
end

local function WayText(o)
    local cost = (o.cost or 0) > 0 and Money(o.cost) or "free"
    if o.priceGuess and (o.cost or 0) > 0 then cost = "about " .. cost end
    if o.priceUnknown then cost = "price not seen yet" end
    local time = (o.minutes or 0) < 4 and "now" or string.format("about %d min", math.floor(o.minutes + 0.5))
    return string.format("%s\n|cff5a4a32%s, %s|r", o.text or o.kind, cost, time)
end

-- Returns the row's height.
local function FillRow(r)
    local a = r.item
    r.name:SetText(string.format("%s  (%s)", a.name or "?", a.group or "slot"))
    r.note:SetText("")
    local n = math.min(#a.options, MAX_WAYS)
    for w = 1, MAX_WAYS do
        local line = r.ways[w]
        local o = a.options[w]
        if w <= n then
            line.text:SetText(WayText(o))
            line.pick:Show()
            line:Show()
        else
            line:Hide()
        end
    end
    r.later:ClearAllPoints()
    r.later:SetPoint("TOPLEFT", 0, -34 - n * WAY_H - 6)
    r.later:Show(); r.never:Show()
    r.chosen = false
    local h = 34 + n * WAY_H + 50
    r:SetHeight(h)
    return h
end

function UI.Choose(r, what, w)
    local rec = ns.Character.GetCurrent()
    if not rec or not r.item or r.chosen then return end
    local a = r.item
    if what == "get" then
        local o = a.options[w or 1]
        if not o then return end
        ns.Acquire.Get(rec, a.id, a.slot, o, a.name)
        r.note:SetText("|cff2a6b1aAdded to the guide's arrow:|r " .. (o.text or o.kind))
    elseif what == "later" then
        ns.Acquire.Later(rec, a.id)
        r.note:SetText("I'll ask again at your next level.")
    else
        ns.Acquire.Never(rec, a.id)
        r.note:SetText("I won't ask about this one again. (The Gear page still lists it.)")
    end
    r.chosen = true
    for _, line in ipairs(r.ways) do line:Hide() end
    r.later:Hide(); r.never:Hide()
end

-- Shows the list. Returns true when there was something to show.
function UI.Show(rec, force)
    rec = rec or ns.Character.GetCurrent()
    if not rec or not ns.Acquire then return false end
    local items = ns.Acquire.ToAsk(rec)
    if #items == 0 then return false end
    frame = frame or Create()
    local f = frame
    f.intro:SetText(string.format("%d item%s would be better than what you wear. Every way to get each one is below, with its cost and time. You choose.",
        #items, #items == 1 and "" or "s"))
    local y = 0
    for i, a in ipairs(items) do
        local r = Row(f, i)
        r.item = a
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 0, -y)
        y = y + FillRow(r) + 14
        r:Show()
    end
    for i = #items + 1, #f.rows do f.rows[i]:Hide() end
    f.child:SetHeight(y)
    -- fits the screen: the list scrolls when it's longer
    local h = math.min(T.ScreenHeight(80), 140 + y)
    f:SetHeight(math.max(300, h))
    f:Show()
    return true
end

---------------------------------------------------------------------------
-- The Auction House: "Find my gear"
---------------------------------------------------------------------------
local AH = C_AuctionHouse
local searching = {}  -- itemID -> true while we wait for results
local queue = {}

local function Wanted(rec)
    local out = {}
    for id, p in pairs(rec.gearPlan or {}) do
        if p.kind == "auction" and not ns.Acquire.Have(id) then out[#out + 1] = { id = id, name = p.name } end
    end
    return out
end

local function NextSearch()
    local it = table.remove(queue, 1)
    if not it then return end
    if not (AH and AH.MakeItemKey and AH.SendSearchQuery) then
        ns.Print("Coinwright: this Auction House can't search for one item.")
        return
    end
    searching[it.id] = it
    local key = AH.MakeItemKey(it.id)
    local ok, err = pcall(AH.SendSearchQuery, key, { { sortOrder = 0, reverseSort = false } }, false)
    if not ok then ns.Print("Coinwright: search failed: " .. tostring(err)) searching[it.id] = nil NextSearch() end
end

function UI.FindMyGear()
    local rec = ns.Character.GetCurrent()
    if not rec then return end
    queue = Wanted(rec)
    if #queue == 0 then
        ns.Print("Coinwright: no Auction House gear on your list. Choose \"Get it\" on the Gear page's list first.")
        return
    end
    ns.Print(string.format("Coinwright: looking for %d item%s...", #queue, #queue == 1 and "" or "s"))
    NextSearch()
end

-- Results for one item: offer the cheapest buyout you can pay, one click.
ns.RegisterEvent("ITEM_SEARCH_RESULTS_UPDATED", function(_, itemKey)
    local id = type(itemKey) == "table" and itemKey.itemID
    local it = id and searching[id]
    if not it then return end
    searching[id] = nil
    local best
    for i = 1, (AH.GetNumItemSearchResults and AH.GetNumItemSearchResults(itemKey)) or 0 do
        local r = AH.GetItemSearchResultInfo(itemKey, i)
        if r and r.buyoutAmount and r.auctionID and (not best or r.buyoutAmount < best.buyoutAmount) then best = r end
    end
    local money = GetMoney and GetMoney() or 0
    if not best then
        ns.Print(string.format("Coinwright: nobody is selling %s right now.", it.name or "it"))
        NextSearch()
    elseif best.buyoutAmount > money then
        ns.Print(string.format("Coinwright: %s costs %s; you have %s. The arrow will farm the difference first.", it.name or "it", Money(best.buyoutAmount), Money(money)))
        local rec = ns.Character.GetCurrent()
        if rec and rec.gearPlan and rec.gearPlan[id] then rec.gearPlan[id].option.cost = best.buyoutAmount; rec.gearPlan[id].option.watch = nil end
        NextSearch()
    else
        ns.Popup.Show({ title = "Buy Your Gear?", dwarf = "guideBuy",
            text = string.format("%s for %s.\n\nYou have %s.", it.name or "?", Money(best.buyoutAmount), Money(money)),
            accept = "Buy it", onAccept = function()
                local ok, err = pcall(AH.PlaceBid, best.auctionID, best.buyoutAmount)
                if not ok then ns.Print("Coinwright: couldn't buy it: " .. tostring(err)) end
                NextSearch()
            end,
            cancel = "Skip", onCancel = NextSearch })
    end
end)

local findButton
ns.On("AH_OPENED", function()
    if findButton or not AuctionHouseFrame then return end
    findButton = ns.Widgets.Button(AuctionHouseFrame, "Find my gear", 140, UI.FindMyGear)
    findButton:SetPoint("BOTTOMRIGHT", AuctionHouseFrame, "TOPRIGHT", -200, -2)
    findButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Find my gear", 0.83, 0.63, 0.09)
        local rec = ns.Character.GetCurrent()
        local n = rec and #Wanted(rec) or 0
        GameTooltip:AddLine(n > 0 and string.format("Searches for the %d item%s you chose to buy here, and asks before buying each one.", n, n == 1 and "" or "s")
            or "Nothing to buy here yet: choose \"Get it\" on the Gear list first.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    findButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
end)
