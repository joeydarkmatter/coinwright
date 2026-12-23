--[[
  Coinwright - Item tooltips
  Adds Auction House value, vendor price and craft-or-sell advice to
  item tooltips. Turn off with /coinwright tooltip.
]]

local _, ns = ...
local Advisor = ns.Advisor

local GOLD = { 0.83, 0.63, 0.09 }

local function AddLines(tooltip, itemID)
    if not ns.db or not ns.db.settings.tooltip or not itemID then return end
    if not ns.IsReadable(itemID) then return end
    if ns.Gear then
        local okG, errG = pcall(ns.Gear.AddTooltip, tooltip, itemID)
        if not okG then ns.Log("gear tooltip: " .. tostring(errG)) end
    end
    if ns.Bags then
        local okB, errB = pcall(ns.Bags.AddTooltip, tooltip, itemID)
        if not okB then ns.Log("bag tooltip: " .. tostring(errB)) end
    end

    local market, lowest, qty, stamp = ns.Prices.GetAuction(itemID)
    local vendorBuy = ns.Prices.GetVendorBuy(itemID)
    local advice = Advisor.ClassifyItem(itemID)
    if not market and not vendorBuy and advice.label == "unknown" then return end

    tooltip:AddLine(" ")
    tooltip:AddDoubleLine("Coinwright", ns.Rules.Badge(advice.label), GOLD[1], GOLD[2], GOLD[3])
    if advice.label == "sell" then
        tooltip:AddLine("Perfect! This passes every one of your selling rules.", 0.3, 1, 0.3, true)
    end
    if market then
        tooltip:AddDoubleLine("Auction House (each)", ns.FormatMoney(market), 1, 1, 1, 1, 1, 1)
        if lowest and lowest < market then
            tooltip:AddDoubleLine("  lowest listing", ns.FormatMoney(lowest), 0.7, 0.7, 0.7, 0.8, 0.8, 0.8)
        end
        tooltip:AddDoubleLine("  " .. (qty or 0) .. " listed, prices from", Advisor.Age(stamp), 0.7, 0.7, 0.7, 0.7, 0.7, 0.7)
        if advice.raw then
            tooltip:AddDoubleLine("  you keep after fees", ns.FormatMoney(math.floor(advice.raw)), 0.7, 0.7, 0.7, 1, 1, 1)
        end
    end
    if vendorBuy then
        tooltip:AddDoubleLine("Vendor sells it for", ns.FormatMoney(math.floor(vendorBuy)), 1, 1, 1, 1, 1, 1)
    end
    local line = ns.Dwarf.Line(advice.label)
    if line then tooltip:AddLine("\"" .. line .. "\"", 0.88, 0.75, 0.5, true) end
    if advice.reason and advice.label ~= "unknown" and advice.label ~= "sell" then
        tooltip:AddLine(advice.reason, 0.9, 0.85, 0.7, true)
    end
    tooltip:Show()
end

if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
        if tooltip ~= GameTooltip and tooltip ~= ItemRefTooltip then return end
        local ok, err = pcall(AddLines, tooltip, data and data.id)
        if not ok then geterrorhandler()(err) end
    end)
elseif GameTooltip and GameTooltip.HookScript then
    local function OnSetItem(tooltip)
        local _, link = tooltip:GetItem()
        local itemID = link and tonumber(link:match("item:(%d+)"))
        AddLines(tooltip, itemID)
    end
    pcall(GameTooltip.HookScript, GameTooltip, "OnTooltipSetItem", OnSetItem)
    if ItemRefTooltip then pcall(ItemRefTooltip.HookScript, ItemRefTooltip, "OnTooltipSetItem", OnSetItem) end
end
