--[[
  Coinwright - wish lists (redesign Joey approved, 2026-12-20)
  Since 1.7.1 every item you chose gets a card, whatever the way (farm it,
  the Auction House, a quest...), with "Change way". Alt crafts keep their
  five-step wish list. The Gear page's "Wish Lists" button and /cw wish
  open them; with none, they say so and offer "Get my gear".
  1.7.2 (Joey): at most 3 cards, nearest to done first, then a "N more wish
  lists" line that opens every one in a scrolling window.
  1. A small card per wish list under the game's quest tracker: the item,
     who it's for and who makes it, a five-part progress bar, "Next: ..."
     in plain words, and two buttons: Open and Go now.
  2. "Open" shows the Wish List window: what the item gives you, the five
     steps as cards (DONE / NOW / NEXT / LAST, and whose step it is), the
     materials with "Farm it" and "Buy it" buttons, the other ways to get
     the item, and Pause, Cancel wish and Go now.
  Steps still tick themselves off. The leveling route stays in charge:
  wish steps join it when they're on your way, or when you press Go now.
]]

local _, ns = ...
local T = ns.Theme
local C = T.colors

local UI = {}
ns.WishTracker = UI

local CARD_W = 360
local GREEN, ORANGE, GREY = { 0.18, 0.42, 0.12 }, { 0.82, 0.54, 0.11 }, { 0.84, 0.79, 0.66 }
local function Money(c) return ns.FormatMoney(math.floor(c or 0)) end
local function Icon(id)
    local fn = C_Item and C_Item.GetItemIconByID
    local ok, icon = pcall(fn or function() return nil end, id)
    return ok and icon or 134400
end

-- Wish lists this character is part of (as the one who wants it or the
-- crafter), then every other item this character chose.
function UI.Lists()
    local out = {}
    if not (ns.db and ns.Acquire) then return out end
    for n, w in ipairs(ns.Acquire.Wishes()) do
        if ns.Acquire.WishActive(w) and (w.from == ns.currentKey or w.crafter == ns.currentKey) then
            out[#out + 1] = { n = n, w = w }
        end
    end
    local rec = ns.Character.GetCurrent()
    if rec and ns.Acquire.PlanCards then
        for _, c in ipairs(ns.Acquire.PlanCards(rec)) do out[#out + 1] = { plan = c.id, p = c.p } end
    end
    return out
end

-- "Next: you. Buy it at the Auction House." for a chosen item.
function UI.PlanNext(rec, id, stages)
    local step = ns.Acquire.PlanStep(rec, id)
    if step and step.title and step.title ~= "" then return "Next: you. " .. step.title .. "." end
    for _, st in ipairs(stages) do
        if not st.done then return "Next: you. " .. st.text .. "." end
    end
    return "Next: nothing to do right now."
end

-- "Next: Alty crafts them." from this character's point of view.
function UI.NextText(w, stages)
    if w.paused then return "Paused. Press Go now to carry on." end
    for _, st in ipairs(stages) do
        if not st.done and st.ready then
            if st.who == ns.currentKey then
                return string.format("Next: you. %s.", st.text)
            end
            return string.format("Next: %s. %s. Log in on %s and the arrow takes over.", st.whoName or "your other character", st.text, st.whoName or "them")
        end
    end
    return "Next: nothing to do right now."
end

---------------------------------------------------------------------------
-- 1. The cards under the quest tracker
---------------------------------------------------------------------------
local holder
local function Holder()
    if holder then return holder end
    local f = CreateFrame("Frame", "CoinwrightWishTracker", UIParent)
    f:SetWidth(CARD_W)
    f:SetFrameStrata("MEDIUM")
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local _, _, _, x, y = self:GetPoint()
        ns.db.settings.wishBoxPos = { x = x, y = y }
    end)
    f.cards = {}
    f.more = false
    f:Hide()
    holder = f
    return f
end

local function Place(f)
    f:ClearAllPoints()
    local pos = ns.db and ns.db.settings and ns.db.settings.wishBoxPos
    if pos then
        f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", pos.x, pos.y)
    elseif ObjectiveTrackerFrame then
        f:SetPoint("TOPRIGHT", ObjectiveTrackerFrame, "BOTTOMRIGHT", 0, -8)
    else
        f:SetPoint("RIGHT", UIParent, "RIGHT", -60, -80)
    end
end

local MAX_STAGES = 6

local function Card(f, i)
    local c = f.cards[i]
    if c then return c end
    c = CreateFrame("Frame", nil, f, "BackdropTemplate")
    c:SetWidth(CARD_W)
    T.Skin(c, "parchment")
    c.icon = c:CreateTexture(nil, "ARTWORK")
    c.icon:SetSize(44, 44)
    c.icon:SetPoint("TOPLEFT", 14, -14)
    c.name = T.Text(c, 17, "bold", C.gold)
    c.name:SetPoint("TOPLEFT", c.icon, "TOPRIGHT", 10, -2)
    c.name:SetWidth(CARD_W - 90)
    c.name:SetWordWrap(false)
    c.who = T.Text(c, 14, "body", C.inkSoft)
    c.who:SetPoint("TOPLEFT", c.name, "BOTTOMLEFT", 0, -4)
    c.who:SetWidth(CARD_W - 90)
    c.bars = {}
    for k = 1, MAX_STAGES do
        c.bars[k] = c:CreateTexture(nil, "ARTWORK")
    end
    c.next = T.Text(c, 15, "body", C.ink)
    c.next:SetPoint("TOPLEFT", 14, -86)
    c.next:SetWidth(CARD_W - 28)
    c.open = ns.Widgets.Button(c, "Open", 90, function() UI.OpenItem(c.item) end)
    c.go = ns.Widgets.Button(c, "Go now", 100, function() UI.GoItem(c.item) end)
    c.change = ns.Widgets.Button(c, "Change way", 130, function() UI.ChangeWay(c.item) end)
    f.cards[i] = c
    return c
end

-- The bar: one segment per stage, green done, orange now, grey later.
local function Bar(c, stages, paused)
    local n = math.max(1, math.min(#stages, MAX_STAGES))
    local segW = math.floor((CARD_W - 28 - (n - 1) * 6) / n)
    local now = false
    for k = 1, MAX_STAGES do
        local b = c.bars[k]
        local st = stages[k]
        if k <= n and st then
            local col = st.done and GREEN or (not now and st.ready and not paused) and ORANGE or GREY
            if not st.done and st.ready then now = true end
            b:ClearAllPoints()
            b:SetSize(segW, 10)
            b:SetPoint("TOPLEFT", 14 + (k - 1) * (segW + 6), -68)
            b:SetColorTexture(col[1], col[2], col[3], 1)
            b:Show()
        else
            b:Hide()
        end
    end
end

-- What a card or list row shows: { itemID, name, who, next, stages,
-- paused, canChange, done (0 to 1) }.
function UI.Describe(item, rec)
    local d = {}
    if item.plan then
        local p = item.p
        d.stages = ns.Acquire.PlanStages(rec, item.plan)
        d.itemID, d.name = item.plan, p.name or "?"
        d.who = "Way: " .. ns.Acquire.WayName(p.option) .. "."
        d.next = UI.PlanNext(rec, item.plan, d.stages)
        d.canChange = true
    else
        local w = item.w
        d.stages = ns.Acquire.Stages(w)
        d.itemID, d.name = w.item, w.name or "?"
        d.who = string.format("For %s. %s makes it.", w.fromName or "?", w.crafterName or "?")
        d.next = UI.NextText(w, d.stages)
        d.paused = w.paused
        d.canChange = w.from == ns.currentKey
    end
    local done = 0
    for _, st in ipairs(d.stages) do if st.done then done = done + 1 end end
    d.done = #d.stages > 0 and done / #d.stages or 0
    return d
end

-- Up to this many cards under the tracker (Joey: 3, then "N more").
UI.MAX_CARDS = 3

-- Nearest to done first (ties: wish lists, then the order you chose them).
function UI.Sorted(lists, rec)
    for i, item in ipairs(lists) do item.d = UI.Describe(item, rec); item.order = i end
    table.sort(lists, function(a, b)
        if a.d.done ~= b.d.done then return a.d.done > b.d.done end
        return a.order < b.order
    end)
    return lists
end

-- 1.10.0 (Joey: "the wishlist needs to go"): the cards and the box are
-- off. The code stays for the tests; UI.off = false brings it back.
UI.off = true

function UI.Refresh()
    if UI.off then
        if holder then holder:Hide() end
        if UI.window then UI.window:Hide() end
        return
    end
    if not ns.db or not ns.Acquire then return end
    ns.Acquire.UpdateWishes()
    local lists = UI.Lists()
    if #lists == 0 then
        if holder then holder:Hide() end
        if UI.window then UI.window:Hide() end
        return
    end
    local f = Holder()
    Place(f)
    local rec = ns.Character.GetCurrent()
    lists = UI.Sorted(lists, rec)
    local y = 0
    local shown = math.min(#lists, UI.MAX_CARDS)
    for i = 1, shown do
        local item = lists[i]
        local d = item.d
        local c = Card(f, i)
        c.item = item
        c.icon:SetTexture(Icon(d.itemID))
        c.name:SetText(d.name)
        c.who:SetText(d.who)
        Bar(c, d.stages, d.paused)
        c.next:SetText(d.next)
        local textH = math.max(20, (c.next.GetStringHeight and c.next:GetStringHeight()) or 40)
        c.open:ClearAllPoints()
        c.open:SetPoint("TOPLEFT", c.next, "BOTTOMLEFT", 0, -10)
        c.go:ClearAllPoints()
        c.go:SetPoint("LEFT", c.open, "RIGHT", 6, 0)
        c.change:ClearAllPoints()
        c.change:SetPoint("LEFT", c.go, "RIGHT", 6, 0)
        c.change:SetShown(d.canChange)
        local h = 86 + textH + 10 + 30 + 16
        c:SetHeight(h)
        c:ClearAllPoints()
        c:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -y)
        c:Show()
        y = y + h + 8
    end
    for i = shown + 1, #f.cards do f.cards[i]:Hide() end
    -- the rest: one line that opens the full list
    if not f.more then
        f.more = ns.Widgets.Button(f, "", CARD_W, function() UI.ShowList() end)
    end
    local rest = #lists - shown
    if rest > 0 then
        f.more.label:SetText(string.format("%d more wish list%s", rest, rest == 1 and "" or "s"))
        f.more:ClearAllPoints()
        f.more:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -y)
        f.more:Show()
        y = y + 40
    else
        f.more:Hide()
    end
    f:SetHeight(math.max(10, y))
    f:Show()
    if UI.window and UI.window:IsShown() then UI.FillWindow() end
    if UI.listWindow and UI.listWindow:IsShown() then UI.FillList() end
end

-- Card buttons, for a wish list ({n, w}) or a chosen item ({plan, p}).
function UI.OpenItem(item)
    if not item then return end
    if item.plan then UI.OpenPlan(item.plan) else UI.Open(item.n) end
end

function UI.GoItem(item)
    if not item then return end
    if item.n then return UI.GoNow(item.n) end
    local rec = ns.Character.GetCurrent()
    local step = ns.Acquire.PlanStep(rec, item.plan)
    if step and ns.Guide and ns.Guide.Go then
        step.goNow = true
        ns.Guide.Go(step)
    else
        ns.Print(UI.PlanNext(rec, item.plan, ns.Acquire.PlanStages(rec, item.plan)))
    end
end

function UI.ChangeWay(item)
    if not item or not ns.AcquireUI then return end
    local id = item.plan or (item.w and item.w.item)
    if id and not ns.AcquireUI.ShowItem(id) then
        ns.Print("Coinwright knows no other way to get it right now.")
    end
end

function UI.GoNow(n)
    local w = ns.Acquire.Wishes()[n]
    if not w then return end
    w.paused = nil
    local step = ns.Acquire.GoNow(n)
    if not step then
        ns.Print(UI.NextText(w, ns.Acquire.Stages(w)))
    end
    UI.Refresh()
end

---------------------------------------------------------------------------
-- 2. The Wish List window
---------------------------------------------------------------------------
local WIN_W = 880

local function WindowFrame()
    if UI.window then return UI.window end
    local f = CreateFrame("Frame", "CoinwrightWishWindow", UIParent, "BackdropTemplate")
    f:SetWidth(WIN_W)
    f:SetPoint("CENTER", 0, 20)
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetClampedToScreen(true)
    table.insert(UISpecialFrames, "CoinwrightWishWindow")
    T.Skin(f, "parchment")
    f.close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    f.close:SetSize(30, 30)
    f.close:SetPoint("TOPRIGHT", -14, -12)
    f.close:SetScript("OnClick", function() f:Hide() end)
    -- everything scrolls, so the window always fits the screen
    f.holder = CreateFrame("Frame", nil, f)
    f.holder:SetPoint("TOPLEFT", 24, -20)
    f.holder:SetPoint("BOTTOMRIGHT", -24, 70)
    f.scroll, f.child = T.ScrollArea(f.holder, WIN_W - 48)
    local c = f.child
    f.icon = c:CreateTexture(nil, "ARTWORK")
    f.icon:SetSize(60, 60)
    f.icon:SetPoint("TOPLEFT", 4, -4)
    f.title = T.Text(c, 24, "title", C.gold)
    f.title:SetPoint("TOPLEFT", f.icon, "TOPRIGHT", 14, -4)
    f.title:SetWidth(WIN_W - 180)
    f.gives = T.Text(c, 15, "body", C.ink)
    f.gives:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -6)
    f.gives:SetWidth(WIN_W - 180)
    -- the steps (up to six), laid out when filled
    f.steps = {}
    for k = 1, MAX_STAGES do
        local s = CreateFrame("Frame", nil, c, "BackdropTemplate")
        s.bg = s:CreateTexture(nil, "BACKGROUND")
        s.bg:SetAllPoints()
        s.tag = T.Text(s, 12, "bold", C.inkSoft)
        s.tag:SetPoint("TOPLEFT", 10, -10)
        s.head = T.Text(s, 15, "bold", C.ink)
        s.head:SetPoint("TOPLEFT", s.tag, "BOTTOMLEFT", 0, -6)
        f.steps[k] = s
    end
    f.matTitle = T.Text(c, 18, "bold", C.gold)
    f.matTitle:SetText("Materials")
    f.matRows = {}
    f.waysTitle = T.Text(c, 18, "bold", C.gold)
    f.ways = {}
    -- the footer
    f.pause = ns.Widgets.Button(f, "Pause", 120, function() UI.Pause(f.n) end)
    f.cancel = ns.Widgets.Button(f, "Cancel wish", 160, function()
        if f.plan then UI.AskStop(f.plan) else UI.AskCancel(f.n) end
    end)
    f.go = ns.Widgets.Button(f, "Go now", 140, function() UI.GoItem(f.item) end)
    f.change = ns.Widgets.Button(f, "Change way", 150, function() UI.ChangeWay(f.item) end)
    f.go:SetPoint("BOTTOMRIGHT", -24, 22)
    f.cancel:SetPoint("RIGHT", f.go, "LEFT", -10, 0)
    f.pause:SetPoint("RIGHT", f.cancel, "LEFT", -10, 0)
    f.change:SetPoint("BOTTOMLEFT", 24, 22)
    f:Hide()
    UI.window = f
    return f
end

local function MatRow(f, i)
    local r = f.matRows[i]
    if r then return r end
    r = CreateFrame("Frame", nil, f.child)
    r:SetSize(WIN_W - 60, 58)
    r.name = T.Text(r, 15, "bold", C.ink)
    r.name:SetPoint("TOPLEFT", 6, -6)
    r.name:SetWidth(170)
    r.need = T.Text(r, 15, "body", C.ink)
    r.need:SetPoint("TOPLEFT", 186, -6)
    r.need:SetWidth(90)
    r.from = T.Text(r, 14, "body", C.ink)
    r.from:SetPoint("TOPLEFT", 286, -6)
    r.from:SetWidth(300)
    r.farm = ns.Widgets.Button(r, "Farm it", 100, function() UI.MatGo(f.n, r.itemID, "farm") end)
    r.farm:SetPoint("TOPRIGHT", -112, -4)
    r.buy = ns.Widgets.Button(r, "Buy it", 100, function() UI.MatGo(f.n, r.itemID, "buy") end)
    r.buy:SetPoint("TOPRIGHT", -4, -4)
    r.done = T.Text(r, 15, "bold", C.green)
    r.done:SetPoint("TOPRIGHT", -10, -8)
    f.matRows[i] = r
    return r
end

local function Way(f, i)
    local wv = f.ways[i]
    if wv then return wv end
    wv = CreateFrame("Frame", nil, f.child, "BackdropTemplate")
    wv:SetSize(math.floor((WIN_W - 56 - 20) / 3), 80)
    T.Skin(wv, "parchment")
    wv.head = T.Text(wv, 15, "bold", C.ink)
    wv.head:SetPoint("TOPLEFT", 10, -10)
    wv.head:SetWidth(math.floor((WIN_W - 56 - 20) / 3) - 20)
    wv.sub = T.Text(wv, 13, "body", C.inkSoft)
    wv.sub:SetPoint("TOPLEFT", wv.head, "BOTTOMLEFT", 0, -4)
    wv.sub:SetWidth(math.floor((WIN_W - 56 - 20) / 3) - 20)
    f.ways[i] = wv
    return wv
end

local TAGS = { done = "DONE", now = "NOW", next = "NEXT", later = "LATER" }

local function Gives(id, rec)
    if not (ns.Gear and ns.Gear.Upgrade) then return nil end
    local pct = ns.Gear.Upgrade(id, rec)
    local t = pct and ns.Gear.UpgradeText(pct)
    if not t then return nil end
    t = (t:sub(1, 1) == "+" or t:sub(1, 1) == "-") and (t .. " better than what you wear") or t
    return t:sub(1, 1):upper() .. t:sub(2)
end

function UI.FillWindow()
    local f = UI.window
    if not f then return end
    local rec = ns.Character.GetCurrent()
    local w, stages, itemID, fromRec, current
    if f.plan then
        local p = rec and rec.gearPlan and rec.gearPlan[f.plan]
        if not p then f:Hide() return end
        stages = ns.Acquire.PlanStages(rec, f.plan)
        itemID, fromRec, current = f.plan, rec, p.option or {}
        f.title:SetText("Wish List: " .. (p.name or "?"))
        local gives = Gives(f.plan, rec)
        f.gives:SetText((gives and (gives .. ". ") or "") .. "Way: " .. ns.Acquire.WayName(current) .. ". " .. (current.text or ""))
    else
        w = ns.Acquire.Wishes()[f.n]
        if not w or not ns.Acquire.WishActive(w) then f:Hide() return end
        stages = ns.Acquire.Stages(w)
        itemID, fromRec, current = w.item, ns.db.characters[w.from], { kind = "alt" }
        f.title:SetText("Wish List: " .. (w.name or "?"))
        -- how much better it is can only be measured on the character wearing the gear
        local gives = w.from == ns.currentKey and Gives(w.item, fromRec) or nil
        f.gives:SetText((gives and (gives .. ". ") or "") .. string.format("For %s. %s makes it.", w.fromName or "?", w.crafterName or "?"))
    end
    f.icon:SetTexture(Icon(itemID))
    -- steps
    local n = math.min(#stages, MAX_STAGES)
    local stepW = math.floor((WIN_W - 56 - (n - 1) * 10) / math.max(1, n))
    local now = false
    for k, s in ipairs(f.steps) do
        local st = stages[k]
        if k <= n and st then
            local kind
            if st.done then kind = "done"
            elseif not now and st.ready then kind = "now"; now = true
            elseif k == n then kind = "later"
            else kind = "next" end
            s:ClearAllPoints()
            s:SetSize(stepW, 120)
            s:SetPoint("TOPLEFT", 4 + (k - 1) * (stepW + 10), -84)
            s.tag:SetWidth(stepW - 20)
            s.head:SetWidth(stepW - 20)
            local col = kind == "done" and { 0.89, 0.94, 0.84 } or kind == "now" and { 0.98, 0.91, 0.77 } or { 0.94, 0.90, 0.82 }
            s.bg:SetColorTexture(col[1], col[2], col[3], 1)
            local who = st.who == ns.currentKey and "YOU" or (st.whoName or "?"):upper()
            s.tag:SetText(string.format("%s · %s", kind == "later" and "LAST" or TAGS[kind], who))
            s.tag:SetTextColor(unpack(kind == "done" and C.green or kind == "now" and C.highlight or C.inkSoft))
            s.head:SetText(string.format("%d. %s", k, st.text))
            s:Show()
        else
            s:Hide()
        end
    end
    local y = -84 - 120 - 22
    -- materials (alt crafts)
    local mats = w and ns.Acquire.WishMats(w) or {}
    f.matTitle:SetShown(#mats > 0)
    if #mats > 0 then
        f.matTitle:ClearAllPoints()
        f.matTitle:SetPoint("TOPLEFT", 4, y)
        y = y - 30
    end
    local myTurn = w and w.crafter == ns.currentKey
    for i, m in ipairs(mats) do
        local r = MatRow(f, i)
        r.itemID = m.itemID
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 0, y)
        r.name:SetText(m.name or "?")
        r.need:SetText(string.format("%d of %d", math.min(m.need, m.have + m.coming), m.need))
        local parts = {}
        if m.sent > 0 then parts[#parts + 1] = string.format("%s mailed %d", w.fromName or "?", m.sent) end
        if m.coming > 0 then parts[#parts + 1] = string.format("%s will mail %d", w.fromName or "?", m.coming) end
        if m.still > 0 then
            parts[#parts + 1] = string.format("%d still to get%s", m.still, m.where and (": " .. m.where:lower()) or "")
            if m.unit then parts[#parts + 1] = string.format("or the AH, about %s each", Money(m.unit)) end
        end
        r.from:SetText(#parts > 0 and table.concat(parts, ". ") or (w.crafterName or "?") .. " has them")
        local short = m.still > 0
        r.done:SetText(short and "" or "Done")
        r.farm:SetShown(short and myTurn)
        r.buy:SetShown(short and myTurn)
        if short and not myTurn then r.done:SetText((w.crafterName or "?") .. "'s step") end
        r:Show()
        y = y - 58
    end
    for i = #mats + 1, #f.matRows do f.matRows[i]:Hide() end
    -- other ways to get it (not the one you're on)
    y = y - 16
    f.waysTitle:ClearAllPoints()
    f.waysTitle:SetPoint("TOPLEFT", 4, y)
    f.waysTitle:SetText("Other ways to get it (Change way to switch)")
    y = y - 30
    local opts = {}
    for _, o in ipairs(ns.Acquire.Options(itemID, fromRec, nil)) do
        local same = o.kind == current.kind and (o.farm and true or false) == (current.farm and true or false)
        if not same and #opts < 3 then opts[#opts + 1] = o end
    end
    local wayW = math.floor((WIN_W - 56 - 20) / 3)
    for i, o in ipairs(opts) do
        local wv = Way(f, i)
        wv:ClearAllPoints()
        wv:SetPoint("TOPLEFT", 4 + (i - 1) * (wayW + 10), y)
        wv.head:SetText(o.text or o.kind)
        local cost = o.priceUnknown and "price not seen yet" or (o.cost or 0) > 0 and Money(o.cost) or "free"
        local time = (o.minutes or 0) < 4 and "now" or string.format("about %d min", math.floor(o.minutes + 0.5))
        wv.sub:SetText(cost .. " · " .. time)
        wv:SetHeight(math.max(80, 30 + (wv.head.GetStringHeight and wv.head:GetStringHeight() or 40)))
        wv:Show()
    end
    for i = #opts + 1, #f.ways do f.ways[i]:Hide() end
    f.waysTitle:SetShown(#opts > 0)
    if #opts > 0 then y = y - 120 end
    f.child:SetHeight(-y + 10)
    f:SetHeight(math.min(T.ScreenHeight(85), -y + 110))
    -- the footer
    f.pause:SetShown(w ~= nil)
    if w then f.pause.label:SetText(w.paused and "Carry on" or "Pause") end
    f.cancel.label:SetText(w and "Cancel wish" or "Stop getting it")
    f.change:SetShown((f.plan and true) or (w ~= nil and w.from == ns.currentKey))
end

function UI.OpenPlan(id)
    local f = WindowFrame()
    f.n, f.plan = false, id
    f.item = { plan = id }
    UI.FillWindow()
    f:Show()
end

function UI.AskStop(id)
    local rec = ns.Character.GetCurrent()
    local p = rec and rec.gearPlan and rec.gearPlan[id]
    if not p then return end
    ns.Popup.Show({ title = "Stop getting it?", dwarf = "guideAsk",
        text = string.format("Stop working on %s? Its steps leave the arrow. \"Get my gear\" will offer it again next level.", p.name or "this item"),
        accept = "Stop", onAccept = function()
            ns.Acquire.Drop(rec, id)
            ns.Acquire.Later(rec, id)
            if UI.window then UI.window:Hide() end
            UI.Refresh()
        end,
        cancel = "Keep it" })
end

function UI.Open(n)
    local f = WindowFrame()
    f.n, f.plan = n, false
    f.item = { n = n, w = ns.Acquire.Wishes()[n] }
    UI.FillWindow()
    f:Show()
end

function UI.Pause(n)
    local w = ns.Acquire.Wishes()[n]
    if not w then return end
    w.paused = not w.paused or nil
    if ns.Guide and ns.Guide.Invalidate then ns.Guide.Invalidate() end
    UI.Refresh()
end

function UI.MatGo(n, itemID, how)
    local step = ns.Acquire.MatStep(n, itemID, how)
    if step and ns.Guide and ns.Guide.Go then
        ns.Guide.Go(step)
    else
        ns.Print("That one isn't yours to get right now.")
    end
end

-- Kept for the 1.6 click-a-line behaviour: point the arrow at stage k.
function UI.Click(n, k)
    local w = ns.Acquire.Wishes()[n]
    if not w then return end
    local st = ns.Acquire.Stages(w)[k]
    if not st or st.done or not st.ready or st.who ~= ns.currentKey then return end
    local step = ns.Acquire.StageStep(w, n, st)
    if step and ns.Guide and ns.Guide.Go then ns.Guide.Go(step) end
end

function UI.AskCancel(n)
    local w = ns.Acquire.Wishes()[n]
    if not w then return end
    ns.Popup.Show({ title = "Cancel Wish List?", dwarf = "guideAsk",
        text = string.format("Stop working on %s? Its steps leave the arrow on every character.", w.name or "this item"),
        accept = "Cancel it", onAccept = function() ns.Acquire.Cancel(n); UI.Refresh() end,
        cancel = "Keep it" })
end

---------------------------------------------------------------------------
-- 3. Every wish list in one scrolling window ("N more", the Gear page's
--    button and /cw wish)
---------------------------------------------------------------------------
local LIST_W = 640

local function ListFrame()
    if UI.listWindow then return UI.listWindow end
    local f = CreateFrame("Frame", "CoinwrightWishList", UIParent, "BackdropTemplate")
    f:SetWidth(LIST_W)
    f:SetPoint("CENTER", 0, 20)
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetClampedToScreen(true)
    table.insert(UISpecialFrames, "CoinwrightWishList")
    T.Skin(f, "parchment")
    f.title = T.Text(f, 22, "title", C.gold)
    f.title:SetPoint("TOP", 0, -24)
    f.title:SetText("Wish Lists")
    f.close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    f.close:SetSize(30, 30)
    f.close:SetPoint("TOPRIGHT", -14, -12)
    f.close:SetScript("OnClick", function() f:Hide() end)
    f.holder = CreateFrame("Frame", nil, f)
    f.holder:SetPoint("TOPLEFT", 24, -64)
    f.holder:SetPoint("BOTTOMRIGHT", -24, 20)
    f.scroll, f.child = T.ScrollArea(f.holder, LIST_W - 48)
    f.rows = {}
    f:Hide()
    UI.listWindow = f
    return f
end

local function ListRow(f, i)
    local r = f.rows[i]
    if r then return r end
    r = CreateFrame("Frame", nil, f.child)
    r:SetWidth(LIST_W - 70)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(36, 36)
    r.icon:SetPoint("TOPLEFT", 0, -4)
    r.name = T.Text(r, 17, "bold", C.gold)
    r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 10, 0)
    r.name:SetWidth(LIST_W - 130)
    r.text = T.Text(r, 15, "body", C.ink)
    r.text:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -4)
    r.text:SetWidth(LIST_W - 130)
    r.text:SetSpacing(2)
    r.open = ns.Widgets.Button(r, "Open", 90, function() UI.OpenItem(r.item) end)
    r.go = ns.Widgets.Button(r, "Go now", 100, function() UI.GoItem(r.item) end)
    r.change = ns.Widgets.Button(r, "Change way", 130, function() UI.ChangeWay(r.item) end)
    f.rows[i] = r
    return r
end

function UI.FillList()
    local f = UI.listWindow
    if not f then return end
    local rec = ns.Character.GetCurrent()
    local lists = UI.Sorted(UI.Lists(), rec)
    if #lists == 0 then f:Hide() return end
    local y = 0
    for i, item in ipairs(lists) do
        local d = item.d
        local r = ListRow(f, i)
        r.item = item
        r.icon:SetTexture(Icon(d.itemID))
        local steps = 0
        for _, st in ipairs(d.stages) do if st.done then steps = steps + 1 end end
        r.name:SetText(string.format("%s  (%d/%d)", d.name, steps, #d.stages))
        r.text:SetText(d.who .. " " .. d.next)
        local textH = math.max(20, (r.text.GetStringHeight and r.text:GetStringHeight()) or 40)
        r.open:ClearAllPoints()
        r.open:SetPoint("TOPLEFT", r.text, "BOTTOMLEFT", 0, -8)
        r.go:ClearAllPoints()
        r.go:SetPoint("LEFT", r.open, "RIGHT", 6, 0)
        r.change:ClearAllPoints()
        r.change:SetPoint("LEFT", r.go, "RIGHT", 6, 0)
        r.change:SetShown(d.canChange)
        local h = 26 + textH + 8 + 30 + 12
        r:SetHeight(h)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 0, -y)
        r:Show()
        y = y + h + 10
    end
    for i = #lists + 1, #f.rows do f.rows[i]:Hide() end
    f.title:SetText(string.format("Wish Lists (%d)", #lists))
    f.child:SetHeight(y)
    f:SetHeight(math.max(240, math.min(T.ScreenHeight(80), 90 + y)))
end

function UI.ShowList()
    local f = ListFrame()
    f:Show()
    UI.FillList()
end

-- The Gear page's "Wish Lists" button and /cw wish: open the first list,
-- or say plainly that there's none yet and offer "Get my gear".
function UI.ShowAll()
    if UI.off then ns.Print("The wish lists are gone (1.10.0): your route is quests and leveling only.") return false end
    UI.Refresh()
    local lists = UI.Lists()
    if #lists > 0 then
        if holder then holder:Show() end
        UI.ShowList()
        return true
    end
    ns.Popup.Show({ title = "Wish Lists", dwarf = "guideAsk",
        text = "You haven't picked any gear to get yet. Press \"Get my gear\" to see every way to get your upgrades.",
        accept = "Get my gear", onAccept = function()
            local rec = ns.Character.GetCurrent()
            if not (ns.AcquireUI and ns.AcquireUI.Show(rec, true)) then
                ns.Print("No upgrades to get right now. Coinwright tells you when one comes along.")
            end
        end,
        cancel = "Close" })
    return false
end

for _, m in ipairs({ "PLAYER_READY", "GEAR_PLAN_CHANGED", "GUIDE_CHANGED", "CHARACTER_UPDATED" }) do
    ns.On(m, function() ns.Try("wish box", UI.Refresh) end)
end
for _, e in ipairs({ "BAG_UPDATE_DELAYED", "PLAYER_EQUIPMENT_CHANGED", "MAIL_CLOSED", "MAIL_INBOX_UPDATE", "PLAYER_MONEY", "QUEST_ACCEPTED", "QUEST_TURNED_IN" }) do
    ns.RegisterEvent(e, function() ns.Try("wish box", UI.Refresh) end)
end
