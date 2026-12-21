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
local LOOP_STOPS = 16

local function Cluster(points, maxPoints)
    -- merge nearby spots into patches (3% of the map)
    local patches = {}
    for _, p in ipairs(points) do
        local hit
        for _, c in ipairs(patches) do
            local dx, dy = c.x - p.x, c.y - p.y
            if dx * dx + dy * dy < 0.0009 then hit = c break end
        end
        if hit then
            hit.n = hit.n + (p.n or 1)
        else
            patches[#patches + 1] = { x = p.x, y = p.y, n = p.n or 1 }
        end
    end
    if #patches <= maxPoints then return patches end
    -- too many: keep the ones around the busiest part of the zone, so the
    -- loop stays one tight area instead of crossing the whole map
    local best, bestSum
    for _, a in ipairs(patches) do
        local sum = 0
        for _, b in ipairs(patches) do
            local dx, dy = a.x - b.x, a.y - b.y
            if dx * dx + dy * dy < 0.0225 then sum = sum + b.n end -- within 15% of the map
        end
        if not bestSum or sum > bestSum then best, bestSum = a, sum end
    end
    table.sort(patches, function(a, b)
        local da = (a.x - best.x) ^ 2 + (a.y - best.y) ^ 2
        local db = (b.x - best.x) ^ 2 + (b.y - best.y) ^ 2
        return da < db
    end)
    while #patches > maxPoints do table.remove(patches) end
    return patches
end

-- Yards between two spots on one map (map units when the game can't say).
local function Gap(a, b, map)
    local ca, ax, ay = Places.World(map, a.x, a.y)
    local cb, bx, by = Places.World(map, b.x, b.y)
    if ca and cb and ca == cb then return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2), true end
    return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) * 4000, false
end

-- The shortest walk through every stop and back to the start: nearest
-- stop first, then untangle any two legs that cross (2-opt).
local function OrderLoop(points, map)
    local n = #points
    if n < 3 then return points end
    local d = {}
    for i = 1, n do
        d[i] = {}
        for j = 1, n do d[i][j] = i == j and 0 or (d[j] and d[j][i]) or Gap(points[i], points[j], map) end
    end
    local order, used = { 1 }, { [1] = true }
    for _ = 2, n do
        local last, pick, pd = order[#order], nil, math.huge
        for j = 1, n do if not used[j] and d[last][j] < pd then pick, pd = j, d[last][j] end end
        order[#order + 1], used[pick] = pick, true
    end
    local improved, rounds = true, 0
    while improved and rounds < 50 do
        improved, rounds = false, rounds + 1
        for i = 1, n - 2 do
            for k = i + 1, n - 1 do
                local a, b, c, e = order[i], order[i + 1], order[k], order[k + 1]
                if d[a][c] + d[b][e] < d[a][b] + d[c][e] - 0.01 then
                    local lo, hi = i + 1, k
                    while lo < hi do order[lo], order[hi] = order[hi], order[lo]; lo, hi = lo + 1, hi - 1 end
                    improved = true
                end
            end
            -- the closing leg back to the start
            local a, b, c, e = order[i], order[i + 1], order[n], order[1]
            if i > 1 and d[a][c] + d[b][e] < d[a][b] + d[c][e] - 0.01 then
                local lo, hi = i + 1, n
                while lo < hi do order[lo], order[hi] = order[hi], order[lo]; lo, hi = lo + 1, hi - 1 end
                improved = true
            end
        end
    end
    local out = {}
    for i, k in ipairs(order) do out[i] = points[k] end
    return out
end
Guide.OrderLoop = OrderLoop

-- One lap: yards and minutes on foot (7 yd/s, plus about 4 s a stop to gather).
function Guide.LoopStats(loop)
    if not loop or #loop < 2 then return nil end
    local yards, real = 0, true
    for i = 1, #loop do
        local a, b = loop[i], loop[i % #loop + 1]
        local g, ok = Gap(a, b, a.map or b.map)
        yards, real = yards + g, real and ok
    end
    local mins = math.max(1, math.floor((yards / 7 + #loop * 4) / 60 + 0.5))
    return #loop, real and yards or nil, mins
end

function Guide.LoopText(loop)
    local stops, yards, mins = Guide.LoopStats(loop)
    if not stops then return "" end
    if yards then
        local y = yards >= 1000 and string.format("%d,%03d", math.floor(yards / 1000), math.floor(yards % 1000)) or tostring(math.floor(yards + 0.5))
        return string.format("%d stops, %s yd, about %d min a lap%s.", stops, y, mins, loop[1].from and loop[1].from ~= "" and (" (spots: " .. loop[1].from .. ")") or "")
    end
    return string.format("%d stops in one loop%s.", stops, loop[1].from and loop[1].from ~= "" and (" (spots: " .. loop[1].from .. ")") or "")
end

Guide.LEARN_BEFORE_ARROW = 3

-- How many times you've gathered with this profession on this map.
function Guide.Gathered(prof, map)
    local n = 0
    for _, s in ipairs(ns.Learn.Spots(prof, map)) do n = n + (s[3] or 1) end
    return n
end

-- Minimap tracking for a gathering profession: the button on the step.
local TRACKING = { Mining = "Find Minerals", Herbalism = "Find Herbs" }
Guide.TRACKING = TRACKING
local function TrackingIndex(name)
    local M = C_Minimap
    if not (M and M.GetNumTrackingTypes and M.GetTrackingInfo) then return nil end
    local ok, n = pcall(M.GetNumTrackingTypes)
    for i = 1, ok and n or 0 do
        local okI, info = pcall(M.GetTrackingInfo, i)
        if okI and type(info) == "table" and info.name == name then return i, info.active end
    end
end
function Guide.TrackingOn(prof)
    local name = TRACKING[prof or ""]
    if not name then return false end
    local _, active = TrackingIndex(name)
    return active and true or false
end
function Guide.TurnOnTracking(prof)
    local name = TRACKING[prof or ""]
    if not name then return end
    local i, active = TrackingIndex(name)
    if i and not active and C_Minimap.SetTracking then pcall(C_Minimap.SetTracking, i, true) end
    if not Guide.TrackingOn(prof) then
        ns.Print(string.format("I couldn't switch it on for you: open your spellbook and click %s, or use the magnifying glass by the minimap.", name))
    end
end

-- A gathering step with no arrow yet: the button and the plain words.
function Guide.NoSpotsText(prof, map, nodes)
    local gathered = #ns.Learn.Spots(prof, map)
    local zone = Places.MapName(map) or "this zone"
    local what = (nodes and nodes[1]) or (prof == "Mining" and "ore" or "herbs")
    local verb = prof == "Mining" and "mine" or "pick"
    local gmNote = ns.GatherMate and ns.GatherMate.MissingText()
    return string.format("Coinwright doesn't know where the %s is in %s yet, so there's no arrow. Nothing is guessed.", what, zone)
            .. (gmNote and (" " .. gmNote) or ""),
        string.format("1. Turn on %s (button below). 2. Look for yellow dots on the minimap and walk to the nearest. 3. Every node you %s is remembered, on all your characters. %d different spots remembered here: the arrow starts once you've found %d.",
            TRACKING[prof] or "tracking", verb, gathered, Guide.LEARN_BEFORE_ARROW)
end

local function NoArrow(step, prof, map, nodes)
    step.noArrow, step.place, step.loop = true, nil, nil
    local first, how = Guide.NoSpotsText(prof, map, nodes)
    step.what = (step.what and step.what ~= "" and (step.what .. " ") or "") .. first
    if not TRACKING[prof or ""] then
        -- monsters and fishing: nothing to learn from, just say so
        step.noArrow = nil
        return step
    end
    step.how = how
    step.look = prof == "Mining" and "ore veins on the minimap (yellow dots)" or "herbs on the minimap (yellow dots)"
    if TRACKING[prof] then
        step.action = Guide.TrackingOn(prof) and (TRACKING[prof] .. " is on") or TRACKING[prof]
        step.onAction = function() Guide.TurnOnTracking(prof); step.action = Guide.TrackingOn(prof) and (TRACKING[prof] .. " is on") or TRACKING[prof] end
    end
    return step
end
Guide.NoArrow = NoArrow

function Guide.FarmLoop(prof, map, tier)
    local points, learned = {}, 0
    for _, s in ipairs(ns.Learn.Spots(prof, map)) do
        points[#points + 1] = { x = s[1], y = s[2], n = (s[3] or 1) * 3 } -- your own spots count extra
        learned = learned + 1
    end
    if Places.HasQuestie() then
        if prof == "Skinning" then
            local rec = ns.Character.GetCurrent() or {}
            for _, s in ipairs(Places.BeastSpots(map, (rec.level or 1) + 2, rec.faction)) do points[#points + 1] = { x = s.x, y = s.y, n = 1 } end
        elseif prof ~= "Fishing" then
            for _, s in ipairs(Places.NodeSpots(tier.nodes, map)) do points[#points + 1] = { x = s.x, y = s.y, n = 1 } end
        end
    end
    -- GatherMate2's veins and herbs, read live (Joey installs it himself)
    local gm = 0
    for _, s in ipairs(ns.GatherMate and ns.GatherMate.Spots(prof, tier and tier.nodes, map) or {}) do
        points[#points + 1] = { x = s.x, y = s.y, n = 1 }
        gm = gm + 1
    end
    local known = #points
    local loop = OrderLoop(Cluster(points, LOOP_STOPS), map)
    local source = learned > 0 and "learned" or gm > 0 and "gathermate" or (#loop > 0 and "questie" or "unknown")
    -- where the stops come from, for the step and the report
    local fromParts = {}
    if gm > 0 then fromParts[#fromParts + 1] = "GatherMate2" end
    if learned > 0 then fromParts[#fromParts + 1] = "yours" end
    if #points - learned - gm > 0 then fromParts[#fromParts + 1] = "Questie" end
    local from = table.concat(fromParts, " + ")
    -- Joey (1.7.2): never point at a guess. Questie's and GatherMate2's spots
    -- count at once; with only your own, the arrow waits until you've gathered three times here.
    local questiePoints = #points - learned
    local gathered = Guide.Gathered(prof, map)
    -- three different spots, not one vein mined three times (Joey, 1.7.3 report)
    if #loop == 0 or (questiePoints == 0 and learned < Guide.LEARN_BEFORE_ARROW) then
        return {}, "unknown", gathered, known
    end
    local name = Places.MapName(map)
    for i, p in ipairs(loop) do
        p.map, p.name, p.title = map, name, string.format("Patch %d of %d", i, #loop)
        p.source, p.from = source, from
        -- "n" marks a world point for the arrow: keep the patch weight under another name
        p.weight, p.n = p.n, nil
    end
    return loop, source, gathered, known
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
                    if not r or (r.classTrainedAt or 0) < level then return false end
                    -- visited: done once nothing marked Train is left that you can pay for
                    local money = GetMoney and GetMoney() or 0
                    for _, sp in ipairs(ns.Mentor and ns.Mentor.Available(r, true) or {}) do
                        if (sp.cost or 0) <= money then return false end
                    end
                    return true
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

local function MailStep(rec, steps)
    local fromAlt = ns.Mail and ns.Mail.WaitingFor()
    if not fromAlt and (not HasNewMail or not HasNewMail()) then return end
    local place = Places.Find("mailbox", rec)
    local d = place and Places.Measure(place)
    if not d or d > 800 then return end -- only when one's close by
    steps[#steps + 1] = {
        id = "mail", kind = "mail", place = place,
        title = "Collect your mail",
        what = "Open the mailbox and take everything out.",
        why = fromAlt and string.format("%s sent you %s.", fromAlt.from or "Your other character", fromAlt.what or "items")
            or "Gold from Auction House sales, and anything that didn't sell, waits in your mail. It doesn't count until you collect it.",
        how = "Click the mailbox, then Open All (or click each letter and take the gold and items).",
        look = "a mailbox: a small post box on a pole, usually by the inn, the bank or the Auction House",
        progress = function() return "" end,
        done = function() return not (ns.Mail and ns.Mail.WaitingFor()) and not (HasNewMail and HasNewMail()) end,
    }
end

---------------------------------------------------------------------------
-- Tools: gathering and some crafting need one in your bags
---------------------------------------------------------------------------
-- ids: any of these will do; buy: what a vendor sells for it
Guide.TOOLS = {
    Mining = { name = "Mining Pick", ids = { 2901, 20723, 40772, 40892 }, buy = { 2901 } },
    Skinning = { name = "Skinning Knife", ids = { 7005, 12709, 19901, 40772, 40893 }, buy = { 7005 } },
    Fishing = { name = "Fishing Pole", ids = { 6256, 6365, 6366, 6367, 12225, 19022, 19970, 25978, 44050 }, buy = { 6256 } },
    Blacksmithing = { name = "Blacksmith Hammer", ids = { 5956, 40772, 40893 }, buy = { 5956 } },
    Engineering = { name = "Arclight Spanner", ids = { 6219, 40772 }, buy = { 6219 } },
}

function Guide.HasTool(key)
    local t = Guide.TOOLS[key]
    if not t then return true end
    local count = C_Item and C_Item.GetItemCount or GetItemCount
    local equipped = C_Item and C_Item.IsEquippedItem or IsEquippedItem
    for _, id in ipairs(t.ids) do
        local okC, n = pcall(count, id)
        if okC and type(n) == "number" and n > 0 then return true end
        if equipped then
            local okE, e = pcall(equipped, id)
            if okE and e then return true end
        end
    end
    return false
end

-- A step to buy the tool first, when it's missing. Returns the step (also added to steps).
local function ToolStep(rec, key, steps)
    local t = Guide.TOOLS[key]
    if not t or Guide.HasTool(key) then return nil end
    for _, st in ipairs(steps) do if st.id == "tool:" .. key then return st end end
    local place = Places.VendorFor and Places.VendorFor(t.buy, rec)
    if not place then place = Places.Find("supplies", rec) end
    local step = {
        id = "tool:" .. key, kind = "tool", place = place, profKey = key,
        title = "Buy a " .. t.name,
        what = string.format("Buy a %s from %s%s.", t.name, place and place.name or "a trade supplies vendor",
            place and place.title and (" <" .. place.title .. ">") or ""),
        why = string.format("%s needs a %s in your bags. Without it the %s does nothing.", key, t.name,
            key == "Fishing" and "fishing spell" or key == "Mining" and "ore vein" or key == "Skinning" and "skinning" or "recipe"),
        how = "Talk to the vendor, find it in their list and right-click it to buy one. It stays in your bags; you never need a second.",
        look = place and place.name and (place.name .. (place.title and (", with <" .. place.title .. "> under the name") or ""))
            or "a vendor with <Trade Supplies> under the name; any city guard can mark one on your map",
        progress = function() return "" end,
        done = function() return Guide.HasTool(key) end,
    }
    steps[#steps + 1] = step
    return step
end
Guide.ToolStep = ToolStep

local function GatherStep(rec, prof, key, steps)
    ToolStep(rec, key, steps)
    local tierPlace, tier = Places.FarmSpot(key, prof.rank, rec)
    if not tierPlace then return end
    local target = math.min(prof.maxRank or 75, tier.max)
    if (prof.rank or 0) >= target then target = prof.maxRank end
    local capped = (prof.rank or 0) >= (prof.maxRank or 0)
    local loop, source, _, known = Guide.FarmLoop(key, tierPlace.map, tier)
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

    local why_ = Places.nodeWhy or {}
    local nodeInfo = (key == "Skinning" and (why_["beasts:" .. tostring(tierPlace.map)] or "not asked") or Places.NodeWhy(tier.nodes, tierPlace.map))
        .. (why_.ownIndex and string.format("; own name index of %d objects", why_.ownIndex) or "")
        .. (why_.error and ("; QuestieDB error: " .. why_.error) or "")
        .. string.format("; your own spots here: %d", #ns.Learn.Spots(key, tierPlace.map))
    local step = {
        id = "gather:" .. key, kind = "gather", loop = loop, nodeInfo = nodeInfo, tier = tier, prof = prof.skillLine, map = tierPlace.map, profKey = key,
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
    if source == "unknown" then
        NoArrow(step, key, tierPlace.map, tier.nodes)
    elseif loop and loop[2] then
        step.how = Guide.LoopText(loop) .. " " .. step.how
        step.loopKnown = known
    end
    steps[#steps + 1] = step
end

---------------------------------------------------------------------------
-- Crafting: what you need, and two ways to get it (buy or farm)
---------------------------------------------------------------------------
local Mats = ns.MaterialData

local function Bags() return ns.Items.ReadBags() end

-- How sure a recipe's skill point is, from its colour right now. The
-- profession window's own answer wins when it's open (it's live).
local function LiveDifficulty(recipeID, stored)
    local TS = C_TradeSkillUI
    if TS and TS.GetRecipeInfo and TS.IsTradeSkillReady and TS.IsTradeSkillReady() then
        local ok, info = pcall(TS.GetRecipeInfo, recipeID)
        if ok and info and info.relativeDifficulty ~= nil and ns.IsReadable(info.relativeDifficulty) then
            return info.relativeDifficulty
        end
    end
    return stored
end
Guide.LiveDifficulty = LiveDifficulty

local COLOUR = { [0] = "orange", [1] = "yellow", [2] = "green", [3] = "grey" }
Guide.COLOUR = COLOUR

-- The cheapest recipe of a colour (0 orange, 1 yellow).
local function Cheapest(book, colour)
    local best, bestCost
    for recipeID, recipe in pairs(book) do
        if LiveDifficulty(recipeID, recipe.d) == colour then
            local eval = ns.Advisor.EvaluateRecipe(recipe)
            local cost = eval.skill and eval.skill.perPoint or (eval.cost or math.huge)
            if not bestCost or cost < bestCost then best, bestCost = recipeID, cost end
        end
    end
    return best, bestCost
end

-- Picks the recipe to level with and works out every material.
-- Orange recipes always give a point, so they come first. The choice is
-- kept as a "batch" (recipe + target skill) until you reach the target or
-- the recipe stops being orange, so crafting one doesn't restart the plan.
function Guide.CraftInfo(rec, prof)
    local book = rec.recipes and rec.recipes[prof.skillLine]
    if not book then return nil end
    local key = ProfKey(prof) or tostring(prof.skillLine)
    local s = State()
    s.batch = s.batch or {}
    local rank = prof.rank or 0
    local batch = s.batch[key]
    local orangeID, orangeCost = Cheapest(book, 0)
    if batch then
        local d = book[batch.id] and LiveDifficulty(batch.id, book[batch.id].d)
        local stale = not d or d >= 2 or rank >= batch.target or rank < batch.start
            or (d == 1 and orangeID ~= nil) -- an orange one is back on offer: always prefer it
        if stale then batch, s.batch[key] = nil, nil end
    end
    if not batch then
        local id, cost = orangeID, orangeCost
        if not id then id, cost = Cheapest(book, 1) end
        if not id then return nil end
        batch = { id = id, start = rank, target = math.min(prof.maxRank or 0, rank + 10), cost = cost }
        if batch.target <= rank then return nil end
        s.batch[key] = batch
    end
    local r = book[batch.id]
    local d = LiveDifficulty(batch.id, r.d)
    local learned = ns.Learn.PointsPerCraft(batch.id)
    local perCraft = d == 0 and 1 or (learned or 0.5)
    local count = math.max(1, math.ceil((batch.target - rank) / perCraft))
    local info = { id = batch.id, recipe = r, name = r.n or ns.Items.GetName(r.o), count = count, target = batch.target,
        colour = COLOUR[d] or "unknown", sure = d == 0, perPoint = batch.cost, needs = {}, buyCost = 0,
        shortAny = false, bankAny = false, unknownPrice = false, skillLine = prof.skillLine }
    local bags, bank = Bags(), ns.Items.GetBank()
    for itemID, per in pairs(r.r or {}) do
        local name = Mats.Name(itemID, ns.Items.GetName(itemID))
        local need = per * count
        local inBags, inBank = bags[itemID] or 0, bank[itemID] or 0
        local fromBank = math.min(inBank, math.max(0, need - inBags))
        local short = math.max(0, need - inBags - fromBank)
        local unit, source = ns.Prices.GetCost(itemID)
        if Mats.vendor[name] then source = "vendor" end
        if short > 0 then
            info.shortAny = true
            if unit then info.buyCost = info.buyCost + unit * short else info.unknownPrice = true end
        end
        if fromBank > 0 then info.bankAny = true end
        info.needs[#info.needs + 1] = { itemID = itemID, name = name, need = need, bags = inBags, fromBank = fromBank,
            short = short, unit = unit, source = source or "ah", mat = Mats.items[name] }
    end
    table.sort(info.needs, function(a, b) return a.name < b.name end)
    info.purse = ns.Goals and ns.Goals.Purse() or GetMoney()
    info.affordable = info.buyCost <= info.purse
    return info
end

local function Count(bags, n)
    if n.itemID then return bags[n.itemID] or 0 end
    local total = 0
    for itemID, c in pairs(bags) do
        if ns.Items.GetName(itemID) == n.name then total = total + c end
    end
    return total
end

local function HaveAll(list)
    local bags = Bags()
    for _, n in ipairs(list) do
        if Count(bags, n) < n.need then return false end
    end
    return true
end

local function ListText(list, field, priced)
    local parts = {}
    for _, n in ipairs(list) do
        local amount = n[field]
        if amount and amount > 0 then
            local text = string.format("%d %s", amount, n.name)
            if priced and n.unit then text = text .. " (~" .. Money(n.unit * amount) .. ")" end
            parts[#parts + 1] = text
        end
    end
    return table.concat(parts, ", ")
end

local function KnowsProf(rec, key)
    for _, prof in ipairs(rec.professions or {}) do
        local k = ProfKey(prof)
        if k == key then return prof end
    end
end

-- The safest, nearest zone from a list for this character.
local function PickZone(rec, zones)
    local enemy = rec.faction == "Alliance" and "H" or rec.faction == "Horde" and "A" or nil
    local level = rec.level or 1
    local safe, risky = {}, {}
    for _, map in ipairs(zones or {}) do
        local info = Data.maps[map]
        if not info or info.side ~= enemy then
            local lv = Data.levels[map]
            local p = { map = map, x = 0.5, y = 0.5, name = Places.MapName(map), levels = lv }
            if not lv or lv[1] <= level + 3 then safe[#safe + 1] = p else risky[#risky + 1] = p end
        end
    end
    local pool = #safe > 0 and safe or risky
    local best, bestD
    for _, p in ipairs(pool) do
        local d = Places.Measure(p)
        if d and (not bestD or d < bestD) then best, bestD = p, d end
    end
    best = best or pool[1]
    if best then best.danger = #safe == 0 end
    return best
end

local function CraftDoneCheck(prof, info)
    return function()
        local p = CurrentProf(prof.skillLine)
        if p and (p.rank or 0) >= info.target then return true end
        local now = ns.Character.GetCurrent()
        local book = now and now.recipes and now.recipes[prof.skillLine]
        local r = book and book[info.id]
        if not r then return true end
        local d = LiveDifficulty(info.id, r.d) or 0
        -- turned green or grey, or an orange one went yellow: time for a new recipe
        return d >= 2 or (info.sure and d >= 1)
    end
end

local function SkillProgress(prof, target)
    return function()
        local p = CurrentProf(prof.skillLine)
        return string.format("Skill %d / %d", p and p.rank or 0, target)
    end
end

local function BagProgress(list)
    return function()
        local bags, have, need = Bags(), 0, 0
        for _, n in ipairs(list) do
            have = have + math.min(Count(bags, n), n.need)
            need = need + n.need
        end
        return string.format("%d / %d gathered", have, need)
    end
end

local function BankStep(rec, key, info, steps)
    local list = {}
    for _, n in ipairs(info.needs) do if n.fromBank > 0 then list[#list + 1] = n end end
    if #list == 0 then return end
    local place = Places.Find("bank", rec)
    steps[#steps + 1] = {
        id = "bank:" .. key, kind = "bank", place = place,
        title = "Fetch materials from your bank",
        what = "Take out " .. ListText(list, "fromBank") .. ".",
        why = "You already own these. No point buying or farming them again.",
        how = "Talk to a banker" .. (place and place.name and (" (" .. place.name .. ")") or "") .. " and drag them into your bags.",
        look = "a banker: look for the bank building and the NPCs with <Banker> under their names",
        progress = BagProgress(list), done = function() return HaveAll(list) end,
    }
end

local function BuyStep(rec, key, list, source, steps)
    if #list == 0 then return end
    local vendor = source == "vendor"
    local place = Places.Find(vendor and "supplies" or "auction", rec)
    local total = 0
    for _, n in ipairs(list) do total = total + (n.unit or 0) * n.short end
    steps[#steps + 1] = {
        id = (vendor and "vendor:" or "buy:") .. key, kind = "buy", place = place,
        title = vendor and "Buy from a trade supplies vendor" or "Buy materials at the Auction House",
        what = "Buy " .. ListText(list, "short", true) .. ".",
        why = (list[1].reason and ("You can't farm these: " .. list[1].reason .. ". ") or "")
            .. (vendor and "Vendors sell them at a fixed low price."
            or string.format("Based on your last scan this costs about %s.", Money(total))),
        how = vendor and "Merchants with <Trade Supplies> under their names sell them."
            or "Search each item by name and buy the cheapest stacks first. Don't buy more than you need.",
        look = vendor and "an NPC with <Trade Supplies> under the name" or "the Auction House: auctioneers stand at the counters inside",
        progress = BagProgress(list), done = function() return HaveAll(list) end,
    }
end

-- Turns a source's spots into a farming loop the arrow walks round.
local function LoopFromSource(src, profForLearning, nodeName)
    local GMod = ns.GatherMate
    if profForLearning and GMod and #GMod.Spots(profForLearning, { nodeName }, src.map) > 0 then
        local loop = Guide.FarmLoop(profForLearning, src.map, { nodes = { nodeName } })
        if loop[2] then return loop end
    end
    if src.spots and #src.spots >= 3 then
        local points = {}
        for _, s in ipairs(src.spots) do points[#points + 1] = { x = s.x, y = s.y, n = 1 } end
        for _, s in ipairs(profForLearning and ns.Learn.Spots(profForLearning, src.map) or {}) do
            points[#points + 1] = { x = s[1], y = s[2], n = (s[3] or 1) * 3 }
        end
        local loop = OrderLoop(Cluster(points, LOOP_STOPS), src.map)
        local name = Places.MapName(src.map)
        for i, p in ipairs(loop) do
            p.map, p.name, p.title, p.source = src.map, name, string.format("Spot %d of %d", i, #loop), "questie"
            p.weight, p.n = p.n, nil -- "n" would read as a world point
        end
        if #loop >= 2 then return loop end
    end
    return (Guide.FarmLoop(profForLearning or "Loot", src.map, { nodes = { nodeName } }))
end

-- Can this character pick up a profession? Fishing and Cooking never use
-- a slot; the others need one of the two primary slots free.
local function CanLearn(rec, prof)
    if prof == "Fishing" or prof == "Cooking" or prof == "First Aid" then return true end
    local used = 0
    for _, p in ipairs(rec.professions or {}) do
        local _, info = ProfKey(p)
        if info and info.kind == "primary" then used = used + 1 end
    end
    return used < 2
end
Guide.CanLearn = CanLearn

-- For each missing material: how the farm option gets it, and why.
-- Each decision: { n, name, need, action = "gather" | "learn" | "vendor" | "ah",
--                  src, prof, reason }
function Guide.FarmPlan(rec, info)
    local knows = function(p) return p and KnowsProf(rec, p) ~= nil end
    local out = {}
    local function Decide(n, name, itemID, need)
        local src = ns.Sources.Find(itemID, name, rec, knows)
        local d = { n = n, name = src.name or name, need = need, src = src }
        if src.how == "vendor" then
            d.action, d.reason = "vendor", src.reason
        elseif src.how == "unknown" or not src.map then
            d.action, d.reason = "ah", src.reason or "I don't know anywhere in the world that has it"
        elseif src.missingProf then
            if src.mobs then
                d.action, d.src = "gather", src.mobs
                d.src.zoneName = ns.Places.MapName(src.mobs.map)
                d.src.levels = Data.levels[src.mobs.map]
                d.note = string.format("you don't have %s, so we'll take it from monsters instead", src.missingProf)
            elseif CanLearn(rec, src.missingProf) then
                d.action, d.prof = "learn", src.missingProf
                d.reason = string.format("you need %s to gather it; I'll take you to learn it first (it's cheap)", src.missingProf)
            else
                d.action = "ah"
                d.reason = string.format("it needs %s and both your profession slots are full", src.missingProf)
            end
        else
            d.action = "gather"
        end
        out[#out + 1] = d
        return d
    end
    for _, n in ipairs(info.needs) do
        if n.short > 0 then
            local src = ns.Sources.Find(n.itemID, n.name, rec, knows)
            if src.how == "smelt" then
                local oreNeed = math.ceil(n.short * (src.per or 1))
                n.make, n.per = src.make, src.per
                for _, ore in ipairs({ src.ore, src.also }) do
                    local d = Decide(n, ore, nil, oreNeed)
                    d.smeltInto = n
                end
            else
                Decide(n, n.name, n.itemID, n.short)
            end
        end
    end
    return out
end

-- One line per material, for the buy-or-farm question and /coinwright plan.
function Guide.FarmPreview(plan)
    local lines, farmable = {}, 0
    for _, d in ipairs(plan) do
        local where = d.src and d.src.zoneName
        if d.action == "gather" or d.action == "learn" then
            farmable = farmable + 1
            lines[#lines + 1] = string.format("%d %s: %s in %s%s", d.need, d.name,
                d.src.how == "loot" and "loot monsters" or d.src.how == "fish" and "fish" or "gather", where or "?",
                d.action == "learn" and (" (learn " .. d.prof .. " first)") or (d.note and (" (" .. d.note .. ")") or ""))
        else
            lines[#lines + 1] = string.format("%d %s: must buy (%s)", d.need, d.name, d.reason or "?")
        end
    end
    return lines, farmable
end

local function LearnStep(rec, prof, steps, seen)
    if seen[prof] then return end
    seen[prof] = true
    local place = Places.Find("prof:" .. prof, rec)
    steps[#steps + 1] = {
        id = "learn:" .. prof, kind = "learn", place = place,
        title = "Learn " .. prof,
        what = string.format("Visit the %s trainer%s and learn Apprentice %s.", prof,
            place and place.name and (" (" .. place.name .. ")") or "", prof),
        why = string.format("You need %s to gather what you're farming, and it levels up while you farm.", prof),
        how = "It costs about 10 silver. Click the trainer, pick Apprentice " .. prof .. ", press Train."
            .. (prof == "Mining" and " Then buy a Mining Pick from a trade supplies vendor or blacksmith nearby." or "")
            .. (prof == "Skinning" and " Then buy a Skinning Knife from a trade supplies vendor or leatherworker nearby." or "")
            .. (prof == "Fishing" and " Then buy a Fishing Pole from the fishing supplies vendor nearby." or ""),
        look = place and place.title and place.name and (place.name .. ", with <" .. place.title .. "> under the name")
            or ("an NPC with <" .. prof .. " Trainer> under the name. Lost? Ask any city guard and they'll mark it on your map"),
        progress = function() return "" end,
        done = function()
            local r = ns.Character.GetCurrent()
            return r and KnowsProf(r, prof) ~= nil
        end,
    }
end

local function FarmSteps(rec, key, info, steps)
    local buyAH, buyVendor, learned = {}, {}, {}
    local gathers = {}
    for _, d in ipairs(Guide.FarmPlan(rec, info)) do
        local n = d.n
        if d.action == "vendor" then
            n.reason = d.reason
            buyVendor[#buyVendor + 1] = n
        elseif d.action == "ah" then
            n.reason = d.reason
            if not d.smeltInto then buyAH[#buyAH + 1] = n end
            if d.smeltInto then
                buyAH[#buyAH + 1] = { name = d.name, need = d.need, short = d.need, reason = d.reason }
            end
        else
            if d.action == "learn" then LearnStep(rec, d.prof, steps, learned) end
            gathers[#gathers + 1] = d
        end
    end
    -- nearest zone first, so the trip is one sweep instead of back and forth
    table.sort(gathers, function(a, b)
        local da = Places.Measure({ map = a.src.map, x = 0.5, y = 0.5 }) or 1e9
        local db = Places.Measure({ map = b.src.map, x = 0.5, y = 0.5 }) or 1e9
        return da < db
    end)
    local smelted = {}
    for _, d in ipairs(gathers) do
        local src, gatherName, gatherNeed = d.src, d.name, d.need
        local prof = src.prof
        local verb = src.how == "loot" and "Collect" or src.how == "fish" and "Fish up"
            or (prof == "Skinning" and "Skin for" or "Gather")
        local loop = LoopFromSource(src, prof, src.node or gatherName)
        local how
        if src.how == "loot" then
            how = "Follow the arrow from spot to spot. Pull the monsters one at a time and loot every body; drops are random, so keep going until the counter is full."
        elseif src.how == "fish" then
            how = Data.strategy.Fishing or ""
        else
            how = (Data.strategy[prof] or "") .. " Turn on Find Herbs or Find Minerals (spellbook) so the nodes show as dots on your minimap."
        end
        if src.danger and src.levels then
            how = string.format("Careful: monsters here are level %d-%d. Stick to the edges. ", src.levels[1], src.levels[2]) .. how
        end
        local itemID = (not d.smeltInto) and d.n.itemID or nil
        for id, nm in pairs(Mats.ids) do if nm == gatherName then itemID = id end end
        local target = { itemID = itemID, name = gatherName, need = d.smeltInto and gatherNeed or d.n.need }
        if loop and not loop[1] then loop = nil end
        local farmStep = {
            id = "farm:" .. key .. ":" .. gatherName, kind = "gather", loop = loop, map = src.map, profKey = prof,
            tier = { nodes = { src.node or gatherName } },
            title = string.format("%s %d %s in %s", verb, gatherNeed, gatherName, src.zoneName or "?"),
            what = string.format("Go to %s and %s %d %s.", src.zoneName or "?", verb:lower(), gatherNeed, gatherName),
            why = string.format("It's free, and you need it to craft %s for your %s.", info.name, key)
                .. (d.note and (" (" .. d.note .. ")") or ""),
            how = how,
            look = src.look,
            progress = BagProgress({ target }),
            done = function() return HaveAll({ target }) end,
        }
        if not loop then
            NoArrow(farmStep, prof or "Loot", src.map, { gatherName })
        elseif loop[2] and TRACKING[prof or ""] then
            farmStep.how = Guide.LoopText(loop) .. " " .. farmStep.how
        end
        steps[#steps + 1] = farmStep
        if d.smeltInto and not smelted[d.smeltInto.name] then
            smelted[d.smeltInto.name] = true
            local bar = d.smeltInto
            if bar.make == "tailor" then
                steps[#steps + 1] = {
                    id = "smelt:" .. key .. ":" .. bar.name, kind = "read", openProf = CurrentProf(197) or { skillLine = 197, name = "Tailoring" },
                    title = "Make " .. bar.name,
                    what = string.format("Open Tailoring and make %d %s from your %s.", bar.need, bar.name, gatherName),
                    why = string.format("The recipe uses bolts, and Tailoring turns cloth into bolts anywhere: %d %s per bolt.", bar.per or 1, gatherName),
                    how = "Press Open below, find " .. bar.name .. " in the list and press Create All. No trainer or forge needed.",
                    progress = BagProgress({ bar }), done = function() return HaveAll({ bar }) end,
                }
            else
            steps[#steps + 1] = {
                id = "smelt:" .. key .. ":" .. bar.name, kind = "smelt", place = Places.Find("forge", rec),
                title = "Smelt " .. bar.name,
                what = string.format("Smelt your ore into %d %s at a forge.", bar.need, bar.name),
                why = "Recipes use bars, not raw ore.",
                how = "Stand next to the forge, open Smelting from your spellbook and press Smelt All.",
                look = "a forge: a glowing furnace, usually beside an anvil (every capital and most towns have one)",
                progress = BagProgress({ bar }), done = function() return HaveAll({ bar }) end,
            }
            end
        end
    end
    BuyStep(rec, key, buyVendor, "vendor", steps)
    BuyStep(rec, key, buyAH, "ah", steps)
end

-- When none of your recipes is orange, the trainer probably has new ones.
local function RecipeTrainStep(rec, prof, key, steps)
    local place = Places.Find("prof:" .. key, rec)
    steps[#steps + 1] = {
        id = "recipes:" .. key, kind = "train", place = place, prof = prof.skillLine,
        title = "Learn new " .. (prof.name or key) .. " recipes",
        what = string.format("None of your %s recipes is orange, so no craft is sure to give a point. Visit the trainer for new ones.", prof.name or key),
        why = "Orange recipes give a skill point every single time. Yellow ones only sometimes.",
        how = "Learn the cheapest recipes the trainer shows. I'll pick the best one the moment you open your profession window again.",
        look = place and place.name and place.title and (place.name .. ", with <" .. place.title .. "> under the name") or nil,
        progress = function() return "" end,
        done = function()
            local r = ns.Character.GetCurrent()
            local book = r and r.recipes and r.recipes[prof.skillLine]
            if book ~= nil and Cheapest(book, 0) ~= nil then return true end
            return Guide.TrainerHadNothing(r, prof, key)
        end,
    }
end

-- You visited this profession's trainer at your current skill and still
-- have no orange recipe: then (and only then) a yellow one is the best there is.
function Guide.TrainerHadNothing(rec, prof, key)
    local seen = rec and rec.profTrainerSeen and rec.profTrainerSeen[key]
    local p = CurrentProf(prof.skillLine) or prof
    return seen ~= nil and seen == (p.rank or 0)
end

local function CraftStep(rec, prof, key, steps)
    if (prof.rank or 0) >= (prof.maxRank or 0) then return end
    if ToolStep(rec, key, steps) then return end -- the tool first; the crafting plan comes after
    local book = rec.recipes and rec.recipes[prof.skillLine]
    if not book or not next(book) then
        steps[#steps + 1] = {
            id = "read:" .. key, kind = "read", prof = prof.skillLine, openProf = prof,
            title = "Open your " .. (prof.name or key) .. " window",
            what = string.format("Open your %s window once.", prof.name or key),
            why = "So I can read your recipes and work out the cheapest way to level it.",
            how = "Press the Open button below, or click the profession in your spellbook.",
            progress = function() return "" end,
            done = function()
                local r = ns.Character.GetCurrent()
                return r and r.recipes and r.recipes[prof.skillLine] and next(r.recipes[prof.skillLine]) ~= nil
            end,
        }
        return
    end
    local info = Guide.CraftInfo(rec, prof)
    if not info then
        RecipeTrainStep(rec, prof, key, steps)
        return
    end
    -- Orange only: a skill point every time. Yellow comes in only when the
    -- trainer had nothing new for you at this skill.
    if not info.sure and not Guide.TrainerHadNothing(rec, prof, key) then
        RecipeTrainStep(rec, prof, key, steps)
        return
    end
    local s = State()
    s.craftChoice = s.craftChoice or {}
    local choiceKey = key .. ":" .. tostring(info.id) .. ":" .. info.target
    local choice = s.craftChoice[choiceKey]

    if info.shortAny and not choice then
        local scanned = ns.Prices.GetScanInfo()
        local preview, farmable = Guide.FarmPreview(Guide.FarmPlan(rec, info))
        steps[#steps + 1] = {
            id = "choose:" .. key, kind = "choose", prof = prof.skillLine, info = info, choiceKey = choiceKey,
            title = string.format("Buy or farm for %s?", info.name),
            what = string.format("To craft %s %d times you still need %s.", info.name, info.count, ListText(info.needs, "short")),
            why = (info.unknownPrice and "Some prices are unknown: scan the Auction House to fill them in. " or "")
                .. string.format("Buying costs about %s and you carry %s%s.", Money(info.buyCost), Money(info.purse),
                    info.affordable and "" or " (not enough!)")
                .. (info.bankAny and (" You also have " .. ListText(info.needs, "fromBank") .. " in your bank.") or "")
                .. "\nIf you farm:\n  " .. table.concat(preview, "\n  "),
            how = (scanned and "" or "Your Auction House prices are missing, so the cost is a guess. ")
                .. (farmable == 0 and "None of these can be farmed by you right now, so buying is the only way."
                    or "Buying is quick. Farming is free and earns skill in your gathering profession too."),
            choices = {
                { label = "Buy them", value = "buy" },
                { label = farmable > 0 and "Farm them" or "Farm (can't)", value = farmable > 0 and "farm" or "buy" },
            },
            progress = function() return info.affordable and "You can afford it" or "Short on gold" end,
            done = function() return State().craftChoice and State().craftChoice[choiceKey] ~= nil end,
        }
        return
    end

    BankStep(rec, key, info, steps)
    if info.shortAny then
        if choice == "farm" then
            FarmSteps(rec, key, info, steps)
        else
            local ah, vendor = {}, {}
            for _, n in ipairs(info.needs) do
                if n.short > 0 then
                    if n.source == "vendor" or Mats.vendor[n.name] then vendor[#vendor + 1] = n else ah[#ah + 1] = n end
                end
            end
            BuyStep(rec, key, vendor, "vendor", steps)
            BuyStep(rec, key, ah, "ah", steps)
        end
    end
    steps[#steps + 1] = {
        id = "craft:" .. key, kind = "craft", prof = prof.skillLine, profName = prof.name or key,
        craft = { recipeID = info.id, skillLine = prof.skillLine, name = info.name, needs = info.needs },
        title = string.format("Craft %s x%d", info.name, info.count),
        what = string.format("Press Craft below %d times (one click each). Each one is %s, so %s.", info.count, info.colour,
            info.sure and "every craft gives a skill point" or "a point isn't certain every time"),
        why = string.format("It's the cheapest %s recipe you know%s. That takes %s from %d to %d.",
            info.colour, info.perPoint and info.perPoint < math.huge and (": about " .. Money(info.perPoint) .. " a point") or "",
            prof.name or key, prof.rank or 0, info.target),
        how = "I'll tell you after every craft whether the point came. If the recipe turns yellow I'll switch you to an orange one. Sell or keep what you make, as the Market tab says.",
        progress = SkillProgress(prof, info.target),
        done = CraftDoneCheck(prof, info),
        blocked = function() return not HaveAll(info.needs) end,
        targetLeft = function()
            local p = CurrentProf(prof.skillLine)
            local left = info.target - (p and p.rank or 0)
            return math.max(1, info.sure and left or math.ceil(left / 0.5))
        end,
    }
end

-- Forget buy/farm answers, batches and skipped steps.
function Guide.Reset()
    local s = State()
    s.craftChoice, s.batch, s.skipped = {}, {}, {}
    ns.Sources.ClearCache()
    Guide.Invalidate()
    ns.Print("Plan wiped clean. I'll ask you buy-or-farm again.")
    if Guide.IsRunning() then Guide.Next(true) end
    ns.Fire("GUIDE_CHANGED")
end

-- The player's answer to "buy or farm?" (key is the step's choiceKey).
function Guide.Choose(key, value)
    local s = State()
    s.craftChoice = s.craftChoice or {}
    s.craftChoice[key] = value
    Guide.Invalidate()
    if key:find("^dungeon:") then
        if ns.Leveling then ns.Leveling.Changed() end
    else
        ns.Dwarf.Say(value == "farm" and "guideFarm" or "guideBuy", true)
    end
    Guide.Check()
    ns.Fire("GUIDE_CHANGED")
end

-- The whole plan for the current character, best first. Rebuilt at most
-- once a second (it's asked for by several things at once).
local planCache, planTime = nil, -10
function Guide.Invalidate() planCache = nil end

function Guide.BuildPlan()
    if planCache and GetTime() - planTime < 1 then
        local fresh = {}
        for _, step in ipairs(planCache) do if not step.done() then fresh[#fresh + 1] = step end end
        return fresh
    end
    planCache = Guide.BuildPlanNow()
    planTime = GetTime()
    return planCache
end

function Guide.BuildPlanNow()
    local rec = ns.Character.GetCurrent()
    if not rec then return {} end
    local steps = {}
    TrainSteps(rec, steps)
    SellStep(rec, steps)
    MailStep(rec, steps)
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
    -- 1.10.0 (Joey, "quests and leveling only"): gear steps (farm a drop,
    -- buy, craft, save gold for it, the wish lists) are off the route
    if ns.gearOnRoute and ns.Acquire then
        for _, step in ipairs(ns.Acquire.Steps(rec)) do steps[#steps + 1] = step end
    end
    -- professions you agreed to in the advice pop-up: their trainers come first
    local learnSeen = {}
    for _, prof in ipairs(ns.GoldPlan and ns.GoldPlan.ToLearn(rec) or {}) do
        LearnStep(rec, prof, steps, learnSeen)
        steps[#steps].profPick = true
    end
    local s = State()
    local function Keep(step)
        local skippedAt = s.skipped[step.id]
        return not (skippedAt and time() - skippedAt < 3600) and not step.done()
    end
    local out = {}
    -- behind on gold: farm first, the route waits until you're back on target
    local farm = Guide.GoldFarmStep(rec)
    if farm and not Keep(farm) then farm = nil end
    -- the leveling route leads; errands and profession steps fit around it
    local route = Guide.LevelingActive(rec) and ns.Leveling.Plan(rec) or {}
    if #route > 0 then
        local near, later = {}, {}
        for _, step in ipairs(ns.Errands.Steps(rec)) do
            if Keep(step) then if step.near then near[#near + 1] = step else later[#later + 1] = step end end
        end
        local gather = ns.Profile.Get(rec).gather
        local front = {}
        for _, step in ipairs(steps) do
            if Keep(step) and step.goNow then
                front[#front + 1] = step -- "Go now" on a wish list
            elseif Keep(step) and (gather or step.kind ~= "gather") then
                local d = step.place and Places.Measure(step.place)
                -- a wish list step you can do on the spot (crafting, equipping) fits in now
                local close = (d and d < 400) or (step.wish and not step.place and not step.loop)
                -- crafting from your bags waits for a town on your route (Joey, 2026-12-21)
                if (step.kind == "craft" or step.kind == "smelt") and not step.place and not step.wish then
                    close = IsResting and IsResting() and true or false
                end
                -- class training on an even level is worth a short trip
                if close or (step.kind == "train" and step.id:find("class", 1, true) and d and d < 2500)
                    or (step.profPick and d and (d < 600 or ((rec.level or 1) >= 10 and d < 4000))) then
                    near[#near + 1] = step
                else
                    later[#later + 1] = step
                end
            end
        end
        for _, step in ipairs(front) do out[#out + 1] = step end
        for _, step in ipairs(near) do out[#out + 1] = step end
        if farm then out[#out + 1] = farm end
        for _, step in ipairs(route) do if Keep(step) then out[#out + 1] = step end end
        for _, step in ipairs(later) do out[#out + 1] = step end
        return Guide.WithDetour(rec, out)
    end
    if farm then out[#out + 1] = farm end
    for _, step in ipairs(steps) do if Keep(step) and step.goNow then table.insert(out, farm and 2 or 1, step) end end
    for _, step in ipairs(steps) do
        if Keep(step) and not step.goNow and not (farm and step.id == "gather:" .. (farm.profKey or "")) then out[#out + 1] = step end
    end
    return Guide.WithDetour(rec, out)
end

-- A herb or ore spot on the way to the first step goes in front of it.
function Guide.WithDetour(rec, out)
    if not ns.Detours or not out[1] or Guide.FarmingGold(rec) then return out end
    local detour = ns.Detours.Step(rec, out[1])
    if detour then table.insert(out, 1, detour) end
    return out
end

function Guide.FarmingGold(rec)
    return ns.GoldPlan and ns.GoldPlan.Farming(rec) or false
end

-- When your gold is under 90% of the target for your level: farm with
-- your best gathering profession until it's back to 100%.
function Guide.GoldFarmStep(rec)
    local GP = ns.GoldPlan
    if not GP then return nil end
    local st = GP.Status(rec)
    if not st or not st.farming then return nil end
    local prof, key = GP.FarmProf(rec)
    if not prof then return nil end -- no gathering: the route leans to gold instead (Leveling weights)
    local tmp = {}
    GatherStep(rec, prof, key, tmp)
    local step
    for _, st in ipairs(tmp) do
        if st.kind == "tool" then st.goldFarm = true return st end -- buy the tool first, then farm
        step = step or st
    end
    if not step then return nil end
    step.id = "goldfarm:" .. key
    step.goldFarm = true
    step.title = "Farm gold: " .. step.title
    step.what = string.format("Gather in %s and sell what you find, until your gold is back on target (%s).",
        Places.MapName(step.map), Money(st.target))
    step.why = string.format("You have %s, and at level %d you'll want %s for: %s. Coinwright isn't a speedrun guide: it keeps you able to buy your spells, gear and food at every level. The route carries on the moment you're on target.",
        Money(st.worth), rec.level or 1, Money(st.target), table.concat(GP.Breakdown(st), "; "))
    step.progress = function() return "Gold " .. GP.Line() end
    step.done = function() return not GP.Farming() end
    return step
end

-- The leveling route runs while you're under the level cap, the Wayfinder
-- module is on and the quest database is ready.
function Guide.LevelingActive(rec)
    if not ns.Leveling or not ns.Quests or ns.Quests.state ~= "ready" then return false end
    if ns.Modules and ns.Modules.IsEnabled and not ns.Modules.IsEnabled("wayfinder") then return false end
    rec = rec or ns.Character.GetCurrent()
    return rec and (rec.level or 1) < ns.LevelingData.maxLevel and true or false
end

---------------------------------------------------------------------------
-- Running the guide
---------------------------------------------------------------------------
function Guide.IsRunning() return State().running and Guide.step ~= nil end

local function Follow(step)
    Guide.step = step
    ns.Navigator.guideStep = step
    if step.choices then
        ns.Popup.Show({
            title = step.title,
            text = step.what .. "\n\n" .. step.why,
            dwarf = step.dwarf or "guideAsk",
            accept = step.choices[1].label, onAccept = function() Guide.Choose(step.choiceKey, step.choices[1].value) end,
            cancel = step.choices[2].label, onCancel = function() Guide.Choose(step.choiceKey, step.choices[2].value) end,
        })
    end
    Guide.SayStep(step)
    if step.loop then
        ns.Navigator.StartLoop(step.loop, true)
    elseif step.place then
        ns.Navigator.Go(step.place)
    else
        ns.Navigator.ShowStepOnly()
    end
    ns.Fire("GUIDE_CHANGED")
end

-- Joey (2026-12-21): the voice reads each new step aloud. Voice E has a
-- line for each kind of step; "Read the step's words" (Settings) also has
-- the game's own text-to-speech read the step's title.
local STEP_VOICE = {
    pickup = "stepPickup", quest = "stepPickup", objective = "stepKill", kill = "stepKill", collect = "stepKill",
    use = "stepKill", explore = "stepTravel", turnin = "stepTurnin", train = "stepTrain", geartrain = "stepTrain",
    gather = "stepGather", wishgather = "stepGather", gearmat = "stepGather", smelt = "stepCraft", craft = "stepCraft",
    gearcraft = "stepCraft", buy = "stepBuy", gearbuy = "stepBuy", vendor = "stepBuy", tool = "stepBuy",
    sell = "stepSell", auction = "stepSell", dungeon = "stepDungeon", geardungeon = "stepDungeon", group = "stepDungeon",
    repair = "stepRepair", restock = "stepRestock", mail = "stepMail", flight = "stepFlight", hearth = "stepHearth",
    learn = "stepLearn", named = "stepTravel", detour = "stepGather",
}
Guide.STEP_VOICE = STEP_VOICE
function Guide.SayStep(step)
    local s = ns.db.settings
    if s.readSteps == false then return end
    local key = STEP_VOICE[step.kind or ""] or "stepGeneric"
    -- after "step done" has had its moment
    C_Timer.After(1.5, function() if Guide.step == step then ns.Dwarf.Say(key, true) end end)
    if s.readStepWords and ns.Dwarf.SpeakText and step.title then
        C_Timer.After(4, function() if Guide.step == step then ns.Dwarf.SpeakText(step.title) end end)
    end
end

-- Why the leveling route can't run yet (nil when it can, or at level 60).
function Guide.RouteBlocked(rec)
    rec = rec or ns.Character.GetCurrent()
    if not rec or (rec.level or 1) >= ns.LevelingData.maxLevel or not ns.Leveling then return nil end
    local state = ns.Leveling.Status()
    if state == "ready" then return nil end
    return state
end

function Guide.ExplainBlocked(state)
    if state == "missing" then
        ns.Popup.Show({
            title = "The Route Needs Questie",
            text = "I can't see any quests yet: the Questie addon isn't loaded.\n\n1. In the CurseForge app, search for Questie and install it (it brings QuestieDB along).\n2. Make sure both are ticked in the AddOns list on the character screen.\n3. Log in again, or type /reload.\n\n"
                .. "What I found: " .. ns.Places.QuestieDiagnosis(),
            accept = "OK",
        })
    elseif state == "reading" or state == "none" then
        ns.Print("Still reading the quest database. Give me a few seconds and press Start again.")
    else
        ns.Print("Reading the quest database failed. Please send a feedback report (/coinwright report).")
    end
end

function Guide.Start()
    local plan = Guide.BuildPlan()
    local blocked = Guide.RouteBlocked()
    if blocked then
        Guide.ExplainBlocked(blocked)
        if #plan == 0 then return false end
    end
    if #plan == 0 then
        ns.Dwarf.Print("guideNothing", true)
        return false
    end
    State().running = true
    State().paused = nil
    ns.Dwarf.Say("guideStart", true)
    Follow(plan[1]) -- the step's own line follows a moment later
    return true
end

-- byUser: the player closed or paused the guide (not finished), so the
-- ways back (edge tab, minimap, Ctrl+G, Hearth card) offer to resume it.
function Guide.Stop(byUser)
    local st = State()
    if byUser and st.running and Guide.step then
        st.paused = { title = Guide.step.title, at = time() }
        if not ns.db.settings.closeHintShown then
            ns.db.settings.closeHintShown = true
            ns.Print("Guide paused. To pick it up again: click the green \"Resume guide\" tab, left-click the coin by the minimap, press Ctrl+G, or type /cw guide.")
        end
    elseif not byUser then
        st.paused = nil
    end
    st.running = false
    Guide.step = nil
    ns.Navigator.guideStep = nil
    ns.Navigator.Stop()
    ns.Fire("GUIDE_CHANGED")
end

-- The step the player paused at, or nil when the guide isn't paused.
function Guide.Paused()
    if Guide.IsRunning() then return nil end
    return State().paused
end

function Guide.Resume() return Guide.Start() end

-- Point the arrow at one step (a line clicked in the Wish Lists box).
-- When it's done, the guide carries on with its own plan.
function Guide.Go(step)
    if not step then return false end
    State().running = true
    State().paused = nil
    Follow(step)
    return true
end

function Guide.Toggle()
    if Guide.IsRunning() then Guide.Stop(true) else Guide.Start() end
end

function Guide.Skip()
    if not Guide.step then return end
    State().skipped[Guide.step.id] = time()
    Guide.Invalidate()
    Guide.Next(true)
end

function Guide.Next(skipped)
    local plan = Guide.BuildPlan()
    if not skipped then
        if ns.Stats then ns.Stats.StepDone() end
        ns.Dwarf.Print("guideStepDone", true)
    end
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
    -- no arrow yet: once three nodes are gathered here (or QuestieDB is ready), the loop starts
    if not step.noArrow and step.loop and step.map and step.profKey and TRACKING[step.profKey] then
        -- a vein you found, or GatherMate2 learned one: rebuild the shortest loop
        local loop, source, _, known = Guide.FarmLoop(step.profKey, step.map, step.tier or { nodes = {} })
        if source ~= "unknown" and loop[2] and step.loopKnown and known ~= step.loopKnown then
            step.loop, step.loopKnown = loop, known
            local text = Guide.LoopText(loop)
            step.how = text .. " " .. (step.how or ""):gsub("^%d+ stops[^.]*%. ", "")
            ns.Navigator.StartLoop(loop, true)
            ns.Fire("GUIDE_CHANGED")
        elseif not step.loopKnown then
            step.loopKnown = known
        end
    end
    -- every gathering step gets the tracking button while tracking is off
    if not step.noArrow and step.profKey and TRACKING[step.profKey] and (not step.onAction or step.trackingButton) then
        local prof = step.profKey
        local want = not Guide.TrackingOn(prof) and TRACKING[prof] or nil
        if want ~= (step.trackingButton and step.action or nil) then
            if want then
                step.action, step.trackingButton = want, true
                step.onAction = function()
                    Guide.TurnOnTracking(prof)
                    if Guide.TrackingOn(prof) then step.action, step.onAction, step.trackingButton = nil, nil, nil end
                    ns.Fire("GUIDE_CHANGED")
                end
            else
                step.action, step.onAction, step.trackingButton = nil, nil, nil
            end
            ns.Fire("GUIDE_CHANGED")
        end
    end
    if step.noArrow and step.map and step.profKey then
        local loop, source, _, known = Guide.FarmLoop(step.profKey, step.map, step.tier or { nodes = {} })
        if source ~= "unknown" and loop[1] then
            step.noArrow, step.loop, step.action, step.onAction = nil, loop, nil, nil
            step.loopKnown = known
            if step.kind ~= "gather" then step.place = loop[1] end
            step.how = Guide.LoopText(loop) .. " The arrow leads you around the spots known here. New ones join the loop as you find them."
            ns.Navigator.StartLoop(loop, true)
            ns.Fire("GUIDE_CHANGED")
        else
            local first, how = Guide.NoSpotsText(step.profKey, step.map, step.tier and step.tier.nodes)
            step.how = how
            if Guide.TRACKING[step.profKey] then
                step.action = Guide.TrackingOn(step.profKey) and (Guide.TRACKING[step.profKey] .. " is on") or Guide.TRACKING[step.profKey]
            end
        end
    end
    if step.done() then
        Guide.Invalidate()
        Guide.Next(step.kind == "detour")
    elseif not step.goldFarm and Guide.FarmingGold() and Guide.GoldFarmStep(ns.Character.GetCurrent()) then
        -- fell behind on gold: switch to farming on the spot
        Guide.Invalidate()
        Guide.Next(true)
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
for _, m in ipairs({ "CHARACTER_UPDATED", "RECIPES_UPDATED", "PRICES_UPDATED", "LEARNED", "PLACES_UPDATED", "TRAINING_UPDATED" }) do ns.On(m, QueueCheck) end
-- every game event that can finish a step
for _, e in ipairs({ "BAG_UPDATE_DELAYED", "PLAYER_MONEY", "HEARTHSTONE_BOUND", "TAXIMAP_OPENED", "TAXIMAP_CLOSED",
    "TRAINER_CLOSED", "SKILL_LINES_CHANGED", "LEARNED_SPELL_IN_SKILL_LINE", "MERCHANT_CLOSED", "MAIL_CLOSED", "MAIL_INBOX_UPDATE",
    "QUEST_ACCEPTED", "QUEST_TURNED_IN", "QUEST_LOG_UPDATE", "PLAYER_LEVEL_UP", "UPDATE_INVENTORY_DURABILITY",
    "PLAYER_EQUIPMENT_CHANGED", "AUCTION_HOUSE_CLOSED", "ZONE_CHANGED", "ZONE_CHANGED_NEW_AREA" }) do
    ns.RegisterEvent(e, QueueCheck)
end
-- and a steady look every 3 seconds, for anything no event announces
local checkTicker
ns.On("PLAYER_READY", function()
    if checkTicker or not (C_Timer and C_Timer.NewTicker) then return end
    checkTicker = C_Timer.NewTicker(3, function() if Guide.IsRunning() then QueueCheck() end end)
end)

-- Time spent farming counts towards how good each zone is for you.
local farmTicker
ns.On("GUIDE_CHANGED", function()
    if farmTicker then return end
    if not (C_Timer and C_Timer.NewTicker) then return end
    farmTicker = C_Timer.NewTicker(10, function()
        local step = Guide.IsRunning() and Guide.step
        if step and step.kind == "gather" then
            local map = Places.PlayerPos()
            if map == step.map and step.profKey then ns.Learn.AddFarmTime(step.profKey, map, 10) end
        end
    end)
end)

-- Carry on after a reload.
ns.On("PLAYER_READY", function()
    if ns.db and State().running then
        C_Timer.After(6, function() if not Guide.step then Guide.Start() end end)
    end
end)

---------------------------------------------------------------------------
-- /coinwright plan: everything the guide thinks, as plain text to copy
---------------------------------------------------------------------------
local function PlaceText(p)
    if not p then return "none" end
    return string.format("%s%s, %s %.1f %.1f (%s)", p.name or "?", p.title and (" <" .. p.title .. ">") or "",
        Places.MapName(p.map), (p.x or 0) * 100, (p.y or 0) * 100, p.source or "?")
end

function Guide.Dump()
    local rec = ns.Character.GetCurrent()
    local out = { "Coinwright " .. tostring(ns.version) .. " plan report", "" }
    local function Add(...) out[#out + 1] = string.format(...) end
    if not rec then Add("No character record yet.") return table.concat(out, "\n") end
    Add("Character: level %s %s %s %s", tostring(rec.level), tostring(rec.raceFile or rec.race), tostring(rec.classFile), tostring(rec.faction))
    local map, x, y = Places.PlayerPos()
    Add("Standing in: %s %.1f %.1f", map and Places.MapName(map) or "unknown", (x or 0) * 100, (y or 0) * 100)
    Add("QuestieDB: %s (%s)", Places.HasQuestie() and "found" or "not installed", Places.questie.state)
    Add("Hearthstone: %s, bound to %s", ns.Route.HearthReady() and "ready" or "not ready",
        tostring(GetBindLocation and GetBindLocation()))
    Add("Roads remembered: %d squares", ns.Roads.Count())
    for _, prof in ipairs(rec.professions or {}) do
        local key, info = ProfKey(prof)
        local book = rec.recipes and rec.recipes[prof.skillLine]
        local n, colours = 0, { [0] = 0, 0, 0, 0 }
        for id, r in pairs(book or {}) do
            n = n + 1
            local d = LiveDifficulty(id, r.d)
            if d and colours[d] then colours[d] = colours[d] + 1 end
        end
        Add("Profession: %s %d/%d (%s, %s) recipes %d: %d orange, %d yellow, %d green, %d grey", tostring(key or prof.name),
            prof.rank or 0, prof.maxRank or 0, info and info.kind or "?", info and info.role or "?", n,
            colours[0], colours[1], colours[2], colours[3])
        if info and info.role == "crafting" and book then
            local ci = Guide.CraftInfo(rec, prof)
            if ci then
                Add("  Batch: %s (%s) x%d to reach %d; choice: %s", ci.name, ci.colour, ci.count, ci.target,
                    tostring(State().craftChoice and State().craftChoice[key .. ":" .. ci.id .. ":" .. ci.target]))
                for _, nd in ipairs(ci.needs) do
                    Add("    %s (item %s): need %d, bags %d, bank %d, short %d, price %s (%s)", nd.name, tostring(nd.itemID),
                        nd.need, nd.bags, nd.fromBank, nd.short, nd.unit and Money(nd.unit) or "unknown", nd.source)
                end
                for _, d in ipairs(Guide.FarmPlan(rec, ci)) do
                    local src = d.src or {}
                    Add("    farm %s x%d -> %s (how %s, prof %s, missing %s, zone %s, spots %d) %s", d.name, d.need, d.action,
                        tostring(src.how), tostring(src.prof), tostring(src.missingProf), tostring(src.zoneName),
                        src.spots and #src.spots or 0, d.reason or d.note or "")
                end
            else
                Add("  No orange or yellow recipe to level with.")
            end
        end
    end
    Add("")
    if ns.GoldPlan then for _, l in ipairs(ns.GoldPlan.Report()) do Add("%s", l) end end
    Add("")
    Add("Guide: %s; current step: %s", State().running and "running" or "stopped", Guide.step and Guide.step.id or "none")
    for i, step in ipairs(Guide.BuildPlanNow()) do
        Add("%d. [%s] %s", i, step.kind, step.title)
        Add("   what: %s", step.what or "")
        Add("   look: %s", step.look or "")
        if step.place then Add("   place: %s", PlaceText(step.place)) end
        if step.loop then
            Add("   loop: %d spots in %s (%s)", #step.loop, Places.MapName(step.loop[1].map), step.loop[1].from or step.loop[1].source or "?")
            if step.nodeInfo then Add("   nodes: %s", step.nodeInfo) end
        end
        local p = step.place or (step.loop and step.loop[1])
        if p and i <= 3 then
            local legs = ns.Route.Plan(p, { learnFlight = step.loop ~= nil })
            for _, line in ipairs({ strsplit and strsplit("\n", ns.Route.Describe(legs)) or ns.Route.Describe(legs) }) do
                Add("   route %s", line)
            end
        end
    end
    local nav = ns.Navigator
    if nav.dest then
        Add("")
        Add("Arrow: heading to %s, leg %d of %d", PlaceText(nav.dest), nav.leg or 0, nav.legs and #nav.legs or 0)
        for _, leg in ipairs(nav.legs or {}) do Add("   %s: %s", leg.kind, leg.text) end
    end
    return table.concat(out, "\n")
end
