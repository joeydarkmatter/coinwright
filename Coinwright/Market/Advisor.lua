--[[
  Coinwright - The Advisor
  Turns prices and recipes into plain answers:
    * What does a craft cost, what does it sell for, what is the profit?
    * For a material: is it worth more sold raw, or crafted into something?
]]

local _, ns = ...
local Prices = ns.Prices

local Advisor = {}
ns.Advisor = Advisor

-- Crafting must beat selling raw by this much to be recommended,
-- because crafting takes time and the market can move.
Advisor.MARGIN = 0.10

-- Full breakdown of one recipe.
-- Returns { cost, value, profit, missing = {itemIDs}, listed, valueSource }
function Advisor.EvaluateRecipe(recipe)
    local result = { cost = 0, missing = {} }
    for itemID, count in pairs(recipe.r or {}) do
        local price = Prices.GetCost(itemID)
        if price then
            result.cost = result.cost + price * count
        else
            table.insert(result.missing, itemID)
        end
    end
    local value, source = Prices.GetSaleValue(recipe.o)
    if value then
        result.value = value * (recipe.q or 1)
        result.valueSource = source
        if #result.missing == 0 then
            result.profit = result.value - result.cost
        end
    end
    result.listed = select(3, Prices.GetAuction(recipe.o))
    return result
end

-- Best way to use one unit of a material, checking every recipe known by
-- any of your characters. Returns:
--   { raw = sale value raw, best = { name, crafter, perUnit, recipe }, verdict = "craft" | "sell" | "unknown" }
-- perUnit is what each unit of this material earns when crafted, after
-- paying for the other materials.
function Advisor.BestUse(itemID)
    local answer = { raw = Prices.GetSaleValue(itemID) }
    local best
    for _, entry in ipairs(ns.Recipes.All()) do
        local recipe = entry.recipe
        local need = recipe.r and recipe.r[itemID]
        if need then
            local eval = Advisor.EvaluateRecipe(recipe)
            if eval.profit or (eval.value and #eval.missing == 1 and eval.missing[1] == itemID) then
                local ownCost = (Prices.GetCost(itemID) or 0) * need
                local others = eval.cost - (eval.missing[1] == itemID and 0 or ownCost)
                local perUnit = (eval.value - others) / need
                if not best or perUnit > best.perUnit then
                    best = { name = recipe.n, crafter = entry.char.name, key = entry.key, perUnit = perUnit, recipe = recipe }
                end
            end
        end
    end
    answer.best = best
    if best and (not answer.raw or best.perUnit > answer.raw * (1 + Advisor.MARGIN)) and best.perUnit > 0 then
        answer.verdict = "craft"
    elseif answer.raw then
        answer.verdict = "sell"
    else
        answer.verdict = "unknown"
    end
    return answer
end

-- Your current character's recipes with their numbers, best profit first.
function Advisor.RankRecipes(skillLine)
    local list = {}
    local key = ns.currentKey
    for _, entry in ipairs(ns.Recipes.All(key)) do
        if not skillLine or entry.skillLine == skillLine then
            entry.eval = Advisor.EvaluateRecipe(entry.recipe)
            table.insert(list, entry)
        end
    end
    table.sort(list, function(a, b)
        local pa, pb = a.eval.profit, b.eval.profit
        if pa and pb then return pa > pb end
        if pa or pb then return pa ~= nil end
        return (a.recipe.n or "") < (b.recipe.n or "")
    end)
    return list
end

-- Materials in your bags worth talking about: things with a price or a use.
-- List of { itemID, count, use = BestUse(...) } sorted by total value.
function Advisor.ReviewBags()
    local list = {}
    local used = {}
    for _, entry in ipairs(ns.Recipes.All()) do
        for itemID in pairs(entry.recipe.r or {}) do used[itemID] = true end
    end
    for itemID, count in pairs(ns.Items.ReadBags()) do
        if used[itemID] or (ns.Items.IsTradeGood(itemID) and Prices.GetAuction(itemID)) then
            local use = Advisor.BestUse(itemID)
            local each = math.max(use.raw or 0, use.best and use.best.perUnit or 0)
            table.insert(list, { itemID = itemID, count = count, use = use, total = each * count })
        end
    end
    table.sort(list, function(a, b) return a.total > b.total end)
    return list
end

-- Short coloured money text with a sign, e.g. "+1g 20s" in green.
function Advisor.FormatProfit(copper)
    if not copper then return "|cff8a7a60unknown|r" end
    local text = ns.FormatMoney(math.abs(math.floor(copper + 0.5)))
    if copper >= 0 then
        return "|cff1f6b12+" .. text .. "|r"
    end
    return "|cff8c1a10-" .. text .. "|r"
end

-- How old a timestamp is, in words.
function Advisor.Age(stamp)
    if not stamp then return "never" end
    local diff = time() - stamp
    if diff < 120 then return "just now" end
    if diff < 7200 then return string.format("%d min ago", math.floor(diff / 60)) end
    if diff < 172800 then return string.format("%d hours ago", math.floor(diff / 3600)) end
    return string.format("%d days ago", math.floor(diff / 86400))
end
