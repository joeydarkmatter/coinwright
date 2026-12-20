--[[
  Coinwright - The guide
  Looks at your character (level, faction, professions, recipes, bags)
  and writes a plan: a short list of steps, best first. Each step says
  what to do, why, and how. Press Start and the arrow walks you through
  it; when a step is done Coinwright notices and moves to the next.

  Step: { id, kind, title, what, why, how, place | loop | nil,
          prof, target, progress = function() -> text, done = function() -> bool }
]]

local _, ns = ...

local Guide = {}
ns.Guide = Guide

local Data = ns.PlaceData
local Places = ns.Places

local function State()
    ns.db.settings.guide = ns.db.settings.guide or {}
    local s = ns.db.settings.guide
    s.skipped = s.skipped or {}
    return s
end

local function Money(c) return ns.FormatMoney(math.floor(c or 0)) end

local function CurrentProf(skillLine)
    local rec = ns.Character.GetCurrent()
    for _, prof in ipairs(rec and rec.professions or {}) do
        if prof.skillLine == skillLine then return prof end
    end
end

local function ProfKey(prof)
    local info = ns.ProfessionData.Get(prof.skillLine) or ns.ProfessionData.FindByName(prof.name)
    return info and info.key, info
end

---------------------------------------------------------------------------
-- Farming loops: the patches the arrow visits, round and round
---------------------------------------------------------------------------
local function Cluster(points, maxPoints)
    -- merge nearby spots into patches, then keep the busiest
    local patches = {}
    for _, p in ipairs(points) do
        local hit
        for _, c in ipairs(patches) do
            local dx, dy = c.x - p.x, c.y - p.y
            if dx * dx + dy * dy < 0.0025 then hit = c break end -- 5% of the map
        end
        if hit then
            hit.n = hit.n + (p.n or 1)
        else
            patches[#patches + 1] = { x = p.x, y = p.y, n = p.n or 1 }
        end
    end
    table.sort(patches, function(a, b) return a.n > b.n end)
    while #patches > maxPoints do table.remove(patches) end
    return patches
end

local function OrderLoop(points)
    if #points < 3 then return points end
    -- walk round the middle so the loop doesn't zig-zag
    local cx, cy = 0, 0
    for _, p in ipairs(points) do cx, cy = cx + p.x, cy + p.y end
    cx, cy = cx / #points, cy / #points
    table.sort(points, function(a, b) return math.atan2(a.y - cy, a.x - cx) < math.atan2(b.y - cy, b.x - cx) end)
    return points
end

function Guide.FarmLoop(prof, map, tier)
    local points, learned = {}, 0
    for _, s in ipairs(ns.Learn.Spots(prof, map)) do
        points[#points + 1] = { x = s[1], y = s[2], n = (s[3] or 1) * 3 } -- your own spots count extra
        learned = learned + 1
    end
    if Places.HasQuestie() then
        for _, s in ipairs(Places.NodeSpots(tier.nodes, map)) do points[#points + 1] = { x = s.x, y = s.y, n = 1 } end
    end
    local loop = OrderLoop(Cluster(points, 8))
    local source = learned > 0 and "learned" or (#loop > 0 and "questie" or "guess")
    if #loop < 3 then
        -- nothing known yet: a ring through the zone; your gathering will refine it
        loop = {}
        for i = 0, 5 do
            local a = i * math.pi / 3
            loop[#loop + 1] = { x = 0.5 + 0.22 * math.cos(a), y = 0.5 + 0.22 * math.sin(a) }
        end
        source = "guess"
    end
    local name = Places.MapName(map)
    for i, p in ipairs(loop) do
        p.map, p.name, p.title = map, name, string.format("Patch %d of %d", i, #loop)
        p.source = source
    end
    return loop, source
end

---------------------------------------------------------------------------
-- Building the plan
---------------------------------------------------------------------------
local function TrainSteps(rec, steps)
    for _, prof in ipairs(rec.professions or {}) do
        local hint, state = ns.ProfessionData.GetTrainingHint(prof.rank, prof.maxRank, rec.level)
        local key = ProfKey(prof)
        if state == "ready" and key then
            local cap = prof.maxRank
            local place = Places.Find("prof:" .. key, rec)
            steps[#steps + 1] = {
                id = "train:" .. key, kind = "train", place = place, prof = prof.skillLine,
                title = string.format("Train %s", prof.name or key),
                what = string.format("Visit the %s trainer%s and learn the next rank.", key, place and place.name and (" (" .. place.name .. ")") or ""),
                why = string.format("Your skill is stuck at %d/%d. Training raises the cap, so every point you earn counts again.", prof.rank or 0, cap or 0),
                how = "Learn any new recipes the trainer shows in orange or yellow too; they give skill points.",
                progress = function() return hint end,
                done = function()
                    local p = CurrentProf(prof.skillLine)
                    return p and (p.maxRank or 0) > (cap or 0)
                end,
            }
        end
    end
    local level = rec.level or 1
    if level % 2 == 0 and (rec.classTrainedAt or 0) < level and level >= 2 then
        local place = Places.Find("class:" .. (rec.classFile or ""), rec)
        if place then
            steps[#steps + 1] = {
                id = "train:class" .. level, kind = "train", place = place,
                title = string.format("Learn new %s spells", rec.className or "class"),
                what = "Visit your class trainer.",
                why = "New spells and ranks arrive every even level; they make every fight (and farm) faster.",
                how = "Buy the spells you use. If gold is tight, skip ones you rarely cast.",
                progress = function() return "Level " .. level end,
                done = function()
                    local r = ns.Character.GetCurrent()
                    return r and (r.classTrainedAt or 0) >= level
                end,
            }
        end
    end
end

local function SellStep(rec, steps)
    local count, gold = 0, 0
    for _, entry in ipairs(ns.Advisor.ReviewBags()) do
        if entry.advice.label == "sell" then count, gold = count + 1, gold + (entry.total or 0) end
    end
    if count < 3 then return end
    steps[#steps + 1] = {
        id = "sell", kind = "sell", place = Places.Find("auction", rec),
        title = string.format("Sell %d items at the Auction House", count),
        what = "Go to the Auction House and list the items marked LIST IT!.",
        why = string.format("They pass every one of your selling rules and should bring about %s.", Money(gold)),
        how = "Open the Market tab there and right-click each green row: Coinwright fills in a fair price. Press Post on each.",
        progress = function() return string.format("%d to list", count) end,
        done = function()
            for _, entry in ipairs(ns.Advisor.ReviewBags()) do
                if entry.advice.label == "sell" then return false end
            end
            return true
        end,
    }
end

local function GatherStep(rec, prof, key, steps)
    local tierPlace, tier = Places.FarmSpot(key, prof.rank, rec)
    if not tierPlace then return end
    local target = math.min(prof.maxRank or 75, tier.max)
    if (prof.rank or 0) >= target then target = prof.maxRank end
    local capped = (prof.rank or 0) >= (prof.maxRank or 0)
    local loop, source = Guide.FarmLoop(key, tierPlace.map, tier)
    local levels = tierPlace.levels
    local why
    if capped then
        why = string.format("You're at your skill cap, but %s still sell. Farm for gold until you can train.", table.concat(tier.nodes, " and "))
    else
        why = string.format("%s give skill points at %d and sell well. %s is the best %s zone for you%s.",
            table.concat(tier.nodes, " and "), prof.rank or 0, tierPlace.name, rec.faction or "",
            tierPlace.rate and string.format(" (you gathered about %d an hour here)", tierPlace.rate) or "")
    end
    local how = Data.strategy[key] or ""
    if tierPlace.danger and levels then
        how = string.format("Careful: monsters here are level %d-%d. Stick to the edges and avoid camps. ", levels[1], levels[2]) .. how
    end
    if source == "guess" then
        how = how .. " I don't know the best patches here yet: I'll learn them from every node you gather."
    end
    steps[#steps + 1] = {
        id = "gather:" .. key, kind = "gather", loop = loop, prof = prof.skillLine, map = tierPlace.map, profKey = key,
        title = string.format("%s in %s", key == "Skinning" and "Skin beasts" or key == "Fishing" and "Fish" or ("Gather " .. tier.nodes[1]), tierPlace.name),
        what = capped and string.format("Farm %s in %s for gold.", table.concat(tier.nodes, " and "), tierPlace.name)
            or string.format("Gather in %s until %s reaches %d.", tierPlace.name, prof.name or key, target),
        why = why, how = how,
        progress = function()
            local p = CurrentProf(prof.skillLine)
            return string.format("Skill %d / %d", p and p.rank or 0, target)
        end,
        done = function()
            if capped then return false end
            local p = CurrentProf(prof.skillLine)
            return p and (p.rank or 0) >= target
        end,
    }
end

local function CraftStep(rec, prof, key, steps)
    if (prof.rank or 0) >= (prof.maxRank or 0) then return end
    local book = rec.recipes and rec.recipes[prof.skillLine]
    if not book or not next(book) then
        steps[#steps + 1] = {
            id = "read:" .. key, kind = "read", prof = prof.skillLine,
            title = "Open your " .. (prof.name or key) .. " window",
            what = string.format("Open your %s window once.", prof.name or key),
            why = "So I can read your recipes and work out the cheapest way to level it.",
            how = "Click the profession in your spellbook (or press K and pick it). That's all.",
            progress = function() return "" end,
            done = function()
                local r = ns.Character.GetCurrent()
                return r and r.recipes and r.recipes[prof.skillLine] and next(r.recipes[prof.skillLine]) ~= nil
            end,
        }
        return
    end
    local best, bestCost
    for recipeID, recipe in pairs(book) do
        if recipe.d and recipe.d <= 1 then
            local eval = ns.Advisor.EvaluateRecipe(recipe)
            local cost = eval.skill and eval.skill.perPoint or (eval.cost or math.huge)
            if not bestCost or cost < bestCost then best, bestCost = { id = recipeID, recipe = recipe, eval = eval }, cost end
        end
    end
    if not best then return end
    local r = best.recipe
    local perCraft = ns.Learn.PointsPerCraft(best.id) or (r.d == 0 and 1 or 0.6)
    local target = math.min(prof.maxRank or 0, (prof.rank or 0) + 10)
    local count = math.max(1, math.ceil((target - (prof.rank or 0)) / perCraft))
    -- what's missing from your bags?
    local missing, missingCost, fromAH = {}, 0, false
    local bags = ns.Items.ReadBags()
    for itemID, need in pairs(r.r or {}) do
        local short = need * count - (bags[itemID] or 0)
        if short > 0 then
            missing[#missing + 1] = string.format("%d %s", short, ns.Items.GetName(itemID))
            local unit, source = ns.Prices.GetCost(itemID)
            missingCost = missingCost + (unit or 0) * short
            if source ~= "vendor" then fromAH = true end
        end
    end
    local name = r.n or ns.Items.GetName(r.o)
    local place = #missing > 0 and Places.Find(fromAH and "auction" or "supplies", rec) or nil
    steps[#steps + 1] = {
        id = "craft:" .. key, kind = "craft", place = place, prof = prof.skillLine,
        title = string.format("Craft %s x%d", name, count),
        what = #missing > 0 and string.format("Buy %s, then craft %s %d times.", table.concat(missing, ", "), name, count)
            or string.format("Open your %s window and craft %s %d times.", prof.name or key, name, count),
        why = string.format("It's the cheapest recipe that still gives skill points%s. That gets %s from %d to about %d.",
            bestCost and bestCost < math.huge and (": about " .. Money(bestCost) .. " a point") or "",
            prof.name or key, prof.rank or 0, target),
        how = (#missing > 0 and string.format("The materials should cost about %s %s (or gather them yourself). ", Money(missingCost),
                fromAH and "at the Auction House" or "from a trade supplies vendor") or "")
            .. "When the recipe turns green it gives fewer points; I'll pick a new one then. Sell or keep the results as the Market tab says.",
        progress = function()
            local p = CurrentProf(prof.skillLine)
            return string.format("Skill %d / %d", p and p.rank or 0, target)
        end,
        done = function()
            local p = CurrentProf(prof.skillLine)
            if p and (p.rank or 0) >= target then return true end
            local now = ns.Character.GetCurrent()
            local book2 = now and now.recipes and now.recipes[prof.skillLine]
            return book2 and book2[best.id] and (book2[best.id].d or 0) >= 2 -- turned green or grey
        end,
    }
end

-- The whole plan for the current character, best first.
function Guide.BuildPlan()
    local rec = ns.Character.GetCurrent()
    if not rec then return {} end
    local steps = {}
    TrainSteps(rec, steps)
    SellStep(rec, steps)
    local gathering, crafting = {}, {}
    for _, prof in ipairs(rec.professions or {}) do
        local key, info = ProfKey(prof)
        if key and Data.farming[key] and key ~= "Fishing" then
            gathering[#gathering + 1] = { prof, key }
        elseif info and info.role == "crafting" then
            crafting[#crafting + 1] = { prof, key }
        end
    end
    -- crafting first when you can level it from your bags, gathering otherwise
    for _, g in ipairs(gathering) do GatherStep(rec, g[1], g[2], steps) end
    for _, c in ipairs(crafting) do CraftStep(rec, c[1], c[2], steps) end
    local s = State()
    local out = {}
    for _, step in ipairs(steps) do
        local skippedAt = s.skipped[step.id]
        if not (skippedAt and time() - skippedAt < 3600) and not step.done() then out[#out + 1] = step end
    end
    return out
end

---------------------------------------------------------------------------
-- Running the guide
---------------------------------------------------------------------------
function Guide.IsRunning() return State().running and Guide.step ~= nil end

local function Follow(step)
    Guide.step = step
    ns.Navigator.guideStep = step
    if step.loop then
        ns.Navigator.StartLoop(step.loop, true)
    elseif step.place then
        ns.Navigator.Go(step.place)
    else
        ns.Navigator.ShowStepOnly()
    end
    ns.Fire("GUIDE_CHANGED")
end

function Guide.Start()
    local plan = Guide.BuildPlan()
    if #plan == 0 then
        ns.Dwarf.Print("guideNothing", true)
        return false
    end
    State().running = true
    ns.Dwarf.Say("guideStart", true)
    Follow(plan[1])
    return true
end

function Guide.Stop()
    State().running = false
    Guide.step = nil
    ns.Navigator.guideStep = nil
    ns.Navigator.Stop()
    ns.Fire("GUIDE_CHANGED")
end

function Guide.Skip()
    if not Guide.step then return end
    State().skipped[Guide.step.id] = time()
    Guide.Next(true)
end

function Guide.Next(skipped)
    local plan = Guide.BuildPlan()
    if not skipped then ns.Dwarf.Print("guideStepDone", true) end
    if #plan == 0 then
        ns.Dwarf.Print("guideNothing", true)
        Guide.Stop()
        return
    end
    Follow(plan[1])
end

-- Is the current step done? Called whenever something changes.
function Guide.Check()
    if not Guide.IsRunning() then return end
    local step = Guide.step
    if step.done() then
        Guide.Next()
    else
        ns.Fire("GUIDE_CHANGED")
    end
end

local queued = false
local function QueueCheck()
    if queued or not ns.db or not Guide.IsRunning() then return end
    queued = true
    C_Timer.After(1, function() queued = false; Guide.Check() end)
end
for _, m in ipairs({ "CHARACTER_UPDATED", "RECIPES_UPDATED", "PRICES_UPDATED", "LEARNED" }) do ns.On(m, QueueCheck) end
ns.RegisterEvent("BAG_UPDATE_DELAYED", QueueCheck)

-- Time spent farming counts towards how good each zone is for you.
local farmTicker
ns.On("GUIDE_CHANGED", function()
    if farmTicker then return end
    if not (C_Timer and C_Timer.NewTicker) then return end
    farmTicker = C_Timer.NewTicker(10, function()
        local step = Guide.IsRunning() and Guide.step
        if step and step.kind == "gather" then
            local map = Places.PlayerPos()
            if map == step.map then ns.Learn.AddFarmTime(step.profKey, map, 10) end
        end
    end)
end)

-- Carry on after a reload.
ns.On("PLAYER_READY", function()
    if ns.db and State().running then
        C_Timer.After(6, function() if not Guide.step then Guide.Start() end end)
    end
end)
