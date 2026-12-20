--[[
  Coinwright - Dungeons for your level
  Which dungeons fit your level right now, and how many of your 5
  dungeon entries per hour you've used (the game locks you out after 5).
  Saved per character: CoinwrightDB.characters[key].dungeonEntries = { time, ... }
]]

local _, ns = ...
local D = ns.LevelingData

local Dungeons = {}
ns.Dungeons = Dungeons

local HOUR = 3600

local function Entries(rec)
    rec = rec or ns.Character.GetCurrent()
    if not rec then return {} end
    rec.dungeonEntries = rec.dungeonEntries or {}
    local now, keep = time(), {}
    for _, t in ipairs(rec.dungeonEntries) do
        if now - t < HOUR then keep[#keep + 1] = t end
    end
    rec.dungeonEntries = keep
    return keep
end

-- used, limit, seconds until the next entry frees up (0 when one is free now)
function Dungeons.EntryState(rec)
    local list = Entries(rec)
    local limit = D.dungeonEntriesPerHour
    local wait = 0
    if #list >= limit then wait = HOUR - (time() - list[1]) end
    return #list, limit, math.max(0, wait)
end

function Dungeons.For(rec)
    rec = rec or ns.Character.GetCurrent() or {}
    return D.DungeonsFor(rec.level or 1, rec.faction)
end

-- Count an entry each time you step into a new dungeon instance.
local lastInstance
ns.RegisterEvent("PLAYER_ENTERING_WORLD", function()
    local inInstance, kind = IsInInstance()
    if not inInstance or kind ~= "party" then
        lastInstance = nil
        return
    end
    local name, _, _, _, _, _, _, instanceID = GetInstanceInfo()
    local id = instanceID or name
    if id == lastInstance then return end -- a zone-in inside the same run
    lastInstance = id
    local list = Entries()
    list[#list + 1] = time()
    local used, limit = #list, D.dungeonEntriesPerHour
    if used >= limit - 1 then
        ns.Print(string.format("Dungeon entry %d of %d this hour. After %d you'll have to wait.", used, limit, limit))
    end
    ns.Fire("DUNGEONS_UPDATED")
end)

local W = ns.Modules.Get("wayfinder")
-- The leveling route comes first on the Hearth.
local function RouteSteps(rec)
    if (rec.level or 1) >= D.maxLevel then return nil end
    local state = ns.Leveling and ns.Leveling.Status()
    if state == "missing" then
        return { score = 70, icon = "Interface\\Icons\\INV_Misc_Book_09", text = "Install Questie for your leveling route",
            why = "Coinwright reads the quest database from the free Questie addon (CurseForge installs QuestieDB with it). Without it the route can't see quests.",
            button = "Show me", action = function() ns.Journal.Open("route") end }
    end
    if state ~= "ready" then return nil end
    if ns.Guide.IsRunning() then return nil end -- the Hearth already shows "Carry on"
    return { score = 90, icon = "Interface\\Icons\\INV_Misc_Map_01", text = "Start your leveling route",
        why = "Coinwright plans quests, dungeons, errands and upgrades for your spec, and the arrow walks you through each step.",
        button = "Start", action = function() ns.Guide.Start() end }
end

function W.NextSteps(rec)
    local level = rec.level or 1
    local route = RouteSteps(rec)
    local list = W.DungeonSteps(rec)
    if route then table.insert(list, 1, route) end
    return list
end

function W.DungeonSteps(rec)
    local level = rec.level or 1
    if level < 12 or level >= D.maxLevel then return {} end
    local fits = Dungeons.For(rec)
    local d = fits[1]
    if not d then return {} end
    local used, limit, wait = Dungeons.EntryState(rec)
    local why = string.format("%s in %s fits levels %d to %d. Dungeon quests pay a lot of XP in Forever and can't be shared, so pick them all up before you go.",
        d.name, d.zone, d.min, d.max)
    if wait > 0 then
        why = why .. string.format(" You've used your %d entries this hour: the next frees up in %d minutes.", limit, math.ceil(wait / 60))
    end
    return { { score = 20, icon = "Interface\\Icons\\INV_Misc_Key_03",
        text = "Dungeon for your level: " .. d.name, why = why,
        button = "See dungeons", action = function() ns.Journal.Open("dungeons") end } }
end

-- The first time the quest database is ready, offer to start the route.
ns.On("QUESTS_READY", function()
    local rec = ns.Character.GetCurrent()
    if not rec or rec.routeOffered or (rec.level or 1) >= D.maxLevel or ns.Guide.IsRunning() then return end
    rec.routeOffered = true
    C_Timer.After(3, function()
        if InCombatLockdown() then return end
        ns.Popup.Show({
            title = "Your Leveling Route Is Ready",
            text = "I've read every quest you can do. Shall I lead the way? I'll plan quests, dungeons and errands for your "
                .. (ns.Profile.Get(rec).spec or "spec") .. ", and the arrow shows each step.\n\nYou can change spec, mode and priorities on the Wayfinder tab, Profile page.",
            dwarf = "guideStart",
            accept = "Lead the way", onAccept = function() ns.Guide.Start() end,
            cancel = "Not now",
        })
    end)
end)
