--[[
  Coinwright - Planning the trip
  Splits a journey into legs, like a real guide would:
    walk   - walk or ride to a spot (along roads you've walked, if any)
    fly    - talk to the flight master and fly to another flight point
    boat   - take a boat or zeppelin to the other continent
    hearth - use your Hearthstone to jump home
  Each leg says what to do and what to look for. The plan picks whatever
  is quickest: walking, flying, hearthing or sailing.

  Flight points come from the game itself (C_TaxiMap, the same list the
  world map draws), checked against the ones this character has really
  learned (Coinwright notes them every time you open a flight map).
]]

local _, ns = ...

local Route = {}
ns.Route = Route

local Places, TD = ns.Places, ns.TravelData

local function Learned()
    ns.db.learn = ns.db.learn or {}
    local l = ns.db.learn
    l.taxi = l.taxi or {}
    l.docks = l.docks or {}
    l.binds = l.binds or {}
    return l
end

local function Side(rec) return rec.faction == "Alliance" and "A" or rec.faction == "Horde" and "H" or nil end

local function WorldOf(p)
    if p.cont and p.n then return p.cont, p.n, p.w end
    return Places.World(p.map, p.x, p.y)
end

local function Yards(a, b)
    local ac, an, aw = WorldOf(a)
    local bc, bn, bw = WorldOf(b)
    if not ac or not bc or ac ~= bc then return nil end
    return math.sqrt((an - bn) ^ 2 + (aw - bw) ^ 2)
end
Route.Yards = Yards

local function Known(spell)
    if C_SpellBook and C_SpellBook.IsSpellKnown then
        local ok, known = pcall(C_SpellBook.IsSpellKnown, spell)
        if ok then return known end
    end
    if IsSpellKnown then
        local ok, known = pcall(IsSpellKnown, spell)
        if ok then return known end
    end
    return false
end

function Route.Speed()
    if Known(33391) then return TD.speed.fastMount end
    if Known(33388) or (IsMounted and IsMounted()) then return TD.speed.mount end
    return TD.speed.foot
end

---------------------------------------------------------------------------
-- Flight points
---------------------------------------------------------------------------
local FACTION = { [0] = "C", [1] = "H", [2] = "A" }

-- Remember which flight points this character knows, every time a flight
-- map opens (it lists them all).
ns.RegisterEvent("TAXIMAP_OPENED", function()
    if not ns.db or not C_TaxiMap or not C_TaxiMap.GetAllTaxiNodes then return end
    local mapID = GetTaxiMapID and GetTaxiMapID()
    local ok, nodes = pcall(C_TaxiMap.GetAllTaxiNodes, mapID)
    if not ok or type(nodes) ~= "table" then return end
    local key = ns.currentKey or "?"
    local mine = Learned().taxi[key] or {}
    Learned().taxi[key] = mine
    local unreachable = Enum and Enum.FlightPathState and Enum.FlightPathState.Unreachable or 2
    for _, node in ipairs(nodes) do
        if node.name and node.state ~= unreachable then mine[node.name] = true end
    end
end)

-- Every flight point on a continent: { name, map, x, y, known, side, npc, title }
function Route.FlightPoints(cont, rec)
    rec = rec or ns.Character.GetCurrent() or {}
    local mine = ns.db and Learned().taxi[ns.currentKey or "?"] or {}
    local own = Side(rec)
    local list = {}
    local contMap = TD.continentMap[cont]
    local reachable = Enum and Enum.FlightPathState and Enum.FlightPathState.Reachable or 1
    local current = Enum and Enum.FlightPathState and Enum.FlightPathState.Current or 0
    if contMap and C_TaxiMap and C_TaxiMap.GetTaxiNodesForMap then
        local ok, nodes = pcall(C_TaxiMap.GetTaxiNodesForMap, contMap)
        for _, node in ipairs(ok and type(nodes) == "table" and nodes or {}) do
            local x, y
            if node.position then
                if node.position.GetXY then x, y = node.position:GetXY() else x, y = node.position.x, node.position.y end
            end
            local side = type(node.faction) == "number" and FACTION[node.faction] or nil
            if x and node.name and (not side or side == "C" or not own or side == own) then
                list[#list + 1] = { name = node.name, map = contMap, x = x, y = y, side = side,
                    known = mine[node.name] or node.state == current or node.state == reachable }
            end
        end
    end
    -- flight masters you've talked to (exact spots), and QuestieDB's (names)
    local npcs = {}
    for _, p in ipairs(ns.db and ns.db.places and ns.db.places.flight or {}) do npcs[#npcs + 1] = { p = p, learned = true } end
    for _, p in ipairs(Places.questie and Places.questie.kinds.flight or {}) do npcs[#npcs + 1] = { p = p } end
    for _, entry in ipairs(npcs) do
        local p = entry.p
        local friendly = not own or not p.side or p.side == "" or p.side:find(own, 1, true) ~= nil
        local c = Places.World(p.map, p.x, p.y)
        if friendly and c == cont then
            local nearest, nd
            for _, fp in ipairs(list) do
                local d = Yards(fp, p)
                if d and d < 120 and (not nd or d < nd) then nearest, nd = fp, d end
            end
            if nearest then
                if not nearest.npc or entry.learned then
                    nearest.npc, nearest.title = p.name, p.title
                    nearest.spot = { map = p.map, x = p.x, y = p.y } -- the NPC's own spot, more exact
                end
                if entry.learned then nearest.known = true end
            elseif entry.learned then
                list[#list + 1] = { name = p.name, map = p.map, x = p.x, y = p.y, known = true, npc = p.name, title = p.title,
                    spot = { map = p.map, x = p.x, y = p.y } }
            end
        end
    end
    return list
end

local function FlightLook(fp)
    if fp.npc then
        return string.format("%s, with <%s> under the name, standing beside the %s", fp.npc, fp.title or "Flight Master",
            (fp.title or ""):find("Wind Rider") and "wind riders" or (fp.title or ""):find("Hippogryph") and "hippogryphs"
            or (fp.title or ""):find("Bat") and "bats" or "flying mounts")
    end
    return "the flight master: an NPC with <Flight Master> or <Wind Rider Master> under the name, standing next to the "
        .. "flying mounts. On your minimap it's the little wing-and-boot icon"
end
Route.FlightLook = FlightLook

local function SpotOf(fp) return fp.spot or { map = fp.map, x = fp.x, y = fp.y } end

local function NearestFP(list, place, knownOnly)
    local best, bd
    for _, fp in ipairs(list) do
        if fp.known or not knownOnly then
            local d = Yards(fp, place)
            if d and (not bd or d < bd) then best, bd = fp, d end
        end
    end
    return best, bd
end

---------------------------------------------------------------------------
-- Hearthstone
---------------------------------------------------------------------------
ns.RegisterEvent("HEARTHSTONE_BOUND", function()
    if not ns.db then return end
    local map, x, y = Places.PlayerPos()
    if not map then
        -- no position here: the innkeeper you're talking to is
        local inn = Places.Find("inn")
        if inn and inn.source ~= "guess" then map, x, y = inn.map, inn.x, inn.y end
    end
    if map then
        Learned().binds[ns.currentKey or "?"] = { name = GetBindLocation and GetBindLocation() or "?", map = map, x = x, y = y }
    end
    local rec = ns.Character.GetCurrent()
    if rec then rec.boundAtLevel = rec.level end
    ns.Fire("PLACES_UPDATED")
end)

-- Where your Hearthstone takes you, if Coinwright knows (nil otherwise).
function Route.Bind()
    local name = GetBindLocation and GetBindLocation()
    local saved = ns.db and Learned().binds[ns.currentKey or "?"]
    if saved and (not name or saved.name == name) then return saved end
    if not name then return nil end
    -- an inn you've visited, by its name
    for _, p in ipairs(ns.db and ns.db.places and ns.db.places.inn or {}) do
        if p.sub == name then return { name = name, map = p.map, x = p.x, y = p.y } end
    end
    -- a capital's name is enough to know where
    for map, info in pairs(ns.PlaceData.maps) do
        if info.name == name and ns.PlaceData.cityCentre[map] then
            local c = ns.PlaceData.cityCentre[map]
            return { name = name, map = map, x = c[1], y = c[2], rough = true }
        end
    end
    return nil
end

function Route.HearthReady()
    local count = 0
    if C_Item and C_Item.GetItemCount then
        local ok, n = pcall(C_Item.GetItemCount, TD.HEARTHSTONE)
        count = ok and n or 0
    elseif GetItemCount then
        count = GetItemCount(TD.HEARTHSTONE) or 0
    end
    if count == 0 then return false end
    local start, duration
    if C_Container and C_Container.GetItemCooldown then
        local ok, s, d = pcall(C_Container.GetItemCooldown, TD.HEARTHSTONE)
        if ok then start, duration = s, d end
    end
    if not start or not ns.IsReadable(start) then return true end
    return start == 0 or (start + (duration or 0) - GetTime()) <= 0
end

---------------------------------------------------------------------------
-- Boats and zeppelins
---------------------------------------------------------------------------
-- Learn the docks: a continent change that wasn't a hearth or a flight.
local lastSpot, hearthing = nil, 0
ns.RegisterEvent("UNIT_SPELLCAST_SUCCEEDED", function(_, unit, _, spellID)
    if unit == "player" and ns.IsReadable(spellID) and (spellID == 8690 or spellID == 556) then hearthing = GetTime() end
end)
if C_Timer and C_Timer.NewTicker then
    C_Timer.NewTicker(2, function()
        if not ns.db then return end
        ns.Try("learning docks", function()
            local map, x, y = Places.PlayerPos()
            local cont = map and Places.World(map, x, y)
            if not cont then return end
            local onTaxi = UnitOnTaxi and UnitOnTaxi("player")
            if lastSpot and lastSpot.cont ~= cont and not onTaxi and GetTime() - hearthing > 120 then
                local docks = Learned().docks
                if #docks < 20 then
                    docks[#docks + 1] = { a = { map = lastSpot.map, x = lastSpot.x, y = lastSpot.y, cont = lastSpot.cont, name = "where you boarded last time" },
                        b = { map = map, x = x, y = y, cont = cont, name = "where you landed last time" },
                        side = "C", kind = "boat", name = "the boat or zeppelin you took last time" }
                end
            end
            lastSpot = { map = map, x = x, y = y, cont = cont }
        end)
    end)
end

local function Transports(rec)
    local own = Side(rec)
    local list = {}
    for _, t in ipairs(TD.transports) do
        if t.side == "C" or not own or t.side == own then list[#list + 1] = t end
    end
    for _, t in ipairs(ns.db and Learned().docks or {}) do list[#list + 1] = t end
    return list
end

---------------------------------------------------------------------------
-- The plan
---------------------------------------------------------------------------
local function Walk(place, text, look, radius)
    return { kind = "walk", place = place, text = text, look = look, radius = radius }
end

local function PlaceName(p)
    if p.title and p.name and p.title ~= p.name then return p.name .. " (" .. p.title .. ")" end
    return p.name or p.title or Places.MapName(p.map)
end

-- Same continent: walk, or walk + fly + walk, whichever is quicker.
-- Returns legs, seconds.
local function Overland(from, dest, rec, cont)
    local speed = Route.Speed()
    local d = Yards(from, dest) or 0
    local walkTime = d / speed
    local legs = { Walk(dest, "Head to " .. PlaceName(dest), dest.look) }
    if walkTime < 90 then return legs, walkTime end
    local fps = Route.FlightPoints(cont, rec)
    local fa, da = NearestFP(fps, from, true)
    local fb, db = NearestFP(fps, dest, true)
    if fa and fb and fa ~= fb and da and db then
        local hop = Yards(fa, fb) or 0
        local flyTime = da / speed + TD.TAXI_WAIT + hop * 1.3 / TD.speed.taxi + db / speed
        if flyTime < walkTime * 0.85 then
            local faSpot = SpotOf(fa)
            faSpot.name, faSpot.title = fa.npc or fa.name, fa.npc and fa.title or "Flight Master"
            legs = {
                Walk(faSpot, string.format("Walk to the flight master at %s", fa.name), FlightLook(fa), 8),
                { kind = "fly", place = SpotOf(fb), from = faSpot, to = fb.name,
                  text = string.format("Talk to %s and fly to %s", fa.npc or "the flight master", fb.name),
                  look = string.format("on the flight map, click %s", fb.name) },
                Walk(dest, string.format("From %s, head to %s", fb.name, PlaceName(dest)), dest.look),
            }
            return legs, flyTime
        end
    end
    return legs, walkTime
end

-- A flight point you haven't got yet, close to where you're going.
local function MissingFlightPoint(dest, rec, cont)
    local fps = Route.FlightPoints(cont, rec)
    local best, bd = nil, nil
    for _, fp in ipairs(fps) do
        if not fp.known then
            local d = Yards(fp, dest)
            if d and d < 700 and (not bd or d < bd) then best, bd = fp, d end
        end
    end
    return best
end

-- The legs to get from where you are to a place.
-- opts.learnFlight: also pick up a new flight point near the end.
function Route.Plan(dest, opts)
    opts = opts or {}
    local rec = ns.Character.GetCurrent() or {}
    local map, x, y = Places.PlayerPos()
    local here = map and { map = map, x = x, y = y }
    local pc = here and Places.World(map, x, y)
    local tc = Places.World(dest.map, dest.x, dest.y)
    if not pc or not tc then return { Walk(dest, "Head to " .. PlaceName(dest), dest.look) } end

    local options = {}
    -- 1. straight there (with flights) when it's on this continent
    if pc == tc then
        local legs, t = Overland(here, dest, rec, pc)
        options[#options + 1] = { legs = legs, t = t }
    else
        -- 2. a boat or zeppelin across
        for _, tr in ipairs(Transports(rec)) do
            for _, pair in ipairs({ { tr.a, tr.b }, { tr.b, tr.a } }) do
                local dep, arr = pair[1], pair[2]
                if dep.cont == pc and arr.cont == tc then
                    local legsA, tA = Overland(here, dep, rec, pc)
                    local after = Yards(arr, dest) or 0
                    local legs = legsA
                    legs[#legs].text = string.format("Go to %s for %s", dep.name, tr.name)
                    legs[#legs].look = tr.kind == "zeppelin"
                        and "the zeppelin tower: climb the ramp to the top platform. Goblin zeppelin masters stand up there"
                        or "the docks: walk to the end of the pier where the ship moors"
                    legs[#legs].radius = 25
                    legs[#legs + 1] = { kind = "boat", place = arr, dep = dep, toCont = tc, name = tr.name,
                        text = string.format("Take %s and get off at %s", tr.name, arr.name),
                        look = tr.kind == "zeppelin" and "the zeppelin: when it docks, walk on board. It comes every few minutes"
                            or "the ship: when it docks, walk on board. It comes every few minutes" }
                    options[#options + 1] = { legs = legs, t = tA + TD.BOAT_WAIT + after / Route.Speed() }
                end
            end
        end
    end
    -- 3. Hearthstone home, then on from there
    local bind = Route.Bind()
    if bind and Route.HearthReady() then
        local bc = Places.World(bind.map, bind.x, bind.y)
        local fromHome = Yards(here, bind)
        if bc == tc and not (fromHome and fromHome < 800) then -- no point hearthing when you're nearly there
            local after = Yards(bind, dest) or 0
            local t = TD.HEARTH_TIME + after / Route.Speed()
            if after < 1500 then
                options[#options + 1] = { t = t, legs = {
                    { kind = "hearth", place = bind, bind = bind.name,
                      text = string.format("Use your Hearthstone to go to %s", bind.name or "your inn"),
                      look = "the Hearthstone in your bags: right-click it and wait for the 10-second cast. Don't move" },
                    Walk(dest, "Then head to " .. PlaceName(dest), dest.look) } }
            end
        end
    end
    if #options == 0 then
        return { { kind = "far", place = dest, text = string.format("It's in %s. Take a boat or zeppelin across.", Places.ContinentName(tc)),
            look = "a boat dock or zeppelin tower. Ask a guard if you're unsure where" } }
    end
    table.sort(options, function(a, b) return a.t < b.t end)
    local legs = options[1].legs
    -- pick up a flight point you don't have yet, near where you're going
    if opts.learnFlight and pc == tc then
        local fp = MissingFlightPoint(dest, rec, tc)
        if fp then
            local spot = SpotOf(fp)
            spot.name, spot.title = fp.npc or fp.name, fp.npc and fp.title or "Flight Master"
            table.insert(legs, #legs, Walk(spot, string.format("On the way: learn the %s flight path", fp.name),
                FlightLook(fp) .. ". Just talk to them once; next time you can fly straight here", 8))
            legs[#legs - 1].learnFlight = fp.name
        end
    end
    for i, leg in ipairs(legs) do leg.index, leg.of = i, #legs end
    return legs, options[1].t
end

-- Plain words for a whole route, for the Travels tab and /coinwright plan.
function Route.Describe(legs)
    local out = {}
    for i, leg in ipairs(legs or {}) do out[#out + 1] = string.format("%d. %s", i, leg.text) end
    return table.concat(out, "\n")
end
