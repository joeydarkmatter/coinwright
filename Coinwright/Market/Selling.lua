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

-- The price Coinwright suggests: 1 copper under the cheapest listing, but
-- never below the floor set by your selling rules.
-- Returns price, floorUsed (true when undercutting would break the rules), floor.
function Selling.SuggestedPrice(itemID)
    local undercut = ns.Rules.ExpectedSalePrice(itemID)
    local floor = ns.Advisor.FloorPrice(itemID)
    if not undercut then return floor, floor ~= nil, floor end
    if floor and undercut < floor then return floor, true, floor end
    return math.max(1, math.floor(undercut)), false, floor
end

-- After the game fills the sell screen, suggest Coinwright's price.
-- Only for "commodities" (materials, potions...), where the price box is
-- clearly per item. Gear keeps the game's own suggestion, so we only warn.
local function SuggestPrice(itemID)
    local price, floorUsed, floor = Selling.SuggestedPrice(itemID)
    local frame = AuctionHouseFrame and AuctionHouseFrame.CommoditiesSellFrame
    local input = frame and frame:IsShown() and frame.PriceInput
    if ns.db.settings.fillPrice and price and input and input.SetAmount then
        local ok = pcall(input.SetAmount, input, price)
        if ok then
            if frame.UpdatePostState then pcall(frame.UpdatePostState, frame) end
            if floorUsed then
                ns.Popup.Show({
                    title = "Holding the Line",
                    text = string.format("Someone is selling %s for less than your profit rules allow.\n\nCoinwright set your price to %s each instead of undercutting them. It may sell more slowly.\n\nYou can still change the price before you press Post.",
                        ns.Items.GetName(itemID), ns.FormatMoney(price)),
                    accept = "Understood",
                })
            else
                ns.Print("Price set to " .. ns.FormatMoney(price) .. " each (just under the cheapest listing, and it meets your profit rules). Change it if you like, then press Post.")
            end
            return
        end
    end
    if floor then
        local undercut = ns.Rules.ExpectedSalePrice(itemID)
        if not undercut or undercut < floor then
            ns.Popup.Show({
                title = "Mind the Price",
                text = string.format("To meet your profit rules, don't list %s below %s each.",
                    ns.Items.GetName(itemID), ns.FormatMoney(floor)),
                accept = "Understood",
            })
        else
            ns.Print(string.format("To meet your profit rules, don't list this below %s each.", ns.FormatMoney(floor)))
        end
    end
end

-- Labels that mean "selling this at the Auction House is not the advice".
local NOT_FOR_AH = {
    vendor = "Coinwright advises: Vendor it",
    keep = "Coinwright advises: Keep it for skill-ups",
    disenchant = "Coinwright advises: Disenchant it",
    craft = "Coinwright advises: Craft it first",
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
    if C_AuctionHouse and C_AuctionHouse.IsSellItemValid and not C_AuctionHouse.IsSellItemValid(location, false) then
        ns.Print(ns.Items.GetName(itemID) .. " cannot be sold at the Auction House.")
        return false
    end
    local advice = ns.Advisor.ClassifyItem(itemID)
    if not confirmed and NOT_FOR_AH[advice.label] then
        ns.Popup.Show({
            title = "A Word of Caution",
            text = NOT_FOR_AH[advice.label] .. "\n\n" .. (advice.reason or "") .. "\n\nSell " .. ns.Items.GetName(itemID) .. " at the Auction House anyway?",
            accept = "Sell anyway",
            onAccept = function() Selling.PutUpForSale(itemID, true) end,
            cancel = "Cancel",
        })
        return false
    end
    local ok, err = pcall(AuctionHouseFrame.SetPostItem, AuctionHouseFrame, location)
    if not ok then
        ns.Print("The Auction House would not take that item (" .. tostring(err) .. ").")
        return false
    end
    C_Timer.After(0.2, function() SuggestPrice(itemID) end)
    return true
end

function Selling.CanSellHere()
    return ns.Scanner.ahOpen and AuctionHouseFrame and AuctionHouseFrame.SetPostItem and true or false
end
