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
local function Meat(node, look, zones) return { how = "loot", node = node, look = look, zones = zones } end
local function Fish(look, zones) return { how = "fish", prof = "Fishing", node = "fishing pools", look = look, zones = zones } end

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
    -- Bolts: Tailoring makes them from cloth (no forge needed)
    ["Bolt of Linen Cloth"]    = { how = "smelt", make = "tailor", ore = "Linen Cloth", per = 2 },
    ["Bolt of Woolen Cloth"]   = { how = "smelt", make = "tailor", ore = "Wool Cloth", per = 3 },
    ["Bolt of Silk Cloth"]     = { how = "smelt", make = "tailor", ore = "Silk Cloth", per = 4 },
    ["Bolt of Mageweave"]      = { how = "smelt", make = "tailor", ore = "Mageweave Cloth", per = 5 },
    ["Bolt of Runecloth"]      = { how = "smelt", make = "tailor", ore = "Runecloth", per = 5 },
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
    -- Cooking: meat and eggs from beasts (no profession needed, just loot them)
    ["Chunk of Boar Meat"]  = Meat("boars", "loot boars and quilboar pigs", { 1411, 1429, 1412, 1426 }),
    ["Stringy Wolf Meat"]   = Meat("wolves", "loot young wolves and coyotes", { 1429, 1420, 1426, 1411 }),
    ["Coyote Meat"]         = Meat("coyotes", "loot coyotes in Westfall and Redridge", { 1436, 1433 }),
    ["Crawler Meat"]        = Meat("crawlers", "loot crabs and crawlers along the coast", { 1436, 1437, 1439 }),
    ["Crawler Claw"]        = Meat("crawlers", "loot crabs and crawlers along the coast", { 1436, 1437, 1439 }),
    ["Goretusk Liver"]      = Meat("Goretusks", "loot Goretusk boars in Westfall", { 1436 }),
    ["Boar Ribs"]           = Meat("boars", "loot mountain and young boars", { 1426, 1433 }),
    ["Bear Meat"]           = Meat("bears", "loot bears", { 1421, 1442, 1424, 1426 }),
    ["Kodo Meat"]           = Meat("kodos", "loot kodos in the Barrens", { 1413, 1412 }),
    ["Strider Meat"]        = Meat("plainstriders", "loot plainstriders and fleetfoot striders", { 1413, 1412 }),
    ["Scorpid Stinger"]     = Meat("scorpids", "loot scorpids in Durotar", { 1411 }),
    ["Crocolisk Meat"]      = Meat("crocolisks", "loot crocolisks by rivers and swamps", { 1437, 1432, 1424 }),
    ["Lion Meat"]           = Meat("lions", "loot lions in Hillsbrad and the Arathi Highlands", { 1424, 1417 }),
    ["Raptor Flesh"]        = Meat("raptors", "loot raptors in the Wetlands, Barrens and Stranglethorn", { 1437, 1413, 1434 }),
    ["Big Bear Meat"]       = Meat("bears", "loot big bears in Hillsbrad and the Arathi Highlands", { 1424, 1417 }),
    ["Tiger Meat"]          = Meat("tigers", "loot tigers in Stranglethorn", { 1434 }),
    ["Small Egg"]           = Meat("birds", "loot small birds, owls and tallstriders", { 1438, 1426, 1429, 1411 }),
    ["Murloc Fin"]          = Meat("murlocs", "loot murlocs along coasts and lakes", { 1436, 1437, 1439, 1429 }),
    ["Tangy Clam Meat"]     = Meat("murlocs", "open Big-mouth Clams: murlocs and makrura on the coast drop them, and you can fish them up", { 1437, 1434, 1417 }),
    ["Zesty Clam Meat"]     = Meat("murlocs", "open Thick-shelled Clams: murlocs and makrura on southern coasts drop them", { 1434, 1446 }),
    -- Fish (needs Fishing, which anyone can learn: it doesn't use a profession slot)
    ["Raw Brilliant Smallfish"]  = Fish("fish in any lake or river in starting zones", { 1411, 1429, 1426, 1420, 1412, 1438 }),
    ["Raw Slitherskin Mackerel"] = Fish("fish in the sea off starting zones", { 1411, 1429, 1439, 1436 }),
    ["Raw Longjaw Mud Snapper"]  = Fish("fish in rivers and lakes in level 10-20 zones", { 1413, 1436, 1421, 1439 }),
    ["Raw Bristle Whisker Catfish"] = Fish("fish in rivers in level 15-30 zones", { 1413, 1437, 1424, 1442 }),
}

-- Item IDs for every material above, so nothing depends on the game having
-- loaded the item's name yet (right after logging in it often hasn't).
M.ids = {
    [2447] = "Peacebloom", [765] = "Silverleaf", [2449] = "Earthroot", [785] = "Mageroyal", [2450] = "Briarthorn",
    [2453] = "Bruiseweed", [2452] = "Swiftthistle", [3820] = "Stranglekelp", [3355] = "Wild Steelbloom",
    [3356] = "Kingsblood", [3357] = "Liferoot", [3369] = "Grave Moss", [3818] = "Fadeleaf", [3821] = "Goldthorn",
    [3358] = "Khadgar's Whisker", [4625] = "Firebloom", [8831] = "Purple Lotus", [8838] = "Sungrass",
    [13464] = "Golden Sansam", [13463] = "Dreamfoil", [13465] = "Mountain Silversage",
    [2770] = "Copper Ore", [2771] = "Tin Ore", [2775] = "Silver Ore", [2772] = "Iron Ore", [2776] = "Gold Ore",
    [3858] = "Mithril Ore", [7911] = "Truesilver Ore", [10620] = "Thorium Ore",
    [2835] = "Rough Stone", [2836] = "Coarse Stone", [2838] = "Heavy Stone", [7912] = "Solid Stone", [12365] = "Dense Stone",
    [2840] = "Copper Bar", [3576] = "Tin Bar", [2841] = "Bronze Bar", [2842] = "Silver Bar", [3575] = "Iron Bar",
    [3577] = "Gold Bar", [3860] = "Mithril Bar", [12359] = "Thorium Bar",
    [2934] = "Ruined Leather Scraps", [2318] = "Light Leather", [783] = "Light Hide", [2319] = "Medium Leather",
    [4232] = "Medium Hide", [4234] = "Heavy Leather", [4235] = "Heavy Hide", [4304] = "Thick Leather",
    [8169] = "Thick Hide", [8170] = "Rugged Leather",
    [2589] = "Linen Cloth", [2592] = "Wool Cloth", [4306] = "Silk Cloth", [4338] = "Mageweave Cloth", [14047] = "Runecloth",
    [769] = "Chunk of Boar Meat", [2672] = "Stringy Wolf Meat", [2673] = "Coyote Meat", [2674] = "Crawler Meat",
    [2675] = "Crawler Claw", [723] = "Goretusk Liver", [2677] = "Boar Ribs", [3173] = "Bear Meat", [5467] = "Kodo Meat",
    [5469] = "Strider Meat", [5466] = "Scorpid Stinger", [2924] = "Crocolisk Meat", [3731] = "Lion Meat",
    [12184] = "Raptor Flesh", [3730] = "Big Bear Meat", [12202] = "Tiger Meat", [6889] = "Small Egg", [1468] = "Murloc Fin",
    [6291] = "Raw Brilliant Smallfish", [6303] = "Raw Slitherskin Mackerel", [6289] = "Raw Longjaw Mud Snapper",
    [6308] = "Raw Bristle Whisker Catfish",
    [3371] = "Empty Vial", [3372] = "Leaded Vial", [8925] = "Crystal Vial", [2320] = "Coarse Thread", [2321] = "Fine Thread",
    [4291] = "Silken Thread", [8343] = "Heavy Silken Thread", [2880] = "Weak Flux", [3466] = "Strong Flux",
    [4289] = "Salt", [15409] = "Refined Deeprock Salt", [30817] = "Simple Flour", [2678] = "Mild Spices",
    [2692] = "Hot Spices", [3713] = "Soothing Spices", [6260] = "Blue Dye", [2604] = "Red Dye", [4340] = "Gray Dye",
    [2605] = "Green Dye", [4341] = "Yellow Dye", [4342] = "Purple Dye", [2325] = "Black Dye",
    [2996] = "Bolt of Linen Cloth", [2997] = "Bolt of Woolen Cloth", [4305] = "Bolt of Silk Cloth",
    [4339] = "Bolt of Mageweave", [14048] = "Bolt of Runecloth", [5504] = "Tangy Clam Meat", [7974] = "Zesty Clam Meat",
    [2324] = "Bleach", [6217] = "Copper Rod", [4470] = "Simple Wood", [3857] = "Coal",
}

-- The material's real name: our own list first (always known), then the game.
function M.Name(itemID, fallback)
    if itemID and M.ids[itemID] then return M.ids[itemID] end
    if fallback and not fallback:find("^Item %d+$") then return fallback end
    return fallback
end

function M.NameKnown(name) return name ~= nil and name ~= "?" and not name:find("^Item %d+$") end

-- Things a trade supplies vendor sells (always cheapest there).
M.vendor = {
    ["Empty Vial"] = true, ["Leaded Vial"] = true, ["Crystal Vial"] = true,
    ["Coarse Thread"] = true, ["Fine Thread"] = true, ["Silken Thread"] = true, ["Heavy Silken Thread"] = true,
    ["Weak Flux"] = true, ["Strong Flux"] = true, ["Salt"] = true, ["Refined Deeprock Salt"] = true,
    ["Simple Flour"] = true, ["Mild Spices"] = true, ["Hot Spices"] = true, ["Soothing Spices"] = true,
    ["Blue Dye"] = true, ["Red Dye"] = true, ["Gray Dye"] = true, ["Bleach"] = true,
    ["Green Dye"] = true, ["Yellow Dye"] = true, ["Purple Dye"] = true, ["Black Dye"] = true,
    ["Copper Rod"] = true, ["Simple Wood"] = true, ["Coal"] = true,
}
