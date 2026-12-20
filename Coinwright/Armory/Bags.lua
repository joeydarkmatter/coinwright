--[[
  Coinwright - Your bags
  Uses the game's own bags, with small marks on the item icons:
    coin            junk: a vendor pays more than the Auction House, nobody
                    buys it there, it's grey, or it's soulbound gear worse
                    than what you wear. One click at any vendor sells it all.
    green arrow +N% an upgrade for your spec, with the percent on the icon.
  Upgrades are put on by themselves as they reach your bags (out of
  combat). Bind on Equip items ask first, with a recommendation.

  Tooltips say why an item is an upgrade, and how close it is to the best
  item Coinwright knows of for that slot at your level (Auction House
  scans, rewards of the quests on your route, your bags and what you wear).
]]

local _, ns = ...
local Gear = ns.Gear
local Bags = {}
ns.Bags = Bags

local function Safe(fn, ...)
    if type(fn) ~= "function" then return nil end
    local r = { pcall(fn, ...) }
    if not r[1] then return nil end
    return unpack(r, 2, table.maxn(r))
end
local function Money(c) return ns.FormatMoney(math.floor(c or 0)) end
local function Settings() return ns.db.settings end
local function InCombat() return InCombatLockdown and InCombatLockdown() end

Bags.AUTO_PCT = 0.02 -- put on anything at least 2% better

---------------------------------------------------------------------------
-- Why it's an upgrade, and how close to the best
---------------------------------------------------------------------------
-- The stats that make the difference, biggest first: "+5 Strength, +3 Stamina".
function Gear.Why(info, rec, slot)
    rec = rec or ns.Character.GetCurrent()
    if not info then return nil end
    local worn = slot and GetInventoryItemLink and GetInventoryItemLink("player", slot)
    local old = worn and Gear.Info(worn)
    local weights = ns.Profile.StatWeights(rec)
    local diffs = {}
    local seen = {}
    for stat in pairs(info.stats or {}) do seen[stat] = true end
    for stat in pairs(old and old.stats or {}) do seen[stat] = true end
    for stat in pairs(seen) do
        local d = (info.stats[stat] or 0) - (old and old.stats[stat] or 0)
        local w = weights[stat] or 0
        if d ~= 0 and w > 0 then diffs[#diffs + 1] = { stat = stat, d = d, value = d * w } end
    end
    table.sort(diffs, function(a, b) return math.abs(a.value) > math.abs(b.value) end)
    local parts = {}
    for i = 1, math.min(3, #diffs) do
        local x = diffs[i]
        local name = ns.SpecData.statNames[x.stat] or x.stat:lower()
        parts[#parts + 1] = string.format("%+d %s", x.d, name)
    end
    if #parts == 0 then return nil end
    return table.concat(parts, ", ") .. (old and (" compared with your " .. old.name) or "")
end

-- One name per kind of slot (one-handers and two-handers both count as "Main hand").
function Gear.SlotName(info)
    local slots = info and Gear.SLOTS[info.equipLoc]
    if not slots then return nil end
    local e = info.equipLoc
    local weaponish = e == "INVTYPE_2HWEAPON" or e == "INVTYPE_WEAPON" or e == "INVTYPE_WEAPONMAINHAND"
    return Gear.slotNames[weaponish and 16 or slots[1]]
end

-- Best item Coinwright knows of per slot, for your spec at your level.
local bestCache, bestKey, bestAt = nil, nil, 0
local function Consider(best, info, rec, where)
    if not info or not Gear.CanUse(info, rec, rec.level or 1) then return end
    local slotName = Gear.SlotName(info)
    if not slotName then return end
    local score = Gear.Score(info, rec)
    if score <= 0 then return end
    local cur = best[slotName]
    if not cur or score > cur.score then best[slotName] = { score = score, name = info.name, where = where, id = info.id } end
end

function Gear.BestKnown(rec)
    rec = rec or ns.Character.GetCurrent()
    if not rec then return {} end
    local spec = ns.Profile.Get(rec).spec or "?"
    local key = (rec.level or 1) .. spec
    if bestCache and bestKey == key and time() - bestAt < 120 then return bestCache end
    local best = {}
    -- what you wear
    for slot = 1, 18 do
        local link = GetInventoryItemLink and GetInventoryItemLink("player", slot)
        if link then Consider(best, Gear.Info(link), rec, "you wear it") end
    end
    -- your bags
    for bag = 0, 4 do
        for s = 1, (C_Container and Safe(C_Container.GetContainerNumSlots, bag)) or 0 do
            local link = Safe(C_Container.GetContainerItemLink, bag, s)
            if link then Consider(best, Gear.Info(link), rec, "in your bags") end
        end
    end
    -- the Auction House scans
    for id, w in pairs(rec.wanted or {}) do
        Consider(best, Gear.Info(id), rec, "Auction House" .. (w.price and (", " .. Money(w.price)) or ""))
    end
    -- rewards of quests near your level
    if ns.Quests and ns.Quests.byId and ns.Leveling and ns.Leveling.Rewards then
        local level = rec.level or 1
        for _, q in pairs(ns.Quests.byId) do
            if (q.level or 0) >= level - 6 and (q.level or 0) <= level + 2 then
                for _, id in ipairs(ns.Leveling.Rewards(q)) do
                    Consider(best, Gear.Info(id), rec, "reward of the quest " .. (q.name or "?"))
                end
            end
        end
    end
    bestCache, bestKey, bestAt = best, key, time()
    return best
end

-- 0.62 = 62% of the best known for that slot, plus that best item.
function Gear.PctOfBest(info, rec)
    if not info then return nil end
    rec = rec or ns.Character.GetCurrent()
    local slotName = Gear.SlotName(info)
    if not slotName then return nil end
    local best = Gear.BestKnown(rec)[slotName]
    if not best or best.score <= 0 then return nil end
    local score = Gear.Score(info, rec)
    return math.min(1, score / best.score), best, slotName
end

---------------------------------------------------------------------------
-- Junk
---------------------------------------------------------------------------
local function Location(bag, slot)
    if ItemLocation and ItemLocation.CreateFromBagAndSlot then return ItemLocation:CreateFromBagAndSlot(bag, slot) end
end

local function IsBound(bag, slot)
    local loc = bag and Location(bag, slot)
    if loc and C_Item and C_Item.IsBound then return Safe(C_Item.IsBound, loc) end
    local info = bag and Safe(C_Container.GetContainerItemInfo, bag, slot)
    return info and info.isBound
end

-- Is it junk? Returns true and the reason (or false).
function Bags.IsJunk(itemID, bag, slot, link)
    if not itemID then return false end
    local name, _, quality, _, _, _, _, _, _, _, sellPrice, classID = Safe(C_Item.GetItemInfo, link or itemID)
    if not name or not sellPrice or sellPrice <= 0 then return false end -- no vendor value: never junk
    if classID == 12 or classID == 0 then return false end                -- quest items and consumables you use
    if itemID == 6948 then return false end                                 -- hearthstone
    if quality == 0 then return true, "a grey item: a vendor pays " .. Money(sellPrice) end
    local rec = ns.Character.GetCurrent()
    local info = Gear.Info(link or itemID)
    if info then
        local pct = Gear.Upgrade(info, rec, (rec and rec.level or 1) + 2)
        if pct and pct >= 0 then return false end -- an upgrade (now or soon) is never junk
        if bag and IsBound(bag, slot) then
            local _, why = Gear.CanUse(info, rec, 60)
            if why == "type" then return true, "soulbound, and your class can't use it" end
            if pct and pct < 0 then return true, "soulbound, and worse than what you wear for your spec" end
            return false
        end
    end
    local a = ns.Advisor.ClassifyItem(itemID)
    if a.label == "vendor" and (a.raw or ns.Rules.Sells(itemID) == false) then
        return true, a.reason
    end
    return false
end

-- Every junk item in your bags: { bag, slot, itemID, count, value, reason }
function Bags.Junk()
    local list, total = {}, 0
    if not C_Container then return list, 0 end
    for bag = 0, 4 do
        for slot = 1, Safe(C_Container.GetContainerNumSlots, bag) or 0 do
            local info = Safe(C_Container.GetContainerItemInfo, bag, slot)
            if info and info.itemID and not info.isLocked and not info.hasNoValue then
                local junk, reason = Bags.IsJunk(info.itemID, bag, slot, info.hyperlink)
                if junk then
                    local each = select(11, Safe(C_Item.GetItemInfo, info.itemID)) or 0
                    local value = each * (info.stackCount or 1)
                    list[#list + 1] = { bag = bag, slot = slot, itemID = info.itemID, count = info.stackCount or 1, value = value, reason = reason }
                    total = total + value
                end
            end
        end
    end
    return list, total
end

---------------------------------------------------------------------------
-- Marks on the bag icons
---------------------------------------------------------------------------
local function Mark(button)
    if type(button.cwMark) == "table" then return button.cwMark end
    local m = {}
    m.junk = button:CreateTexture(nil, "OVERLAY", nil, 7)
    m.junk:SetSize(16, 16)
    m.junk:SetPoint("TOPLEFT", 1, -1)
    m.junk:SetTexture("Interface\\Buttons\\UI-GroupLoot-Coin-Up")
    m.up = button:CreateTexture(nil, "OVERLAY", nil, 7)
    m.up:SetSize(16, 16)
    m.up:SetPoint("TOPLEFT", 0, 0)
    m.up:SetTexture("Interface\\PetBattles\\BattleBar-AbilityBadge-Strong")
    m.pct = button:CreateFontString(nil, "OVERLAY")
    ns.Theme.SetFont(m.pct, "bold", 10, "OUTLINE")
    m.pct:SetPoint("BOTTOMLEFT", 2, 2)
    m.pct:SetTextColor(0.3, 1, 0.3)
    button.cwMark = m
    return m
end

function Bags.MarkButton(button, bag, slot)
    if not button or not bag or not slot then return end
    local m = Mark(button)
    m.junk:Hide(); m.up:Hide(); m.pct:SetText("")
    if not ns.db or not Settings().bagMarks then return end
    local info = Safe(C_Container.GetContainerItemInfo, bag, slot)
    if not info or not info.itemID then return end
    local item = Gear.Info(info.hyperlink or info.itemID)
    if item then
        local rec = ns.Character.GetCurrent()
        local pct = Gear.Upgrade(item, rec, rec and rec.level or 1)
        if pct and pct >= Bags.AUTO_PCT then
            m.up:Show()
            m.pct:SetText(pct >= 1 and "new" or string.format("+%d%%", math.floor(pct * 100 + 0.5)))
            return
        end
    end
    if Bags.IsJunk(info.itemID, bag, slot, info.hyperlink) then m.junk:Show() end
end

-- Every bag button the game shows (its own bags, single or combined).
local function EachButton(fn)
    local enum = _G.ContainerFrameUtil_EnumerateContainerFrames
    if enum then
        local ok = pcall(function()
            for _, frame in enum() do
                if frame and frame.IsShown and frame:IsShown() and frame.EnumerateValidItems then
                    for _, button in frame:EnumerateValidItems() do
                        if button.GetBagID then fn(button, button:GetBagID(), button:GetID()) end
                    end
                end
            end
        end)
        if ok then return end
    end
    for i = 1, (NUM_CONTAINER_FRAMES or 13) do
        local frame = _G["ContainerFrame" .. i]
        if frame and frame:IsShown() then
            local bag = frame:GetID()
            for s = 1, 40 do
                local b = _G["ContainerFrame" .. i .. "Item" .. s]
                if b then fn(b, bag, b:GetID()) end
            end
        end
    end
end

local refreshQueued
function Bags.Refresh()
    if refreshQueued then return end
    refreshQueued = true
    C_Timer.After(0.05, function()
        refreshQueued = false
        EachButton(function(button, bag, slot) ns.Try("bag marks", Bags.MarkButton, button, bag, slot) end)
    end)
end

local function HookBags()
    for _, name in ipairs({ "ToggleAllBags", "OpenAllBags", "ToggleBag", "OpenBag", "ToggleBackpack", "OpenBackpack" }) do
        if type(_G[name]) == "function" then hooksecurefunc(name, Bags.Refresh) end
    end
    local enum = _G.ContainerFrameUtil_EnumerateContainerFrames
    if enum then
        pcall(function()
            for _, frame in enum() do
                if frame.UpdateItems then hooksecurefunc(frame, "UpdateItems", Bags.Refresh) end
            end
        end)
    end
    if _G.ContainerFrameCombinedBags and _G.ContainerFrameCombinedBags.UpdateItems then
        hooksecurefunc(_G.ContainerFrameCombinedBags, "UpdateItems", Bags.Refresh)
    end
end
ns.On("PLAYER_READY", function() ns.Try("hook bags", HookBags) end)
for _, e in ipairs({ "BAG_UPDATE_DELAYED", "PLAYER_EQUIPMENT_CHANGED", "PLAYER_LEVEL_UP" }) do
    ns.RegisterEvent(e, function() Bags.Refresh() end)
end
ns.On("PRICES_UPDATED", function() Bags.Refresh() end)

---------------------------------------------------------------------------
-- Tooltip lines (bag items know their bag and slot through the owner)
---------------------------------------------------------------------------
function Bags.AddTooltip(tooltip, itemID)
    if not ns.db or not itemID then return end
    local owner = tooltip.GetOwner and tooltip:GetOwner()
    local bag, slot
    if owner and owner.GetBagID then bag, slot = Safe(owner.GetBagID, owner), Safe(owner.GetID, owner) end
    local junk, reason = Bags.IsJunk(itemID, bag, slot)
    if junk then tooltip:AddLine("Coinwright: junk. " .. (reason or ""), 1, 0.8, 0.3, true) end
end

---------------------------------------------------------------------------
-- One click at the vendor
---------------------------------------------------------------------------
function Bags.SellJunk()
    if InCombat() then return 0 end
    local list, total = Bags.Junk()
    for _, j in ipairs(list) do Safe(C_Container.UseContainerItem, j.bag, j.slot) end
    if #list > 0 then
        ns.Print(string.format("Sold %d junk item%s for %s. Changed your mind? The vendor's Buyback tab has the last 12.", #list, #list == 1 and "" or "s", Money(total)))
    end
    Bags.UpdateSellButton()
    return #list
end

function Bags.UpdateSellButton()
    local b = Bags.sellButton
    if not b then return end
    local list, total = Bags.Junk()
    b.label:SetText(#list > 0 and string.format("Sell junk: %d for %s", #list, Money(total)) or "No junk to sell")
    b:SetDimmed(#list == 0)
    b:SetEnabled(#list > 0)
end

local function CreateSellButton()
    local host = _G.MerchantFrame
    if Bags.sellButton or not host then return end
    local b = ns.Widgets.Button(host, "Sell junk", 180, function() Bags.SellJunk() end)
    b:SetHeight(26)
    b:SetPoint("TOPRIGHT", host, "BOTTOMRIGHT", 0, -2)
    b:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText("Coinwright: sell all junk", 1, 0.82, 0.1)
        local list = Bags.Junk()
        for i = 1, math.min(#list, 12) do
            local j = list[i]
            local name = Safe(C_Item.GetItemInfo, j.itemID) or "?"
            GameTooltip:AddDoubleLine(name .. (j.count > 1 and (" x" .. j.count) or ""), Money(j.value), 1, 1, 1, 1, 1, 1)
        end
        GameTooltip:AddLine("Junk: a vendor pays more than the Auction House, nobody buys it there, it's grey, or it's soulbound gear worse than yours. Coin marks show it in your bags.", 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    b:HookScript("OnLeave", function() GameTooltip:Hide() end)
    Bags.sellButton = b
end

ns.RegisterEvent("MERCHANT_SHOW", function()
    CreateSellButton()
    if Bags.sellButton then
        Bags.sellButton:Show()
        C_Timer.After(0.3, function() ns.Try("sell junk button", Bags.UpdateSellButton) end)
    end
end)
ns.RegisterEvent("MERCHANT_CLOSED", function() if Bags.sellButton then Bags.sellButton:Hide() end end)

---------------------------------------------------------------------------
-- Putting on upgrades
---------------------------------------------------------------------------
local function AutoOn() return ns.db and Settings().autoEquip ~= false end

local function Equip(link, slot)
    local fn = (C_Item and C_Item.EquipItemByName) or EquipItemByName
    Safe(fn, link, slot)
end

-- Bind on Equip: ask, with a recommendation.
local pendingBind
function Bags.AskBoE(item, pct, slot, rec)
    rec.boeAsked = rec.boeAsked or {}
    rec.boeAsked[item.id] = true
    local market = ns.Prices.GetAuction(item.id)
    local vendor = ns.Items.GetVendorSellPrice(item.id) or 0
    local level = rec.level or 1
    -- worth more on the Auction House than it helps you: sell it
    local sell = market and market >= math.max(vendor * 3, level * 2000) and pct < 0.25
    local spec = ns.Profile.Get(rec).spec or "your spec"
    local why = Gear.Why(item, rec, slot)
    local text = string.format("%s is Bind on Equip. Once you wear it, it's yours for good and can't be sold on the Auction House.\n\nFor your %s it's %s%s.\n\nAuction House: %s.\n\n",
        item.link or item.name, spec, Gear.UpgradeText(pct), why and (" (" .. why .. ")") or "",
        market and ("about " .. Money(market)) or "no price yet (scan to find out)")
    if sell then
        text = text .. "My advice: sell it. The gold is worth more to you than this upgrade, and you'll find something as good soon."
        ns.Popup.Show({ title = "Wear it or sell it?", text = text, dwarf = "guideAsk",
            accept = "Keep it to sell", onAccept = function()
                rec.toSell = rec.toSell or {}
                rec.toSell[item.id] = true
                ns.Print(item.name .. " stays in your bags. Sell it at the Auction House (right-click it there).")
            end,
            cancel = "Wear it anyway", onCancel = function() pendingBind = GetTime(); Equip(item.link, slot) end })
    else
        text = text .. "My advice: wear it. The upgrade is worth more than what it would sell for."
        ns.Popup.Show({ title = "Wear it?", text = text, dwarf = "guideAsk",
            accept = "Wear it", onAccept = function() pendingBind = GetTime(); Equip(item.link, slot) end,
            cancel = "Keep it in my bags" })
    end
end

-- The game asks "this will bind it to you, sure?": you already said yes.
for _, e in ipairs({ "EQUIP_BIND_CONFIRM", "EQUIP_BIND_TRADEABLE_CONFIRM", "EQUIP_BIND_REFUNDABLE_CONFIRM" }) do
    ns.RegisterEvent(e, function(_, slot)
        if pendingBind and GetTime() - pendingBind < 5 then
            pendingBind = nil
            if EquipPendingItem then Safe(EquipPendingItem, slot) end
            if StaticPopup_Hide then
                for _, which in ipairs({ "EQUIP_BIND", "EQUIP_BIND_TRADEABLE", "EQUIP_BIND_REFUNDABLE" }) do StaticPopup_Hide(which) end
            end
        end
    end)
end

function Bags.CheckUpgrades()
    if not AutoOn() or InCombat() or not C_Container then return end
    if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return end
    local rec = ns.Character.GetCurrent()
    if not rec then return end
    local best
    for bag = 0, 4 do
        for s = 1, Safe(C_Container.GetContainerNumSlots, bag) or 0 do
            local info = Safe(C_Container.GetContainerItemInfo, bag, s)
            if info and info.itemID and not info.isLocked then
                local item = Gear.Info(info.hyperlink or info.itemID)
                if item then
                    local pct, slot = Gear.Upgrade(item, rec, rec.level or 1)
                    local tries = rec.equipTries and rec.equipTries[item.id] or 0
                    if pct and pct >= Bags.AUTO_PCT and tries < 2 and (not best or pct > best.pct) then
                        best = { item = item, pct = pct, slot = slot, bag = bag, bagSlot = s }
                    end
                end
            end
        end
    end
    if not best then return end
    local bindType = select(14, Safe(C_Item.GetItemInfo, best.item.link))
    local boe = (bindType == 2 or bindType == 3) and not IsBound(best.bag, best.bagSlot)
    if boe then
        if not (rec.boeAsked and rec.boeAsked[best.item.id]) and not (ns.Popup.frame and ns.Popup.frame:IsShown()) then
            Bags.AskBoE(best.item, best.pct, best.slot, rec)
        end
        return
    end
    rec.equipTries = rec.equipTries or {}
    rec.equipTries[best.item.id] = (rec.equipTries[best.item.id] or 0) + 1 -- the game refused twice: stop trying
    Equip(best.item.link, best.slot)
    local why = Gear.Why(best.item, rec, best.slot)
    ns.Print(string.format("Put on %s: %s for your %s%s.", best.item.link or best.item.name, Gear.UpgradeText(best.pct),
        ns.Profile.Get(rec).spec or "spec", why and (" (" .. why .. ")") or ""))
    C_Timer.After(1, Bags.Queue) -- there may be another one
end

local queued
function Bags.Queue()
    if queued then return end
    queued = true
    C_Timer.After(0.8, function() queued = false; ns.Try("auto equip", Bags.CheckUpgrades) end)
end
for _, e in ipairs({ "BAG_UPDATE_DELAYED", "PLAYER_LEVEL_UP", "PLAYER_REGEN_ENABLED" }) do
    ns.RegisterEvent(e, function() if ns.ready then Bags.Queue() end end)
end
