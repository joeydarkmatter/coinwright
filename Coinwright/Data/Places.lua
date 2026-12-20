--[[
  Coinwright - Places
  Where things are in the world. Coinwright finds exact spots three ways,
  best first:
    1. Places you've been: every trainer and merchant you talk to is
       remembered (Travel/Places.lua).
    2. The QuestieDB addon, if you have it installed, which knows every
       NPC's spot.
    3. This file: the right city or zone, written by hand. Spots marked
       approx are rough; once there, ask a city guard for directions.

  Map numbers are the game's uiMapIDs for the classic world. x and y run
  from 0 to 1 across the map.
]]

local _, ns = ...

local P = {}
ns.PlaceData = P

P.maps = {
    [1411] = { name = "Durotar", side = "H" },        [1412] = { name = "Mulgore", side = "H" },
    [1413] = { name = "The Barrens", side = "H" },    [1416] = { name = "Alterac Mountains", side = "C" },
    [1417] = { name = "Arathi Highlands", side = "C" }, [1418] = { name = "Badlands", side = "C" },
    [1419] = { name = "Blasted Lands", side = "C" },  [1420] = { name = "Tirisfal Glades", side = "H" },
    [1421] = { name = "Silverpine Forest", side = "H" }, [1422] = { name = "Western Plaguelands", side = "C" },
    [1423] = { name = "Eastern Plaguelands", side = "C" }, [1424] = { name = "Hillsbrad Foothills", side = "C" },
    [1425] = { name = "The Hinterlands", side = "C" }, [1426] = { name = "Dun Morogh", side = "A" },
    [1427] = { name = "Searing Gorge", side = "C" },  [1428] = { name = "Burning Steppes", side = "C" },
    [1429] = { name = "Elwynn Forest", side = "A" },  [1431] = { name = "Duskwood", side = "A" },
    [1432] = { name = "Loch Modan", side = "A" },     [1433] = { name = "Redridge Mountains", side = "A" },
    [1434] = { name = "Stranglethorn Vale", side = "C" }, [1435] = { name = "Swamp of Sorrows", side = "C" },
    [1436] = { name = "Westfall", side = "A" },       [1437] = { name = "Wetlands", side = "A" },
    [1438] = { name = "Teldrassil", side = "A" },     [1439] = { name = "Darkshore", side = "A" },
    [1440] = { name = "Ashenvale", side = "C" },      [1441] = { name = "Thousand Needles", side = "C" },
    [1442] = { name = "Stonetalon Mountains", side = "C" }, [1443] = { name = "Desolace", side = "C" },
    [1444] = { name = "Feralas", side = "C" },        [1445] = { name = "Dustwallow Marsh", side = "C" },
    [1446] = { name = "Tanaris", side = "C" },        [1447] = { name = "Azshara", side = "C" },
    [1448] = { name = "Felwood", side = "C" },        [1449] = { name = "Un'Goro Crater", side = "C" },
    [1451] = { name = "Silithus", side = "C" },       [1452] = { name = "Winterspring", side = "C" },
    [1453] = { name = "Stormwind City", side = "A" }, [1454] = { name = "Orgrimmar", side = "H" },
    [1455] = { name = "Ironforge", side = "A" },      [1456] = { name = "Thunder Bluff", side = "H" },
    [1457] = { name = "Darnassus", side = "A" },      [1458] = { name = "Undercity", side = "H" },
}

-- Capital cities: the middle of town, where a guard is never far away.
P.capitals = {
    Alliance = { 1453, 1455, 1457 },
    Horde = { 1454, 1456, 1458 },
}
P.cityCentre = {
    [1453] = { 0.62, 0.62 }, [1454] = { 0.52, 0.62 }, [1455] = { 0.52, 0.50 },
    [1456] = { 0.46, 0.50 }, [1457] = { 0.42, 0.45 }, [1458] = { 0.66, 0.40 },
}

-- Race (UnitRace's second value) -> home city.
P.homeCity = {
    Human = 1453, Dwarf = 1455, Gnome = 1455, NightElf = 1457,
    Orc = 1454, Troll = 1454, Tauren = 1456, Scourge = 1458, Undead = 1458,
}

-- Which capitals train each class (classic).
P.classCities = {
    WARRIOR = { 1453, 1455, 1457, 1454, 1456, 1458 },
    PALADIN = { 1453, 1455 },
    HUNTER  = { 1455, 1457, 1454, 1456 },
    ROGUE   = { 1453, 1455, 1454, 1458 },
    PRIEST  = { 1453, 1455, 1457, 1458 },
    SHAMAN  = { 1454, 1456 },
    MAGE    = { 1453, 1455, 1454, 1458 },
    WARLOCK = { 1453, 1455, 1454, 1458 },
    DRUID   = { 1457, 1456 },
}

-- Riding trainers by race (approx spots).
P.riding = {
    Human    = { map = 1429, x = 0.84, y = 0.65, where = "Eastvale Logging Camp" },
    Dwarf    = { map = 1426, x = 0.63, y = 0.50, where = "Amberstill Ranch" },
    Gnome    = { map = 1426, x = 0.49, y = 0.48, where = "Steelgrill's Depot" },
    NightElf = { map = 1457, x = 0.38, y = 0.15, where = "Darnassus" },
    Orc      = { map = 1454, x = 0.69, y = 0.13, where = "Valley of Honor" },
    Troll    = { map = 1411, x = 0.55, y = 0.75, where = "Sen'jin Village" },
    Tauren   = { map = 1412, x = 0.47, y = 0.58, where = "Bloodhoof Village" },
    Scourge  = { map = 1420, x = 0.60, y = 0.52, where = "Brill" },
}

-- Names that QuestieDB and NPC titles use, to recognise each trainer.
P.professionWords = {
    Alchemy = { "alchem" }, Blacksmithing = { "blacksmith", "armorsmith", "weaponsmith" },
    Enchanting = { "enchant" }, Engineering = { "engineer" }, Herbalism = { "herbal" },
    Leatherworking = { "leatherwork" }, Mining = { "mining", "miner" }, Skinning = { "skinn" },
    Tailoring = { "tailor" }, Cooking = { "cook", "chef" }, Fishing = { "fish" }, ["First Aid"] = { "first aid" },
}

-- Gathering: the best zones for each skill range. side lets Coinwright
-- skip zones held by the other faction. nodes are what you'll gather.
P.farming = {
    Mining = {
        { min = 1, max = 65, nodes = { "Copper Vein" }, zones = { 1411, 1412, 1420, 1429, 1426, 1439 } },
        { min = 65, max = 125, nodes = { "Tin Vein", "Silver Vein" }, zones = { 1413, 1436, 1433, 1424, 1442, 1432 } },
        { min = 125, max = 175, nodes = { "Iron Deposit", "Gold Vein" }, zones = { 1417, 1443, 1434, 1441 } },
        { min = 175, max = 245, nodes = { "Mithril Deposit", "Truesilver Deposit" }, zones = { 1418, 1425, 1446, 1427 } },
        { min = 245, max = 300, nodes = { "Small Thorium Vein", "Rich Thorium Vein" }, zones = { 1449, 1428, 1452, 1423, 1451 } },
    },
    Herbalism = {
        { min = 1, max = 70, nodes = { "Peacebloom", "Silverleaf", "Earthroot" }, zones = { 1411, 1412, 1420, 1429, 1438, 1426 } },
        { min = 70, max = 125, nodes = { "Mageroyal", "Briarthorn", "Bruiseweed" }, zones = { 1413, 1421, 1439, 1436, 1432 } },
        { min = 125, max = 160, nodes = { "Wild Steelbloom", "Kingsblood", "Liferoot" }, zones = { 1424, 1440, 1442, 1437 } },
        { min = 160, max = 205, nodes = { "Fadeleaf", "Goldthorn", "Khadgar's Whisker" }, zones = { 1417, 1434, 1435, 1445 } },
        { min = 205, max = 250, nodes = { "Sungrass", "Purple Lotus", "Firebloom" }, zones = { 1444, 1425, 1446 } },
        { min = 250, max = 300, nodes = { "Golden Sansam", "Dreamfoil", "Mountain Silversage" }, zones = { 1449, 1448, 1452, 1423 } },
    },
    Skinning = {
        { min = 1, max = 75, nodes = { "Boars, wolves and cats" }, zones = { 1411, 1412, 1420, 1429, 1438, 1426 } },
        { min = 75, max = 150, nodes = { "Plainstriders, kodos, wolves" }, zones = { 1413, 1436, 1433, 1421, 1439 } },
        { min = 150, max = 200, nodes = { "Raptors, tigers, panthers" }, zones = { 1434, 1417, 1443 } },
        { min = 200, max = 250, nodes = { "Yetis, hyenas, gorillas" }, zones = { 1444, 1446, 1425 } },
        { min = 250, max = 300, nodes = { "Devilsaurs, bears, chimaeras" }, zones = { 1449, 1452, 1448 } },
    },
    Fishing = {
        { min = 1, max = 75, nodes = { "Any water near town" }, zones = { 1411, 1412, 1420, 1429, 1438, 1426 } },
        { min = 75, max = 150, nodes = { "Rivers and coasts" }, zones = { 1413, 1436, 1421, 1439 } },
        { min = 150, max = 225, nodes = { "Coasts and lakes" }, zones = { 1434, 1443, 1445, 1417 } },
        { min = 225, max = 300, nodes = { "Open sea and pools" }, zones = { 1446, 1444, 1447 } },
    },
}

-- Monster levels in each zone, so the guide never sends a level 12
-- character into a level 40 zone.
P.levels = {
    [1411] = { 1, 10 }, [1412] = { 1, 10 }, [1413] = { 10, 25 }, [1416] = { 30, 40 }, [1417] = { 30, 40 },
    [1418] = { 35, 45 }, [1419] = { 45, 55 }, [1420] = { 1, 10 }, [1421] = { 10, 20 }, [1422] = { 51, 58 },
    [1423] = { 53, 60 }, [1424] = { 20, 30 }, [1425] = { 40, 50 }, [1426] = { 1, 10 }, [1427] = { 43, 50 },
    [1428] = { 50, 58 }, [1429] = { 1, 10 }, [1431] = { 18, 30 }, [1432] = { 10, 20 }, [1433] = { 15, 25 },
    [1434] = { 30, 45 }, [1435] = { 35, 45 }, [1436] = { 10, 20 }, [1437] = { 20, 30 }, [1438] = { 1, 10 },
    [1439] = { 10, 20 }, [1440] = { 18, 30 }, [1441] = { 25, 35 }, [1442] = { 15, 27 }, [1443] = { 30, 40 },
    [1444] = { 40, 50 }, [1445] = { 35, 45 }, [1446] = { 40, 50 }, [1447] = { 45, 55 }, [1448] = { 48, 55 },
    [1449] = { 48, 55 }, [1451] = { 55, 60 }, [1452] = { 55, 60 },
}

-- The spells the game casts when you gather, to learn where nodes are.
P.gatherSpells = {
    [2366] = "Herbalism", [2368] = "Herbalism", [3570] = "Herbalism", [11993] = "Herbalism",
    [2575] = "Mining", [2576] = "Mining", [3564] = "Mining", [10248] = "Mining",
    [8613] = "Skinning", [8617] = "Skinning", [8618] = "Skinning", [10768] = "Skinning",
}
P.gatherSpellNames = { ["Herb Gathering"] = "Herbalism", ["Mining"] = "Mining", ["Skinning"] = "Skinning" }

-- What to tell the player about each kind of farming.
P.strategy = {
    Mining = "Turn on Find Minerals (in your spellbook) so ore shows on the minimap. Follow the arrow from patch to patch and mine every vein you pass, even ones that no longer give skill. Keep a Mining Pick in your bags.",
    Herbalism = "Turn on Find Herbs (in your spellbook) so herbs show on the minimap. Follow the arrow from patch to patch and pick every herb you pass. Herbs hug hillsides, riverbanks and tree lines.",
    Skinning = "Kill the beasts along the loop and skin every one, even the grey ones that give no loot. Keep a Skinning Knife in your bags. Pull one beast at a time.",
    Fishing = "Equip your fishing pole, find open water near the arrow and fish until the next skill point. Fishing is slow at first; a Shiny Bauble lure helps.",
}
