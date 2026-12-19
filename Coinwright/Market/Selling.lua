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
                ns.Print(string.format("Price set to %s each: the cheapest listing is below your profit rules, so Coinwright will not undercut it. It may sell slowly.", ns.FormatMoney(price)))
            else
                ns.Print("Price set to " .. ns.FormatMoney(price) .. " each (just under the cheapest listing, and it meets your profit rules). Change it if you like, then press Post.")
            end
            return
        end
    end
    if floor then
        ns.Print(string.format("To meet your profit rules, don't list this below %s each.", ns.FormatMoney(floor)))
    end
end

-- Labels that mean "selling this at the Auction House is not the advice".
local NOT_FOR_AH = {
    vendor = "Coinwright says Vendor it",
    keep = "Coinwright says Keep it for skill-ups",
    disenchant = "Coinwright says Disenchant it",
    craft = "Coinwright says it is worth more crafted",
}

-- Returns true if the item was placed in the sell screen.
function Selling.PutUpForSale(itemID)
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
    local ok, err = pcall(AuctionHouseFrame.SetPostItem, AuctionHouseFrame, location)
    if not ok then
        ns.Print("The Auction House would not take that item (" .. tostring(err) .. ").")
        return false
    end
    local advice = ns.Advisor.ClassifyItem(itemID)
    if NOT_FOR_AH[advice.label] then
        ns.Print(NOT_FOR_AH[advice.label] .. ": " .. (advice.reason or "") .. " Placed in the sell screen anyway, in case you want to.")
    end
    C_Timer.After(0.2, function() SuggestPrice(itemID) end)
    return true
end

function Selling.CanSellHere()
    return ns.Scanner.ahOpen and AuctionHouseFrame and AuctionHouseFrame.SetPostItem and true or false
end
