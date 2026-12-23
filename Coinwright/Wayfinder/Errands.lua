--[[
  Coinwright - Errands on the way
  The small stops a good guide never forgets, each with the arrow:
    repair       gear under 40% (at the nearest NPC who repairs)
    restock      food and water for your level (at the nearest innkeeper)
    hearth       make the inn of the hub you're questing in your home
    flight path  learn a flight point you're walking past
    train        new class spells at even levels (your class trainer)
  Errands close to you go before the route's next step; far ones wait.
]]

local _, ns = ...
local Quests, Places = ns.Quests, ns.Places

local Errands = {}
ns.Errands = Errands

Errands.NEAR = 350 -- yards

local function DrinkUser(classFile)
    return classFile ~= "WARRIOR" and classFile ~= "ROGUE"
end

-- How many food and drink items you carry (consumables, Food & Drink).
function Errands.FoodCount()
    local count = 0
    if not (C_Container and C_Container.GetContainerNumSlots) then return nil end
    for bag = 0, 4 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.itemID then
                local ok, _, _, _, _, _, classID, subclassID = pcall(C_Item.GetItemInfoInstant, info.itemID)
                if ok and classID == 0 and subclassID == 5 then count = count + (info.stackCount or 1) end
            end
        end
    end
    return count
end

local function Dist(place)
    if not place then return nil end
    local d = Places.Measure(place)
    return d
end

local function Step(t) t.errand = true return t end

-- an exact spot (talked to, or from QuestieDB), not a city-centre guess
local function Exact(place) return place and place.source ~= "guess" and place or nil end

function Errands.Steps(rec)
    local out = {}
    rec = rec or ns.Character.GetCurrent()
    if not rec then return out end
    local level = rec.level or 1

    -- repair
    local dur = ns.Hearth.LowestDurability and ns.Hearth.LowestDurability()
    if dur and dur < 0.4 then
        local place = Exact(Places.Find("repair", rec))
        out[#out + 1] = Step({
            id = "errand:repair", kind = "repair", place = place,
            title = "Repair your gear",
            what = string.format("Your gear is down to %d%%. Repair at %s.", math.floor(dur * 100), place and place.name or "the next vendor with a hammer icon"),
            why = "Broken gear gives no stats at all, and a death costs another 10%.",
            how = "Talk to them and press the anvil button (Repair All). Coinwright repairs and sells junk for you automatically if you turned that on.",
            look = place and string.format("%s%s", place.name or "", place.title and (" <" .. place.title .. ">") or "") or "a smith or armorer: their window has a hammer button",
            near = place and (Dist(place) or 9999) < Errands.NEAR * 3,
            progress = function() return string.format("%d%%", math.floor((ns.Hearth.LowestDurability() or 0) * 100)) end,
            done = function() local d = ns.Hearth.LowestDurability(); return not d or d >= 0.7 end,
        })
    end

    -- restock food and water
    local food = Errands.FoodCount()
    if food and food < 8 and level >= 5 then
        local inn = Exact(Places.Find("inn", rec))
        local d = Dist(inn)
        if inn and d and d < Errands.NEAR * 2 then
            out[#out + 1] = Step({
                id = "errand:food", kind = "restock", place = inn,
                title = DrinkUser(rec.classFile) and "Buy food and water" or "Buy food",
                what = string.format("You have %d food and drink left. Buy %s at %s.", food,
                    DrinkUser(rec.classFile) and "20 of each for your level" or "20 for your level", inn.name or "the innkeeper"),
                why = "Eating and drinking between fights is faster than resting with nothing.",
                how = "Talk to the innkeeper, pick the highest-level food (and water) you can use, Shift-click it to buy a stack.",
                look = (inn.name or "the innkeeper") .. " <Innkeeper>, inside the inn",
                near = true,
                progress = function() return tostring(Errands.FoodCount() or 0) .. " in bags" end,
                done = function() return (Errands.FoodCount() or 0) >= 15 end,
            })
        end
    end

    -- hearth at the inn where you're questing
    local bind = ns.Route and ns.Route.Bind and ns.Route.Bind()
    local inn = Exact(Places.Find("inn", rec))
    local d = Dist(inn)
    local here = Quests.Here()
    -- not again within two levels of the last time you bound (no back and forth)
    local recent = rec.boundAtLevel and level < rec.boundAtLevel + 2
    if inn and d and d < 250 and here and level >= 3 and not recent then
        local bindFar = not bind or (Quests.Distance(bind, here) or 99999) > 1500
        local fit = ns.ZoneData.Fit(Places.MapName(here.map), level, rec.faction, rec.raceFile)
        if bindFar and fit >= 0.9 then
            out[#out + 1] = Step({
                id = "errand:hearth:" .. tostring(here.map), kind = "hearth", place = inn,
                title = "Make this inn your home",
                what = string.format("Talk to %s and set your Hearthstone here.", inn.name or "the innkeeper"),
                why = string.format("You'll be questing around here for a while; your Hearthstone now takes you to %s, far away.",
                    bind and bind.name or "somewhere else"),
                how = "Talk to the innkeeper and choose \"Make this inn your home\", then confirm.",
                look = (inn.name or "the innkeeper") .. " <Innkeeper>",
                near = true,
                progress = function() return "" end,
                done = function()
                    local b = ns.Route.Bind()
                    local h = Quests.Here()
                    return b and h and (Quests.Distance(b, h) or 99999) < 1500 or false
                end,
            })
        end
    end

    -- a flight path you're walking past
    if here and ns.Route and ns.Route.FlightPoints then
        local cont = Places.World(here.map, here.x, here.y)
        if cont then
            for _, fp in ipairs(ns.Route.FlightPoints(cont, rec)) do
                local spot = fp.spot or fp
                local dd = Quests.Distance(spot, here)
                if not fp.known and dd and dd < 300 then
                    out[#out + 1] = Step({
                        id = "errand:flight:" .. (fp.name or "?"), kind = "flight", place = { map = spot.map, x = spot.x, y = spot.y, name = fp.npc or fp.name, title = "Flight Master" },
                        title = "Learn this flight path",
                        what = string.format("Talk to %s to learn the %s flight path.", fp.npc or "the flight master", fp.name or "local"),
                        why = "It costs nothing, and later trips here take a flight instead of a long walk.",
                        how = "Right-click the flight master once; the map opens and the path is learned. Close the map.",
                        look = (fp.npc or "the flight master") .. ", next to a gryphon, wyvern or hippogryph",
                        near = true,
                        progress = function() return "" end,
                        done = function()
                            for _, p in ipairs(ns.Route.FlightPoints(cont, rec)) do
                                if p.name == fp.name then return p.known end
                            end
                            return true
                        end,
                    })
                    break
                end
            end
        end
    end
    return out
end
