--[[
  Coinwright - Boats, zeppelins and flight speeds
  The ships and zeppelins that cross between the continents. Spots are
  approximate (where you stand to board); Coinwright learns the exact
  spot the first time you sail, and uses yours from then on.
  side: A = Alliance only, H = Horde only, C = anyone.
  cont: 0 = Eastern Kingdoms, 1 = Kalimdor.
]]

local _, ns = ...

local T = {}
ns.TravelData = T

-- The continent map for each continent (for flight points).
T.continentMap = { [0] = 1415, [1] = 1414 }

T.transports = {
    { kind = "zeppelin", side = "H", name = "the zeppelin to Undercity",
      a = { map = 1411, x = 0.506, y = 0.126, name = "Zeppelin tower outside Orgrimmar", cont = 1 },
      b = { map = 1420, x = 0.607, y = 0.588, name = "Zeppelin tower near Undercity", cont = 0 } },
    { kind = "zeppelin", side = "H", name = "the zeppelin to Grom'gol (Stranglethorn)",
      a = { map = 1411, x = 0.509, y = 0.138, name = "Zeppelin tower outside Orgrimmar", cont = 1 },
      b = { map = 1434, x = 0.316, y = 0.291, name = "Grom'gol zeppelin tower", cont = 0 } },
    { kind = "boat", side = "C", name = "the boat between Ratchet and Booty Bay",
      a = { map = 1413, x = 0.637, y = 0.386, name = "Ratchet docks", cont = 1 },
      b = { map = 1434, x = 0.259, y = 0.731, name = "Booty Bay docks", cont = 0 } },
    { kind = "boat", side = "A", name = "the boat between Theramore and Menethil",
      a = { map = 1445, x = 0.715, y = 0.563, name = "Theramore docks", cont = 1 },
      b = { map = 1437, x = 0.049, y = 0.634, name = "Menethil Harbor docks", cont = 0 } },
    { kind = "boat", side = "A", name = "the boat between Auberdine and Menethil",
      a = { map = 1439, x = 0.324, y = 0.438, name = "Auberdine docks", cont = 1 },
      b = { map = 1437, x = 0.046, y = 0.571, name = "Menethil Harbor docks", cont = 0 } },
}

-- Rough speeds in yards a second.
T.speed = { foot = 7, mount = 11.2, fastMount = 14, taxi = 28 }
T.TAXI_WAIT = 25     -- seconds to talk, pick and take off
T.HEARTH_TIME = 25   -- cast plus loading screen
T.BOAT_WAIT = 150    -- average wait for a boat or zeppelin
T.HEARTHSTONE = 6948
