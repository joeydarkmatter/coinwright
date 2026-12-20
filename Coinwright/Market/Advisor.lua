--[[
  Coinwright - The Advisor
  Turns prices, recipes and the selling rules into plain answers:
    * Crafts:  List it / Thin / Not worth it, plus Craft for skill
    * Items:   Keep (skill-up) / Craft it / Disenchant / List it / Vendor it
]]

local _, ns = ...
local Prices = ns.Prices
local Rules = ns.Rules

local Advisor = {}
ns.Advisor = Advisor

local cache = {}
local function ClearCache() cache = {} end
ns.On("PRICES_UPDATED", ClearCache)
ns.On("RECIPES_UPDATED", ClearCache)
ns.On("RULES_CHANGED", ClearCache)
ns.RegisterEvent("BAG_UPDATE_DELAYED", ClearCache) -- tools you carry change what to keep
Advisor.ClearCache = ClearCache

local function Money(c) return ns.FormatMoney(math.floor((c or 0) + 0.5)) end

---------------------------------------------------------------------------
-- Crafts
---------------------------------------------------------------------------

-- Full breakdown of one recipe:
-- { cost, value, valueEach, profit, profitEach, margin, missing, listed,
--   valueSource, label, reason, skill = { perPoint } }
function Advisor.EvaluateRecipe(recipe)
    local r = { cost = 0, missing = {} }
    for itemID, count in pairs(recipe.r or {}) do
        local price = Prices.GetCost(itemID)
        if price then
            r.cost = r.cost + price * count
        else
            table.insert(r.missing, itemID)
        end
    end
    local qty = recipe.q or 1
    local each, source = Rules.NetSale(recipe.o)
    if each then
        r.valueEach, r.valueSource = each, source
        r.value = each * qty
        if #r.missing == 0 then
            r.profit = r.value - r.cost
            r.profitEach = r.profit / qty
            r.margin = r.cost > 0 and (r.profit / r.cost * 100) or 100
        end
    end
    r.listed = select(3, Prices.GetAuction(recipe.o))
    Advisor.ClassifyCraft(recipe, r)
    return r
end

-- Applies rules 1-3 and 6 to an evaluated recipe.
function Advisor.ClassifyCraft(recipe, r)
    if not r.profit then
        r.label = "unknown"
        r.reason = #r.missing > 0 and ("No price for " .. ns.Items.GetName(r.missing[1]) .. " yet.") or "No price for what it makes yet."
    else
        local vendor = ns.Items.GetVendorSellPrice(recipe.o) or 0
        local beatsVendor = r.valueEach >= vendor * Rules.Get("vendorMultiple")
        local sells = Rules.Sells(recipe.o)
        local bigEnough = r.profitEach >= Rules.Get("minProfit")
        if r.valueSource == "vendor" then
            r.label = r.profit > 0 and "vendor" or "skip"
            r.reason = "Only sells to a vendor."
        elseif r.margin >= Rules.Get("minMargin") and bigEnough and beatsVendor and sells then
            r.label = "list"
            r.reason = string.format("Perfect! %d%% margin, %s profit each, and it sells steadily.", math.floor(r.margin), Money(r.profitEach))
        elseif r.profit > 0 and r.margin >= Rules.Get("thinMargin") then
            r.label = "thin"
            if sells == false then
                r.reason = "Your listings keep expiring."
            elseif r.margin < Rules.Get("minMargin") then
                r.reason = string.format("Only %d%% margin: one undercut wipes it out.", math.floor(r.margin))
            elseif not bigEnough then
                r.reason = string.format("Only %s profit each.", Money(r.profitEach))
            elseif not beatsVendor then
                r.reason = "Barely beats the vendor price."
            else
                r.reason = "Seen in only one scan so far; scan again later to confirm it sells."
            end
        else
            r.label = "skip"
            r.reason = r.profit > 0 and string.format("Only %d%% margin.", math.floor(r.margin)) or "Loses gold."
        end
    end

    -- Rule 6: crafts that can still give a skill point (orange = 0, yellow = 1)
    if recipe.d and recipe.d <= 1 and Rules.GiveSkillAdvice() and #r.missing == 0 then
        local back = r.value or ((ns.Items.GetVendorSellPrice(recipe.o) or 0) * (recipe.q or 1))
        local chance = recipe.d == 0 and 1 or 0.5
        r.skill = { perPoint = math.max(0, r.cost - back) / chance, chance = chance }
    end

    r.batchProfit = (r.profit or 0) * Rules.Get("batchSize")
    local batchGold = Rules.Get("batchGold")
    r.hidden = (r.label ~= "list" and r.label ~= "thin")
        or (batchGold > 0 and r.batchProfit < batchGold * 10000)
    return r
end

-- Your current character's recipes with their numbers, best first.
-- includeHidden: also return crafts the rules say are not worth it.
function Advisor.RankRecipes(skillLine, includeHidden)
    local list, hidden = {}, 0
    for _, entry in ipairs(ns.Recipes.All(ns.currentKey)) do
        if not skillLine or entry.skillLine == skillLine then
            entry.eval = Advisor.EvaluateRecipe(entry.recipe)
            if includeHidden or not entry.eval.hidden then
                table.insert(list, entry)
            else
                hidden = hidden + 1
            end
        end
    end
    table.sort(list, function(a, b)
        local pa, pb = a.eval.profit, b.eval.profit
        if pa and pb then return pa > pb end
        if pa or pb then return pa ~= nil end
        return (a.recipe.n or "") < (b.recipe.n or "")
    end)
    return list, hidden
end

---------------------------------------------------------------------------
-- Skill-up shopping list (rule 6): materials for the three cheapest
-- skill-up recipes of each profession, on every character.
---------------------------------------------------------------------------
function Advisor.SkillUpNeeds()
    if cache.skillNeeds then return cache.skillNeeds end
    local needs = {}
    if Rules.GiveSkillAdvice() and ns.db then
        for _, rec in pairs(ns.db.characters) do
            for _, book in pairs(rec.recipes or {}) do
                local options = {}
                for _, recipe in pairs(book) do
                    if recipe.d and recipe.d <= 1 then
                        local eval = Advisor.EvaluateRecipe(recipe)
                        local perPoint = eval.skill and eval.skill.perPoint or math.huge
                        table.insert(options, { recipe = recipe, perPoint = perPoint })
                    end
                end
                table.sort(options, function(a, b) return a.perPoint < b.perPoint end)
                for i = 1, math.min(3, #options) do
                    for itemID in pairs(options[i].recipe.r or {}) do
                        needs[itemID] = needs[itemID] or { name = options[i].recipe.n, crafter = rec.name }
                    end
                end
            end
        end
    end
    cache.skillNeeds = needs
    return needs
end

---------------------------------------------------------------------------
-- Disenchanting (rule 5)
---------------------------------------------------------------------------
local function FindEnchanter()
    if not ns.db then return nil end
    local current = ns.Character.GetCurrent()
    local function Has(rec)
        for _, prof in ipairs(rec and rec.professions or {}) do
            if prof.key == "Enchanting" then return true end
        end
    end
    if Has(current) then return current, ns.currentKey end
    for key, rec in pairs(ns.db.characters) do
        if Has(rec) then return rec, key end
    end
end

-- Expected value of disenchanting one of this item.
-- Returns value, enchanter record, enchanter key.
function Advisor.DisenchantValue(itemID)
    local enchanter, enchanterKey = FindEnchanter()
    if not enchanter then return nil end
    local GetInfo = (C_Item and C_Item.GetItemInfo) or _G.GetItemInfo
    if not GetInfo then return nil end
    local _, _, quality, itemLevel, _, _, _, _, _, _, _, classID = GetInfo(itemID)
    if classID ~= 2 and classID ~= 4 then return nil end -- weapons and armour only
    local outcomes = ns.DisenchantData.GetOutcomes(quality, itemLevel, classID == 2)
    if not outcomes then return nil end
    local value, priced = 0, false
    for _, o in ipairs(outcomes) do
        local each = Rules.NetSale(o[1])
        if each then
            value = value + o[2] * o[3] * each
            priced = true
        end
    end
    if priced then return value, enchanter, enchanterKey end
end

---------------------------------------------------------------------------
-- Best use of a material (craft vs sell raw), across all your characters
---------------------------------------------------------------------------
function Advisor.BestCraftUse(itemID)
    local best
    for _, entry in ipairs(ns.Recipes.All()) do
        local recipe = entry.recipe
        local need = recipe.r and recipe.r[itemID]
        if need then
            local eval = Advisor.EvaluateRecipe(recipe)
            local onlyThisMissing = #eval.missing == 1 and eval.missing[1] == itemID
            if eval.value and eval.valueSource == "ah" and (#eval.missing == 0 or onlyThisMissing) then
                local ownCost = onlyThisMissing and 0 or (Prices.GetCost(itemID) or 0) * need
                local perUnit = (eval.value - (eval.cost - ownCost)) / need
                if not best or perUnit > best.perUnit then
                    best = { name = recipe.n, crafter = entry.char.name, key = entry.key, perUnit = perUnit, recipe = recipe }
                end
            end
        end
    end
    return best
end

---------------------------------------------------------------------------
-- One verdict per item in your bags (or on a tooltip)
-- Returns { label, reason, each = best value per item, raw, vendor, best, de }
---------------------------------------------------------------------------
-- Profession tools (Mining Pick, Skinning Knife...): Joey's rule. Offer one
-- for sale only when you carry more than one for a profession you have, and
-- then only the worst of them (it still has to pass every other rule).
-- Returns a reason to keep it, or nil.
function Advisor.ToolKeep(itemID)
    local tools = ns.Guide and ns.Guide.TOOLS
    if not tools then return nil end
    local rec = ns.Character.GetCurrent() or {}
    local count = C_Item and C_Item.GetItemCount or GetItemCount
    local function Level(id)
        local info = C_Item and C_Item.GetItemInfo or GetItemInfo
        local ok, _, _, _, ilvl = pcall(info, id)
        return ok and ilvl or 0
    end
    for prof, t in pairs(tools) do
        local isTool = false
        for _, id in ipairs(t.ids) do if id == itemID then isTool = true end end
        local hasProf = false
        for _, p in ipairs(rec.professions or {}) do if p.name == prof then hasProf = true end end
        if isTool and hasProf then
            local owned, total, worst = {}, 0, nil
            for _, id in ipairs(t.ids) do
                local ok, n = pcall(count, id, false)
                n = ok and type(n) == "number" and n or 0
                if n > 0 then
                    owned[#owned + 1] = id
                    total = total + n
                    if not worst or Level(id) < Level(worst) then worst = id end
                end
            end
            if total <= 1 then
                return string.format("Keep it: it's your only %s, and %s needs it.", t.name, prof)
            elseif itemID ~= worst then
                return string.format("Keep it: it's your better %s. Sell the worse one if you want.", t.name)
            end
        end
    end
    return nil
end

function Advisor.ClassifyItem(itemID)
    local cached = cache[itemID]
    if cached then return cached end
    local keepTool = Advisor.ToolKeep(itemID)
    if keepTool then
        local a = { label = "keep", reason = keepTool, each = ns.Items.GetVendorSellPrice(itemID) or 0, tool = true }
        cache[itemID] = a
        return a
    end

    local a = {}
    a.raw = select(1, Prices.GetAuction(itemID)) and Rules.NetSale(itemID) or nil
    a.vendor = ns.Items.GetVendorSellPrice(itemID)
    a.best = Advisor.BestCraftUse(itemID)
    local enchanterKey
    a.de, a.enchanter, enchanterKey = Advisor.DisenchantValue(itemID)
    local need = Advisor.SkillUpNeeds()[itemID]

    local sellValue = math.max(a.raw or 0, a.vendor or 0)
    local craftWins = a.best and a.best.perUnit > 0
        and a.best.perUnit >= sellValue * (1 + Rules.Get("minMargin") / 100)
    local deWins = a.de and a.de >= sellValue * (1 + Rules.Get("deMargin") / 100)
    local sells = Rules.Sells(itemID)
    local beatsVendor = a.raw and a.raw >= (a.vendor or 0) * Rules.Get("vendorMultiple")
    local craftCost = a.raw and Advisor.CraftCostEach(itemID)
    local marginOk = not craftCost or craftCost <= 0
        or (a.raw - craftCost) / craftCost * 100 >= Rules.Get("minMargin")
    -- "List it" only when every rule passes
    local perfect = beatsVendor and sells == true and marginOk

    if craftWins then
        a.label = "craft"
        local where = a.best.key ~= ns.currentKey and (" on " .. a.best.crafter) or ""
        a.reason = string.format("Use it to craft %s%s: worth %s each that way, instead of %s sold as is.", a.best.name, where, Money(a.best.perUnit), Money(sellValue))
        a.each = a.best.perUnit
    elseif need then
        a.label = "keep"
        a.reason = string.format("Keep it: %s needs it to gain skill crafting %s.", need.crafter, need.name)
        a.each = sellValue
    elseif deWins then
        a.label = "disenchant"
        local who = enchanterKey ~= ns.currentKey and a.enchanter.name
        a.reason = who and string.format("Send to %s to disenchant: about %s in materials.", who, Money(a.de))
            or string.format("Disenchant it: about %s in materials.", Money(a.de))
        a.each = a.de
    elseif perfect then
        a.label = "sell"
        local ratio = (a.vendor and a.vendor > 0) and a.raw / a.vendor
        local times = ratio and (ratio >= 10 and ", far more than a vendor pays" or string.format(", %.1fx what a vendor pays", ratio)) or ""
        a.reason = string.format("Perfect! Passes every rule: you keep %s each after fees%s, and it sells steadily.", Money(a.raw), times)
        a.each = a.raw
    elseif beatsVendor and sells == nil then
        a.label = "hold"
        a.reason = "Keep it for now: it has only shown up in one scan. Scan again in 15 minutes or more to see if it really sells."
        a.each = a.raw
    elseif beatsVendor and sells ~= false and not marginOk then
        a.label = "hold"
        a.reason = string.format("Keep it for now: today's price (%s after fees) is under what it cost to make plus your %d%% margin. Check again after your next scan.",
            Money(a.raw), Rules.Get("minMargin"))
        a.each = a.raw
    elseif a.vendor then
        a.label = "vendor"
        if sells == false then
            a.reason = "Your auctions of this keep expiring. Sell it to a vendor."
        elseif a.raw then
            a.reason = string.format("Not worth the Auction House: you would keep %s vs %s from a vendor.", Money(a.raw), Money(a.vendor))
        else
            a.reason = string.format("A vendor pays %s each.", Money(a.vendor))
        end
        a.each = a.vendor
    else
        a.label = "unknown"
        a.reason = "No price yet. Scan the Auction House."
        a.each = 0
    end
    cache[itemID] = a
    return a
end

-- Items in your bags worth talking about, sorted by total value.
function Advisor.ReviewBags()
    local list = {}
    local used = {}
    for _, entry in ipairs(ns.Recipes.All()) do
        for itemID in pairs(entry.recipe.r or {}) do used[itemID] = true end
    end
    local GetQuality = C_Item and C_Item.GetItemQualityByID
    for itemID, count in pairs(ns.Items.ReadBags()) do
        local quality = GetQuality and GetQuality(itemID)
        if quality ~= 0 and (used[itemID] or ns.Items.IsTradeGood(itemID) or Prices.GetAuction(itemID)
            or (quality and quality >= 2 and Advisor.DisenchantValue(itemID))) then
            local a = Advisor.ClassifyItem(itemID)
            table.insert(list, { itemID = itemID, count = count, advice = a, total = (a.each or 0) * count })
        end
    end
    -- list-ready items first, then by value
    local order = { sell = 1, craft = 2, disenchant = 3, keep = 4, hold = 5, vendor = 6, unknown = 7 }
    table.sort(list, function(a, b)
        local oa, ob = order[a.advice.label] or 9, order[b.advice.label] or 9
        if oa ~= ob then return oa < ob end
        return a.total > b.total
    end)
    return list
end

---------------------------------------------------------------------------
-- Lowest price that still passes the "List it" rules
---------------------------------------------------------------------------

-- What one of this item costs you to craft (cheapest of your recipes), or nil.
function Advisor.CraftCostEach(itemID)
    local best
    for _, entry in ipairs(ns.Recipes.All(ns.currentKey)) do
        if entry.recipe.o == itemID then
            local eval = Advisor.EvaluateRecipe(entry.recipe)
            if #eval.missing == 0 then
                local each = eval.cost / (entry.recipe.q or 1)
                if not best or each < best then best = each end
            end
        end
    end
    return best
end

-- The lowest listing price (per item) worth posting for something you
-- already have: below it a vendor pays nearly as much (the 1.5x vendor
-- rule, after cut and deposit). What it cost to craft is already spent,
-- so it does not raise this floor; it only decides whether to craft more.
-- Returns floor (or nil), craft cost each (or nil).
function Advisor.FloorPrice(itemID)
    local vendor = ns.Items.GetVendorSellPrice(itemID) or 0
    local cost = Advisor.CraftCostEach(itemID)
    local need = vendor * Rules.Get("vendorMultiple")
    if need <= 0 then return nil, cost end
    local fees = Rules.Deposit(itemID) * Rules.ExpectedExpiries(itemID)
    return math.ceil((need + fees) / (1 - Rules.Cut())), cost
end

---------------------------------------------------------------------------
-- Formatting
---------------------------------------------------------------------------
function Advisor.FormatProfit(copper)
    if not copper then return "|cff8a7a60unknown|r" end
    local text = ns.FormatMoney(math.abs(math.floor(copper + 0.5)))
    if copper >= 0 then
        return "|cff1f6b12+" .. text .. "|r"
    end
    return "|cff8c1a10-" .. text .. "|r"
end

function Advisor.Age(stamp)
    if not stamp then return "never" end
    local diff = time() - stamp
    if diff < 120 then return "just now" end
    if diff < 7200 then return string.format("%d min ago", math.floor(diff / 60)) end
    if diff < 172800 then return string.format("%d hours ago", math.floor(diff / 3600)) end
    return string.format("%d days ago", math.floor(diff / 86400))
end
