--[[
  Coinwright - The Hearth
  Asks every switched-on module for "next step" ideas, scores them and
  keeps the best few. The Hearth page and the minimap tooltip show them.

  A step: { score = 0-100, text, why, icon, button, action = function,
            place = { map, x, y, name } (the button then guides you there) }
  Higher score = more urgent. Ties keep module order.

  Also keeps an eye on your leveling pace (XP per hour this session).
]]

local _, ns = ...
local D = ns.LevelingData

local Hearth = {}
ns.Hearth = Hearth

local function Safe(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b, c = pcall(fn, ...)
    if ok then return a, b, c end
end

---------------------------------------------------------------------------
-- Collecting steps
---------------------------------------------------------------------------
function Hearth.Steps(rec)
    rec = rec or ns.Character.GetCurrent()
    local all = {}
    if not rec then return all end
    for order, module in ipairs(ns.Modules.All()) do
        if module.NextSteps and ns.Modules.IsEnabled(module.id) then
            local ok, list = ns.Try("next steps: " .. module.id, module.NextSteps, rec)
            if ok and type(list) == "table" then
                for _, step in ipairs(list) do
                    step.module = module.id
                    step.order = order
                    all[#all + 1] = step
                end
            end
        end
    end
    table.sort(all, function(a, b)
        if (a.score or 0) ~= (b.score or 0) then return (a.score or 0) > (b.score or 0) end
        return a.order < b.order
    end)
    return all
end

function Hearth.Best(rec) return Hearth.Steps(rec)[1] end

-- Runs a step's button: its own action, or the arrow to its place.
function Hearth.Run(step)
    if not step then return end
    if step.action then
        step.action()
    elseif step.place then
        ns.Navigator.Start(step.place)
    end
end

---------------------------------------------------------------------------
-- Leveling pace
---------------------------------------------------------------------------
local pace = { start = nil, gained = 0, lastXP = nil, lastMax = nil }
Hearth.pace = pace

local function ReadXP()
    local xp, max = Safe(UnitXP, "player"), Safe(UnitXPMax, "player")
    if not ns.IsReadable(xp) or not ns.IsReadable(max) then return nil end
    return xp, max
end

function Hearth.OnXP()
    local xp, max = ReadXP()
    if not xp then return end
    if pace.lastXP then
        local gain = xp - pace.lastXP
        if gain < 0 then gain = (pace.lastMax or 0) - pace.lastXP + xp end -- levelled up
        if gain > 0 and gain < 1e6 then pace.gained = pace.gained + gain end
    end
    pace.lastXP, pace.lastMax = xp, max
end

-- { level, xp, max, rested, toNext, total, totalMax, perHour, minutesToNext }
function Hearth.Progress(rec)
    rec = rec or ns.Character.GetCurrent() or {}
    local level = rec.level or 1
    local xp, max = ReadXP()
    local p = { level = level, xp = xp or 0, max = max or (D.xp[level] or 1) }
    p.rested = Safe(GetXPExhaustion) or 0
    if not ns.IsReadable(p.rested) then p.rested = 0 end
    p.total = D.TotalTo(level) + p.xp
    p.totalMax = D.TotalTo(D.maxLevel)
    local minutes = pace.start and (GetTime() - pace.start) / 60 or 0
    if minutes >= 5 and pace.gained > 0 then
        p.perHour = pace.gained / minutes * 60
        p.minutesToNext = (p.max - p.xp) / pace.gained * minutes
    end
    return p
end

ns.On("PLAYER_READY", function()
    pace.start = GetTime()
    Hearth.OnXP()
end)
ns.RegisterEvent("PLAYER_XP_UPDATE", function() Hearth.OnXP() end)

---------------------------------------------------------------------------
-- The Hearth's own everyday checks
---------------------------------------------------------------------------
local function FreeBagSlots()
    if not C_Container or not C_Container.GetContainerNumFreeSlots then return nil end
    local free = 0
    for bag = 0, 4 do
        local n = Safe(C_Container.GetContainerNumFreeSlots, bag)
        if type(n) == "number" then free = free + n end
    end
    return free
end
Hearth.FreeBagSlots = FreeBagSlots

-- Lowest durability of your worn gear, 0 to 1 (nil if unknown).
local function LowestDurability()
    if type(GetInventoryItemDurability) ~= "function" then return nil end
    local lowest
    for slot = 1, 18 do
        local cur, max = Safe(GetInventoryItemDurability, slot)
        if cur and max and max > 0 then
            local r = cur / max
            if not lowest or r < lowest then lowest = r end
        end
    end
    return lowest
end
Hearth.LowestDurability = LowestDurability

local H = ns.Modules.Get("hearth")
function H.NextSteps(rec)
    local steps = {}
    local level = rec.level or 1

    if ns.Guide and ns.Guide.IsRunning() and ns.Guide.step then
        steps[#steps + 1] = { score = 85, icon = "Interface\\Icons\\INV_Misc_Map_01",
            text = "Carry on: " .. (ns.Guide.step.title or "your guide"),
            why = ns.Guide.step.why or "Your step-by-step guide is running. Follow the arrow.",
            button = "Show arrow", action = function() ns.Guide.Check() end }
    end

    local dur = LowestDurability()
    if dur and dur < 0.25 then
        steps[#steps + 1] = { score = dur < 0.1 and 92 or 75, icon = "Interface\\Icons\\Trade_BlackSmithing",
            text = string.format("Repair your gear (%d%% left)", math.floor(dur * 100)),
            why = "Broken gear gives no stats at all. Any vendor with an anvil sign repairs, and I'll do it for you when you open one.",
            place = ns.Places.Find("forge", rec) }
    end

    local free = FreeBagSlots()
    if free and free <= 3 then
        steps[#steps + 1] = { score = free == 0 and 80 or 60, icon = "Interface\\Icons\\INV_Misc_Bag_08",
            text = free == 0 and "Your bags are full" or string.format("Only %d bag slot%s left", free, free == 1 and "" or "s"),
            why = "Full bags mean lost loot. Visit a vendor: I'll sell the grey junk the moment you open the window. Check the Ledger for what to sell at the Auction House."}
    end

    if level >= 5 then
        local primaries = 0
        for _, prof in ipairs(rec.professions or {}) do
            if prof.kind == "primary" then primaries = primaries + 1 end
        end
        if primaries < 2 and ns.GoldPlan then
            local sug = ns.GoldPlan.Suggest(rec)
            steps[#steps + 1] = { score = 50, icon = "Interface\\Icons\\INV_Pick_02",
                text = primaries == 0 and ("Pick up two professions: " .. table.concat(sug.picks, " and "))
                    or ("Pick up a second profession: " .. table.concat(sug.picks, " and ")),
                why = "Gathering earns gold from the first minute while you level. Press the button to see why I suggest these; Accept and the arrow takes you to the trainer.",
                button = "Why these?", action = function() ns.GoldPlan.ShowPick(rec, true) end }
        end
    end

    -- 1.10.0 (Joey): no gear suggestions; the route is quests and leveling only
    if ns.gearOnRoute and ns.BiS and rec.bis then
        local missing = ns.BiS.Missing(rec)
        if #missing > 0 then
            steps[#steps + 1] = { score = 40, icon = "Interface\\Icons\\INV_Chest_Chain_04",
                text = string.format("%d gear upgrade%s you can get", #missing, #missing == 1 and "" or "s"),
                why = (missing[1].text or "") .. (#missing > 1 and " The Gear page lists the rest." or ""),
                button = "Show me", action = function() ns.Journal.Open("gear") end }
        end
    end

    if ns.GoldPlan and level >= 5 then
        local st = ns.GoldPlan.Status(rec)
        if st and st.farming then
            steps[#steps + 1] = { score = 70, icon = "Interface\\Icons\\INV_Misc_Coin_02",
                text = "Behind on gold: " .. ns.GoldPlan.Line(st),
                why = "At your level you'll want this for: " .. table.concat(ns.GoldPlan.Breakdown(st), "; ") .. ". Start the guide: it farms with your gathering profession until you're back on target.",
                button = "Start guide", action = function() ns.Guide.Start() end }
        end
    end

    local rested = Safe(GetXPExhaustion)
    if level < D.maxLevel and (not rested or rested == 0) and IsResting and Safe(IsResting) then
        steps[#steps + 1] = { score = 15, icon = "Interface\\Icons\\Spell_Nature_Sleep",
            text = "Log out here to earn rested XP",
            why = "Logging out in an inn or a capital builds rested XP, which doubles kill XP until it's used up." }
    end
    return steps
end

---------------------------------------------------------------------------
-- Other modules' steps that live with code that already existed
---------------------------------------------------------------------------
local Workshop = ns.Modules.Get("workshop")
function Workshop.NextSteps(rec)
    local steps = {}
    for _, prof in ipairs(rec.professions or {}) do
        local hint, state = ns.ProfessionData.GetTrainingHint(prof.rank, prof.maxRank, rec.level)
        if state == "ready" then
            steps[#steps + 1] = { score = 65, icon = prof.icon,
                text = string.format("Train %s at your %s trainer", hint:match("train (.-)!") or "the next rank", prof.name),
                why = string.format("Your %s skill is capped at %d until you train the next rank.", prof.name, prof.maxRank or 0),
                place = ns.Places.Find("prof:" .. (prof.key or prof.name), rec) }
        end
    end
    return steps
end

local Ledger = ns.Modules.Get("ledger")
function Ledger.NextSteps(rec)
    local goal = ns.Goals.GetMain()
    if not goal or goal.done then return {} end
    local money = rec.money or 0
    local level = rec.level or 1
    if goal.level > level + 8 then return {} end
    local left = goal.cost - money
    if left <= 0 then
        return { { score = goal.level <= level and 78 or 30, icon = "Interface\\Icons\\INV_Misc_Coin_02",
            text = "You can afford: " .. goal.name,
            why = goal.level <= level and goal.note or string.format("Keep it safe until level %d.", goal.level),
            button = "Open Goals", action = function() ns.Journal.Open("goals") end } }
    end
    return { { score = goal.level <= level and 45 or 25, icon = "Interface\\Icons\\INV_Misc_Coin_02",
        text = string.format("Save %s more for %s", ns.FormatMoney(left), goal.name),
        why = goal.level > level and string.format("You'll need it at level %d. The Goals page shows the quickest way to earn it.", goal.level)
            or "The Goals page shows the quickest way to earn it.",
        button = "Open Goals", action = function() ns.Journal.Open("goals") end } }
end
