--[[
  Coinwright - Selling rules
  The numbers behind every "List it / Thin / Vendor / Disenchant / Keep"
  label, all adjustable on the Settings page.

  What you keep from a sale =
      expected sale price x (1 - Auction House cut)
    - deposit x expected number of times it expires first
  Expected sale price = the lower of the market price and the cheapest
  listing, minus a 1 copper undercut.
]]

local _, ns = ...

local Rules = {}
ns.Rules = Rules

Rules.DEFAULTS = {
    minMargin = 20,         -- List it: profit at least this % of material cost
    minProfit = 5000,       -- ...and at least this much copper per item (50s)
    vendorMultiple = 1.5,   -- ...and you keep at least this many times the vendor price
    thinMargin = 5,         -- Thin: profit between this % and minMargin
    maxExpires = 3,         -- Vendor it after this many of your auctions expire
    deMargin = 10,          -- Disenchant when it beats selling by this %
    batchGold = 5,          -- hide crafts whose batch earns less than this (gold, 0 = off)
    batchSize = 5,          -- how many you would craft and sell in one go
    postHours = 8,          -- auction length you usually pick: 2, 8 or 24
    undercut = 1,           -- copper below the cheapest listing
    deferMastercraft = true, -- let Mastercraft handle skill-up advice when installed
    showAllCrafts = false,  -- show crafts that are not worth it too
}

function Rules.Get(key)
    local r = ns.db and ns.db.settings.rules
    local v = r and r[key]
    if v == nil then v = Rules.DEFAULTS[key] end
    return v
end

function Rules.Set(key, value)
    ns.db.settings.rules[key] = value
    ns.Fire("RULES_CHANGED")
    ns.Fire("PRICES_UPDATED")
end

---------------------------------------------------------------------------
-- Auction House costs
---------------------------------------------------------------------------
local DEPOSIT_RATE = { [2] = 0.05, [8] = 0.20, [24] = 0.60 }

function Rules.IsNeutral()
    return ns.Prices.IsAtNeutralAuctionHouse and ns.Prices.IsAtNeutralAuctionHouse() and ns.Scanner.ahOpen
end

function Rules.Cut()
    return Rules.IsNeutral() and 0.15 or ns.Prices.AH_CUT
end

-- Deposit for posting one item (a share of its vendor price).
function Rules.Deposit(itemID)
    local vendor = ns.Items.GetVendorSellPrice(itemID) or 0
    local rate = DEPOSIT_RATE[Rules.Get("postHours")] or DEPOSIT_RATE[8]
    if Rules.IsNeutral() then rate = rate * 5 end
    return math.max(1, vendor * rate)
end

-- How many times a listing is likely to expire before it sells, from your
-- own sales history. With no history this is 1.
function Rules.ExpectedExpiries(itemID)
    local sold, expired = ns.Prices.GetSales(itemID)
    local chanceToExpire = (expired + 1) / (sold + expired + 2)
    return math.min(3, chanceToExpire / (1 - chanceToExpire))
end

function Rules.ExpectedSalePrice(itemID)
    local market, lowest = ns.Prices.GetAuction(itemID)
    if not market then return nil end
    local price = math.min(market, lowest or market) - Rules.Get("undercut")
    return math.max(1, price)
end

-- What you actually pocket per item. Returns copper, source ("ah"/"vendor").
function Rules.NetSale(itemID)
    local price = Rules.ExpectedSalePrice(itemID)
    if price then
        local keep = price * (1 - Rules.Cut()) - Rules.Deposit(itemID) * Rules.ExpectedExpiries(itemID)
        return math.max(0, keep), "ah"
    end
    local vendor = ns.Items.GetVendorSellPrice(itemID)
    if vendor then return vendor, "vendor" end
end

-- true = sells, false = does not (expired too often), nil = not sure yet
-- (seen in fewer than two scans).
function Rules.Sells(itemID)
    local _, expired = ns.Prices.GetSales(itemID)
    if expired >= Rules.Get("maxExpires") then return false end
    if ns.Prices.TimesSeen(itemID) >= 2 then return true end
    return nil
end

---------------------------------------------------------------------------
-- Mastercraft (another addon with its own levelling guides)
---------------------------------------------------------------------------
local mastercraft
function Rules.MastercraftLoaded()
    if mastercraft ~= nil then return mastercraft end
    mastercraft = false
    local A = C_AddOns
    if A and A.GetNumAddOns and A.GetAddOnInfo and A.IsAddOnLoaded then
        for i = 1, A.GetNumAddOns() do
            local name, title = A.GetAddOnInfo(i)
            local text = ((name or "") .. " " .. (title or "")):lower()
            if text:find("mastercraft", 1, true) and A.IsAddOnLoaded(name) then
                mastercraft = true
                break
            end
        end
    end
    return mastercraft
end

-- Should Coinwright give its own skill-up advice?
function Rules.GiveSkillAdvice()
    return not (Rules.Get("deferMastercraft") and Rules.MastercraftLoaded())
end

---------------------------------------------------------------------------
-- Labels
---------------------------------------------------------------------------
Rules.LABELS = {
    list       = { text = "CRAFT & LIST IT!", color = "0f8a00", star = true },
    sell       = { text = "LIST IT!",        color = "0f8a00", star = true },
    craft      = { text = "Use for crafting", color = "1a4f8a" },
    hold       = { text = "Keep for now",    color = "1a4f8a" },
    thin       = { text = "Thin",            color = "9a6a00" },
    skip       = { text = "Not worth it",    color = "7a6a55" },
    vendor     = { text = "Vendor it",       color = "6b3a14" },
    disenchant = { text = "Disenchant",      color = "6a2a9a" },
    keep       = { text = "Keep (skill-up)", color = "1a4f8a" },
    -- "Perfect" labels: list (crafts) and sell (items) pass every rule
    skill      = { text = "Craft for skill", color = "1a4f8a" },
    unknown    = { text = "No price yet",    color = "7a6a55" },
}

function Rules.Badge(label)
    local l = Rules.LABELS[label] or Rules.LABELS.unknown
    local text = "|cff" .. l.color .. l.text .. "|r"
    if l.star then
        local star = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_1:12|t"
        text = star .. " " .. text .. " " .. star
    end
    return text
end
