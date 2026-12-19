--[[
  Coinwright - Price book
  Stores Auction House prices (from full scans and from anything you
  search for at the Auction House) and vendor prices (learned whenever
  you open a merchant).

  CoinwrightDB.prices[scope][itemID] = { m = lowest, p = market, q = quantity, t = time }
  CoinwrightDB.vendor[itemID]        = copper per item when bought from a vendor

  "market" is the average of the cheapest 15% of listings, so a single
  odd cheap auction does not mislead you.
]]

local _, ns = ...

local Prices = {}
ns.Prices = Prices

Prices.AH_CUT = 0.05 -- the Auction House keeps 5% of each sale

-- Each faction has its own Auction House.
function Prices.GetScope()
    local _, _, realm = ns.GetCharacterKey()
    local faction = UnitFactionGroup("player") or "Neutral"
    return realm .. "-" .. faction
end

local function Book()
    if not ns.db then return nil end
    local scope = Prices.GetScope()
    ns.db.prices[scope] = ns.db.prices[scope] or {}
    return ns.db.prices[scope]
end

-- Returns market price, lowest price, quantity listed and scan time.
function Prices.GetAuction(itemID)
    local book = Book()
    local e = book and itemID and book[itemID]
    if not e then return nil end
    return e.p, e.m, e.q, e.t
end

function Prices.GetVendorBuy(itemID)
    return ns.db and itemID and ns.db.vendor[itemID]
end

-- Cheapest way to get one of this item: Auction House or vendor.
-- Returns price, source ("ah" or "vendor").
function Prices.GetCost(itemID)
    local ah = Prices.GetAuction(itemID)
    local vendor = Prices.GetVendorBuy(itemID)
    if vendor and (not ah or vendor <= ah) then return vendor, "vendor" end
    if ah then return ah, "ah" end
end

-- What you would actually pocket selling one on the Auction House.
function Prices.GetSaleValue(itemID)
    local ah = Prices.GetAuction(itemID)
    if ah then return ah * (1 - Prices.AH_CUT), "ah" end
    local vendorSell = ns.Items.GetVendorSellPrice(itemID)
    if vendorSell then return vendorSell, "vendor" end
end

-- Builds one price entry from a list of { unit price, quantity } pairs.
function Prices.Summarize(listings)
    if #listings == 0 then return nil end
    table.sort(listings, function(a, b) return a[1] < b[1] end)
    local total = 0
    for _, l in ipairs(listings) do total = total + l[2] end
    local want = math.max(1, total * 0.15)
    local qty, sum = 0, 0
    for _, l in ipairs(listings) do
        local take = math.min(l[2], want - qty)
        sum = sum + l[1] * take
        qty = qty + take
        if qty >= want then break end
    end
    return { m = math.floor(listings[1][1]), p = math.floor(sum / qty + 0.5), q = total, t = time() }
end

-- Replaces the whole price book after a full scan.
function Prices.StoreScan(entries, auctions)
    local scope = Prices.GetScope()
    ns.db.prices[scope] = entries
    local count = 0
    for _ in pairs(entries) do count = count + 1 end
    ns.db.scans[scope] = { t = time(), items = count, auctions = auctions }
    ns.Fire("PRICES_UPDATED")
end

function Prices.StoreOne(itemID, entry)
    local book = Book()
    if book and itemID and entry then
        book[itemID] = entry
        ns.Fire("PRICES_UPDATED", itemID)
    end
end

function Prices.GetScanInfo()
    return ns.db and ns.db.scans[Prices.GetScope()]
end

---------------------------------------------------------------------------
-- Passive learning from normal Auction House searches
---------------------------------------------------------------------------
local AH = C_AuctionHouse

ns.RegisterEvent("COMMODITY_SEARCH_RESULTS_UPDATED", function(_, itemID)
    if not AH or not itemID or not AH.GetNumCommoditySearchResults then return end
    local listings = {}
    for i = 1, AH.GetNumCommoditySearchResults(itemID) or 0 do
        local r = AH.GetCommoditySearchResultInfo(itemID, i)
        if r and r.unitPrice and r.quantity then
            table.insert(listings, { r.unitPrice, r.quantity })
        end
    end
    Prices.StoreOne(itemID, Prices.Summarize(listings))
end)

ns.RegisterEvent("ITEM_SEARCH_RESULTS_UPDATED", function(_, itemKey)
    if not AH or type(itemKey) ~= "table" or not AH.GetNumItemSearchResults then return end
    local listings = {}
    for i = 1, AH.GetNumItemSearchResults(itemKey) or 0 do
        local r = AH.GetItemSearchResultInfo(itemKey, i)
        if r and r.buyoutAmount and r.quantity and r.quantity > 0 then
            table.insert(listings, { r.buyoutAmount / r.quantity, r.quantity })
        end
    end
    Prices.StoreOne(itemKey.itemID, Prices.Summarize(listings))
end)

---------------------------------------------------------------------------
-- Vendor prices, learned whenever a merchant window opens
---------------------------------------------------------------------------
local function ReadMerchantItem(i)
    if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
        local info = C_MerchantFrame.GetItemInfo(i)
        if info then
            return info.price, info.stackCount, info.numAvailable, info.hasExtendedCost
        end
    elseif GetMerchantItemInfo then
        local _, _, price, stack, available, _, _, extended = GetMerchantItemInfo(i)
        return price, stack, available, extended
    end
end

ns.RegisterEvent("MERCHANT_SHOW", function()
    if not ns.db or not GetMerchantNumItems or not GetMerchantItemID then return end
    for i = 1, GetMerchantNumItems() or 0 do
        local itemID = GetMerchantItemID(i)
        local price, stack, available, extended = ReadMerchantItem(i)
        -- only unlimited stock bought with plain gold
        if itemID and price and price > 0 and not extended and available == -1 then
            ns.db.vendor[itemID] = price / math.max(stack or 1, 1)
        end
    end
    ns.Fire("PRICES_UPDATED")
end)
