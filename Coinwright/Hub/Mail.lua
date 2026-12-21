--[[
  Coinwright - Mail to your alts (Joey, 2026-12-21)
  At a mailbox, Coinwright looks in your bags for what your other
  characters (same side) need:
    - materials for their next skill-up crafts (orange and yellow
      recipes their profession window showed last time)
    - a bigger bag than their smallest one
  It never offers what the character you're playing needs itself: its
  own skill-up materials, a bag bigger than its own smallest, anything
  bound to you, or a camp object that can't be mailed.
  "Fill the next mail" fills ONE letter (name, subject, attachments) and
  you press Send. When your alt logs in, its route has a "collect your
  mail" step and the voice tells it mail is waiting.
]]

local _, ns = ...
local T = ns.Theme

local Mail = {}
ns.Mail = Mail

local MAX_ATTACH = 12

local function Safe(fn, ...)
    if type(fn) ~= "function" then return nil end
    local r = { pcall(fn, ...) }
    if not r[1] then return nil end
    return unpack(r, 2, table.maxn(r))
end

local function Waiting()
    ns.db.mailWaiting = ns.db.mailWaiting or {}
    return ns.db.mailWaiting
end

---------------------------------------------------------------------------
-- What a character needs
---------------------------------------------------------------------------
-- itemID -> how many, for a character's next skill-ups (orange, then yellow).
function Mail.Needs(rec)
    local out = {}
    for _, prof in ipairs(rec.professions or {}) do
        local book = rec.recipes and rec.recipes[prof.skillLine]
        if book and prof.role == "crafting" then
            local left = math.max(0, math.min((prof.maxRank or 0), (prof.rank or 0) + 10) - (prof.rank or 0))
            for _, colour in ipairs({ 0, 1 }) do
                for _, r in pairs(book) do
                    if left <= 0 then break end
                    if r.d == colour and r.r then
                        local crafts = math.min(left, 5)
                        for itemID, per in pairs(r.r) do out[itemID] = (out[itemID] or 0) + per * crafts end
                        left = left - crafts
                    end
                end
            end
        end
    end
    return out
end

local function BagSlots(bag, slot)
    local TI = C_TooltipInfo
    local data = TI and TI.GetBagItem and Safe(TI.GetBagItem, bag, slot)
    for _, line in ipairs(data and data.lines or {}) do
        local t = line.leftText
        local n = type(t) == "string" and tonumber(t:match("(%d+) Slot"))
        if n then return n end
    end
end

-- Your bags' contents that could be mailed: { bag, slot, id, name, count, bagSlots }
function Mail.Mailable()
    local out = {}
    if not C_Container then return out end
    for bag = 0, 4 do
        for slot = 1, Safe(C_Container.GetContainerNumSlots, bag) or 0 do
            local info = Safe(C_Container.GetContainerItemInfo, bag, slot)
            if info and info.itemID and not info.isBound then
                local name = Safe(C_Item.GetItemInfo, info.itemID) or info.itemName or "?"
                local _, _, _, _, _, classID = Safe(C_Item.GetItemInfoInstant, info.itemID)
                local it = { bag = bag, slot = slot, id = info.itemID, name = name, count = info.stackCount or 1, classID = classID }
                if classID == 1 then it.bagSlots = BagSlots(bag, slot) end
                out[#out + 1] = it
            end
        end
    end
    return out
end

local function SmallestBag(rec)
    local small
    for _, n in ipairs(rec.bagSizes or {}) do if not small or n < small then small = n end end
    return small
end

-- The letters to fill: { { to, key, items = { {bag, slot, id, name, count} }, why } }, best first.
function Mail.Plan()
    local me = ns.Character.GetCurrent()
    if not me then return {} end
    local mine = Mail.Needs(me)
    local mySmall = SmallestBag(me) or 0
    local have = Mail.Mailable()
    local used = {}
    local letters = {}
    for key, alt in pairs(ns.db.characters) do
        if alt ~= me and alt.name and alt.faction == me.faction and (not alt.realm or not me.realm or alt.realm == me.realm) then
            local items, why = {}, {}
            local needs = Mail.Needs(alt)
            for _, it in ipairs(have) do
                local id = it.bag .. ":" .. it.slot
                if not used[id] and #items < MAX_ATTACH then
                    local want = needs[it.id]
                    -- consumables (food, water, potions, bandages) are yours to use: never mailed away
                    if want and want > 0 and not mine[it.id] and it.classID ~= 0 then
                        items[#items + 1] = it
                        used[id] = true
                        needs[it.id] = want - it.count
                        why.mats = true
                    elseif it.bagSlots and it.bagSlots > (SmallestBag(alt) or 99) and it.bagSlots <= mySmall then
                        -- a bag you don't need (yours are as big) that beats their smallest
                        items[#items + 1] = it
                        used[id] = true
                        why.bag = true
                    end
                end
            end
            -- a camp object you carry a spare of, for an alt with none (if it can be mailed)
            if ns.Camp and (alt.campObjects or 0) == 0 and #items < MAX_ATTACH then
                local objs = ns.Camp.Objects()
                if #objs >= 2 then
                    local o = objs[#objs]
                    local oid = o.bag .. ":" .. o.slot
                    if not used[oid] and ns.Camp.CanMail(o.bag, o.slot) == true then
                        items[#items + 1] = { bag = o.bag, slot = o.slot, id = o.id, name = o.name, count = 1 }
                        used[oid] = true
                        why.camp = true
                    end
                end
            end
            if #items > 0 then
                local reason = {}
                if why.mats then reason[#reason + 1] = "skill-up materials" end
                if why.bag then reason[#reason + 1] = "a bag upgrade" end
                if why.camp then reason[#reason + 1] = "a camp object" end
                letters[#letters + 1] = { to = alt.name, key = key, items = items, why = table.concat(reason, " and ") }
            end
        end
    end
    table.sort(letters, function(a, b) return #a.items > #b.items end)
    return letters
end

---------------------------------------------------------------------------
-- Filling a letter (you press Send)
---------------------------------------------------------------------------
function Mail.Fill(letter)
    if not letter or not ClickSendMailItemButton or not C_Container or not C_Container.PickupContainerItem then return 0 end
    if MailFrameTab_OnClick and MailFrameTab2 then pcall(MailFrameTab_OnClick, MailFrameTab2, 2) end
    if ClearSendMail then pcall(ClearSendMail) end
    if SendMailNameEditBox then SendMailNameEditBox:SetText(letter.to) end
    if SendMailSubjectEditBox then SendMailSubjectEditBox:SetText("From Coinwright: " .. letter.why) end
    local n = 0
    for _, it in ipairs(letter.items) do
        if n >= MAX_ATTACH then break end
        Safe(C_Container.PickupContainerItem, it.bag, it.slot)
        n = n + 1
        Safe(ClickSendMailItemButton, n)
    end
    Mail.pending = letter
    ns.Dwarf.Say("mailReady", true)
    return n
end

function Mail.Sent()
    local l = Mail.pending
    if not l then return end
    Mail.pending = nil
    local w = Waiting()
    local names = {}
    for _, it in ipairs(l.items) do names[#names + 1] = it.count .. " " .. it.name end
    w[l.key] = { from = (ns.Character.GetCurrent() or {}).name, what = table.concat(names, ", "), t = time and time() or 0 }
    Mail.skip = Mail.skip or {}
    Mail.Refresh()
end

---------------------------------------------------------------------------
-- The card beside the mailbox
---------------------------------------------------------------------------
function Mail.Refresh()
    local c = Mail.card
    if not c or not c:IsShown() then return end
    local letters = Mail.Plan()
    local list = {}
    for _, l in ipairs(letters) do if not (Mail.skip and Mail.skip[l.key]) then list[#list + 1] = l end end
    Mail.letters = list
    if #list == 0 then c:Hide() return end
    local lines = {}
    for i, l in ipairs(list) do
        if i > 4 then lines[#lines + 1] = string.format("... and %d more", #list - 4) break end
        local first = l.items[1]
        lines[#lines + 1] = string.format("|cffffffff%s|r to %s: %s%s", first.count .. " " .. first.name, l.to, l.why,
            #l.items > 1 and string.format(" (+%d more)", #l.items - 1) or "")
    end
    c.text:SetText(table.concat(lines, "\n"))
    c:SetHeight(84 + (c.text:GetStringHeight() or 40))
end

function Mail.Show()
    if Mail.card then Mail.card:Show() Mail.Refresh() return end
    local c = CreateFrame("Frame", "CoinwrightMailCard", MailFrame or UIParent)
    c:SetSize(340, 150)
    if MailFrame then c:SetPoint("TOPLEFT", MailFrame, "TOPRIGHT", 8, 0) else c:SetPoint("CENTER") end
    c.bg = c:CreateTexture(nil, "BACKGROUND"); c.bg:SetAllPoints(); c.bg:SetColorTexture(0.05, 0.07, 0.09, 0.94)
    c.edge = c:CreateTexture(nil, "BORDER"); c.edge:SetPoint("TOPLEFT"); c.edge:SetPoint("BOTTOMLEFT"); c.edge:SetWidth(4)
    c.edge:SetColorTexture(0.35, 0.68, 1, 1)
    c.head = T.Text(c, 12, "bold", { 0.61, 0.78, 1 }); c.head:SetPoint("TOPLEFT", 16, -10); c.head:SetText("MAIL FOR YOUR ALTS")
    c.text = T.Text(c, 14, "body", { 0.84, 0.86, 0.89 }); c.text:SetPoint("TOPLEFT", 16, -30); c.text:SetWidth(310); c.text:SetSpacing(3)
    c.fill = ns.Widgets.Button(c, "Fill the next mail", 150, function()
        local l = Mail.letters and Mail.letters[1]
        if l then
            local n = Mail.Fill(l)
            ns.Print(string.format("Filled a letter to %s with %d item%s. Check it and press Send.", l.to, n, n == 1 and "" or "s"))
        end
    end)
    c.skipBtn = ns.Widgets.Button(c, "Skip", 80, function()
        local l = Mail.letters and Mail.letters[1]
        if l then Mail.skip = Mail.skip or {}; Mail.skip[l.key] = true end
        Mail.Refresh()
    end)
    c.fill:SetPoint("BOTTOMLEFT", 16, 12); c.skipBtn:SetPoint("LEFT", c.fill, "RIGHT", 8, 0)
    Mail.card = c
    Mail.Refresh()
end

ns.RegisterEvent("MAIL_SHOW", function()
    ns.Try("alt mail", function()
        Mail.skip = {}
        -- mail your other characters sent you: you're collecting it now
        local w = ns.db and Waiting()
        if w and w[ns.currentKey] then w[ns.currentKey].opened = true end
        if #Mail.Plan() > 0 then Mail.Show() end
    end)
end)
ns.RegisterEvent("MAIL_CLOSED", function() if Mail.card then Mail.card:Hide() end end)
ns.RegisterEvent("MAIL_SEND_SUCCESS", function() ns.Try("alt mail", Mail.Sent) end)
ns.RegisterEvent("MAIL_INBOX_UPDATE", function()
    local w = ns.db and Waiting()
    if w and w[ns.currentKey] and w[ns.currentKey].opened and not (HasNewMail and HasNewMail()) then w[ns.currentKey] = nil end
end)
ns.RegisterEvent("BAG_UPDATE_DELAYED", function() if Mail.card and Mail.card:IsShown() then ns.Try("alt mail", Mail.Refresh) end end)

-- Your alt logs in: mail is waiting.
ns.On("PLAYER_READY", function()
    local w = ns.db and Waiting()[ns.currentKey]
    if w and C_Timer and C_Timer.After then
        C_Timer.After(8, function()
            ns.Dwarf.Say("mailWaiting", true)
            ns.Print(string.format("%s sent you mail: %s. Your route picks it up at the next mailbox.", w.from or "Your other character", w.what or "items"))
        end)
    end
end)

-- Mail from your other characters waiting for this one.
function Mail.WaitingFor(key) return ns.db and Waiting()[key or ns.currentKey] end

function Mail.Report(add)
    local w = Waiting()
    local n = 0
    for _ in pairs(w) do n = n + 1 end
    add("Alt mail: %d character(s) have mail waiting; %d letter(s) you could send now", n, #Mail.Plan())
end
