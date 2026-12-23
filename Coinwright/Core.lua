--[[
  Coinwright - Core
  The addon's backbone: a shared namespace, saved data, game events and
  internal messages. Every other file receives the same `ns` table, so
  later chapters (auction scans, gold goals, travel arrow) plug in by
  listening to the messages fired here.

  Internal messages fired:
    "DB_READY"            saved data is loaded (CoinwrightDB is usable)
    "PLAYER_READY"        the character has fully entered the world
    "CHARACTER_UPDATED"   (key, record) a character scan just finished
    "PRICES_UPDATED"      Auction House or vendor prices changed
    "RECIPES_UPDATED"     (skillLine) recipes were read from a profession window
    "SCAN_STATE"          an Auction House scan started, progressed or ended
    "AH_OPENED"           the Auction House window opened
    "ITEMS_LOADED"        item names finished loading from the server
    "RULES_CHANGED"       a selling rule or option was changed
    "GOALS_CHANGED"       a gold goal was added, removed, starred or finished
    "PLACES_UPDATED"      a trainer or vendor spot was learned
    "TRAVEL_CHANGED"      the travel arrow started, moved on or stopped
    "GUIDE_CHANGED"       the guide started, stopped or moved to another step
    "BANK_UPDATED"        the bank was read (CoinwrightDB.characters[key].bank)
    "LEARNED"             (what, ...) Coinwright learned a gathering spot or a craft's skill gain
    "MODULES_CHANGED"     (id, on) a hub module was switched on or off
    "TRAINING_UPDATED"    the class trainer's list was read, or a skill was learned
    "DUNGEONS_UPDATED"    you entered a dungeon (entries per hour changed)
]]

local ADDON_NAME, ns = ...
_G.Coinwright = ns -- handy for /dump Coinwright while testing

ns.ADDON_NAME = ADDON_NAME

local GetMeta = (C_AddOns and C_AddOns.GetAddOnMetadata) or _G.GetAddOnMetadata
ns.version = (GetMeta and GetMeta(ADDON_NAME, "Version")) or "dev"

---------------------------------------------------------------------------
-- Chat output
---------------------------------------------------------------------------
local PREFIX = "|cffd4a017Coinwright|r: "

function ns.Print(...)
    local parts = {}
    for i = 1, select("#", ...) do
        parts[#parts + 1] = tostring((select(i, ...)))
    end
    local text = table.concat(parts, " ")
    print(PREFIX .. text)
    ns.Log(text)
end

-- The last 40 things Coinwright said or noticed, for the feedback report.
ns.log = {}
function ns.Log(text)
    local stamp = date and date("%H:%M:%S") or ""
    table.insert(ns.log, stamp .. "  " .. tostring(text):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", ""))
    while #ns.log > 40 do table.remove(ns.log, 1) end
end

---------------------------------------------------------------------------
-- Error catcher: a problem in one part of Coinwright never floods you with
-- errors. Each different error is reported once in chat, saved, and can be
-- copied with /coinwright errors.
---------------------------------------------------------------------------
ns.errors = {}
local seen = {}

local function Trace(err)
    local stack = debugstack and debugstack(3, 12, 0) or ""
    return tostring(err) .. "\n" .. stack
end

function ns.ReportError(err, where)
    local text = tostring(err)
    local key = (where or "?") .. "|" .. text:gsub("\n.*", "")
    if seen[key] then
        seen[key].count = seen[key].count + 1
        return
    end
    local entry = { where = where or "?", text = text, count = 1, t = time and time() or 0, version = ns.version }
    seen[key] = entry
    table.insert(ns.errors, entry)
    if ns.db then
        ns.db.errors = ns.db.errors or {}
        table.insert(ns.db.errors, entry)
        while #ns.db.errors > 20 do table.remove(ns.db.errors, 1) end
    end
    print("|cffd4a017Coinwright|r: |cffff6060hit a problem (" .. entry.where .. ").|r Type /coinwright report (or press Send feedback on the Hearth) to copy the details for Claude.")
    ns.Log("problem: " .. entry.where .. ": " .. text:gsub("\n.*", ""))
    geterrorhandler()(text:gsub("\n.*", ""))
end

-- Runs fn safely. Returns ok plus fn's results.
function ns.Try(where, fn, ...)
    local n, args = select("#", ...), { ... }
    local results = { xpcall(function() return fn(unpack(args, 1, n)) end, Trace) }
    if not results[1] then
        ns.ReportError(results[2], where)
        return false
    end
    return unpack(results)
end

-- An OnUpdate (or other per-frame script) that switches itself off if it
-- ever errors, instead of erroring every frame.
function ns.SafeScript(frame, script, where, fn)
    frame:SetScript(script, function(...)
        local ok = ns.Try(where, fn, ...)
        if not ok then frame:SetScript(script, nil) end
    end)
end

---------------------------------------------------------------------------
-- Internal messages (a tiny publish / subscribe system)
---------------------------------------------------------------------------
local listeners = {}
local depth = 0

function ns.On(message, fn)
    listeners[message] = listeners[message] or {}
    table.insert(listeners[message], fn)
end

function ns.Fire(message, ...)
    local list = listeners[message]
    if not list then return end
    if depth > 12 then
        ns.ReportError("messages kept triggering each other (" .. message .. ")", "loop guard")
        return
    end
    depth = depth + 1
    for _, fn in ipairs(list) do
        ns.Try("message " .. message, fn, ...)
    end
    depth = depth - 1
end

---------------------------------------------------------------------------
-- Game events
---------------------------------------------------------------------------
local eventFrame = CreateFrame("Frame")
local eventHandlers = {}

-- Registers a handler for a game event. Returns false (instead of
-- throwing an error) if this version of the game does not know the event.
function ns.RegisterEvent(event, fn)
    if not eventHandlers[event] then
        local ok = pcall(eventFrame.RegisterEvent, eventFrame, event)
        if not ok then return false end
        eventHandlers[event] = {}
    end
    table.insert(eventHandlers[event], fn)
    return true
end

eventFrame:SetScript("OnEvent", function(_, event, ...)
    local list = eventHandlers[event]
    if not list then return end
    for _, fn in ipairs(list) do
        ns.Try("event " .. event, fn, event, ...)
    end
end)

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------

-- Midnight-era clients can hand addons "secret" values that may be shown
-- but not read. Coinwright never needs combat data, but we guard anyway.
-- 11400 -> "11,400"
function ns.Thousands(n)
    local s = tostring(math.floor((n or 0) + 0.5))
    local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
    return (out:gsub("^,", ""):gsub("^%-,", "-"))
end

function ns.IsReadable(value)
    if type(issecretvalue) == "function" and issecretvalue(value) then
        return false
    end
    return value ~= nil
end

-- Unique key for the logged-in character, e.g. "Joey-Forever".
-- WoW: Forever uses realmless mega-realms and GetRealmName() can be "",
-- so we fall back to a fixed realm label.
function ns.GetCharacterKey()
    local name, realm = UnitFullName("player")
    name = name or UnitName("player") or "Unknown"
    if not realm or realm == "" then
        realm = (GetNormalizedRealmName and GetNormalizedRealmName()) or ""
    end
    if not realm or realm == "" then
        realm = "Forever"
    end
    return name .. "-" .. realm, name, realm
end

-- Formats copper as gold/silver/copper with coin icons.
function ns.FormatMoney(copper)
    copper = math.floor(tonumber(copper) or 0)
    local fn = (C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString) or _G.GetCoinTextureString
    if fn then
        local ok, text = pcall(fn, copper)
        if ok and text then return text end
    end
    local g = math.floor(copper / 10000)
    local s = math.floor((copper % 10000) / 100)
    local c = copper % 100
    return string.format("%dg %ds %dc", g, s, c)
end

---------------------------------------------------------------------------
-- Saved data
--   CoinwrightDB = {
--     dbVersion  = 1,
--     settings   = { minimap = {...}, journal = {...} },
--     characters = { ["Name-Realm"] = { level, faction, professions, ... } },
--   }
-- One account-wide table keyed by character, so every alt is remembered
-- and later chapters can compare them.
---------------------------------------------------------------------------
local DB_VERSION = 2

local DEFAULTS = {
    settings = {
        minimap = { hide = false, angle = 215 },
        journal = { page = "hearth", sub = {} },
        modules = {},        -- [moduleId] = false when you switched a module off
        autoSellJunk = true, -- sell grey items when you open a vendor
        autoRepair = true,   -- repair when you open a vendor that can
        repairLimit = 0,     -- gold; 0 = no limit
        levelCard = true,    -- the "Level N!" card with what's new
        trainAllButton = true, -- "Train all" on the class trainer window
        trainerAdvice = true,  -- Train / Later / Skip list beside the class trainer
        autoBars = true,       -- rearrange the bars when you learn a spell
        autoEquip = true,      -- put on upgrades as they reach your bags
        bagMarks = true,       -- junk and upgrade marks on bag icons
        feedbackMinutes = 30,  -- feedback pop-up every N minutes; 0 = off
        tooltip = true,
        professionPanel = true,
        lastFullScan = 0,
        rules = {},   -- overrides of ns.Rules.DEFAULTS
        fillPrice = true, -- suggest Coinwright's price in the sell screen
        dwarf = { text = true, voiceMode = "coinwright", rate = -2, volume = 100 }, -- persona and voice
        updateReminders = true, -- remind to check for a new Coinwright after a game patch
        scanReminders = true, -- remind to scan in Auction House towns every 15 minutes
        travel = { pin = true }, -- travel arrow: map pin, saved position, current destination
    },
    characters = {},
    prices = {},  -- [scope][itemID] = { m, p, q, t }
    scans = {},   -- [scope] = { t, items, auctions }
    vendor = {},  -- [itemID] = copper
    sales = {},   -- [itemID] = { s = sold, e = expired }
    places = {},  -- [kind] = { {name, title, map, x, y, side, t} }, spots you've visited
    goals = {},   -- ["Name-Realm"] = { custom, done, hidden, main, told }
}

local function ApplyDefaults(target, source)
    for k, v in pairs(source) do
        if type(v) == "table" then
            if type(target[k]) ~= "table" then target[k] = {} end
            ApplyDefaults(target[k], v)
        elseif target[k] == nil then
            target[k] = v
        end
    end
end

local function Migrate(db)
    -- 0.9.0: the hub opens on the Hearth (the old first page was "character")
    if (db.dbVersion or 1) < 2 then
        db.settings.journal.page = "hearth"
    end
    db.dbVersion = DB_VERSION
end

ns.RegisterEvent("ADDON_LOADED", function(_, loadedName)
    if loadedName ~= ADDON_NAME then return end
    if type(CoinwrightDB) ~= "table" then CoinwrightDB = {} end
    ApplyDefaults(CoinwrightDB, DEFAULTS)
    Migrate(CoinwrightDB)
    ns.db = CoinwrightDB
    ns.Fire("DB_READY")
end)

ns.RegisterEvent("PLAYER_LOGIN", function()
    ns.ready = true
    ns.Fire("PLAYER_READY")
end)
