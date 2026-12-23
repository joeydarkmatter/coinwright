--[[
  Coinwright - Learning from your play (Joey, 2026-12-21: "Coinwright must
  learn from play")
  Everything here is measured while you play and saved in
  CoinwrightDB.learn.play, shared by all your characters, so alts start
  with your real numbers:

    levels    minutes, XP and gold earned at each level: your usual XP and
              gold per hour there, for the pace card ("4 min ahead")
    steps     how long each kind of guide step really takes you
    use       how fast you go through food, water, bandages and potions,
              so the supply belt warns when you have under an hour left
    camps     where you built a campfire

  The session (since you logged in) is counted here too: XP, gold earned
  by source (quests, loot, vendor, mail and Auction House) and gold spent.
]]

local _, ns = ...

local Stats = {}
ns.Stats = Stats

local function Safe(fn, ...)
    if type(fn) ~= "function" then return nil end
    local r = { pcall(fn, ...) }
    if not r[1] then return nil end
    return unpack(r, 2, table.maxn(r))
end
local function Now() return GetTime and GetTime() or 0 end
local function Readable(v) return v ~= nil and not (issecretvalue and issecretvalue(v)) end

function Stats.DB()
    ns.db.learn = ns.db.learn or {}
    local l = ns.db.learn
    l.play = l.play or {}
    local p = l.play
    p.levels, p.steps, p.use, p.camps = p.levels or {}, p.steps or {}, p.use or {}, p.camps or {}
    return p
end

---------------------------------------------------------------------------
-- The session
---------------------------------------------------------------------------
local session = { start = nil, money = nil, earned = 0, spent = 0, by = {}, xp = 0 }
Stats.session = session
local context = { merchant = false, mail = false, questAt = -99 }

function Stats.StartSession()
    session.start = Now()
    session.money = Safe(GetMoney)
    session.earned, session.spent, session.by, session.xp = 0, 0, {}, 0
end

-- Where a change in your gold came from.
function Stats.Source()
    if context.merchant then return "vendor" end
    if Now() - context.questAt < 2 then return "quests" end
    if context.mail then return "mail" end
    return "loot"
end

function Stats.OnMoney()
    local now = Safe(GetMoney)
    if not Readable(now) then return end
    if session.money == nil then session.money = now return end
    local d = now - session.money
    session.money = now
    if d > 0 then
        local src = Stats.Source()
        session.earned = session.earned + d
        session.by[src] = (session.by[src] or 0) + d
        Stats.AddLevel("gold", d)
    elseif d < 0 then
        session.spent = session.spent - d
    end
end

function Stats.Minutes()
    return session.start and (Now() - session.start) / 60 or 0
end

-- { minutes, xpPerHour, goldPerHour, earned, spent, by = { quests, loot, vendor, mail } }
function Stats.Session()
    local mins = Stats.Minutes()
    local xp = ns.Hearth and ns.Hearth.pace and ns.Hearth.pace.gained or session.xp
    local out = { minutes = mins, earned = session.earned, spent = session.spent, by = session.by, xp = xp }
    if mins >= 5 then
        out.xpPerHour = xp / mins * 60
        out.goldPerHour = session.earned / mins * 60
    end
    return out
end

---------------------------------------------------------------------------
-- Per level (every minute of play adds to the level you're at)
---------------------------------------------------------------------------
local function Level()
    local rec = ns.Character.GetCurrent()
    return rec and rec.level or nil
end

-- The session card in words (the Today page shows it).
function Stats.SessionText(level)
    local s = Stats.Session()
    local lines = {}
    local mins = math.floor(s.minutes or 0)
    if mins < 5 then
        lines[1] = string.format("Playing %d min. Your XP and gold an hour show after 5 minutes.", mins)
    else
        lines[1] = string.format("Playing %d min:  %s XP an hour,  %s an hour.", mins, ns.Thousands(s.xpPerHour or 0), ns.FormatMoney(math.floor(s.goldPerHour or 0)))
    end
    local parts = {}
    for _, src in ipairs({ { "quests", "quests" }, { "loot", "loot" }, { "vendor", "vendors" }, { "mail", "mail and AH" } }) do
        local v = s.by and s.by[src[1]] or 0
        if v > 0 then parts[#parts + 1] = ns.FormatMoney(v) .. " from " .. src[2] end
    end
    lines[#lines + 1] = "Earned " .. ns.FormatMoney(s.earned or 0) .. (#parts > 0 and (" (" .. table.concat(parts, ", ") .. ")") or "") .. ".  Spent " .. ns.FormatMoney(s.spent or 0) .. "."
    local xpU, goldU = Stats.Usual(level)
    if xpU then lines[#lines + 1] = string.format("Your usual at this level: %s XP an hour, %s an hour.", ns.Thousands(xpU), ns.FormatMoney(math.floor(goldU or 0))) end
    return table.concat(lines, "\n")
end

function Stats.AddLevel(field, amount, level)
    level = level or Level()
    if not level or not ns.db then return end
    local L = Stats.DB().levels
    L[level] = L[level] or { mins = 0, xp = 0, gold = 0 }
    L[level][field] = (L[level][field] or 0) + amount
end

-- Your usual XP and gold per hour at a level (needs 10 minutes there).
function Stats.Usual(level)
    local l = ns.db and Stats.DB().levels[level or Level() or 0]
    if not l or (l.mins or 0) < 10 then return nil end
    return l.xp / l.mins * 60, l.gold / l.mins * 60, l.mins
end

local lastXP
function Stats.OnXP()
    local xp, max = Safe(UnitXP, "player"), Safe(UnitXPMax, "player")
    if not Readable(xp) or not Readable(max) then return end
    if lastXP then
        local gain = xp - lastXP[1]
        if gain < 0 then gain = lastXP[2] - lastXP[1] + xp end
        if gain > 0 and gain < 1e6 then session.xp = session.xp + gain; Stats.AddLevel("xp", gain) end
    end
    lastXP = { xp, max }
end

-- Pace: how far ahead (+) or behind (-) your usual this level is, in minutes to level up.
function Stats.Pace()
    local p = ns.Hearth.Progress()
    local usual = Stats.Usual(p.level)
    local out = { perHour = p.perHour, minutesToNext = p.minutesToNext, rested = p.rested, max = p.max, usual = usual }
    if p.perHour and usual and usual > 0 and p.perHour > 0 then
        local left = p.max - p.xp
        out.ahead = left / usual * 60 - left / p.perHour * 60
    end
    return out
end

---------------------------------------------------------------------------
-- Guide steps: how long each kind takes you
---------------------------------------------------------------------------
local stepStart, stepKind
function Stats.StepStarted(step)
    stepStart, stepKind = Now(), step and step.kind or nil
end

function Stats.StepDone()
    if not stepStart or not stepKind or not ns.db then return end
    local secs = Now() - stepStart
    stepStart = nil
    if secs < 5 or secs > 3600 then return end -- a misclick or an afk break isn't a real step time
    local S = Stats.DB().steps
    local s = S[stepKind] or { n = 0, secs = 0 }
    S[stepKind] = s
    s.n, s.secs = s.n + 1, s.secs + secs
end

-- Your usual minutes for a kind of step (after 3 of them), or nil.
function Stats.StepMinutes(kind)
    local s = ns.db and Stats.DB().steps[kind or ""]
    if not s or s.n < 3 then return nil end
    return s.secs / s.n / 60
end

---------------------------------------------------------------------------
-- Supplies: how fast you use them
---------------------------------------------------------------------------
local lastCounts
function Stats.Counts()
    local out = { food = 0, drink = 0, bandage = 0, health = 0, mana = 0 }
    if not C_Container then return out end
    for bag = 0, 4 do
        for slot = 1, Safe(C_Container.GetContainerNumSlots, bag) or 0 do
            local info = Safe(C_Container.GetContainerItemInfo, bag, slot)
            if info and info.itemID then
                local name = Safe(C_Item.GetItemInfo, info.itemID) or info.itemName
                local kind = ns.Bars.ConsumableKind(info.itemID, name)
                if kind and out[kind] then out[kind] = out[kind] + (info.stackCount or 1) end
            end
        end
    end
    return out
end

function Stats.OnBags()
    if not ns.db then return end
    local now = Stats.Counts()
    -- items leaving while a vendor, the mail or the bank is open were sold or moved, not eaten
    if lastCounts and not context.merchant and not context.mail and not context.bank then
        local U = Stats.DB().use
        for kind, n in pairs(now) do
            local d = (lastCounts[kind] or 0) - n
            if d > 0 and d <= 5 then
                U[kind] = U[kind] or { used = 0, mins = 0 }
                U[kind].used = U[kind].used + d
            end
        end
    end
    lastCounts = now
end

-- Items of a kind you use per hour (after an hour of play), or nil.
function Stats.UseRate(kind)
    local u = ns.db and Stats.DB().use[kind]
    if not u or (u.mins or 0) < 60 then return nil end
    return u.used / u.mins * 60
end

---------------------------------------------------------------------------
-- Camps
---------------------------------------------------------------------------
function Stats.CampBuilt()
    local map, x, y = ns.Places.PlayerPos()
    if not map or not ns.db then return end
    local C = Stats.DB().camps
    C[#C + 1] = { map = map, x = x, y = y, t = time and time() or 0 }
    while #C > 50 do table.remove(C, 1) end
end

---------------------------------------------------------------------------
-- Events and the minute clock
---------------------------------------------------------------------------
function Stats.Tick()
    if not ns.db then return end
    Stats.AddLevel("mins", 1)
    local U = Stats.DB().use
    for _, kind in ipairs({ "food", "drink", "bandage", "health", "mana" }) do
        U[kind] = U[kind] or { used = 0, mins = 0 }
        U[kind].mins = U[kind].mins + 1
    end
end

ns.On("PLAYER_READY", function()
    Stats.StartSession()
    Stats.OnXP()
    Stats.OnBags()
    if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(60, function() ns.Try("stats", Stats.Tick) end) end
end)
ns.RegisterEvent("PLAYER_MONEY", function() ns.Try("stats", Stats.OnMoney) end)
ns.RegisterEvent("PLAYER_XP_UPDATE", function() ns.Try("stats", Stats.OnXP) end)
ns.RegisterEvent("BAG_UPDATE_DELAYED", function() ns.Try("stats", Stats.OnBags) end)
ns.RegisterEvent("QUEST_TURNED_IN", function() context.questAt = Now() end)
ns.RegisterEvent("MERCHANT_SHOW", function() context.merchant = true end)
ns.RegisterEvent("MERCHANT_CLOSED", function() context.merchant = false end)
ns.RegisterEvent("MAIL_SHOW", function() context.mail = true end)
ns.RegisterEvent("MAIL_CLOSED", function() context.mail = false end)
ns.RegisterEvent("BANKFRAME_OPENED", function() context.bank = true end)
ns.RegisterEvent("BANKFRAME_CLOSED", function() context.bank = false end)
ns.On("GUIDE_CHANGED", function()
    local step = ns.Guide.step
    if not step then return end
    Stats.StepStarted(step)
    local rec = ns.Character.GetCurrent()
    if rec then rec.nextStep = step.title; rec.nextStepZone = step.place and ns.Places.MapName(step.place.map) or nil end
end)

function Stats.Report(add)
    local s = Stats.Session()
    add("Session %d min: XP/h %s, gold/h %s, earned %s (quests %s, loot %s, vendor %s, mail %s), spent %s",
        math.floor(s.minutes), s.xpPerHour and tostring(math.floor(s.xpPerHour)) or "-", s.goldPerHour and ns.FormatMoney(math.floor(s.goldPerHour)) or "-",
        ns.FormatMoney(s.earned), ns.FormatMoney(s.by.quests or 0), ns.FormatMoney(s.by.loot or 0), ns.FormatMoney(s.by.vendor or 0),
        ns.FormatMoney(s.by.mail or 0), ns.FormatMoney(s.spent))
    local L = Stats.DB().levels
    local lv = {}
    for level, l in pairs(L) do
        if (l.mins or 0) > 0 then lv[#lv + 1] = string.format("%d: %d min, %d XP/h", level, l.mins, math.floor(l.xp / l.mins * 60)) end
    end
    table.sort(lv)
    add("Learned per level: %s", #lv > 0 and table.concat(lv, "; ") or "nothing yet")
    local st = {}
    for kind, v in pairs(Stats.DB().steps) do st[#st + 1] = string.format("%s %.1f min (%d)", kind, v.secs / v.n / 60, v.n) end
    table.sort(st)
    add("Learned step times: %s", #st > 0 and table.concat(st, ", ") or "nothing yet")
    local us = {}
    for kind, v in pairs(Stats.DB().use) do if v.used > 0 then us[#us + 1] = string.format("%s %d in %d min", kind, v.used, v.mins) end end
    add("Supplies used: %s; camps built: %d", #us > 0 and table.concat(us, ", ") or "none yet", #Stats.DB().camps)
end
