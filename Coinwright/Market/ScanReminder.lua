--[[
  Coinwright - Auction House scan reminders
  When you walk into a town with an Auction House and your prices are
  more than 15 minutes old, Coinwright reminds you to scan. While you
  stay in that town he reminds you again every 15 minutes. Out in the
  wild he leaves you be.
]]

local _, ns = ...

local Reminder = {}
ns.ScanReminder = Reminder

local STALE = 15 * 60
local AH_TOWNS = { ["Gadgetzan"] = true, ["Booty Bay"] = true, ["Everlook"] = true }

local inTown = false
Reminder.last = 0 -- when we last reminded

function Reminder.InAuctionTown()
    local map = ns.Places and ns.Places.PlayerPos()
    if map and ns.PlaceData.cityCentre[map] then return true end
    local sub = GetSubZoneText and GetSubZoneText() or ""
    local mini = GetMinimapZoneText and GetMinimapZoneText() or ""
    return AH_TOWNS[sub] or AH_TOWNS[mini] or false
end

local function Age()
    local last = ns.db and ns.db.settings.lastFullScan or 0
    return time() - last
end

function Reminder.Remind()
    Reminder.last = time()
    local age = Age()
    local ageText = (ns.db.settings.lastFullScan or 0) == 0 and "You haven't scanned the Auction House yet."
        or string.format("Your prices are %d minutes old.", math.floor(age / 60))
    ns.Popup.Show({
        title = "Time for a Scan",
        text = ageText .. " Visit an auctioneer and press Scan so my advice stays sharp.",
        dwarf = "scanRemind",
        accept = "Guide me there", onAccept = function()
            local place = ns.Places.Find("auction")
            if place then ns.Navigator.Start(place) end
        end,
        cancel = "Later",
    })
end

function Reminder.Check(entered)
    if not ns.db or ns.db.settings.scanReminders == false then return end
    local here = Reminder.InAuctionTown()
    local wasInTown = inTown
    inTown = here and true or false
    if not here or (ns.Scanner and ns.Scanner.ahOpen) or (InCombatLockdown and InCombatLockdown()) then return end
    if Age() < STALE then return end
    local justArrived = not wasInTown and entered
    if justArrived and time() - Reminder.last > 120 then
        Reminder.Remind()
    elseif time() - Reminder.last >= STALE then
        Reminder.Remind()
    end
end

ns.RegisterEvent("ZONE_CHANGED_NEW_AREA", function() C_Timer.After(3, function() Reminder.Check(true) end) end)
ns.RegisterEvent("ZONE_CHANGED", function() C_Timer.After(1, function() Reminder.Check(true) end) end)
ns.On("PLAYER_READY", function()
    C_Timer.After(20, function() Reminder.Check(true) end)
    if C_Timer.NewTicker then C_Timer.NewTicker(60, function() Reminder.Check(false) end) end
end)
