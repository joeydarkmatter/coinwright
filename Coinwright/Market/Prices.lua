--[[
  Coinwright - Price book
  Stores Auction House prices (from full scans and from anything you
  search for at the Auction House) and vendor prices (learned whenever
  you open a merchant).

  CoinwrightDB.prices[scope][itemID] = { m = lowest, p = market, q = quantity, t = time,
                                         n = scans it has been seen in, h = recent history }
  CoinwrightDB.vendor[itemID]        = copper per item when bought from a vendor
  CoinwrightDB.sales[itemID]         = { s = times sold, e = times expired } (your own auctions)

  "market" is the median price of the cheapest 25% of items listed, so a
  single odd cheap auction, or a few silly expensive ones, do not mislead
  you. "lowest" ignores tiny bait listings far below that market price.
]]

local _, ns = ...

local Prices = {}
ns.Prices = Prices

Prices.AH_CUT = 0.05 -- the Auction House keeps 5% of each sale
Prices.HISTORY = 5   -- scans remembered per item

-- Each faction has its own Auction House. The neutral goblin houses
-- (Gadgetzan, Booty Bay, Everlook) share one, kept separately.
function Prices.GetScope(neutral)
    local _, _, realm = ns.GetCharacterKey()
    local faction = neutral and "Neutral" or UnitFactionGroup("player") or "Neutral"
    return realm .. "-" .. faction
end

local NEUTRAL_TOWNS = { ["Gadgetzan"] = true, ["Booty Bay"] = true, ["Everlook"] = true }
function Prices.IsAtNeutralAuctionHouse()
    local zone = GetSubZoneText and GetSubZoneText() or ""
    local mini = GetMinimapZoneText and GetMinimapZoneText() or ""
    return NEUTRAL_TOWNS[zone] or NEUTRAL_TOWNS[mini] or false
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

    -- market: the price of the item halfway through the cheapest 25%
    local window = math.max(1, total * 0.25)
    local target, seen, market = window / 2, 0, listings[1][1]
    for _, l in ipairs(listings) do
        seen = seen + l[2]
        if seen >= target then
            market = l[1]
            break
        end
    end

    -- lowest: skip listings under 60% of market that hold less than 5%
    -- of the supply (one-off bait or mistakes)
    local lowest, skipped = listings[1][1], 0
    for _, l in ipairs(listings) do
        if l[1] >= market * 0.6 or skipped + l[2] > total * 0.05 then
            lowest = l[1]
            break
        end
        skipped = skipped + l[2]
    end
    return { m = math.floor(lowest), p = math.floor(market + 0.5), q = total, t = time() }
end

-- Carries the old entry's history into a new one.
local function Merge(old, new, countAsNewScan)
    if not old then
        new.n, new.h = 1, {}
        return new
    end
    new.n = (old.n or 1) + (countAsNewScan and 1 or 0)
    new.h = { { t = old.t, p = old.p, q = old.q } }
    for i = 1, math.min(#(old.h or {}), Prices.HISTORY - 1) do
        table.insert(new.h, old.h[i])
    end
    return new
end

-- Updates the price book after a full scan. Items not seen this time
-- keep their old (now ageing) price.
function Prices.StoreScan(entries, auctions, scope)
    scope = scope or Prices.GetScope()
    local book = ns.db.prices[scope] or {}
    ns.db.prices[scope] = book
    local count = 0
    for itemID, entry in pairs(entries) do
        book[itemID] = Merge(book[itemID], entry, true)
        count = count + 1
    end
    ns.db.scans[scope] = { t = time(), items = count, auctions = auctions }
    ns.Fire("PRICES_UPDATED")
end

function Prices.StoreOne(itemID, entry)
    local scope = Prices.GetScope(Prices.IsAtNeutralAuctionHouse())
    if not ns.db then return end
    ns.db.prices[scope] = ns.db.prices[scope] or {}
    local book = ns.db.prices[scope]
    if book and itemID and entry then
        local old = book[itemID]
        -- a search more than an hour after the last sighting counts as a new sighting
        book[itemID] = Merge(old, entry, old and old.t and (time() - old.t) > 3600)
        ns.Fire("PRICES_UPDATED", itemID)
    end
end

-- How many separate scans or searches have seen this item listed.
function Prices.TimesSeen(itemID)
    local book = Book()
    local e = book and itemID and book[itemID]
    return e and (e.n or 1) or 0
end

---------------------------------------------------------------------------
-- Your own auctions: count sales and expiries from the system messages
---------------------------------------------------------------------------
local function ToPattern(format)
    if not format then return nil end
    local pattern = format:gsub("([%%%(%)%.%+%-%*%?%[%]%^%$])", "%%%1")
    pattern = pattern:gsub("%%%%s", "(.+)"):gsub("%%%%d", "(%%d+)")
    return "^" .. pattern .. "$"
end

local function ItemIDFromName(name)
    if not name then return nil end
    local link = name:match("|H(item:[^|]+)|h")
    if link then return tonumber(link:match("item:(%d+)")) end
    local GetInstant = (C_Item and C_Item.GetItemInfoInstant) or _G.GetItemInfoInstant
    return GetInstant and GetInstant(name)
end

function Prices.GetSales(itemID)
    local r = ns.db and itemID and ns.db.sales[itemID]
    return r and r.s or 0, r and r.e or 0
end

local function Count(itemID, field)
    if not itemID or not ns.db then return end
    local r = ns.db.sales[itemID] or { s = 0, e = 0 }
    r[field] = (r[field] or 0) + 1
    if field == "s" then r.e = 0 end -- a sale shows it moves again
    ns.db.sales[itemID] = r
    ns.Fire("PRICES_UPDATED", itemID)
    ns.Fire("AUCTION_RESULT", field == "s" and "sold" or "expired", itemID)
end

ns.RegisterEvent("CHAT_MSG_SYSTEM", function(_, message)
    if type(message) ~= "string" then return end
    local expired = ToPattern(_G.ERR_AUCTION_EXPIRED_S)
    local sold = ToPattern(_G.ERR_AUCTION_SOLD_S)
    local name = expired and message:match(expired)
    if name then return Count(ItemIDFromName(name), "e") end
    name = sold and message:match(sold)
    if name then return Count(ItemIDFromName(name), "s") end
end)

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
