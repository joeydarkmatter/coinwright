--[[
  Coinwright - Gold on the road
  Two jobs, both feeding the main guide arrow:

  1. Profession advice. From level 5, with fewer than two main
     professions, a pop-up suggests the best pair for your class and race
     and says why. Accept and the arrow takes you to the nearest trainers
     first. Decline and you choose yourself (the Workshop page opens).

  2. A gold target per level: enough for the spells you should train now
     and at the next visit, the gear the Auction House scans found for
     your level, your food, drink and potions, profession training due
     soon, and savings for riding at 40. Coinwright watches your gold and
     bags all the time. Fall below 90% of the target and the arrow sends
     you to the best gathering spot for your professions until you're
     back on 100%, then the route carries on.

  This is not a speedrun guide: it aims to have you in the best spot
  you can be at every level.

  Prices are what your own scans and vendors showed; where Coinwright has
  never seen a price it uses a typical one for the level and says so.
]]

local _, ns = ...

local GoldPlan = {}
ns.GoldPlan = GoldPlan

local G, S, C = 10000, 100, 1
local function Money(c) return ns.FormatMoney(math.floor(c or 0)) end

local function Safe(fn, ...)
    if type(fn) ~= "function" then return nil end
    local r = { pcall(fn, ...) }
    if not r[1] then return nil end
    return select(2, unpack(r))
end

-- Straight line between anchor points { {level, value}, ... }.
local function Curve(points, level)
    if level <= points[1][1] then return points[1][2] end
    for i = 2, #points do
        local a, b = points[i - 1], points[i]
        if level <= b[1] then return a[2] + (b[2] - a[2]) * (level - a[1]) / (b[1] - a[1]) end
    end
    return points[#points][2]
end

-- What a character usually has on hand at a level (only used to keep
-- one expensive Auction House item from swallowing the whole target).
GoldPlan.TYPICAL = { { 1, 0 }, { 10, 1 * G }, { 20, 8 * G }, { 30, 30 * G }, { 40, 80 * G }, { 50, 150 * G }, { 60, 300 * G } }
-- One trainer visit's cost when the class trainer list hasn't been read yet.
GoldPlan.VISIT = { { 2, 10 * C }, { 10, 15 * S }, { 20, 1 * G }, { 30, 3 * G }, { 40, 6 * G }, { 50, 10 * G }, { 60, 15 * G } }
GoldPlan.ENTER, GoldPlan.LEAVE = 0.9, 1.0
-- In the starting zones quests pay better than nodes: the target shows,
-- but the arrow only switches to farming from this level.
GoldPlan.FARM_FROM = 10

---------------------------------------------------------------------------
-- 1. Which professions?
---------------------------------------------------------------------------
local REASONS = {
    Mining = "Ore and stone sell at every level, and blacksmiths and engineers buy them all the way to 60.",
    Herbalism = "Herbs grow along every quest road and every alchemist buys them, so they sell at every level.",
    Skinning = "Every beast you kill on quests turns into leather to sell, so you earn without leaving the route.",
}
-- The pair to level with, best first, by class.
local PAIRS = {
    HUNTER = { "Skinning", "Mining" }, ROGUE = { "Skinning", "Mining" }, SHAMAN = { "Skinning", "Mining" },
    DRUID = { "Herbalism", "Skinning" },
}
local DEFAULT_PAIR = { "Mining", "Herbalism" }
-- What you could swap one for later, to make your own gear.
local LATER = {
    WARRIOR = "Blacksmithing (plate and weapons)", PALADIN = "Blacksmithing (plate and weapons)",
    HUNTER = "Leatherworking (mail and leather)", SHAMAN = "Leatherworking (mail and leather)",
    ROGUE = "Leatherworking (leather)", DRUID = "Leatherworking (leather)",
    MAGE = "Tailoring (cloth and bags)", PRIEST = "Tailoring (cloth and bags)", WARLOCK = "Tailoring (cloth and bags)",
}
-- A crafting profession you already have, and the gathering one that feeds it.
local FEEDS = {
    Blacksmithing = "Mining", Engineering = "Mining", Jewelcrafting = "Mining",
    Leatherworking = "Skinning", Alchemy = "Herbalism", Inscription = "Herbalism",
    Tailoring = "Herbalism", Enchanting = "Herbalism",
}
GoldPlan.REASONS, GoldPlan.PAIRS = REASONS, PAIRS

local function Primaries(rec)
    local list = {}
    for _, prof in ipairs(rec.professions or {}) do
        if prof.kind == "primary" then list[#list + 1] = prof.key or prof.name end
    end
    return list
end
GoldPlan.Primaries = Primaries

-- Returns { picks = {name, ...}, lines = {text, ...}, later = text }.
function GoldPlan.Suggest(rec)
    local have = Primaries(rec)
    local known = {}
    for _, k in ipairs(have) do known[k] = true end
    local order = {}
    local function Want(p) if p and not known[p] then for _, o in ipairs(order) do if o == p then return end end order[#order + 1] = p end end
    local race = rec.raceFile or rec.race or ""
    if race == "Tauren" then Want("Herbalism") end
    for _, k in ipairs(have) do Want(FEEDS[k]) end
    -- across your characters (Joey, 2026-12-21): what none of them has comes first,
    -- so together they gather everything their crafters need
    local others, byWho = GoldPlan.OtherProfessions(rec)
    local rest = {}
    for _, p in ipairs(PAIRS[rec.classFile or ""] or DEFAULT_PAIR) do rest[#rest + 1] = p end
    for _, p in ipairs(DEFAULT_PAIR) do rest[#rest + 1] = p end
    rest[#rest + 1] = "Skinning"
    for _, p in ipairs(rest) do if not others[p] then Want(p) end end
    for _, p in ipairs(rest) do Want(p) end
    local picks = {}
    for i = 1, math.max(0, 2 - #have) do picks[#picks + 1] = order[i] end
    local lines = {}
    for _, p in ipairs(picks) do
        local why = REASONS[p] or ""
        if p == "Herbalism" and race == "Tauren" then why = why .. " Tauren also gather herbs faster and from higher skill (Cultivation)." end
        for _, k in ipairs(have) do
            if FEEDS[k] == p then why = why .. " It also feeds your " .. k .. "." end
        end
        if p == "Skinning" and (rec.classFile == "HUNTER") then why = why .. " Hunters kill more beasts than anyone." end
        lines[#lines + 1] = p .. ": " .. why
    end
    local covered = {}
    for p, who in pairs(byWho) do covered[#covered + 1] = string.format("%s (%s)", p, table.concat(who, ", ")) end
    table.sort(covered)
    if #covered > 0 then
        lines[#lines + 1] = "Your other characters already have " .. table.concat(covered, ", ")
            .. ". These picks fill the gaps, so together your characters gather what their crafters need. Mats can go between them by mail."
    end
    return { picks = picks, lines = lines, later = LATER[rec.classFile or ""], have = have, others = others }
end

-- Main professions your other characters have: set, and { prof = { names } }.
function GoldPlan.OtherProfessions(rec)
    local set, byWho = {}, {}
    for key, other in pairs(ns.db and ns.db.characters or {}) do
        if other ~= rec and key ~= (rec and rec.key) then
            for _, prof in ipairs(other.professions or {}) do
                if prof.kind == "primary" then
                    local k = prof.key or prof.name
                    set[k] = true
                    byWho[k] = byWho[k] or {}
                    table.insert(byWho[k], other.name or key)
                end
            end
        end
    end
    return set, byWho
end

-- The professions you agreed to and haven't learned yet.
function GoldPlan.ToLearn(rec)
    local pick = rec and rec.profPick
    if not pick or not pick.accepted then return {} end
    local known = {}
    for _, k in ipairs(Primaries(rec)) do known[k] = true end
    local out = {}
    for _, p in ipairs(pick.list or {}) do if not known[p] then out[#out + 1] = p end end
    return out
end

function GoldPlan.ShowPick(rec, again)
    rec = rec or ns.Character.GetCurrent()
    if not rec then return end
    local s = GoldPlan.Suggest(rec)
    if #s.picks == 0 then
        if again then ns.Print("You already have two main professions.") end
        return
    end
    local text = string.format("For a %s %s, I'd pick %s.\n\n%s\n\nGathering pays from the first minute and needs no gold to level.",
        rec.race or "", rec.className or "", table.concat(s.picks, " and "), table.concat(s.lines, "\n\n"))
    if s.later then
        text = text .. string.format(" Later, once your gold is on target, you could swap one for %s to make your own gear.", s.later)
    end
    text = text .. "\n\nAccept and the arrow takes you to the nearest trainer first."
    ns.Popup.Show({
        title = "Choose Your Professions",
        text = text, dwarf = "learnProf",
        accept = "Take me there", cancel = "I'll choose myself",
        onAccept = function()
            rec.profPick = { list = s.picks, accepted = true, at = time() }
            ns.Print("The trainer trip joins the route when a trainer is close by, and from level 10 even when it's further (in the starting zone the quests come first).")
            ns.Guide.Invalidate()
            if ns.Guide.IsRunning() then ns.Guide.Next(true) else ns.Guide.Start() end
            ns.Fire("GUIDE_CHANGED")
        end,
        onCancel = function()
            rec.profPick = { list = s.picks, accepted = false, at = time() }
            ns.Print("No problem. The Workshop page lists every profession; learn any two from their trainers. Type /cw professions to see my advice again.")
            if ns.Journal and ns.Journal.Open then ns.Journal.Open("character") end
        end,
    })
end

local lastAsk = 0
function GoldPlan.MaybeAsk()
    local rec = ns.Character.GetCurrent()
    if not rec or rec.profPick or (rec.level or 1) < 5 or #Primaries(rec) >= 2 then return end
    if ns.db.settings.profAdvice == false then return end
    if InCombatLockdown and InCombatLockdown() then return end
    if ns.Popup.frame and ns.Popup.frame:IsShown() then return end
    if GetTime() - lastAsk < 60 then return end
    lastAsk = GetTime()
    GoldPlan.ShowPick(rec)
end
for _, m in ipairs({ "PLAYER_READY", "CHARACTER_UPDATED" }) do
    ns.On(m, function() C_Timer.After(8, function() ns.Try("profession advice", GoldPlan.MaybeAsk) end) end)
end
ns.RegisterEvent("PLAYER_REGEN_ENABLED", function() C_Timer.After(3, function() ns.Try("profession advice", GoldPlan.MaybeAsk) end) end)

---------------------------------------------------------------------------
-- 2. The gold target
---------------------------------------------------------------------------
-- Food, drink and healing potions by the level that can use them.
local FOOD = { { 1, 4540 }, { 5, 4541 }, { 15, 4542 }, { 25, 4544 }, { 35, 4601 }, { 45, 8950 } }
local DRINK = { { 1, 159 }, { 5, 1179 }, { 15, 1205 }, { 25, 1708 }, { 35, 1645 }, { 45, 8766 } }
local POTION = { { 1, 118 }, { 3, 858 }, { 12, 929 }, { 21, 1710 }, { 35, 3928 }, { 45, 13446 } }
-- typical prices when Coinwright has never seen one (by tier)
local FOOD_PRICE = { 5 * C, 25 * C, 1 * S, 2 * S, 4 * S, 6 * S }
local POTION_PRICE = { 20 * C, 1 * S, 5 * S, 10 * S, 30 * S, 1 * G }
GoldPlan.FOOD, GoldPlan.DRINK, GoldPlan.POTION = FOOD, DRINK, POTION

local function Tier(list, level)
    local n = 1
    for i, t in ipairs(list) do if level >= t[1] then n = i end end
    return n, list[n][2]
end

local function UsesMana(rec)
    local cls = rec.classFile
    return cls ~= "WARRIOR" and cls ~= "ROGUE"
end

local function InBags(id)
    local fn = C_Item and C_Item.GetItemCount or GetItemCount
    return Safe(fn, id) or 0
end

local function PriceOf(id, fallback)
    local p = ns.Prices
    local v = p and (Safe(p.GetVendorBuy, id) or Safe(p.GetAuction, id))
    if type(v) == "number" and v > 0 then return v, true end
    return fallback, false
end

local function KnowsRiding()
    for _, id in ipairs({ 33388, 33391, 34090 }) do
        if Safe(IsPlayerSpell, id) or Safe(IsSpellKnown, id) then return true end
    end
    return false
end

-- What the next profession rank costs, and the level it needs.
local PROF_RANKS = { [75] = { 10, 5 * S }, [150] = { 20, 1 * G }, [225] = { 35, 5 * G } }

-- Returns total (copper), parts { {label, copper, note} }.
function GoldPlan.Target(rec)
    rec = rec or ns.Character.GetCurrent()
    if not rec then return 0, {} end
    local level = rec.level or 1
    local parts = {}
    local function Part(label, copper, note) if copper and copper > 0 then parts[#parts + 1] = { label = label, copper = math.floor(copper), note = note } end end

    -- spells: what to train now and at the next visit (Train verdicts only)
    local M = ns.Mentor
    if M and M.HasTrainerList(rec) then
        local _, now = M.Available(rec, true)
        local soon = 0
        for _, s in ipairs(M.Upcoming(rec, 2)) do
            if M.Advice(s.n, rec) == "train" then soon = soon + (s.cost or 0) end
        end
        Part("Spells", now + soon, "the ones marked Train, now and at your next visit")
    else
        local nextEven = level % 2 == 0 and level or level + 1
        Part("Spells", Curve(GoldPlan.VISIT, nextEven) * (level % 2 == 0 and (rec.classTrainedAt or 0) < level and 2 or 1),
            "a typical trainer visit (I'll know the real price once you open your trainer)")
    end

    -- profession ranks due soon, and new professions you agreed to
    local profCost = 0
    for _, prof in ipairs(rec.professions or {}) do
        local r = PROF_RANKS[prof.maxRank or 0]
        if r and prof.kind == "primary" and level >= r[1] - 2 then profCost = profCost + r[2] end
    end
    profCost = profCost + 10 * S * #GoldPlan.ToLearn(rec)
    Part("Profession training", profCost, "the next rank of your professions")

    -- 1.10.0 (Joey): no gold-for-gear any more; the route is quests and
    -- leveling only, so gear upgrades are no longer part of the target
    local typical = Curve(GoldPlan.TYPICAL, level)
    if ns.gearOnRoute and ns.Gear and ns.Gear.Wanted then
        local sum, n = 0, 0
        for _, w in ipairs(ns.Gear.Wanted(rec)) do
            if w.price and w.price > 0 then
                sum, n = sum + math.min(w.price, typical * 0.25), n + 1
            end
        end
        sum = math.min(sum, typical * 0.5)
        Part("Gear upgrades", sum, n > 0 and string.format("%d upgrade%s the Auction House has for you", n, n == 1 and "" or "s") or nil)
    end

    -- consumables for the bars: 20 food, 20 drink (mana users), 5 potions
    local cons, guessed = 0, false
    local function Need(list, prices, want)
        local n, id = Tier(list, level)
        local have = InBags(id)
        local price, known = PriceOf(id, prices[n])
        if not known then guessed = true end
        cons = cons + math.max(0, want - have) * price
    end
    Need(FOOD, FOOD_PRICE, 20)
    if UsesMana(rec) then Need(DRINK, FOOD_PRICE, 20) end
    if level >= 10 then Need(POTION, POTION_PRICE, 5) end
    Part("Food, drink and potions", cons, guessed and "typical prices; scan the Auction House for real ones" or nil)

    -- riding at 40: save a little every level from 30
    if level >= 30 and not KnowsRiding() then
        local cost = 100 * G
        for _, m in ipairs(ns.GoalData and ns.GoalData.milestones or {}) do if m.id == "riding40" then cost = m.cost end end
        Part("Riding savings", cost * math.min(1, (level - 29) / 11), "riding at level 40")
    end

    local total = 0
    for _, p in ipairs(parts) do total = total + p.copper end
    return total, parts
end

-- Your gold plus what the junk in your bags sells for.
function GoldPlan.Worth(rec)
    local money = (Safe(GetMoney)) or (rec and rec.money) or 0
    local junk = 0
    if ns.Bags and ns.Bags.Junk then
        local _, total = ns.Bags.Junk()
        junk = total or 0
    end
    return money + junk, money, junk
end

-- Cached for a few seconds; the guide asks often.
local cache, cacheAt = nil, -100
function GoldPlan.Status(rec, fresh)
    rec = rec or ns.Character.GetCurrent()
    if not rec then return nil end
    if not fresh and cache and cache.rec == rec and GetTime() - cacheAt < 5 then return cache end
    local target, parts = GoldPlan.Target(rec)
    local worth, money, junk = GoldPlan.Worth(rec)
    local st = { rec = rec, target = target, parts = parts, worth = worth, money = money, junk = junk }
    st.ratio = target > 0 and worth / target or 1
    -- 90% in, 100% out, so the arrow doesn't flip back and forth
    if ns.db.settings.goldFarm == false or (rec.level or 1) < GoldPlan.FARM_FROM then
        rec.goldFarm = nil
    elseif rec.goldFarm then
        if st.ratio >= GoldPlan.LEAVE then
            rec.goldFarm = nil
            ns.Print(string.format("You're back on your gold target (%s of %s). On with the route!", Money(worth), Money(target)))
        end
    elseif st.ratio < GoldPlan.ENTER and target - worth >= 10 * S then
        rec.goldFarm = { since = time(), target = target }
        if GoldPlan.FarmProf(rec) then
            ns.Print(string.format("You've fallen behind on gold (%s of %s). The arrow takes you farming until you're back on target.", Money(worth), Money(target)))
        else
            ns.Print(string.format("You've fallen behind on gold (%s of %s). With no gathering profession, the route now favours quests that pay well.", Money(worth), Money(target)))
        end
    end
    st.farming = rec.goldFarm ~= nil
    cache, cacheAt = st, GetTime()
    return st
end

function GoldPlan.Invalidate() cache = nil end
for _, m in ipairs({ "CHARACTER_UPDATED", "TRAINING_UPDATED", "PRICES_UPDATED" }) do ns.On(m, GoldPlan.Invalidate) end
ns.RegisterEvent("PLAYER_MONEY", GoldPlan.Invalidate)

function GoldPlan.Farming(rec)
    local st = GoldPlan.Status(rec)
    return st and st.farming
end

-- "12g 40s of 20g (62%)"
function GoldPlan.Line(st)
    st = st or GoldPlan.Status()
    if not st then return "" end
    return string.format("%s of %s (%d%%)", Money(st.worth), Money(st.target), math.floor(math.min(st.ratio, 9.99) * 100))
end

function GoldPlan.Breakdown(st)
    st = st or GoldPlan.Status()
    local lines = {}
    for _, p in ipairs(st and st.parts or {}) do
        lines[#lines + 1] = string.format("%s: %s%s", p.label, Money(p.copper), p.note and (" (" .. p.note .. ")") or "")
    end
    return lines
end

-- The best gathering profession to farm gold with (nil if you have none).
local FARM_ORDER = { Herbalism = 1, Mining = 2, Skinning = 3 }
function GoldPlan.FarmProf(rec)
    local best, bestN
    for _, prof in ipairs(rec.professions or {}) do
        local key = prof.key or prof.name
        local n = FARM_ORDER[key]
        if n and (not bestN or n < bestN) then best, bestN = prof, n end
    end
    return best, best and (best.key or best.name)
end

-- Report lines for /coinwright plan and the feedback report.
function GoldPlan.Report()
    local st = GoldPlan.Status(nil, true)
    if not st then return { "Gold target: no character" } end
    local out = { string.format("Gold target: %s; money %s, junk %s; %s", GoldPlan.Line(st), Money(st.money), Money(st.junk),
        st.farming and "FARMING until 100%" or "on the route") }
    for _, l in ipairs(GoldPlan.Breakdown(st)) do out[#out + 1] = "  " .. l end
    local _, key = GoldPlan.FarmProf(st.rec)
    out[#out + 1] = "  Farm with: " .. (key or "no gathering profession (the route leans to gold instead)")
    local pick = st.rec.profPick
    out[#out + 1] = string.format("  Profession advice: %s", pick and ((pick.accepted and "accepted " or "declined ") .. table.concat(pick.list or {}, " + ")) or "not asked yet")
    return out
end
