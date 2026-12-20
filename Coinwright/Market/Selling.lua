--[[
  Coinwright - Put up for sale
  Right-click an item in Coinwright's lists while the Auction House is open
  and it is placed in the Auction House's sell screen. You still choose the
  quantity and press the game's own Post button yourself, as Blizzard's
  rules require: Coinwright never posts anything for you.
]]

local _, ns = ...

local Selling = {}
ns.Selling = Selling

-- The biggest unbound stack of an item in your bags, as an ItemLocation.
function Selling.FindInBags(itemID)
    if not C_Container or not ItemLocation then return nil end
    local bestBag, bestSlot, bestCount
    for bag = 0, 5 do
        local ok, slots = pcall(C_Container.GetContainerNumSlots, bag)
        if ok and slots then
            for slot = 1, slots do
                local info = C_Container.GetContainerItemInfo(bag, slot)
                if info and info.itemID == itemID and not info.isBound and not info.isLocked then
                    if not bestCount or (info.stackCount or 1) > bestCount then
                        bestBag, bestSlot, bestCount = bag, slot, info.stackCount or 1
                    end
                end
            end
        end
    end
    if bestBag then return ItemLocation:CreateFromBagAndSlot(bestBag, bestSlot) end
end

-- The price Coinwright suggests: 1 copper under the cheapest real listing.
-- Returns price (nil when listing is not worth it), floor, craft cost each.
function Selling.SuggestedPrice(itemID)
    local undercut = ns.Rules.ExpectedSalePrice(itemID)
    local floor, cost = ns.Advisor.FloorPrice(itemID)
    if not undercut then return nil, floor, cost end
    undercut = math.max(1, math.floor(undercut))
    if floor and undercut < floor then return nil, floor, cost end
    return undercut, floor, cost
end

-- After the game fills the sell screen (and has searched the live
-- listings), suggest Coinwright's price. Only for "commodities"
-- (materials, potions...), where the price box is clearly per item.
local function SuggestPrice(itemID)
    local price, floor, cost = Selling.SuggestedPrice(itemID)
    local name = ns.Items.GetName(itemID)
    local market, lowest = ns.Prices.GetAuction(itemID)

    if not price and floor and lowest then
        local vendor = ns.Items.GetVendorSellPrice(itemID) or 0
        ns.Popup.Show({
            title = ns.Dwarf.Enabled() and "Not Worth Listin' Today" or "Not Worth Listing Today",
            dwarf = "notWorth",
            text = string.format("%s is selling for %s each right now. After the Auction House cut and deposit you would keep less than 1.5x the %s a vendor pays.\n\nCoinwright suggests selling it to a vendor instead. You can still set your own price and post it.",
                name, ns.FormatMoney(lowest), ns.FormatMoney(vendor)),
            accept = "Understood",
        })
        return
    end
    if not price then return end

    -- materials use the commodities screen, gear the item screen
    local frame
    for _, key in ipairs({ "CommoditiesSellFrame", "ItemSellFrame" }) do
        local f = AuctionHouseFrame and AuctionHouseFrame[key]
        if f and f.IsShown and f:IsShown() then frame = f break end
    end
    local input = frame and frame.PriceInput
    local filled = false
    if ns.db.settings.fillPrice and input and input.SetAmount then
        filled = pcall(input.SetAmount, input, price)
        if filled and frame.UpdatePostState then pcall(frame.UpdatePostState, frame) end
    end
    if filled then
        ns.Print(string.format("Price set to %s each, 1 copper under the cheapest listing. Change it if you like, then press Post.", ns.FormatMoney(price)))
        ns.Dwarf.Say("priceSet")
    else
        ns.Print(string.format("Coinwright suggests %s each for %s.", ns.FormatMoney(price), name))
    end
    -- Crafted it yourself? Say if today's price no longer covers the materials.
    if cost and price * (1 - ns.Rules.Cut()) < cost then
        ns.Print(string.format("Note: at this price you get back less than the %s the materials cost, so don't craft more %s for now.",
            ns.FormatMoney(math.floor(cost)), name))
    end
end

-- Wait for the sell screen's own live search, so the price is today's.
local waiting = {}
local function SuggestWhenReady(itemID)
    waiting[itemID] = true
    C_Timer.After(2, function()
        if waiting[itemID] then
            waiting[itemID] = nil
            SuggestPrice(itemID)
        end
    end)
end
ns.RegisterEvent("COMMODITY_SEARCH_RESULTS_UPDATED", function(_, itemID)
    if itemID and waiting[itemID] then
        waiting[itemID] = nil
        C_Timer.After(0.1, function() SuggestPrice(itemID) end)
    end
end)
Selling._SuggestPrice = SuggestPrice -- for tests

-- Labels that mean "selling this at the Auction House is not the advice".
local NOT_FOR_AH = {
    vendor = "Coinwright advises: Vendor it",
    keep = "Coinwright advises: Keep it for skill-ups",
    disenchant = "Coinwright advises: Disenchant it",
    craft = "Coinwright advises: Use it for crafting",
    hold = "Coinwright advises: Keep it for now",
}

-- Returns true if the item was placed in the sell screen.
-- confirmed: the player already chose "Sell anyway" on the warning.
function Selling.PutUpForSale(itemID, confirmed)
    if not itemID then return false end
    if not ns.Scanner.ahOpen or not AuctionHouseFrame or not AuctionHouseFrame.SetPostItem then
        ns.Print("Open the Auction House first, then right-click the item again.")
        return false
    end
    local location = Selling.FindInBags(itemID)
    if not location then
        ns.Print(ns.Items.GetName(itemID) .. " is not in your bags.")
        return false
    end

    local advice = ns.Advisor.ClassifyItem(itemID)
    if not confirmed and NOT_FOR_AH[advice.label] then
        ns.Popup.Show({
            title = ns.Dwarf.Enabled() and "A Word o' Caution" or "A Word of Caution",
            dwarf = advice.label,
            text = NOT_FOR_AH[advice.label] .. "\n\n" .. (advice.reason or "") .. "\n\nSell " .. ns.Items.GetName(itemID) .. " at the Auction House anyway?",
            accept = "Sell anyway",
            onAccept = function() Selling.PutUpForSale(itemID, true) end,
            cancel = "Cancel",
        })
        return false
    end
    Selling.ownPost = true
    local ok, err = pcall(AuctionHouseFrame.SetPostItem, AuctionHouseFrame, location)
    Selling.ownPost = false
    if not ok then
        ns.Print("The Auction House would not take " .. ns.Items.GetName(itemID) .. " (" .. tostring(err) .. "). Soulbound items and quest items can't be sold there.")
        return false
    end
    if advice.label == "sell" then ns.Dwarf.Print("sell") end
    SuggestWhenReady(itemID)
    return true
end

-- The game's own right-click on a bag item (with the Auction House open)
-- puts it in the sell screen; Coinwright then adds its advice and price.
local hooked
local function HookBags()
    if hooked or not AuctionHouseFrame or not AuctionHouseFrame.SetPostItem or not hooksecurefunc then return end
    hooked = true
    hooksecurefunc(AuctionHouseFrame, "SetPostItem", function(_, location)
        if Selling.ownPost then return end
        local ok, itemID = pcall(C_Item.GetItemID, location)
        if ok and itemID then SuggestWhenReady(itemID) end
    end)
end
ns.On("AH_OPENED", function() C_Timer.After(0, HookBags) end)
Selling.HookBags = HookBags

function Selling.CanSellHere()
    return ns.Scanner.ahOpen and AuctionHouseFrame and AuctionHouseFrame.SetPostItem and true or false
end
