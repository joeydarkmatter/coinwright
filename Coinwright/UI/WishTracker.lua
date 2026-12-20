--[[
  Coinwright - the Wish Lists box
  Joey approved (2026-12-20): a small box under the game's quest tracker,
  styled like a quest. Each wish list is one group:

    Wish List: Alt Bracers (2/5)            [Go now] [X]
      [done] Mail 2 Peacebloom to Alty (Joey)
      [done] Get 30 Silverleaf (Alty)
      [ ]    Craft Alt Bracers (Alty)
      [ ]    Mail it to Joey (Alty)
      [ ]    Equip it (Joey)

  - Every character sees the whole list, so you can tell what's waiting on
    the other one.
  - Steps tick themselves off (letters sent, bag counts, the item worn).
  - Click a line to point the arrow at it (when it's this character's step).
  - Click the title to fold the group away; X cancels the wish list.
  - The leveling route stays in charge: wish steps join it only when they're
    on your way, or when you press "Go now".
]]

local _, ns = ...
local T = ns.Theme
local C = T.colors

local UI = {}
ns.WishTracker = UI

local WIDTH = 330
local LINE_H = 24
local READY = "|TInterface\\RaidFrame\\ReadyCheck-Ready:16:16|t"
local WAIT = "|TInterface\\RaidFrame\\ReadyCheck-Waiting:16:16|t"

local box
local function Create()
    local f = CreateFrame("Frame", "CoinwrightWishTracker", UIParent, "BackdropTemplate")
    f:SetWidth(WIDTH)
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
    T.Skin(f, "parchment")
    f.head = T.Text(f, 17, "title", C.gold)
    f.head:SetPoint("TOPLEFT", 16, -12)
    f.head:SetText("Wish Lists")
    f.groups = {}
    f:Hide()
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

local function Group(f, i)
    local g = f.groups[i]
    if g then return g end
    g = CreateFrame("Frame", nil, f)
    g:SetWidth(WIDTH - 24)
    g.title = CreateFrame("Button", nil, g)
    g.title:SetSize(WIDTH - 140, LINE_H)
    g.title:SetPoint("TOPLEFT", 0, 0)
    g.title.text = T.Text(g.title, 15, "bold", C.gold)
    g.title.text:SetPoint("LEFT", 0, 0)
    g.title.text:SetWidth(WIDTH - 140)
    g.title.text:SetWordWrap(false)
    g.title:SetScript("OnClick", function() UI.Fold(g.n) end)
    g.close = CreateFrame("Button", nil, g, "UIPanelCloseButton")
    g.close:SetSize(22, 22)
    g.close:SetPoint("TOPRIGHT", 0, 0)
    g.close:SetScript("OnClick", function() UI.AskCancel(g.n) end)
    g.go = ns.Widgets.Button(g, "Go now", 80, function() UI.GoNow(g.n) end)
    g.go:SetHeight(22)
    g.go:SetPoint("RIGHT", g.close, "LEFT", -4, 0)
    g.lines = {}
    for k = 1, 5 do
        local line = CreateFrame("Button", nil, g)
        line:SetSize(WIDTH - 40, LINE_H)
        line:SetPoint("TOPLEFT", 10, -(k * LINE_H) - 2)
        line.text = T.Text(line, 14, "body", C.ink)
        line.text:SetPoint("LEFT", 0, 0)
        line.text:SetWidth(WIDTH - 40)
        line.text:SetWordWrap(false)
        line:SetScript("OnClick", function() UI.Click(g.n, k) end)
        line:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:SetText(self.full or "", 0.83, 0.63, 0.09, 1, true)
            if self.hint then GameTooltip:AddLine(self.hint, 1, 1, 1, true) end
            GameTooltip:Show()
        end)
        line:SetScript("OnLeave", function() GameTooltip:Hide() end)
        g.lines[k] = line
    end
    f.groups[i] = g
    return g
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

function UI.Refresh()
    if not ns.db or not ns.Acquire then return end
    ns.Acquire.UpdateWishes()
    local lists = UI.Lists()
    if #lists == 0 then
        if box then box:Hide() end
        return
    end
    box = box or Create()
    Place(box)
    local y = 40
    for i, item in ipairs(lists) do
        local g = Group(box, i)
        local w = item.w
        g.n = item.n
        local stages = ns.Acquire.Stages(w)
        local done = 0
        for _, st in ipairs(stages) do if st.done then done = done + 1 end end
        g.title.text:SetText(string.format("%s Wish List: %s (%d/%d)", w.folded and "+" or "-", w.name or "?", done, #stages))
        local shown = w.folded and 0 or #stages
        for k, line in ipairs(g.lines) do
            local st = stages[k]
            if st and k <= shown then
                local mine = st.who == ns.currentKey
                local text = string.format("%s %s (%s)", st.done and READY or WAIT, st.text, st.whoName or "?")
                line.text:SetText(text)
                line.text:SetTextColor(unpack((st.done or not st.ready) and C.inkSoft or C.ink))
                line.full = st.text .. " (" .. (st.whoName or "?") .. ")"
                line.hint = st.done and "Done."
                    or not st.ready and "Waits until the steps above are done."
                    or mine and "Click to point the arrow here."
                    or string.format("This one is for %s. Log in on them and the arrow takes them there.", st.whoName or "your other character")
                line:Show()
            else
                line:Hide()
            end
        end
        local h = LINE_H * (shown + 1) + 6
        g:SetHeight(h)
        g:ClearAllPoints()
        g:SetPoint("TOPLEFT", box, "TOPLEFT", 14, -y)
        g:Show()
        y = y + h + 8
    end
    for i = #lists + 1, #box.groups do box.groups[i]:Hide() end
    box:SetHeight(y + 8)
    box:Show()
end

function UI.Fold(n)
    local w = ns.Acquire.Wishes()[n]
    if not w then return end
    w.folded = not w.folded
    UI.Refresh()
end

function UI.GoNow(n)
    local step = ns.Acquire.GoNow(n)
    if not step then
        local w = ns.Acquire.Wishes()[n]
        local next
        for _, st in ipairs(ns.Acquire.Stages(w)) do if not st.done then next = next or st end end
        if next and next.who ~= ns.currentKey then
            ns.Print(string.format("The next step is for %s: \"%s\". Log in on them and the arrow takes them there.", next.whoName or "your other character", next.text))
        else
            ns.Print("Nothing to do for this wish list right now.")
        end
    end
    UI.Refresh()
end

function UI.Click(n, k)
    local w = ns.Acquire.Wishes()[n]
    if not w then return end
    local st = ns.Acquire.Stages(w)[k]
    if not st or st.done then return end
    if not st.ready then
        ns.Print("That step waits until the ones above it are done.")
        return
    end
    if st.who ~= ns.currentKey then
        ns.Print(string.format("That step is for %s. Log in on them and the arrow takes them there.", st.whoName or "your other character"))
        return
    end
    local step = ns.Acquire.StageStep(w, n, st)
    if step and ns.Guide and ns.Guide.Go then
        ns.Guide.Go(step)
    else
        ns.Print("Coinwright doesn't know a mailbox near you yet. Open any mailbox once and it remembers it.")
    end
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
