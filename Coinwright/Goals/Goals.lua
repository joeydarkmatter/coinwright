--[[
  Coinwright - Chapter III: Gold goals
  What each character is saving for (riding, epic mount, respecs, or
  your own goals), how close the gold in your purse and your alts'
  purses gets you, and the quickest way to earn the rest.

  Saved per character in CoinwrightDB.goals["Name-Realm"]:
    { custom = { {id, name, cost, level} }, done = {id=true},
      hidden = {id=true}, main = id, told = {id = "half"|"reached"} }
]]

local _, ns = ...

local Goals = {}
ns.Goals = Goals

local Data = ns.GoalData

local function State(key)
    key = key or ns.currentKey or ns.GetCharacterKey()
    ns.db.goals = ns.db.goals or {}
    local s = ns.db.goals[key]
    if not s then
        s = {}
        ns.db.goals[key] = s
    end
    s.custom = s.custom or {}
    s.done = s.done or {}
    s.hidden = s.hidden or {}
    s.told = s.told or {}
    return s
end
Goals.State = State

---------------------------------------------------------------------------
-- Discounts and what you already know
---------------------------------------------------------------------------

-- Your standing with your race's home city, or nil if unknown.
local function HomeStanding(rec)
    local id = Data.homeFaction[(rec and (rec.raceFile or rec.race)) or ""]
    if not id then return nil end
    if C_Reputation and C_Reputation.GetFactionDataByID then
        local ok, info = pcall(C_Reputation.GetFactionDataByID, id)
        if ok and type(info) == "table" then return info.reaction end
    end
    if GetFactionInfoByID then
        local ok, _, _, standing = pcall(GetFactionInfoByID, id)
        if ok then return standing end
    end
end

function Goals.IsHonored()
    local standing = HomeStanding(ns.Character.GetCurrent())
    return standing and ns.IsReadable(standing) and standing >= Data.HONORED or false
end

local function Knows(spells)
    for _, id in ipairs(spells or {}) do
        local known = false
        if IsPlayerSpell then
            local ok, v = pcall(IsPlayerSpell, id)
            known = ok and v
        end
        if not known and IsSpellKnown then
            local ok, v = pcall(IsSpellKnown, id)
            known = ok and v
        end
        if known then return true end
    end
    return false
end

---------------------------------------------------------------------------
-- The goal list
---------------------------------------------------------------------------

-- Every goal for the current character, built-ins first (by level),
-- then your own. Each: { id, name, cost, baseCost, level, note, custom,
-- done, hidden, main }.
function Goals.GetAll(includeHidden)
    local s = State()
    local honored = Goals.IsHonored()
    local list = {}
    for _, m in ipairs(Data.milestones) do
        local done = s.done[m.id] or Knows(m.spells)
        local cost = m.cost
        if honored and m.discount ~= false then cost = math.floor(cost * Data.HONORED_DISCOUNT) end
        list[#list + 1] = { id = m.id, name = m.name, cost = cost, baseCost = m.cost, level = m.level,
            note = m.note, done = done, hidden = s.hidden[m.id], discounted = cost < m.cost }
    end
    for _, c in ipairs(s.custom) do
        list[#list + 1] = { id = c.id, name = c.name, cost = c.cost, baseCost = c.cost, level = c.level or 1,
            note = "Your own goal.", custom = true, done = s.done[c.id], hidden = false }
    end
    local out = {}
    for _, g in ipairs(list) do
        g.main = s.main == g.id
        if includeHidden or not g.hidden then out[#out + 1] = g end
    end
    return out
end

function Goals.Find(id)
    for _, g in ipairs(Goals.GetAll(true)) do
        if g.id == id then return g end
    end
end

-- The goal Coinwright works towards: the one you starred, otherwise the
-- first one not done yet that your level allows (or the next one coming).
function Goals.GetMain()
    local s = State()
    local list = Goals.GetAll()
    for _, g in ipairs(list) do
        if g.id == s.main and not g.done then return g end
    end
    local level = (ns.Character.GetCurrent() or {}).level or 1
    local soonest
    for _, g in ipairs(list) do
        if not g.done then
            if g.level <= level then return g end
            soonest = soonest or g
        end
    end
    return soonest
end

function Goals.Add(name, gold, level)
    name = (name or ""):gsub("^%s+", ""):gsub("%s+$", "")
    gold = tonumber(gold)
    if name == "" or not gold or gold <= 0 then return nil end
    local s = State()
    s.nextId = (s.nextId or 0) + 1
    local goal = { id = "custom" .. s.nextId, name = name:sub(1, 40), cost = math.floor(gold * 10000), level = level or 1 }
    table.insert(s.custom, goal)
    ns.Fire("GOALS_CHANGED")
    ns.Dwarf.Print("goalAdded")
    return goal
end

function Goals.Remove(id)
    local s = State()
    for i, c in ipairs(s.custom) do
        if c.id == id then
            table.remove(s.custom, i)
            s.done[id], s.told[id] = nil, nil
            if s.main == id then s.main = nil end
            ns.Fire("GOALS_CHANGED")
            return true
        end
    end
    s.hidden[id] = true -- built-ins are hidden, not deleted
    if s.main == id then s.main = nil end
    ns.Fire("GOALS_CHANGED")
    return true
end

function Goals.ShowHidden()
    State().hidden = {}
    ns.Fire("GOALS_CHANGED")
end

function Goals.SetDone(id, done)
    local s = State()
    s.done[id] = done and true or nil
    if done then
        if s.main == id then s.main = nil end
        ns.Dwarf.Print("goalDone")
    end
    ns.Fire("GOALS_CHANGED")
end

function Goals.SetMain(id)
    local s = State()
    s.main = (s.main ~= id) and id or nil
    ns.Fire("GOALS_CHANGED")
end

---------------------------------------------------------------------------
-- Gold you have
---------------------------------------------------------------------------

function Goals.Purse()
    local rec = ns.Character.GetCurrent()
    return rec and rec.money or (GetMoney and GetMoney()) or 0
end

-- Gold held by your other characters of the same faction (gold can be
-- mailed between them). Returns total and a list sorted richest first.
function Goals.KinGold()
    local me = ns.Character.GetCurrent()
    local total, list = 0, {}
    for _, rec in ipairs(ns.Character.GetAll()) do
        if rec.key ~= ns.currentKey and (not me or rec.faction == me.faction) and (rec.money or 0) > 0 then
            total = total + rec.money
            list[#list + 1] = rec
        end
    end
    table.sort(list, function(a, b) return (a.money or 0) > (b.money or 0) end)
    return total, list
end

function Goals.Progress(goal, money)
    if not goal or goal.cost <= 0 then return 1 end
    return math.min(1, (money or Goals.Purse()) / goal.cost)
end

---------------------------------------------------------------------------
-- The fastest road to a goal
---------------------------------------------------------------------------

-- Returns { remaining, steps = { {kind, text, gold} } } listing the
-- quickest sources of gold, most useful first. kind: "bags", "craft",
-- "vendor", "kin".
function Goals.Road(goal)
    local money = Goals.Purse()
    local road = { remaining = math.max(0, goal.cost - money), steps = {} }
    if road.remaining <= 0 then return road end
    local left = road.remaining
    local Money = function(c) return ns.FormatMoney(math.floor(c)) end

    -- 1. Things already in your bags that pass the selling rules
    local sellGold, sellCount, vendorGold = 0, 0, 0
    for _, entry in ipairs(ns.Advisor.ReviewBags()) do
        local label = entry.advice.label
        if label == "sell" then
            sellGold = sellGold + (entry.total or 0)
            sellCount = sellCount + 1
        elseif label == "vendor" then
            vendorGold = vendorGold + (entry.total or 0)
        end
    end
    if sellGold > 0 then
        road.steps[#road.steps + 1] = { kind = "bags", gold = sellGold,
            text = string.format("List the %d LIST IT! item%s in your bags: about %s.", sellCount, sellCount == 1 and "" or "s", Money(sellGold)) }
        left = left - sellGold
    end

    -- 2. Your best crafts that pass every rule
    local crafts = ns.Advisor.RankRecipes(nil, false)
    local shown = 0
    for _, entry in ipairs(crafts) do
        local eval = entry.eval
        if eval.label == "list" and eval.profit and eval.profit > 0 and shown < 2 then
            shown = shown + 1
            local need = math.max(1, math.ceil(math.max(left, 0) / eval.profit))
            local name = entry.recipe.n or ns.Items.GetName(entry.recipe.o)
            road.steps[#road.steps + 1] = { kind = "craft", gold = eval.profit, itemID = entry.recipe.o,
                text = left > 0
                    and string.format("Craft and list %s about %d time%s (%s profit each).", name, need, need == 1 and "" or "s", Money(eval.profit))
                    or string.format("Craft and list %s for %s profit each.", name, Money(eval.profit)) }
        end
    end

    -- 3. Junk the Auction House won't pay for
    if vendorGold >= 10000 then
        road.steps[#road.steps + 1] = { kind = "vendor", gold = vendorGold,
            text = string.format("Sell your vendor-only items to a merchant: %s.", Money(vendorGold)) }
    end

    -- 4. Your alts
    local kinTotal, kin = Goals.KinGold()
    if kinTotal > 0 then
        local richest = kin[1]
        local give = math.min(richest.money, road.remaining)
        road.steps[#road.steps + 1] = { kind = "kin", gold = kinTotal,
            text = kinTotal >= road.remaining
                and string.format("Or have your alts mail it: %s alone could send %s.", richest.name or "?", Money(give))
                or string.format("Your alts hold %s you could mail over (%s has the most).", Money(kinTotal), richest.name or "?") }
    end
    return road
end

---------------------------------------------------------------------------
-- Coinwright keeps an eye on your purse
---------------------------------------------------------------------------
local function Check(key, rec)
    if not rec or key ~= ns.currentKey or not ns.loginSettled then return end
    local s = State(key)
    local popped = false
    for _, g in ipairs(Goals.GetAll()) do
        if not g.done and g.cost > 0 then
            local money = rec.money or 0
            local told = s.told[g.id]
            local levelOk = (rec.level or 1) >= g.level
            if money >= g.cost and levelOk and told ~= "reached" then
                s.told[g.id] = "reached"
                if g.cost >= 500000 and not popped then
                    popped = true
                    ns.Popup.Show({
                        title = "Goal Reached!",
                        text = string.format("You have the %s for |cff2a6619%s|r.\nOnce you've bought it, mark it Done on the Goals page.",
                            ns.FormatMoney(g.cost), g.name),
                        dwarf = "goalReached",
                        accept = "Show me", onAccept = function() ns.Journal.Open("goals") end,
                        cancel = "Later",
                    })
                else
                    ns.Print(string.format("You can afford %s (%s).", g.name, ns.FormatMoney(g.cost)))
                end
            elseif money >= g.cost / 2 and not told and g.cost >= 50000 then
                s.told[g.id] = "half"
                ns.Dwarf.Print("goalHalf")
                ns.Print(string.format("Halfway to %s (%s of %s).", g.name, ns.FormatMoney(money), ns.FormatMoney(g.cost)))
            elseif money < g.cost / 2 and told then
                s.told[g.id] = nil -- spent it; cheer again next time
            end
        end
    end
end

ns.On("CHARACTER_UPDATED", Check)
