--[[
  Coinwright - wish lists (redesign Joey approved, 2026-12-20)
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

local CARD_W = 330
local GREEN, ORANGE, GREY = { 0.18, 0.42, 0.12 }, { 0.82, 0.54, 0.11 }, { 0.84, 0.79, 0.66 }
local function Money(c) return ns.FormatMoney(math.floor(c or 0)) end
local function Icon(id)
    local fn = C_Item and C_Item.GetItemIconByID
    local ok, icon = pcall(fn or function() return nil end, id)
    return ok and icon or 134400
end

-- Wish lists this character is part of (as the one who wants it or the crafter).
function UI.Lists()
    local out = {}
    if not (ns.db and ns.Acquire) then return out end
    for n, w in ipairs(ns.Acquire.Wishes()) do
        if ns.Acquire.WishActive(w) and (w.from == ns.currentKey or w.crafter == ns.currentKey) then
            out[#out + 1] = { n = n, w = w }
        end
    end
    return out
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
    local segW = math.floor((CARD_W - 28 - 4 * 6) / 5)
    for k = 1, 5 do
        local b = c:CreateTexture(nil, "ARTWORK")
        b:SetSize(segW, 10)
        b:SetPoint("TOPLEFT", 14 + (k - 1) * (segW + 6), -68)
        c.bars[k] = b
    end
    c.next = T.Text(c, 15, "body", C.ink)
    c.next:SetPoint("TOPLEFT", 14, -86)
    c.next:SetWidth(CARD_W - 28)
    c.open = ns.Widgets.Button(c, "Open", 140, function() UI.Open(c.n) end)
    c.go = ns.Widgets.Button(c, "Go now", 140, function() UI.GoNow(c.n) end)
    f.cards[i] = c
    return c
end

function UI.Refresh()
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
    local y = 0
    for i, item in ipairs(lists) do
        local c = Card(f, i)
        local w = item.w
        c.n = item.n
        local stages = ns.Acquire.Stages(w)
        c.icon:SetTexture(Icon(w.item))
        c.name:SetText(w.name or "?")
        c.who:SetText(string.format("For %s. %s makes it.", w.fromName or "?", w.crafterName or "?"))
        local now = false
        for k, st in ipairs(stages) do
            local col = st.done and GREEN or (not now and st.ready and not w.paused) and ORANGE or GREY
            if not st.done and st.ready then now = true end
            c.bars[k]:SetColorTexture(col[1], col[2], col[3], 1)
        end
        c.next:SetText(UI.NextText(w, stages))
        local textH = math.max(20, (c.next.GetStringHeight and c.next:GetStringHeight()) or 40)
        c.open:ClearAllPoints()
        c.open:SetPoint("TOPLEFT", c.next, "BOTTOMLEFT", 0, -10)
        c.go:ClearAllPoints()
        c.go:SetPoint("LEFT", c.open, "RIGHT", 8, 0)
        local h = 86 + textH + 10 + 30 + 16
        c:SetHeight(h)
        c:ClearAllPoints()
        c:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -y)
        c:Show()
        y = y + h + 8
    end
    for i = #lists + 1, #f.cards do f.cards[i]:Hide() end
    f:SetHeight(math.max(10, y))
    f:Show()
    if UI.window and UI.window:IsShown() then UI.FillWindow() end
end

function UI.GoNow(n)
    local w = ns.Acquire.Wishes()[n]
    if not w then return end
    w.paused = nil
    local step = ns.Acquire.GoNow(n)
    if not step then
        print(ns.PREFIX or "Coinwright:", UI.NextText(w, ns.Acquire.Stages(w)))
    end
    UI.Refresh()
end

---------------------------------------------------------------------------
-- 2. The Wish List window
---------------------------------------------------------------------------
local WIN_W = 880
local STEP_W = math.floor((WIN_W - 56 - 4 * 10) / 5)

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
    -- the five steps
    f.steps = {}
    for k = 1, 5 do
        local s = CreateFrame("Frame", nil, c, "BackdropTemplate")
        s:SetSize(STEP_W, 120)
        s:SetPoint("TOPLEFT", 4 + (k - 1) * (STEP_W + 10), -84)
        s.bg = s:CreateTexture(nil, "BACKGROUND")
        s.bg:SetAllPoints()
        s.tag = T.Text(s, 12, "bold", C.inkSoft)
        s.tag:SetPoint("TOPLEFT", 10, -10)
        s.tag:SetWidth(STEP_W - 20)
        s.head = T.Text(s, 15, "bold", C.ink)
        s.head:SetPoint("TOPLEFT", s.tag, "BOTTOMLEFT", 0, -6)
        s.head:SetWidth(STEP_W - 20)
        f.steps[k] = s
    end
    f.matTitle = T.Text(c, 18, "bold", C.gold)
    f.matTitle:SetText("Materials")
    f.matRows = {}
    f.waysTitle = T.Text(c, 18, "bold", C.gold)
    f.ways = {}
    -- the footer
    f.pause = ns.Widgets.Button(f, "Pause", 120, function() UI.Pause(f.n) end)
    f.cancel = ns.Widgets.Button(f, "Cancel wish", 140, function() UI.AskCancel(f.n) end)
    f.go = ns.Widgets.Button(f, "Go now", 140, function() UI.GoNow(f.n) end)
    f.go:SetPoint("BOTTOMRIGHT", -24, 22)
    f.cancel:SetPoint("RIGHT", f.go, "LEFT", -10, 0)
    f.pause:SetPoint("RIGHT", f.cancel, "LEFT", -10, 0)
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

function UI.FillWindow()
    local f = UI.window
    local w = f and ns.Acquire.Wishes()[f.n]
    if not w or not ns.Acquire.WishActive(w) then if f then f:Hide() end return end
    local stages = ns.Acquire.Stages(w)
    f.icon:SetTexture(Icon(w.item))
    f.title:SetText("Wish List: " .. (w.name or "?"))
    local fromRec = ns.db.characters[w.from]
    -- how much better it is can only be measured on the character wearing the gear
    local gives
    if w.from == ns.currentKey and ns.Gear and ns.Gear.Upgrade then
        local pct = ns.Gear.Upgrade(w.item, fromRec)
        local t = pct and ns.Gear.UpgradeText(pct)
        if t then gives = (t:sub(1, 1) == "+" or t:sub(1, 1) == "-") and (t .. " better than what you wear") or t end
    end
    f.gives:SetText((gives and (gives:sub(1, 1):upper() .. gives:sub(2) .. ". ") or "") .. string.format("For %s. %s makes it.", w.fromName or "?", w.crafterName or "?"))
    -- steps
    local now = false
    for k, s in ipairs(f.steps) do
        local st = stages[k]
        local kind
        if st.done then kind = "done"
        elseif not now and st.ready then kind = "now"; now = true
        elseif k == 5 then kind = "later"
        else kind = "next" end
        local col = kind == "done" and { 0.89, 0.94, 0.84 } or kind == "now" and { 0.98, 0.91, 0.77 } or { 0.94, 0.90, 0.82 }
        s.bg:SetColorTexture(col[1], col[2], col[3], 1)
        local who = st.who == ns.currentKey and "YOU" or (st.whoName or "?"):upper()
        s.tag:SetText(string.format("%s · %s", kind == "later" and "LAST" or TAGS[kind], who))
        s.tag:SetTextColor(unpack(kind == "done" and C.green or kind == "now" and C.highlight or C.inkSoft))
        s.head:SetText(string.format("%d. %s", k, st.text))
    end
    -- materials
    local y = -84 - 120 - 22
    f.matTitle:ClearAllPoints()
    f.matTitle:SetPoint("TOPLEFT", 4, y)
    y = y - 30
    local mats = ns.Acquire.WishMats(w)
    local myTurn = w.crafter == ns.currentKey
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
    if #mats == 0 then y = y - 4 end
    -- other ways to get it
    y = y - 16
    f.waysTitle:ClearAllPoints()
    f.waysTitle:SetPoint("TOPLEFT", 4, y)
    f.waysTitle:SetText("Other ways to get " .. (w.name or "it"))
    y = y - 30
    local opts = {}
    for _, o in ipairs(ns.Acquire.Options(w.item, fromRec, nil)) do
        if o.kind ~= "alt" and #opts < 3 then opts[#opts + 1] = o end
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
        wv:Show()
    end
    for i = #opts + 1, #f.ways do f.ways[i]:Hide() end
    f.waysTitle:SetShown(#opts > 0)
    if #opts > 0 then y = y - 90 end
    f.child:SetHeight(-y + 10)
    f:SetHeight(math.min(T.ScreenHeight(85), -y + 110))
    f.pause.label:SetText(w.paused and "Carry on" or "Pause")
end

function UI.Open(n)
    local f = WindowFrame()
    f.n = n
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
        print("Coinwright: that one isn't yours to get right now.")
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

for _, m in ipairs({ "PLAYER_READY", "GEAR_PLAN_CHANGED", "GUIDE_CHANGED", "CHARACTER_UPDATED" }) do
    ns.On(m, function() ns.Try("wish box", UI.Refresh) end)
end
for _, e in ipairs({ "BAG_UPDATE_DELAYED", "PLAYER_EQUIPMENT_CHANGED", "MAIL_CLOSED", "MAIL_INBOX_UPDATE" }) do
    ns.RegisterEvent(e, function() ns.Try("wish box", UI.Refresh) end)
end
