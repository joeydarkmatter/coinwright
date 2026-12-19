--[[
  Coinwright - Item tooltips
  Adds Auction House value, vendor price and craft-or-sell advice to
  item tooltips. Turn off with /coinwright tooltip.
]]

local _, ns = ...
local Advisor = ns.Advisor

local cache = {}
local function ClearCache() cache = {} end
ns.On("PRICES_UPDATED", ClearCache)
ns.On("RECIPES_UPDATED", ClearCache)

local GOLD = { 0.83, 0.63, 0.09 }

local function AddLines(tooltip, itemID)
    if not ns.db or not ns.db.settings.tooltip or not itemID then return end
    if not ns.IsReadable(itemID) then return end

    local market, lowest, qty, stamp = ns.Prices.GetAuction(itemID)
    local vendorBuy = ns.Prices.GetVendorBuy(itemID)
    local use = cache[itemID]
    if use == nil then
        use = Advisor.BestUse(itemID)
        cache[itemID] = use
    end
    if not market and not vendorBuy and not use.best then return end

    tooltip:AddLine(" ")
    tooltip:AddLine("Coinwright", GOLD[1], GOLD[2], GOLD[3])
    if market then
        tooltip:AddDoubleLine("Auction House (each)", ns.FormatMoney(market), 1, 1, 1, 1, 1, 1)
        if lowest and lowest < market then
            tooltip:AddDoubleLine("  lowest listing", ns.FormatMoney(lowest), 0.7, 0.7, 0.7, 0.8, 0.8, 0.8)
        end
        tooltip:AddDoubleLine("  " .. (qty or 0) .. " listed, prices from", Advisor.Age(stamp), 0.7, 0.7, 0.7, 0.7, 0.7, 0.7)
    end
    if vendorBuy then
        tooltip:AddDoubleLine("Vendor sells it for", ns.FormatMoney(vendorBuy), 1, 1, 1, 1, 1, 1)
    end
    if use.best then
        if use.verdict == "craft" then
            tooltip:AddLine(string.format("Best use: craft %s (%s)", use.best.name, use.best.crafter), 0.3, 0.9, 0.3, true)
            tooltip:AddDoubleLine("  worth per item crafted", ns.FormatMoney(math.max(0, math.floor(use.best.perUnit))), 0.7, 0.7, 0.7, 1, 1, 1)
        elseif use.verdict == "sell" then
            tooltip:AddLine(string.format("Best use: sell it raw (crafting %s earns less)", use.best.name), 1, 0.82, 0.3, true)
        end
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
