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

local MAX_WAYS = 8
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
    return string.format("%s\n|cffd8c8a8%s, %s|r", o.text or o.kind, cost, time)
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
    r.later:SetShown(not a.only); r.never:SetShown(not a.only)
    r.chosen = false
    local h = 34 + n * WAY_H + (a.only and 10 or 50)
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
        if o.altItem then
            -- the other item instead: this one asks again next level
            ns.Acquire.Get(rec, o.altItem.id, a.slot, o, o.altItem.name)
            if rec.gearPlan[a.id] then ns.Acquire.Drop(rec, a.id) end
            ns.Acquire.Later(rec, a.id)
        else
            ns.Acquire.Get(rec, a.id, a.slot, o, a.name)
        end
        r.note:SetText("|cff8ef0b5Added to the guide's arrow:|r " .. (o.text or o.kind))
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

-- "Change way": the ways for one item you already chose, in the same window.
function UI.ShowItem(id, rec)
    rec = rec or ns.Character.GetCurrent()
    if not rec or not ns.Acquire then return false end
    local p = rec.gearPlan and rec.gearPlan[id]
    local opts = ns.Acquire.Options(id, rec, nil)
    if not opts[1] then return false end
    return UI.Show(rec, true, { { id = id, slot = p and p.slot, group = p and p.slot and ("slot " .. p.slot) or nil,
        name = (p and p.name) or ns.Items.GetName(id), options = opts, now = p and p.option and p.option.text, only = true } })
end

-- Shows the list. Returns true when there was something to show.
function UI.Show(rec, force, only)
    rec = rec or ns.Character.GetCurrent()
    if not rec or not ns.Acquire then return false end
    local items = only or ns.Acquire.ToAsk(rec)
    if #items == 0 then return false end
    frame = frame or Create()
    local f = frame
    if only then
        f.title:SetText("Change Way")
        f.intro:SetText(string.format("Every way to get %s. %s Pick another and the old one stops.", only[1].name or "it",
            only[1].now and ("Now: " .. only[1].now .. ".") or ""))
    else
        f.title:SetText("Gear You Can Get")
        f.intro:SetText(string.format("%d item%s would be better than what you wear. Every way to get each one is below, with its cost and time. You choose.",
            #items, #items == 1 and "" or "s"))
    end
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
local results = {} -- the "Find my gear" window rows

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
    if not ok then
        ns.Print("Coinwright: search failed: " .. tostring(err))
        searching[it.id] = nil
        if it.res then it.res.searching = nil end
        NextSearch()
    end
end

function UI.FindMyGear()
    local rec = ns.Character.GetCurrent()
    if not rec then return end
    queue = Wanted(rec)
    if #queue == 0 then
        ns.Print("Coinwright: no Auction House gear on your list. Choose \"Get it\" on the Gear page's list first.")
        return
    end
    results = {}
    for _, it in ipairs(queue) do
        it.res = { id = it.id, name = it.name, searching = true }
        results[#results + 1] = it.res
    end
    UI.ShowResults()
    NextSearch()
end

---------------------------------------------------------------------------
-- The results window: each item, its cheapest buyout, whether you can
-- afford it, and a one-click "Buy now" (Joey, 1.6.0 report)
---------------------------------------------------------------------------
local resFrame
local RES_W, RES_ROW = 560, 74

local function ResFrame()
    if resFrame then return resFrame end
    local f = CreateFrame("Frame", "CoinwrightAHResults", UIParent, "BackdropTemplate")
    f:SetWidth(RES_W)
    f:SetPoint("LEFT", AuctionHouseFrame or UIParent, AuctionHouseFrame and "RIGHT" or "CENTER", 8, 0)
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetClampedToScreen(true)
    table.insert(UISpecialFrames, "CoinwrightAHResults")
    T.Skin(f, "parchment")
    f.title = T.Text(f, 20, "title", C.gold)
    f.title:SetPoint("TOP", 0, -22)
    f.title:SetText("Your Gear on the Auction House")
    f.money = T.Text(f, 15, "body", C.ink)
    f.money:SetPoint("TOPLEFT", 26, -54)
    f.money:SetWidth(RES_W - 52)
    f.close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    f.close:SetSize(26, 26)
    f.close:SetPoint("TOPRIGHT", -14, -12)
    f.close:SetScript("OnClick", function() f:Hide() end)
    f.holder = CreateFrame("Frame", nil, f)
    f.holder:SetPoint("TOPLEFT", 22, -84)
    f.holder:SetPoint("BOTTOMRIGHT", -22, 20)
    f.scroll, f.child = T.ScrollArea(f.holder, RES_W - 44)
    f.rows = {}
    resFrame = f
    return f
end

local function ResRow(f, i)
    local r = f.rows[i]
    if r then return r end
    r = CreateFrame("Frame", nil, f.child)
    r:SetSize(RES_W - 60, RES_ROW)
    r:SetPoint("TOPLEFT", 0, -(i - 1) * RES_ROW)
    r.name = T.Text(r, 16, "bold", C.gold)
    r.name:SetPoint("TOPLEFT", 0, -4)
    r.name:SetWidth(RES_W - 200)
    r.price = T.Text(r, 15, "body", C.ink)
    r.price:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -4)
    r.price:SetWidth(RES_W - 200)
    r.price:SetSpacing(2)
    r.buy = ns.Widgets.Button(r, "Buy now", 120, function() UI.Buy(r.res) end)
    r.buy:SetPoint("RIGHT", 0, 6)
    f.rows[i] = r
    return r
end

function UI.ShowResults()
    local f = ResFrame()
    local money = GetMoney and GetMoney() or 0
    f.money:SetText(string.format("You have %s. Each \"Buy now\" is one click, and it arrives in your mailbox.", Money(money)))
    for i, res in ipairs(results) do
        local r = ResRow(f, i)
        r.res = res
        r.name:SetText(res.name or "?")
        if res.bought then
            r.price:SetText("|cff8ef0b5Bought! Collect it from a mailbox.|r")
            r.buy:Hide()
        elseif res.searching then
            r.price:SetText("Searching...")
            r.buy:Hide()
        elseif not res.best then
            r.price:SetText("Nobody is selling it right now. Coinwright keeps watching your scans.")
            r.buy:Hide()
        elseif res.best.buyoutAmount <= money then
            r.price:SetText(string.format("%s. |cff8ef0b5You can afford it|r (you'd have %s left).", Money(res.best.buyoutAmount), Money(money - res.best.buyoutAmount)))
            r.buy:Show()
        else
            r.price:SetText(string.format("%s. |cffff8a8aYou're %s short.|r The arrow helps you farm it.", Money(res.best.buyoutAmount), Money(res.best.buyoutAmount - money)))
            r.buy:Hide()
        end
        r:Show()
    end
    for i = #results + 1, #f.rows do f.rows[i]:Hide() end
    f.child:SetHeight(#results * RES_ROW)
    f:SetHeight(math.max(220, math.min(T.ScreenHeight(80), 110 + #results * RES_ROW)))
    f:Show()
end

function UI.Buy(res)
    if not res or not res.best or res.bought then return end
    local money = GetMoney and GetMoney() or 0
    if res.best.buyoutAmount > money then UI.ShowResults() return end
    local ok, err = pcall(AH.PlaceBid, res.best.auctionID, res.best.buyoutAmount)
    if ok then
        res.bought = true
        ns.Print(string.format("Bought %s for %s. It's waiting in your mailbox.", res.name or "it", Money(res.best.buyoutAmount)))
    else
        ns.Print("Coinwright: couldn't buy it: " .. tostring(err))
    end
    UI.ShowResults()
end

-- Results for one item: the cheapest buyout goes in the window.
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
    local res = it.res
    if res then res.searching, res.best = nil, best end
    local rec = ns.Character.GetCurrent()
    if best and rec and rec.gearPlan and rec.gearPlan[id] then
        rec.gearPlan[id].option.cost = best.buyoutAmount
        rec.gearPlan[id].option.watch = nil
    end
    UI.ShowResults()
    NextSearch()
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
