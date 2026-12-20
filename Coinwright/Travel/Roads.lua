--[[
  Coinwright - Roads you've walked
  An addon can't see the ground: walls, cliffs and rivers are invisible to
  it. So Coinwright remembers where YOU walk (and ride), as a web of small
  squares about 20 yards across, and links each square to the next one you
  stepped into. When it later guides you somewhere it looks for a way along
  those remembered roads (an A* search), so the arrow and the minimap trail
  follow paths that are known to work: round the hill, over the bridge,
  through the city gate. Where you've never walked, it points straight.

  Saved per continent in CoinwrightDB.learn.roads, shared by all your
  characters. Nothing is recorded while flying on a taxi or a boat.
]]

local _, ns = ...

local Roads = {}
ns.Roads = Roads

local Places = ns.Places
local CELL = 20               -- yards per square
local MAX_CELLS = 25000       -- per continent, to keep the saved file small
local OFFSET = 50000

local function DB()
    ns.db.learn = ns.db.learn or {}
    ns.db.learn.roads = ns.db.learn.roads or {}
    return ns.db.learn.roads
end

local function Graph(cont)
    local roads = DB()
    local g = roads[cont]
    if not g then g = { cells = {}, n = 0 }; roads[cont] = g end
    return g
end
Roads.Graph = Graph

local function Key(cx, cy) return (cx + OFFSET) * 100000 + (cy + OFFSET) end
local function Unkey(k)
    local cx = math.floor(k / 100000)
    return cx - OFFSET, (k - cx * 100000) - OFFSET
end
local function CellOf(n, w) return math.floor(n / CELL + 0.5), math.floor(w / CELL + 0.5) end
Roads.Key, Roads.CellOf = Key, CellOf

-- Links two squares you walked between (both ways).
function Roads.Link(cont, a, b)
    local g = Graph(cont)
    for _, k in ipairs({ a, b }) do
        if not g.cells[k] then
            if g.n >= MAX_CELLS then return end
            g.cells[k] = {}
            g.n = g.n + 1
        end
    end
    g.cells[a][b] = math.min((g.cells[a][b] or 0) + 1, 99)
    g.cells[b][a] = math.min((g.cells[b][a] or 0) + 1, 99)
end

---------------------------------------------------------------------------
-- Recording
---------------------------------------------------------------------------
local last -- { cont, key, n, w }

function Roads.Record()
    if not ns.db then return end
    if (UnitOnTaxi and UnitOnTaxi("player")) or (IsFlying and IsFlying()) or (UnitIsDeadOrGhost and UnitIsDeadOrGhost("player")) then
        last = nil
        return
    end
    local map, x, y = Places.PlayerPos()
    local cont, n, w = Places.World(map, x, y)
    if not cont then last = nil return end
    local cx, cy = CellOf(n, w)
    local k = Key(cx, cy)
    if last and last.cont == cont then
        if last.key == k then return end
        local dn, dw = n - last.n, w - last.w
        local d = math.sqrt(dn * dn + dw * dw)
        if d < CELL * 4 then
            Roads.Link(cont, last.key, k) -- a real step, not a teleport or a loading screen
        end
    end
    last = { cont = cont, key = k, n = n, w = w }
end

if C_Timer and C_Timer.NewTicker then
    C_Timer.NewTicker(0.5, function() ns.Try("remembering roads", Roads.Record) end)
end

---------------------------------------------------------------------------
-- Finding a way along them
---------------------------------------------------------------------------
-- The remembered square nearest a spot, within a few squares.
local function Nearest(g, n, w, reach)
    local cx, cy = CellOf(n, w)
    local best, bestD
    for dx = -reach, reach do
        for dy = -reach, reach do
            local k = Key(cx + dx, cy + dy)
            if g.cells[k] then
                local d = dx * dx + dy * dy
                if not bestD or d < bestD then best, bestD = k, d end
            end
        end
    end
    return best
end

-- A tiny binary heap for the search.
local function Push(heap, item, f)
    heap[#heap + 1] = { item, f }
    local i = #heap
    while i > 1 do
        local p = math.floor(i / 2)
        if heap[p][2] <= heap[i][2] then break end
        heap[p], heap[i] = heap[i], heap[p]
        i = p
    end
end
local function Pop(heap)
    local top = heap[1]
    if not top then return nil end
    local lastItem = table.remove(heap)
    if #heap > 0 then
        heap[1] = lastItem
        local i = 1
        while true do
            local l, r, s = i * 2, i * 2 + 1, i
            if heap[l] and heap[l][2] < heap[s][2] then s = l end
            if heap[r] and heap[r][2] < heap[s][2] then s = r end
            if s == i then break end
            heap[s], heap[i] = heap[i], heap[s]
            i = s
        end
    end
    return top[1]
end

local function Dist(a, b)
    local ax, ay = Unkey(a)
    local bx, by = Unkey(b)
    return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2)
end

-- Drops points that sit on a straight line, so the arrow doesn't twitch.
local function Simplify(points)
    if #points <= 2 then return points end
    local out = { points[1] }
    for i = 2, #points - 1 do
        local a, b, c = out[#out], points[i], points[i + 1]
        local a1 = math.atan2(b.w - a.w, b.n - a.n)
        local a2 = math.atan2(c.w - b.w, c.n - b.n)
        local turn = math.abs((a2 - a1 + math.pi) % (2 * math.pi) - math.pi)
        local gap = math.sqrt((b.n - a.n) ^ 2 + (b.w - a.w) ^ 2)
        if turn > 0.3 or gap > 80 then out[#out + 1] = b end
    end
    out[#out + 1] = points[#points]
    return out
end

-- A way from one world spot to another along roads you've walked, as a
-- list of world points { n, w } ending at the goal; nil if there's no
-- sensible one (then just head straight).
function Roads.Path(cont, sn, sw, tn, tw)
    if not ns.db then return nil end
    local g = DB()[cont]
    if not g or not next(g.cells) then return nil end
    local straight = math.sqrt((tn - sn) ^ 2 + (tw - sw) ^ 2)
    if straight < 50 then return nil end
    local start = Nearest(g, sn, sw, 4)
    local goal = Nearest(g, tn, tw, 4)
    if not start or not goal or start == goal then return nil end
    local open, came, cost, closed = {}, {}, { [start] = 0 }, {}
    Push(open, start, Dist(start, goal))
    local found, expanded = false, 0
    while true do
        local cur = Pop(open)
        if not cur then break end
        if cur == goal then found = true break end
        if not closed[cur] then
            closed[cur] = true
            expanded = expanded + 1
            if expanded > 8000 then break end
            for nb, uses in pairs(g.cells[cur] or {}) do
                if not closed[nb] then
                    -- roads you've used often are a touch cheaper (they're proven)
                    local step = Dist(cur, nb) * (uses >= 3 and 0.9 or 1)
                    local c = cost[cur] + step
                    if not cost[nb] or c < cost[nb] then
                        cost[nb], came[nb] = c, cur
                        Push(open, nb, c + Dist(nb, goal))
                    end
                end
            end
        end
    end
    if not found then return nil end
    local cells = {}
    local k = goal
    while k do
        table.insert(cells, 1, k)
        k = came[k]
    end
    local points = {}
    for _, key in ipairs(cells) do
        local cx, cy = Unkey(key)
        points[#points + 1] = { n = cx * CELL, w = cy * CELL }
    end
    points[#points + 1] = { n = tn, w = tw }
    local length = 0
    local pn, pw = sn, sw
    for _, p in ipairs(points) do
        length = length + math.sqrt((p.n - pn) ^ 2 + (p.w - pw) ^ 2)
        pn, pw = p.n, p.w
    end
    -- a detour of more than about double isn't worth it
    if length > straight * 2 + 150 then return nil end
    return Simplify(points), length
end

function Roads.Count()
    local n = 0
    for _, g in pairs(ns.db and ns.db.learn and ns.db.learn.roads or {}) do n = n + (g.n or 0) end
    return n
end
