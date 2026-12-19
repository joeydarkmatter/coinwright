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

-- After the game fills the sell screen, suggest Coinwright's price.
-- Only for "commodities" (materials, potions...), where the price box is
-- clearly per item. Gear keeps the game's own suggestion.
local function SuggestPrice(itemID)
    if not ns.db.settings.fillPrice then return end
    local frame = AuctionHouseFrame and AuctionHouseFrame.CommoditiesSellFrame
    if not frame or not frame:IsShown() then return end
    local price = ns.Rules.ExpectedSalePrice(itemID)
    local input = frame.PriceInput
    if price and input and input.SetAmount then
        price = math.max(1, math.floor(price))
        local ok = pcall(input.SetAmount, input, price)
        if ok then
            if frame.UpdatePostState then pcall(frame.UpdatePostState, frame) end
            ns.Print("Price set to " .. ns.FormatMoney(price) .. " each (just under the cheapest listing). Change it if you like, then press Post.")
        end
    end
end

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
    C_Timer.After(0.2, function() SuggestPrice(itemID) end)
    return true
end

function Selling.CanSellHere()
    return ns.Scanner.ahOpen and AuctionHouseFrame and AuctionHouseFrame.SetPostItem and true or false
end
