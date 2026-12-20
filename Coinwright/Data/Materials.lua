--[[
  Coinwright - Where crafting materials come from
  Keyed by item name. For each material: how to get it (gather with a
  profession, loot from monsters, or buy from a vendor), the node or
  monsters, the zones, and what it looks like so you can spot it.
  Zones are uiMapIDs (see Data/Places.lua).
]]

local _, ns = ...

local M = {}
ns.MaterialData = M

local function Herb(look, zones) return { how = "gather", prof = "Herbalism", look = look, zones = zones } end
local function Ore(node, look, zones, per) return { how = "gather", prof = "Mining", node = node, look = look, zones = zones, per = per } end
local function Skin(look, zones) return { how = "gather", prof = "Skinning", node = "beasts", look = look, zones = zones } end
local function Cloth(look, zones) return { how = "loot", node = "humanoids", look = look, zones = zones } end

M.items = {
    -- Herbs (the herb and the plant share a name)
    ["Peacebloom"]        = Herb("small white flowers on short stems in grassy meadows", { 1411, 1412, 1420, 1429, 1438, 1426 }),
    ["Silverleaf"]        = Herb("a low silvery-green leafy plant, often under trees and near hills", { 1411, 1412, 1420, 1429, 1438, 1426 }),
    ["Earthroot"]         = Herb("a knobbly brown root poking out of the ground by hills and rocks", { 1411, 1412, 1420, 1429, 1426 }),
    ["Mageroyal"]         = Herb("a stalk with small purple-blue flowers in open fields", { 1413, 1421, 1439, 1436, 1432 }),
    ["Briarthorn"]        = Herb("a thorny bush with pink flowers, near hills and roads", { 1413, 1421, 1439, 1436, 1432 }),
    ["Bruiseweed"]        = Herb("spiky dark-green leaves on hillsides and riverbanks", { 1413, 1442, 1440, 1424, 1433 }),
    ["Swiftthistle"]      = Herb("a bonus herb you sometimes get when picking Mageroyal or Briarthorn", { 1413, 1421, 1439, 1436 }),
    ["Stranglekelp"]      = Herb("long green seaweed swaying underwater along the coast", { 1439, 1436, 1421, 1437 }),
    ["Wild Steelbloom"]   = Herb("a steel-grey flowering plant on rocky hills", { 1424, 1442, 1417, 1434 }),
    ["Kingsblood"]        = Herb("a tall plant with red bell-shaped flowers in grassy areas", { 1424, 1440, 1437, 1417 }),
    ["Liferoot"]          = Herb("a green bulb plant along rivers and lake shores", { 1424, 1440, 1437, 1434 }),
    ["Grave Moss"]        = Herb("dark moss growing in graveyards and crypts", { 1431, 1437, 1443 }),
    ["Fadeleaf"]          = Herb("a pale leafy plant in shady swamps and forests", { 1417, 1434, 1435, 1445 }),
    ["Goldthorn"]         = Herb("a golden thorny plant on hillsides", { 1417, 1434, 1435, 1445 }),
    ["Khadgar's Whisker"] = Herb("a tall plant with yellow whiskers in swamps and hills", { 1417, 1434, 1435, 1445 }),
    ["Firebloom"]         = Herb("a bright red-orange flower in dry, hot lands", { 1446, 1427, 1418, 1419 }),
    ["Purple Lotus"]      = Herb("a purple lotus flower near ruins and on hills", { 1444, 1446, 1425, 1440 }),
    ["Sungrass"]          = Herb("tall golden grass in open plains", { 1444, 1425, 1446, 1448 }),
    ["Golden Sansam"]     = Herb("a golden-leafed plant in jungles and forests", { 1449, 1444, 1448, 1428 }),
    ["Dreamfoil"]         = Herb("a pale blue-green fern in lush valleys", { 1449, 1448, 1451, 1447 }),
    ["Mountain Silversage"] = Herb("a silver plant on mountain slopes", { 1452, 1449, 1428, 1451 }),
    -- Ore and stone
    ["Copper Ore"]    = Ore("Copper Vein", "dull orange-brown streaks in rock faces and cave walls", { 1411, 1412, 1420, 1429, 1426, 1439 }),
    ["Rough Stone"]   = Ore("Copper Vein", "comes with the ore when you mine Copper Veins", { 1411, 1412, 1420, 1429, 1426 }),
    ["Tin Ore"]       = Ore("Tin Vein", "grey-green streaks in rocky hills", { 1413, 1436, 1433, 1424, 1442, 1432 }),
    ["Coarse Stone"]  = Ore("Tin Vein", "comes with the ore when you mine Tin Veins", { 1413, 1436, 1433, 1424 }),
    ["Silver Ore"]    = Ore("Silver Vein", "a rare shiny silver seam that sometimes appears instead of tin", { 1413, 1436, 1433, 1424 }),
    ["Iron Ore"]      = Ore("Iron Deposit", "dark rock with rusty red streaks", { 1417, 1443, 1434, 1441 }),
    ["Heavy Stone"]   = Ore("Iron Deposit", "comes with the ore when you mine Iron Deposits", { 1417, 1443, 1434 }),
    ["Gold Ore"]      = Ore("Gold Vein", "a rare yellow seam that sometimes appears instead of iron", { 1417, 1443, 1434 }),
    ["Mithril Ore"]   = Ore("Mithril Deposit", "blue-silver rock seams on mountain cliffs", { 1418, 1425, 1446, 1427 }),
    ["Solid Stone"]   = Ore("Mithril Deposit", "comes with the ore when you mine Mithril Deposits", { 1418, 1425, 1446 }),
    ["Truesilver Ore"] = Ore("Truesilver Deposit", "a rare bright silver seam among mithril", { 1418, 1425, 1446 }),
    ["Thorium Ore"]   = Ore("Small Thorium Vein", "green-gold glowing rock seams", { 1449, 1428, 1452, 1423, 1451 }),
    ["Dense Stone"]   = Ore("Small Thorium Vein", "comes with the ore when you mine Thorium Veins", { 1449, 1428, 1452 }),
    -- Bars: mine the ore, then smelt it at a forge
    ["Copper Bar"]  = { how = "smelt", ore = "Copper Ore", per = 1 },
    ["Tin Bar"]     = { how = "smelt", ore = "Tin Ore", per = 1 },
    ["Bronze Bar"]  = { how = "smelt", ore = "Copper Ore", also = "Tin Ore", per = 0.5 },
    ["Silver Bar"]  = { how = "smelt", ore = "Silver Ore", per = 1 },
    ["Iron Bar"]    = { how = "smelt", ore = "Iron Ore", per = 1 },
    ["Gold Bar"]    = { how = "smelt", ore = "Gold Ore", per = 1 },
    ["Mithril Bar"] = { how = "smelt", ore = "Mithril Ore", per = 1 },
    ["Thorium Bar"] = { how = "smelt", ore = "Thorium Ore", per = 1 },
    -- Leather
    ["Ruined Leather Scraps"] = Skin("skin any low-level beast: wolves, boars, cats", { 1411, 1412, 1420, 1429, 1438, 1426 }),
    ["Light Leather"]  = Skin("skin beasts level 5-20: boars, wolves, plainstriders", { 1411, 1412, 1413, 1436, 1429, 1421 }),
    ["Light Hide"]     = Skin("an occasional bonus when skinning beasts level 5-20", { 1413, 1436, 1421 }),
    ["Medium Leather"] = Skin("skin beasts level 20-30: wolves, bears, kodos", { 1413, 1424, 1440, 1442, 1437 }),
    ["Medium Hide"]    = Skin("an occasional bonus when skinning beasts level 20-30", { 1424, 1440, 1437 }),
    ["Heavy Leather"]  = Skin("skin beasts level 30-40: raptors, tigers, panthers", { 1434, 1417, 1443, 1441 }),
    ["Heavy Hide"]     = Skin("an occasional bonus when skinning beasts level 30-40", { 1434, 1417, 1443 }),
    ["Thick Leather"]  = Skin("skin beasts level 40-50: yetis, hyenas, gorillas", { 1444, 1446, 1425 }),
    ["Thick Hide"]     = Skin("an occasional bonus when skinning beasts level 40-50", { 1444, 1446, 1425 }),
    ["Rugged Leather"] = Skin("skin beasts level 50-60: devilsaurs, bears, chimaeras", { 1449, 1452, 1448 }),
    -- Cloth (no profession needed)
    ["Linen Cloth"]    = Cloth("drops from humanoids level 5-15: bandits, cultists, kobold miners", { 1436, 1421, 1411, 1413, 1439 }),
    ["Wool Cloth"]     = Cloth("drops from humanoids level 15-25: bandits, ogres, harpies", { 1431, 1424, 1442, 1440, 1433 }),
    ["Silk Cloth"]     = Cloth("drops from humanoids level 25-35: trolls, ogres, centaurs", { 1417, 1443, 1434, 1441 }),
    ["Mageweave Cloth"] = Cloth("drops from humanoids level 35-45: trolls, ogres, pirates", { 1446, 1444, 1425, 1434 }),
    ["Runecloth"]      = Cloth("drops from humanoids level 45-60: undead, demons, satyrs", { 1422, 1423, 1452, 1448 }),
}

-- Things a trade supplies vendor sells (always cheapest there).
M.vendor = {
    ["Empty Vial"] = true, ["Leaded Vial"] = true, ["Crystal Vial"] = true,
    ["Coarse Thread"] = true, ["Fine Thread"] = true, ["Silken Thread"] = true, ["Heavy Silken Thread"] = true,
    ["Weak Flux"] = true, ["Strong Flux"] = true, ["Salt"] = true, ["Refined Deeprock Salt"] = true,
    ["Simple Flour"] = true, ["Mild Spices"] = true, ["Hot Spices"] = true, ["Soothing Spices"] = true,
    ["Blue Dye"] = true, ["Red Dye"] = true, ["Gray Dye"] = true, ["Bleach"] = true,
    ["Copper Rod"] = true, ["Simple Wood"] = true, ["Coal"] = true,
}
