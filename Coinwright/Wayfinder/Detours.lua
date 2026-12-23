--[[
  Coinwright - Gathering detours
  While the arrow takes you somewhere, Coinwright looks for herb and ore
  spots up to about a minute's run away (420 yards) that lie TOWARDS
  where you're going: the spot must be closer to your goal than you are,
  and the extra walking at most about half a minute. Then the arrow
  bends through the spot and carries on, so it still feels like you're
  heading to your goal.

  Spots come from where you've gathered before and, with QuestieDB, from
  where these nodes can grow. A spot is where a node CAN be, not proof
  that one is there now (addons can't see nodes): if it's empty, walk on
  and the step clears itself once you've passed it.

  Skinning has no spots (beasts move), so it never detours.
]]

local _, ns = ...

local Detours = {}
ns.Detours = Detours

Detours.MAX_REACH = 420   -- yards from you: about a minute at running speed
Detours.MAX_EXTRA = 210   -- extra yards walked compared with going straight
Detours.ARRIVE = 15
Detours.REVISIT = 600     -- seconds before the same spot is offered again
Detours.GAP = 45          -- seconds between detours

local NODE_PROFS = { Herbalism = true, Mining = true }

local visited, lastEnd, current = {}, -1000, nil

local function Data() return ns.PlaceData end

-- The node names you can gather at your skill: your tier and the ones below.
local function NodesFor(key, rank)
    local tiers = Data().farming[key]
    if not tiers then return {} end
    local out = {}
    for _, t in ipairs(tiers) do
        if (t.min or 0) <= (rank or 0) then
            for _, n in ipairs(t.nodes) do out[#out + 1] = n end
        end
    end
    return out
end

-- Spots on one map, with their world position, cached per map and skill tier.
local spotCache = {}
local function SpotsOn(key, rank, map)
    local nodes = NodesFor(key, rank)
    local ck = key .. ":" .. #nodes .. ":" .. tostring(map)
    local c = spotCache[ck]
    if c and GetTime() - c.at < 300 then return c.list end
    local list = {}
    local function Add(x, y, name, source)
        local cont, wx, wy = ns.Places.World(map, x, y)
        if cont then list[#list + 1] = { map = map, x = x, y = y, cont = cont, wx = wx, wy = wy, node = name, source = source, prof = key } end
    end
    for _, s in ipairs(ns.Learn.Spots(key, map)) do Add(s[1], s[2], nil, "learned") end
    if ns.Places.HasQuestie() then
        for _, node in ipairs(nodes) do
            for _, s in ipairs(ns.Places.NodeSpots({ node }, map)) do Add(s.x, s.y, node, "questie") end
        end
    end
    spotCache[ck] = { at = GetTime(), list = list }
    return list
end

function Detours.ClearCache() spotCache = {} end

local function Dist(ax, ay, bx, by)
    local dx, dy = ax - bx, ay - by
    return math.sqrt(dx * dx + dy * dy)
end

local function SpotKey(s) return string.format("%d:%.3f:%.3f", s.map, s.x, s.y) end

-- The best spot on the way to dest (a place), or nil.
function Detours.Find(rec, dest)
    if not rec or not dest or not dest.map then return nil end
    local pmap, px, py = ns.Places.PlayerPos()
    if not pmap then return nil end
    local pc, pwx, pwy = ns.Places.World(pmap, px, py)
    local dc, dwx, dwy = ns.Places.World(dest.map, dest.x, dest.y)
    if not pc or pc ~= dc then return nil end
    local toGoal = Dist(pwx, pwy, dwx, dwy)
    if toGoal < 60 then return nil end -- nearly there: don't bother
    local best, bestExtra
    for _, prof in ipairs(rec.professions or {}) do
        local key = prof.key or prof.name
        if NODE_PROFS[key] and (not ns.Guide.HasTool or ns.Guide.HasTool(key)) then
            for _, s in ipairs(SpotsOn(key, prof.rank, pmap)) do
                if s.cont == pc and not (visited[SpotKey(s)] and time() - visited[SpotKey(s)] < Detours.REVISIT) then
                    local reach = Dist(pwx, pwy, s.wx, s.wy)
                    local onward = Dist(s.wx, s.wy, dwx, dwy)
                    local extra = reach + onward - toGoal
                    if reach <= Detours.MAX_REACH and reach > Detours.ARRIVE and onward < toGoal and extra <= Detours.MAX_EXTRA
                        and (not bestExtra or extra < bestExtra) then
                        best, bestExtra = s, extra
                    end
                end
            end
        end
    end
    if best then best.extra, best.reach = bestExtra, Dist(pwx, pwy, best.wx, best.wy) end
    return best
end

local function Finish(spot)
    visited[SpotKey(spot)] = time()
    if current and current.spot == spot then current = nil end
    lastEnd = GetTime()
end

-- How far the player is from a world point (nil if unknown).
local function FromPlayer(wx, wy)
    local pmap, px, py = ns.Places.PlayerPos()
    if not pmap then return nil end
    local pc, pwx, pwy = ns.Places.World(pmap, px, py)
    if not pc then return nil end
    return Dist(pwx, pwy, wx, wy), pwx, pwy
end

local function MakeStep(spot, destStep)
    local node = spot.node or (spot.prof == "Mining" and "ore" or "herbs")
    local dest = destStep.place
    local _, dwx, dwy = ns.Places.World(dest.map, dest.x, dest.y)
    local onward = dwx and Dist(spot.wx, spot.wy, dwx, dwy) or 0
    local secs = math.max(5, math.floor((spot.extra or 0) / 7 + 0.5))
    local place = { map = spot.map, x = spot.x, y = spot.y, name = ns.Places.MapName(spot.map),
        title = spot.node or "gathering spot", source = spot.source }
    return {
        id = "detour:" .. SpotKey(spot), kind = "detour", place = place, profKey = spot.prof,
        title = "On the way: " .. (spot.node or (spot.prof == "Mining" and "an ore spot" or "a herb spot")),
        what = string.format("Gather %s here, then carry on to: %s.", node, destStep.title or "your next step"),
        why = string.format("It's on your way and adds only about %d seconds. %s", secs,
            spot.prof == "Mining" and "Ore sells well and levels your Mining." or "Herbs sell well and level your Herbalism."),
        how = string.format("Turn on %s in the minimap tracking menu so the node shows up. If nothing is there, just keep walking: this step clears itself once you've passed it.",
            spot.prof == "Mining" and "Find Minerals" or "Find Herbs"),
        look = spot.source == "learned" and "the spot where you gathered before" or ("a " .. node .. " node, shown on your minimap"),
        progress = function()
            local d = FromPlayer(spot.wx, spot.wy)
            return d and string.format("%d yards", math.floor(d)) or ""
        end,
        done = function()
            local d, pwx, pwy = FromPlayer(spot.wx, spot.wy)
            if not d then return false end
            -- arrived, or walked on past it towards the goal
            if d <= Detours.ARRIVE or (dwx and Dist(pwx, pwy, dwx, dwy) < onward - 40) then
                Finish(spot)
                return true
            end
            if d > Detours.MAX_REACH * 1.5 then Finish(spot) return true end -- went another way
            return false
        end,
    }
end

-- A detour step to put before destStep, or nil.
function Detours.Step(rec, destStep)
    if not destStep or not destStep.place or destStep.loop or destStep.kind == "gather" or destStep.kind == "detour" then return nil end
    local p = ns.Profile.Get(rec)
    if not p or not p.gather then return nil end
    if current and current.destId == destStep.id then
        if not current.step.done() then return current.step end
        current = nil
    end
    if GetTime() - lastEnd < Detours.GAP then return nil end
    if InCombatLockdown and InCombatLockdown() then return nil end
    local spot = Detours.Find(rec, destStep.place)
    if not spot then return nil end
    current = { destId = destStep.id, spot = spot, step = MakeStep(spot, destStep) }
    return current.step
end

function Detours.Current() return current end

-- A gathered node counts as done for the current detour.
ns.On("LEARNED", function(kind)
    if kind ~= "gather" then return end
    spotCache = {}
    if current then Finish(current.spot) end
end)

-- While walking a route step, look for a detour every few seconds.
local ticker
ns.On("GUIDE_CHANGED", function()
    if ticker or not (C_Timer and C_Timer.NewTicker) then return end
    ticker = C_Timer.NewTicker(4, function()
        ns.Try("gathering detour", function()
            local G = ns.Guide
            if not G.IsRunning() then return end
            local step = G.step
            if step.kind == "detour" then
                if step.done() then G.Invalidate(); G.Next(true) end
            elseif not current and step.place and not step.loop then
                local rec = ns.Character.GetCurrent()
                if Detours.Step(rec, step) then G.Invalidate(); G.Next(true) end
            end
        end)
    end)
end)
