--[[
  Coinwright - Character scan
  Reads who you are (name, level, class, race, faction, gold, zone) and
  which professions you know, then saves it under your character's key.
  Runs on login and again whenever something relevant changes, so
  switching to an alt "just works".
]]

local _, ns = ...
local P = ns.ProfessionData

local Character = {}
ns.Character = Character

local function Pack(...)
    return { n = select("#", ...), ... }
end

-- Calls a game API without letting a missing or changed function break us.
local function Safe(fn, ...)
    if type(fn) ~= "function" then return nil end
    local r = Pack(pcall(fn, ...))
    if not r[1] then return nil end
    return unpack(r, 2, r.n)
end

---------------------------------------------------------------------------
-- Profession reading
---------------------------------------------------------------------------

local function AddProfession(list, seen, entry)
    local info = P.Get(entry.skillLine) or P.FindByName(entry.name)
    local id = (info and info.id) or entry.skillLine or entry.name
    if seen[id] then return end
    seen[id] = true

    entry.skillLine = entry.skillLine or (info and info.id)
    entry.key = info and info.key or entry.name
    entry.kind = info and info.kind or "primary"
    entry.role = info and info.role or "crafting"
    entry.icon = entry.icon or (info and info.icon) or "Interface\\Icons\\INV_Misc_QuestionMark"
    entry.rank = tonumber(entry.rank) or 0
    entry.maxRank = tonumber(entry.maxRank) or 0
    entry.modifier = tonumber(entry.modifier) or 0
    entry.rankTitle = select(2, P.GetRank(entry.maxRank))
    table.insert(list, entry)
end

-- Modern API (the one WoW: Forever uses): GetProfessions/GetProfessionInfo
local function ReadModern(list, seen)
    if type(GetProfessions) ~= "function" or type(GetProfessionInfo) ~= "function" then
        return
    end
    local indices = Pack(Safe(GetProfessions))
    for i = 1, indices.n do
        local index = indices[i]
        if index then
            local name, icon, rank, maxRank, _, _, skillLine, modifier = Safe(GetProfessionInfo, index)
            if name then
                AddProfession(list, seen, {
                    name = name, icon = icon, rank = rank, maxRank = maxRank,
                    modifier = modifier, skillLine = skillLine,
                })
            end
        end
    end
end

-- Older skill-list API, used as a backup if the client still has it.
local function ReadLegacy(list, seen)
    if type(GetNumSkillLines) ~= "function" or type(GetSkillLineInfo) ~= "function" then
        return
    end
    local count = Safe(GetNumSkillLines) or 0
    for i = 1, count do
        local name, isHeader, _, rank, _, modifier, maxRank = Safe(GetSkillLineInfo, i)
        if name and not isHeader then
            local info = P.FindByName(name)
            if info then
                AddProfession(list, seen, {
                    name = name, rank = rank, maxRank = maxRank,
                    modifier = modifier, skillLine = info.id,
                })
            end
        end
    end
end

function Character.ReadProfessions()
    local list, seen = {}, {}
    ReadModern(list, seen)
    ReadLegacy(list, seen)
    table.sort(list, function(a, b)
        if a.kind ~= b.kind then return a.kind == "primary" end
        return (a.name or "") < (b.name or "")
    end)
    return list
end

---------------------------------------------------------------------------
-- Full scan
---------------------------------------------------------------------------
local levelOverride -- PLAYER_LEVEL_UP passes the new level before UnitLevel updates

function Character.Scan()
    if not ns.db then return end
    local key, name, realm = ns.GetCharacterKey()
    local rec = ns.db.characters[key] or {}
    ns.db.characters[key] = rec

    rec.name = name
    rec.realm = realm
    rec.className, rec.classFile = UnitClass("player")
    rec.race, rec.raceFile = UnitRace("player")
    rec.sex = UnitSex("player")

    local level = levelOverride or UnitLevel("player")
    if ns.IsReadable(level) then rec.level = level end
    levelOverride = nil

    rec.faction, rec.factionName = UnitFactionGroup("player")
    rec.money = GetMoney()
    rec.zone = GetRealZoneText and GetRealZoneText() or rec.zone

    local professions = Character.ReadProfessions()
    -- Right after login the profession list can be briefly empty. Keep the
    -- old list until the game has really loaded it.
    local keepOld = #professions == 0 and not ns.loginSettled
        and rec.professions and #rec.professions > 0
    if not keepOld then
        rec.professions = professions
    end

    -- bag sizes and camp objects, for mail from your other characters
    if C_Container and C_Container.GetContainerNumSlots then
        local sizes = {}
        for bag = 1, 4 do
            local ok, n = pcall(C_Container.GetContainerNumSlots, bag)
            sizes[#sizes + 1] = ok and n or 0
        end
        rec.bagSizes = sizes
    end
    if ns.Camp then
        local ok, objs = pcall(ns.Camp.Objects)
        if ok then rec.campObjects = #objs end
    end
    -- rested XP when you left, for the Alts tab's estimate
    local rested, xpMax = GetXPExhaustion and GetXPExhaustion(), UnitXPMax and UnitXPMax("player")
    if ns.IsReadable(rested) and ns.IsReadable(xpMax) then rec.restedXP, rec.xpMax = rested or 0, xpMax end
    if IsResting then rec.resting = IsResting() and true or false end
    rec.lastSeen = time()
    rec.addonVersion = ns.version

    ns.currentKey = key
    ns.Fire("CHARACTER_UPDATED", key, rec)
    return rec
end

-- Many events fire in bursts; wait a moment and scan once.
local scanQueued = false
function Character.RequestScan(delay)
    if not ns.ready or scanQueued then return end
    scanQueued = true
    C_Timer.After(delay or 0.5, function()
        scanQueued = false
        Character.Scan()
    end)
end

-- The record of the character you are playing right now.
function Character.GetCurrent()
    if not ns.db then return nil end
    return ns.db.characters[ns.currentKey or ns.GetCharacterKey()]
end

-- Rested XP an alt has built up since you left it (an estimate): 5% of a
-- level every 8 hours in an inn, a city or a sleeping bag, a quarter of
-- that out in the world; at most 150% of a level. Returns bubbles (20 a level).
function Character.RestedNow(rec)
    if not rec or not rec.xpMax or rec.xpMax <= 0 or (rec.level or 1) >= 60 then return nil end
    local hours = math.max(0, (time() - (rec.lastSeen or time())) / 3600)
    if rec.key == ns.currentKey then hours = 0 end
    local per8 = rec.xpMax * 0.05 * (rec.resting and 1 or 0.25)
    local rested = math.min(rec.xpMax * 1.5, (rec.restedXP or 0) + per8 * hours / 8)
    return rested / rec.xpMax * 20
end

-- Every remembered character, sorted by level then name.
function Character.GetAll()
    local list = {}
    if not ns.db then return list end
    for key, rec in pairs(ns.db.characters) do
        rec.key = key
        table.insert(list, rec)
    end
    table.sort(list, function(a, b)
        if (a.level or 0) ~= (b.level or 0) then return (a.level or 0) > (b.level or 0) end
        return (a.name or "") < (b.name or "")
    end)
    return list
end

function Character.Forget(key)
    if ns.db and ns.db.characters[key] then
        ns.db.characters[key] = nil
        if ns.db.goals then ns.db.goals[key] = nil end
        ns.Fire("CHARACTER_UPDATED", key, nil)
        return true
    end
    return false
end

---------------------------------------------------------------------------
-- When to scan
---------------------------------------------------------------------------
ns.On("PLAYER_READY", function()
    Character.Scan()
    -- Professions sometimes arrive a few seconds after login.
    C_Timer.After(5, function()
        ns.loginSettled = true
        Character.Scan()
    end)
end)

ns.RegisterEvent("PLAYER_LEVEL_UP", function(_, newLevel)
    levelOverride = newLevel
    Character.RequestScan()
end)

local RESCAN_EVENTS = {
    "SKILL_LINES_CHANGED",   -- profession learned, unlearned or skill-up
    "TRADE_SKILL_SHOW",      -- profession window opened
    "LEARNED_SPELL_IN_SKILL_LINE",
    "LEARNED_SPELL_IN_TAB",  -- older name of the event above
    "PLAYER_MONEY",
    "ZONE_CHANGED_NEW_AREA",
    "NEUTRAL_FACTION_SELECT_RESULT",
}
for _, event in ipairs(RESCAN_EVENTS) do
    ns.RegisterEvent(event, function() Character.RequestScan() end)
end
