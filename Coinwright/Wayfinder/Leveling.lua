--[[
  Coinwright - The leveling route
  After every step you finish, looks at where you are, your quest log and
  every quest you could take, and lays out the next trip:

    1. hand in finished quests nearby, pick up the worthwhile quests here
    2. do the objectives, nearest first
    3. hand them in, picking up the follow-ups
    4. then the best next hub, or a dungeon, chosen by your profile:
         speed (XP per minute), gold (coin and loot per minute) and gear
         (reward upgrades for your spec), weighted by your sliders, nudged
         towards zones your faction's guides use at your level.

  Steps use the same shape as the rest of the guide:
    { id, kind, place, loop, title, what, why, how, look, progress(), done() }
]]

local _, ns = ...
local Quests, Places = ns.Quests, ns.Places
local D, Z = ns.LevelingData, ns.ZoneData

local Lev = {}
ns.Leveling = Lev

Lev.PICKUP_RADIUS = 220    -- yards: givers this close count as "here"
Lev.LOCAL_RADIUS = 1400    -- yards: objectives within this are worth walking to
Lev.HUB_MAX = 10           -- quests picked up per hub trip
Lev.lastPlan = {}

local function Money(c) return ns.FormatMoney(math.floor(c or 0)) end
local function Profile(rec) return ns.Profile.Get(rec) end

local function Speed()
    local yps = ns.Route and ns.Route.Speed and ns.Route.Speed() or 7
    return yps * 60 -- yards a minute
end

local function XPToLevel(level) return D.xp[level] or D.xp[#D.xp] end

-- Rough coin reward of a quest: Forever pays more from level 48 on.
function Lev.QuestGold(q)
    local L = q.level or 1
    local c = L * L * 4
    if L >= 48 then c = c + 10000 end
    return c
end

local function KillXP(level) return 45 + level * 5 end

---------------------------------------------------------------------------
-- Is a quest worth doing for this profile?
---------------------------------------------------------------------------
function Lev.Worth(q, rec, prof)
    prof = prof or Profile(rec)
    local level = rec.level or 1
    if Quests.IsGrey(q, level) then return false, "grey: almost no XP left at your level" end
    -- you chose this quest for its gear reward
    if rec.gearQuests and rec.gearQuests[q.id] and (q.req or 1) <= level then return true, "for your gear" end
    local limit = level + ns.Profile.DangerLevels(rec)
    -- the monsters' level (checked below) is the real danger; the quest's
    -- own level may run two above it (orange quests are normal leveling)
    if (q.level or 0) > limit + 2 and not q.dungeon then
        return false, string.format("a level %d quest (your limit is %d)", q.level, limit + 2)
    end
    if not Quests.Locatable(q, rec) then return false, "nowhere to go for it (Questie has no spot for an objective)" end
    if prof.mode == "solo" then
        if q.dungeon then return false, "a dungeon quest (Solo mode)" end
        if q.elite then return false, "elite monsters, made for a group (Solo mode)" end
    end
    if prof.mode == "dungeons" and not q.dungeon and not q.leadsToDungeon then
        return false, "not part of a dungeon (Dungeons-only mode)"
    end
    if q.mobLevel and q.mobLevel > limit and not q.dungeon then
        return false, string.format("monsters up to level %d (your limit is %d)", q.mobLevel, limit)
    end
    if q.elite and not q.dungeon and not IsInGroup() then
        -- an elite (Hogger, Mor'Ladim...) kills a lone player near its level
        local top = q.mobLevel or q.level or level
        if level < top + 3 then
            return false, string.format("elite monsters (level %d): needs a group, or come back at level %d", top, top + 3)
        end
        return true, "elite, but you out-level it now"
    end
    return true
end

---------------------------------------------------------------------------
-- Scoring
---------------------------------------------------------------------------
local function RewardGear(q, rec)
    local best = 0
    for _, itemId in ipairs(Lev.Rewards(q)) do
        local pct = ns.Gear.Upgrade(itemId, rec)
        if pct and pct > best then best = pct end
    end
    return math.min(best, 1)
end

-- Your sliders, with a temporary nudge towards gold while you're behind
-- on the gold target for your level (Wayfinder/Gold.lua).
Lev.NEED_AT_40 = 150 * 10000
function Lev.Weights(rec, prof)
    prof = prof or Profile(rec)
    local w = prof.weights
    local st = ns.GoldPlan and ns.GoldPlan.Status(rec)
    if st and st.farming then
        Lev.goldNudge = string.format("You have %s of the %s you'll want at this level, so gold counts more until you're back on target.",
            Money(st.worth), Money(st.target))
        local g = math.min(1, (w.gold or 0) + 0.2)
        local rest = 1 - (w.gold or 0)
        local scale = rest > 0 and (1 - g) / rest or 0
        return { speed = (w.speed or 0) * scale, gold = g, gear = (w.gear or 0) * scale }
    end
    Lev.goldNudge = nil
    return w
end

-- How long quests really take you compared with Coinwright's guess
-- (learned from accept to hand-in, 1 = as guessed).
function Lev.PaceRatio(rec)
    return rec and rec.questPace or 1
end
local accepted = {}
ns.RegisterEvent("QUEST_ACCEPTED", function(_, a, b)
    local id = (type(b) == "number" and b) or a
    if type(id) == "number" then accepted[id] = time() end
end)
ns.RegisterEvent("QUEST_TURNED_IN", function(_, id)
    local rec = ns.Character.GetCurrent()
    local t = id and accepted[id]
    if not rec or not t then return end
    accepted[id] = nil
    local minutes = (time() - t) / 60
    if minutes < 1 or minutes > 90 then return end -- a quick hand-in, or you went off for a while
    local ratio = minutes / 7
    rec.questPace = (rec.questPace or 1) * 0.85 + ratio * 0.15
end)

-- value per minute, in "average minutes of leveling" (1 = typical)
function Lev.Score(xp, gold, gear, minutes, rec, prof)
    prof = prof or Profile(rec)
    local level = rec.level or 1
    minutes = math.max(minutes, 1)
    local refXP = XPToLevel(level) / 90          -- a level every hour and a half
    local refGold = math.max(level * level * 4, 100) / 6 -- one quest's coin every 6 minutes
    local w = Lev.Weights(rec, prof)
    local value = (w.speed or 0) * (xp / refXP) + (w.gold or 0) * (gold / refGold) + (w.gear or 0) * (gear * 60)
    return 3 * value / minutes
end

-- Minutes to get from a to b (nil spots: unknown, assume 5).
local function TravelMinutes(a, b)
    if not a or not b then return 5 end
    local d, same = Quests.Distance(a, b)
    if same == false then return 25 end -- boats, zeppelins and the walk to them
    if not d then return 6 end
    -- walking time counts extra (no XP on the way), and changing zones
    -- costs a few minutes of finding your feet
    return 1.5 * d / Speed() + (a.map ~= b.map and 5 or 0)
end

---------------------------------------------------------------------------
-- Quest rewards (from QuestieDB items), indexed once
---------------------------------------------------------------------------
local rewards, rewardsState = {}, "none"
function Lev.Rewards(q) return rewards[q.id] or {} end
function Lev.RewardsState() return rewardsState end
function Lev.IndexRewards()
    local lib = Places.QDB and Places.QDB()
    if not lib or not lib.Item or rewardsState ~= "none" then return end
    rewardsState = "reading"
    local ok, ids = pcall(lib.Item.GetAllIds)
    if not ok or type(ids) ~= "table" then rewardsState = "failed" return end
    local i = 1
    local function Step()
        for n = i, math.min(i + 600, #ids) do
            local id = ids[n]
            local okR, quests = pcall(lib.Item.questRewards, id)
            if okR and type(quests) == "table" then
                for _, qid in ipairs(quests) do
                    if Quests.byId[qid] then
                        rewards[qid] = rewards[qid] or {}
                        table.insert(rewards[qid], id)
                    end
                end
            end
        end
        i = i + 601
        if i <= #ids then C_Timer.After(0, function() ns.Try("reading rewards", Step) end)
        else rewardsState = "ready" end
    end
    ns.Try("reading rewards", Step)
end
ns.On("QUESTS_READY", function() Lev.IndexRewards(); Lev.MarkDungeonChains(); Lev.Changed() end)

-- Quests whose chain ends in a dungeon quest count as dungeon prep.
function Lev.MarkDungeonChains()
    for _, q in pairs(Quests.byId) do
        local nextQ, hops = q.nextQ, 0
        while nextQ and hops < 6 do
            local n = Quests.byId[nextQ]
            if not n then break end
            if n.dungeon then q.leadsToDungeon = n.dungeon break end
            nextQ, hops = n.nextQ, hops + 1
        end
    end
end

---------------------------------------------------------------------------
-- Steps
---------------------------------------------------------------------------
local function Nearest(spots, from)
    local best, bestD
    for _, s in ipairs(spots or {}) do
        local d = from and Quests.Distance(from, s)
        if d and (not bestD or d < bestD) then best, bestD = s, d end
    end
    return best or (spots and spots[1]), bestD
end

local function InLog(id)
    local log = Quests.Log()
    return log[id]
end

local function PickupStep(q, spot, rec)
    local names = select(2, Quests.Givers(q, rec)) or {}
    local giver = spot.name or names[1] or "the quest giver"
    local xp = Quests.XP(q, rec.level)
    return {
        id = "pick:" .. q.id, kind = "pickup", quest = q.id, place = { map = spot.map, x = spot.x, y = spot.y, name = giver, title = "quest giver", source = spot.source or "questie" },
        title = "Pick up: " .. (q.name or "quest"),
        what = string.format("Talk to %s and accept \"%s\".", giver, q.name or "?"),
        why = string.format("Level %d quest worth about %d XP%s. It fits your route.", q.level, xp,
            q.dungeon and (" (for " .. q.dungeon .. ")") or ""),
        how = spot.kind == "object" and "Right-click the object to read it, then Accept."
            or "Right-click them, choose the quest (yellow !), then Accept." .. Lev.NotHereText(spot),
        look = spot.kind == "object" and (giver .. ", an object with a yellow ! over it")
            or (giver .. ", with a yellow ! over their head"),
        progress = function() return "" end,
        done = function() return InLog(q.id) ~= nil or Quests.IsDone(q.id) end,
    }
end

local function ObjectiveText(o)
    if o.kind == "kill" then return string.format("Kill %s", o.name or "the monsters") end
    if o.kind == "collect" then
        if o.fromObject and o.fromObject == o.name then return string.format("Pick up %s (it lies on the ground)", o.name) end
        if o.fromObject then return string.format("Collect %s from %s", o.name or "the items", o.fromObject) end
        return string.format("Collect %s%s", o.name or "the items", o.dropFrom and (" (dropped by " .. o.dropFrom .. ")") or "")
    end
    if o.kind == "use" then return string.format("Use %s", o.name or "the object") end
    if o.kind == "talk" then return string.format("Talk to %s", o.name or "them") end
    if o.kind == "buy" then return string.format("Buy %s from %s", o.name or "the items", o.buyFrom or "the merchant") end
    return o.text or o.name or "Explore the marked spot"
end

local function LevelText(o)
    if o.minLevel and o.maxLevel then
        return o.minLevel == o.maxLevel and (" (level " .. o.minLevel .. ")") or string.format(" (levels %d-%d)", o.minLevel, o.maxLevel)
    end
    return ""
end

-- Which quest log line belongs to each objective. The quest database and
-- the game list them in different orders, so match by name first, then by
-- kind. A log line that says "slain" makes it a fight, whatever the
-- database thought.
local LOG_TYPE = { kill = "monster", talk = "monster", collect = "item", buy = "item", use = "object", explore = "event" }
-- "Raise your mining skill to 20" -> "Mining", 20. The quest log is the
-- truth: QuestieDB sometimes lists a person to talk to instead.
function Lev.SkillObjective(text)
    if type(text) ~= "string" then return nil end
    local low = text:lower()
    local name, n = low:match("raise your ([%a ]-) skill to (%d+)")
    if not name then name, n = low:match("([%a ]-) skill.-(%d+)") end
    if not name or name == "" then return nil end
    name = name:gsub("^%s+", ""):gsub("%s+$", "")
    name = name:gsub("(%a)([%w]*)", function(a, b) return a:upper() .. b end)
    return name, tonumber(n)
end

function Lev.MatchLog(objs, entry)
    local map, used = {}, {}
    local logs = entry and entry.objectives or {}
    -- skill objectives get their own steps, never a QuestieDB objective
    for j, lo in ipairs(logs) do
        if Lev.SkillObjective(lo.text) then used[j] = true end
    end
    for i, o in ipairs(objs) do
        local name = o.name and o.name:lower()
        if name and name ~= "" then
            for j, lo in ipairs(logs) do
                if not used[j] and lo.text and lo.text:lower():find(name, 1, true) then
                    map[i], used[j] = j, true
                    break
                end
            end
        end
    end
    for i, o in ipairs(objs) do
        if not map[i] then
            for j, lo in ipairs(logs) do
                if not used[j] and (lo.type == nil or lo.type == LOG_TYPE[o.kind]) then
                    map[i], used[j] = j, true
                    break
                end
            end
        end
    end
    -- the quest is in your log with objectives, and this one isn't among them:
    -- the log wins, so it gets no step
    if entry and #logs > 0 then
        for i in ipairs(objs) do
            if not map[i] then map[i] = false end
        end
    end
    for i, o in ipairs(objs) do
        local lo = map[i] and logs[map[i]]
        local text = lo and lo.text and lo.text:lower() or ""
        if o.kind == "talk" and (text:find("slain") or text:find("killed") or text:find("destroyed")) then
            o.kind = "kill"
        end
    end
    return map
end

local function ObjectiveStep(q, entry, index, o, centre, patch, rec)
    local logObj = entry and entry.objectives[index]
    local loop
    if patch and #patch >= 3 then
        loop = {}
        for n, s in ipairs(patch) do
            if n > 12 then break end
            loop[#loop + 1] = { map = s.map, x = s.x, y = s.y, name = o.name }
        end
    end
    return {
        id = "obj:" .. q.id .. ":" .. index, kind = "objective", quest = q.id,
        place = { map = centre.map, x = centre.x, y = centre.y, name = o.name or q.name, title = q.name, source = centre.source or "questie" },
        loop = loop,
        title = ObjectiveText(o),
        what = string.format("%s for \"%s\".", (logObj and logObj.text) or ObjectiveText(o), q.name or "?"),
        why = string.format("Part of %s, the nearest unfinished objective on your route.", q.name or "a quest"),
        how = o.kind == "collect" and o.dropFrom and "Kill them and loot the bodies until you have enough. Not every one drops it."
            or o.kind == "use" and "Right-click the objects in the marked area."
            or o.kind == "talk" and "Right-click them and pick the chat option the quest names (it's a conversation, not a fight)."
            or o.kind == "buy" and "Right-click the merchant and buy what the quest asks for (it's sold, not dropped)."
            or o.kind == "explore" and "Walk to the marked spot; the quest ticks off when you arrive."
            or "The marked area is where most of them stand. Pull one or two at a time.",
        look = (o.name or "the target") .. LevelText(o) .. (o.elite and ", ELITE: bring a friend" or ""),
        progress = function()
            local e = InLog(q.id)
            local lo = e and e.objectives[index]
            if lo and lo.need and lo.need > 0 then return string.format("%d/%d", lo.have or 0, lo.need) end
            return ""
        end,
        done = function()
            local e = InLog(q.id)
            if not e then return true end
            if e.complete then return true end
            local lo = e.objectives[index]
            return lo and lo.done or false
        end,
    }
end

-- A quest objective that's a profession skill: gather (or craft) until the
-- skill reaches the number the quest log asks for.
function Lev.SkillStep(q, entry, index, profName, target, rec)
    local prof
    for _, p in ipairs(rec.professions or {}) do
        if p.name and p.name:lower() == profName:lower() then prof = p end
    end
    local function Rank()
        local r = ns.Character.GetCurrent()
        for _, p in ipairs(r and r.professions or {}) do
            if p.name and p.name:lower() == profName:lower() then return p.rank or 0 end
        end
        return 0
    end
    local gather = profName == "Mining" or profName == "Herbalism" or profName == "Skinning"
    local place, loop, farmMap, farmTier
    if gather and ns.Places.FarmSpot then
        local spot, tier = ns.Places.FarmSpot(profName, prof and prof.rank or 0, rec)
        if spot then
            farmMap, farmTier = spot.map, tier
            loop = ns.Guide.FarmLoop(profName, spot.map, tier)
            -- no known spots: no arrow at all (Joey: never point at a guess)
            if loop and loop[1] then place = loop[1] else loop = nil end
        end
    end
    local step = {
        id = "obj:" .. q.id .. ":" .. index, kind = gather and "objective" or "skill", quest = q.id, skillGoal = true,
        place = place, loop = loop, profKey = profName,
        title = string.format("Raise %s to %d", profName, target),
        what = string.format("%s for \"%s\".", entry.objectives[index].text or ("Raise your " .. profName .. " skill to " .. target), q.name or "?"),
        why = string.format("%s asks for %s %d. You're at %d.", q.name or "The quest", profName, target, prof and prof.rank or 0),
        how = gather and string.format("Gather every %s node on the loop. Each one you gather while it's orange or yellow gives a skill point.",
                profName == "Mining" and "ore" or profName == "Herbalism" and "herb" or "beast")
            or string.format("Craft from your %s window: orange and yellow recipes give skill points. The Workshop page lists the cheapest ones.", profName),
        look = gather and (profName == "Mining" and "ore veins on the minimap (turn on Find Minerals)" or profName == "Herbalism"
                and "herbs on the minimap (turn on Find Herbs)" or "beasts you've killed (right-click the body)") or "",
        progress = function() return string.format("%s %d / %d", profName, Rank(), target) end,
        done = function()
            if Rank() >= target then return true end
            local e = InLog(q.id)
            if not e or e.complete then return true end
            local lo = e.objectives[index]
            return lo and lo.done or false
        end,
    }
    if gather and loop and loop[2] and (profName == "Mining" or profName == "Herbalism") then
        step.map, step.tier = farmMap, farmTier
        step.how = ns.Guide.LoopText(loop) .. " " .. step.how
    end
    if gather and farmMap and not place and (profName == "Mining" or profName == "Herbalism") then
        step.map, step.tier = farmMap, farmTier
        ns.Guide.NoArrow(step, profName, farmMap, farmTier and farmTier.nodes)
    end
    local spot = place and { map = place.map, x = place.x, y = place.y } or nil
    return step, spot
end

-- Questie's positions are mostly Classic's: say so, and what happens next.
function Lev.NotHereText(spot)
    if spot.source == "seen" or spot.source == "game" or spot.kind == "object" then return "" end
    return " This spot is from Questie, which mostly uses Classic positions. If they're not here, look nearby (upstairs, downstairs, inside) or ask a guard. Once you talk to them, Coinwright remembers where they really are."
end

local function TurnInStep(q, spot, rec)
    local names = select(2, Quests.Finishers(q, rec)) or {}
    local who = spot.name or names[1] or "the quest giver"
    return {
        id = "turn:" .. q.id, kind = "turnin", quest = q.id,
        place = { map = spot.map, x = spot.x, y = spot.y, name = who, title = "turn in", source = spot.source or "questie" },
        title = "Hand in: " .. (q.name or "quest"),
        what = string.format("Take \"%s\" back to %s.", q.name or "?", who),
        why = string.format("About %d XP and %s waiting for you.", Quests.XP(q, rec.level), Money(Lev.QuestGold(q))),
        how = "Right-click them (yellow ?), Continue, choose your reward and Complete Quest. Coinwright tells you which reward to take." .. Lev.NotHereText(spot),
        look = who .. ", with a yellow ? over their head",
        progress = function() return "" end,
        done = function() return InLog(q.id) == nil end,
    }
end

---------------------------------------------------------------------------
-- Choosing the next hub
---------------------------------------------------------------------------
local function IsCity(map)
    return map and Z.cities[Places.MapName(map) or ""] or false
end

local function ZoneOf(spot)
    return spot and Places.MapName(spot.map)
end

-- Groups available quests by where their givers stand.
function Lev.Hubs(rec, prof, here)
    local level = rec.level or 1
    local hubs = {}
    for _, q in ipairs(Quests.Available(rec)) do
        local ok = Lev.Worth(q, rec, prof)
        if ok then
            local spot = Nearest(Quests.Givers(q, rec), here)
            if spot then
                local hub
                for _, h in ipairs(hubs) do
                    local d = Quests.Distance(h.spot, spot)
                    if d and d < 160 then hub = h break end
                end
                if not hub then
                    hub = { spot = spot, quests = {}, xp = 0, gold = 0, gear = 0 }
                    hubs[#hubs + 1] = hub
                end
                hub.quests[#hub.quests + 1] = { q = q, spot = spot }
                hub.xp = hub.xp + Quests.XP(q, level) + 8 * KillXP(level)
                hub.gold = hub.gold + Lev.QuestGold(q)
                hub.gear = math.max(hub.gear, RewardGear(q, rec))
            end
        end
    end
    for _, h in ipairs(hubs) do
        -- a trip takes the best 10 quests of a hub, not all of them
        table.sort(h.quests, function(a, b) return Quests.XP(a.q, level) > Quests.XP(b.q, level) end)
        while #h.quests > Lev.HUB_MAX do
            local e = table.remove(h.quests)
            h.xp = h.xp - Quests.XP(e.q, level) - 8 * KillXP(level)
            h.gold = h.gold - Lev.QuestGold(e.q)
        end
        local n = #h.quests
        h.minutes = TravelMinutes(here, h.spot) + n * 7 * Lev.PaceRatio(rec)
        h.zone = ZoneOf(h.spot)
        h.fit = Z.Fit(h.zone, level, rec.faction, rec.raceFile)
        -- another continent this early means walking through zones far above you
        local far
        if here then far = select(2, Quests.Distance(here, h.spot)) end
        if far == false and level < 15 then h.fit = h.fit * 0.25 end
        h.score = Lev.Score(h.xp, h.gold, h.gear, h.minutes, rec, prof) * h.fit
    end
    table.sort(hubs, function(a, b) return a.score > b.score end)
    Lev.lastHubs = hubs
    return hubs
end

---------------------------------------------------------------------------
-- Dungeons
---------------------------------------------------------------------------
local function DungeonQuests(name, rec, log)
    local list = {}
    for _, q in pairs(Quests.byId) do
        if q.dungeon == name and (log[q.id] or (q.req <= rec.level and not Quests.WhyNot(q, rec, log))) then
            if not Quests.IsGrey(q, rec.level) then list[#list + 1] = q end
        end
    end
    return list
end

function Lev.DungeonOptions(rec, prof, here, log)
    local out = {}
    if prof.mode == "solo" then return out end
    local used, limit = ns.Dungeons.EntryState(rec)
    for _, d in ipairs(D.DungeonsFor(rec.level or 1, rec.faction)) do
        local qs = DungeonQuests(d.name, rec, log)
        local entrance = Quests.dungeonEntrances and Quests.dungeonEntrances[d.name]
        entrance = entrance and Nearest(entrance, here)
        local xp, gold = 0, 0
        for _, q in ipairs(qs) do xp, gold = xp + Quests.XP(q, rec.level), gold + Lev.QuestGold(q) end
        xp = xp + XPToLevel(rec.level) * 0.45 -- the monsters inside: +50% XP in Forever
        local minutes = 55 + TravelMinutes(here, entrance) + #qs * 3
        local score = Lev.Score(xp, gold + rec.level * 150, 0.15, minutes, rec, prof)
        if prof.mode == "dungeons" then score = score * 3 else score = score * 0.85 end -- needs a group
        if used >= limit then score = score * 0.2 end
        if d.side and d.side ~= rec.faction then score = score * 0.3 end
        out[#out + 1] = { dungeon = d, quests = qs, entrance = entrance, xp = xp, minutes = minutes, score = score }
    end
    table.sort(out, function(a, b) return a.score > b.score end)
    return out
end

local function InDungeon(name)
    local inInstance, kind = IsInInstance()
    if not inInstance or kind ~= "party" then return false end
    local iname = GetInstanceInfo()
    return iname and name and (iname == name or iname:find(name, 1, true) or name:find(iname, 1, true)) and true or false
end

function Lev.LFMText(rec, d)
    local prof = Profile(rec)
    local role = ns.Profile.Role(rec)
    return string.format("LFG %s: level %d %s %s (%s). Have the quests, can share where possible.",
        d.name, rec.level or 1, prof.spec or "", rec.className or "", role)
end

function Lev.DungeonSteps(opt, rec, steps, here)
    local d = opt.dungeon
    local log = Quests.Log()
    -- 1. collect its quests, nearest first
    local pickups = {}
    for _, q in ipairs(opt.quests) do
        if not log[q.id] then
            local spot = Nearest(Quests.Givers(q, rec), here)
            if spot then pickups[#pickups + 1] = { q = q, spot = spot } end
        end
    end
    local from = here
    while #pickups > 0 do
        local bi, bd = 1, nil
        for i, p in ipairs(pickups) do
            local dd = from and Quests.Distance(from, p.spot)
            if dd and (not bd or dd < bd) then bi, bd = i, dd end
        end
        local p = table.remove(pickups, bi)
        local step = PickupStep(p.q, p.spot, rec)
        step.why = string.format("A %s quest: dungeon quests pay double XP in Forever. Collect them all before you go in.", d.name)
        steps[#steps + 1] = step
        from = p.spot
    end
    -- 2. ready check
    steps[#steps + 1] = {
        id = "prep:" .. d.name, kind = "prep", title = "Get ready for " .. d.name,
        what = "Repair, fill your bags with food and water, and empty your bags of junk.",
        why = "A wipe from broken gear or no water costs more time than this stop.",
        how = "Any vendor repairs and sells food; Coinwright sells your junk for you when you open one.",
        progress = function()
            local dur = ns.Hearth.LowestDurability and ns.Hearth.LowestDurability()
            return dur and string.format("Durability %d%%", math.floor(dur * 100)) or ""
        end,
        done = function()
            local dur = ns.Hearth.LowestDurability and ns.Hearth.LowestDurability()
            return (not dur or dur >= 0.7) and (ns.Hearth.FreeBagSlots and ns.Hearth.FreeBagSlots() or 10) >= 6
        end,
    }
    -- 3. a group
    steps[#steps + 1] = {
        id = "group:" .. d.name, kind = "group", title = "Find a group for " .. d.name,
        what = "Post in Looking For Group chat. Press the button to get a ready-made line to copy.",
        why = "Forever has no dungeon finder: groups are made in chat.",
        how = "Type /4 (or your LookingForGroup channel), paste the line, and wait for whispers. Press Skip if nobody comes: the route goes back to questing.",
        action = "Copy LFG line", onAction = function()
            ns.ErrorReport.ShowText("Looking for group: press Ctrl+C, then paste it in chat", Lev.LFMText(rec, d), "Paste it in the LookingForGroup channel.", true)
        end,
        progress = function() return string.format("%d in group", GetNumGroupMembers and GetNumGroupMembers() or 1) end,
        done = function() return (GetNumGroupMembers and GetNumGroupMembers() or 0) >= 4 or InDungeon(d.name) end,
    }
    -- 4. the dungeon itself
    local entrance = opt.entrance
    steps[#steps + 1] = {
        id = "enter:" .. d.name, kind = "dungeon", title = "Go to " .. d.name,
        place = entrance and { map = entrance.map, x = entrance.x, y = entrance.y, name = d.name, title = "dungeon entrance" },
        what = string.format("Travel to the %s entrance in %s and walk in with your group.", d.name, d.zone),
        why = "Your group is ready.",
        how = "The entrance is a swirling portal. Meeting stones near the entrance let a group summon the rest.",
        progress = function() return "" end,
        done = function() return InDungeon(d.name) end,
    }
    local wasInside = false
    steps[#steps + 1] = {
        id = "clear:" .. d.name, kind = "dungeon", title = "Clear " .. d.name,
        what = "Kill the bosses and finish your quests inside. Roll Need only on gear Coinwright marks as an upgrade.",
        why = string.format("About %d XP with the quests, in roughly %d minutes.", math.floor(opt.xp), math.floor(opt.minutes)),
        how = "Item tooltips say \"+X% for your spec\". The step ends when you leave the dungeon.",
        progress = function()
            local left = 0
            for _, q in ipairs(opt.quests) do
                local e = InLog(q.id)
                if e and not e.complete then left = left + 1 end
            end
            return left > 0 and (left .. " quests to finish") or "quests done"
        end,
        done = function()
            if InDungeon(d.name) then wasInside = true return false end
            return wasInside
        end,
    }
end

---------------------------------------------------------------------------
-- The plan
---------------------------------------------------------------------------
local function NNOrder(items, from)
    local out = {}
    local left = {}
    for _, it in ipairs(items) do left[#left + 1] = it end
    while #left > 0 do
        local bi, bd = 1, nil
        for i, it in ipairs(left) do
            local d = from and it.spot and Quests.Distance(from, it.spot)
            if d and (not bd or d < bd) then bi, bd = i, d end
        end
        local it = table.remove(left, bi)
        out[#out + 1] = it
        from = it.spot or from
    end
    return out
end

function Lev.Status()
    if not Places.HasQuestie() then return "missing" end
    if Quests.state == "missing" then Quests.state = "none"; Quests.Index() end -- found it on a later look
    return Quests.state
end

-- Planning reads hundreds of quests: keep the result a few seconds unless
-- something changed (a quest, your level, the profile).
local planCache, planTime, dirty = nil, -100, true
function Lev.Plan(rec)
    local now = GetTime and GetTime() or 0
    if planCache and not dirty and now - planTime < 8 then
        local fresh = {}
        for _, step in ipairs(planCache) do if not step.done() then fresh[#fresh + 1] = step end end
        if #fresh > 0 then return fresh end
    end
    dirty = false
    planCache = Lev.PlanNow(rec)
    planTime = now
    return planCache
end

function Lev.PlanNow(rec)
    rec = rec or ns.Character.GetCurrent()
    local steps = {}
    if not rec or Quests.state ~= "ready" then return steps end
    if (rec.level or 1) >= D.maxLevel then return steps end
    local prof = Profile(rec)
    local here = Quests.Here()
    local log, order = Quests.Log()

    -- dungeon run in progress? keep going
    local inInstance, kind = IsInInstance()
    if inInstance and kind == "party" and Lev.activeDungeon then
        Lev.DungeonSteps(Lev.activeDungeon, rec, steps, here)
        return steps
    end

    -- 1. finished quests near you and quests to pick up here
    local first, objectives, turnins = {}, {}, {}
    -- an objective in a city you're not in waits for the trip there, and
    -- the quest's hand-in follows it straight away (often the same person)
    local cityObjs = {}
    local objCount = {}
    local function AddObjective(item, qid)
        objCount[qid] = (objCount[qid] or 0) + 1
        local c = item.spot
        item.qid = qid
        if here and c and IsCity(c.map) and c.map ~= here.map then
            cityObjs[#cityObjs + 1] = item
        else
            objectives[#objectives + 1] = item
        end
    end
    for _, id in ipairs(order) do
        local entry, q = log[id], Quests.byId[id]
        if q then
            local fin = Nearest(Quests.Finishers(q, rec), here)
            -- ready to hand in: the game's own map marker beats Questie's
            -- (Classic) spot, unless you've seen the person yourself
            local mark = entry.complete and ns.Live.Quest(id)
            if mark and fin and fin.source ~= "seen" then
                fin = { map = mark.map, x = mark.x, y = mark.y, name = fin.name, kind = fin.kind, id = fin.id, source = "game" }
            end
            if entry.complete and fin then
                local d = here and Quests.Distance(here, fin)
                local item = { step = TurnInStep(q, fin, rec), spot = fin }
                if d and d < Lev.PICKUP_RADIUS then first[#first + 1] = item else turnins[#turnins + 1] = item end
            elseif not entry.complete and not q.dungeon then
                local ok = Lev.Worth(q, rec, prof)
                if ok then
                    local objs = Quests.Objectives(q)
                    local map = Lev.MatchLog(objs, entry)
                    -- "Raise your mining skill to 20": a skill step, from the log's own words
                    for li, lo in ipairs(entry.objectives) do
                        local profName, target = Lev.SkillObjective(lo.text)
                        if profName and target and not lo.done then
                            local st, spot = Lev.SkillStep(q, entry, li, profName, target, rec)
                            if st and spot then AddObjective({ step = st, spot = spot }, id) end
                        end
                    end
                    for i, o in ipairs(objs) do
                        local li = map[i]
                        local lo = li and entry.objectives[li]
                        if li ~= false and not (lo and lo.done) then
                            local centre, patch = Quests.Centre(o.spots, here)
                            local d = centre and here and Quests.Distance(here, centre)
                            if centre and (not here or (d and d < Lev.LOCAL_RADIUS * 2)) then
                                AddObjective({ step = ObjectiveStep(q, entry, li or 0, o, centre, patch, rec), spot = centre }, id)
                            end
                        end
                    end
                    -- no step can finish it (a crafting skill, say): no hand-in trip yet
                    if fin and ((objCount[id] or 0) > 0 or (#objs == 0 and #entry.objectives == 0)) then turnins[#turnins + 1] = { step = TurnInStep(q, fin, rec), spot = fin, later = true, qid = id } end
                end
            end
        end
    end

    local count, max = Quests.LogSize()
    local room = max - count
    local hereCity = here and IsCity(here.map)
    local pickups = {}
    if room > 0 then
        for _, q in ipairs(Quests.Available(rec, log)) do
            local spot, d = Nearest(Quests.Givers(q, rec), here)
            -- in a city, take every quest in it at once (givers stand far apart)
            local near = spot and d and (d < Lev.PICKUP_RADIUS or (hereCity and spot.map == here.map))
            if near and Lev.Worth(q, rec, prof) and (prof.mode ~= "dungeons" or q.dungeon or q.leadsToDungeon) then
                if not q.dungeon or prof.mode ~= "solo" then
                    pickups[#pickups + 1] = { step = PickupStep(q, spot, rec), spot = spot, q = q }
                end
            end
        end
        table.sort(pickups, function(a, b) return Quests.XP(a.q, rec.level) > Quests.XP(b.q, rec.level) end)
        while #pickups > math.min(room, Lev.HUB_MAX) do table.remove(pickups) end
        -- the new quests' objectives join the trip
        for _, p in ipairs(pickups) do
            if not p.q.dungeon and not Quests.SkillQuest(p.q) then
                for i, o in ipairs(Quests.Objectives(p.q)) do
                    local centre, patch = Quests.Centre(o.spots, p.spot)
                    if centre then
                        AddObjective({ step = ObjectiveStep(p.q, nil, i, o, centre, patch, rec), spot = centre }, p.q.id)
                    end
                end
                local fin = Nearest(Quests.Finishers(p.q, rec), p.spot)
                if fin and ((objCount[p.q.id] or 0) > 0 or (#Quests.Objectives(p.q) == 0 and not Quests.SkillQuest(p.q))) then turnins[#turnins + 1] = { step = TurnInStep(p.q, fin, rec), spot = fin, later = true, qid = p.q.id } end
            end
        end
    end
    for _, it in ipairs(first) do pickups[#pickups + 1] = it end

    -- 2. dungeon instead of questing?
    local dungeon = Lev.DungeonOptions(rec, prof, here, log)[1]
    local hubs
    if #objectives == 0 and #pickups == 0 then hubs = Lev.Hubs(rec, prof, here) end
    local questScore = hubs and hubs[1] and hubs[1].score or (#objectives > 0 and 1.2 or 0)
    if dungeon and dungeon.score > questScore and (prof.mode == "dungeons" or #dungeon.quests >= 2) then
        -- Joey (2026-12-21): ask before adding a dungeon to the route
        -- (Dungeons-only mode is your answer already)
        local answer = prof.mode == "dungeons" and "yes" or Lev.DungeonAnswer(rec, dungeon.dungeon.name)
        if answer == nil then
            steps[#steps + 1] = Lev.AskDungeonStep(rec, dungeon)
            return steps
        end
        if answer == "yes" then
        Lev.activeDungeon = dungeon
        for _, it in ipairs(NNOrder(first, here)) do steps[#steps + 1] = it.step end
        Lev.DungeonSteps(dungeon, rec, steps, here)
        Lev.why = string.format("%s beats questing right now (%s mode).", dungeon.dungeon.name, prof.mode)
        return steps
        end
    end
    Lev.activeDungeon = nil

    -- 3. this trip: pick-ups here, objectives nearest first, then hand-ins
    local from = here
    for _, it in ipairs(NNOrder(pickups, from)) do steps[#steps + 1] = it.step; from = it.spot end
    -- hand-ins in another zone wait until the work here is done, so you
    -- don't walk a zone over and back for one quest
    local near, far = {}, {}
    local waiting = {}
    for _, it in ipairs(cityObjs) do waiting[it.qid] = true far[#far + 1] = it end
    for _, it in ipairs(turnins) do
        if it.qid and waiting[it.qid] then
            -- goes right after its city objective
            for _, o in ipairs(cityObjs) do
                if o.qid == it.qid then o.after = o.after or {} table.insert(o.after, it.step) break end
            end
        else
        local d = here and Quests.Distance(here, it.spot)
        -- a city hand-in waits too, so one trip there covers them all
        local cityTrip = here and IsCity(it.spot.map) and it.spot.map ~= here.map
        if here and (not d or d > Lev.LOCAL_RADIUS * 2 or cityTrip) then far[#far + 1] = it
        else near[#near + 1] = it end
        end
    end
    local function Emit(it)
        steps[#steps + 1] = it.step
        for _, s2 in ipairs(it.after or {}) do steps[#steps + 1] = s2 end
    end
    local function EmitAll(list) for _, it in ipairs(NNOrder(list, from)) do Emit(it); from = it.spot end end
    if hereCity then
        -- in a city: finish everything in it before walking out, so you
        -- don't leave and come back for the same quest
        local outside = {}
        for _, it in ipairs(objectives) do if it.spot.map ~= here.map and it.qid then outside[it.qid] = true end end
        local cObj, rObj, cTurn, rTurn = {}, {}, {}, {}
        for _, it in ipairs(objectives) do
            if it.spot.map == here.map then cObj[#cObj + 1] = it else rObj[#rObj + 1] = it end
        end
        for _, it in ipairs(near) do
            if it.spot.map == here.map and not (it.qid and outside[it.qid]) then cTurn[#cTurn + 1] = it else rTurn[#rTurn + 1] = it end
        end
        EmitAll(cObj) EmitAll(cTurn) EmitAll(rObj) EmitAll(rTurn)
    else
        EmitAll(objectives)
        EmitAll(near)
    end
    if #steps > 0 then
        for _, it in ipairs(NNOrder(far, from)) do Emit(it) end
    elseif #far > 0 then
        -- nothing left here: hand in on the way, unless a hub on this map beats it
        hubs = hubs or Lev.Hubs(rec, prof, here)
        local hub = hubs[1]
        local farFirst = NNOrder(far, here)
        -- go now only if it's on the way to the next hub (or there is none)
        local onWay = not hub
        if hub and here then
            local toHub = Quests.Distance(here, hub.spot)
            local toFar = Quests.Distance(here, farFirst[1].spot)
            local farToHub = Quests.Distance(farFirst[1].spot, hub.spot)
            onWay = toFar and farToHub and toHub and (toFar + farToHub <= toHub * 1.3 + 1500) or false
            if not toHub and toFar then onWay = true end -- the hub is overseas: hand in first
        end
        if onWay then
            for _, it in ipairs(farFirst) do Emit(it) end
            Lev.why = "Handing in finished quests in the next zone, on the way to new work."
        end
    end

    -- 4. nothing left here: the best hub elsewhere
    if #steps == 0 then
        hubs = hubs or Lev.Hubs(rec, prof, here)
        local hub = hubs[1]
        if hub then
            Lev.why = string.format("Best next hub: %s (%d quests, about %d XP), score %.2f.", hub.zone or "?", #hub.quests, hub.xp, hub.score)
            local items = {}
            for _, e in ipairs(hub.quests) do items[#items + 1] = { step = PickupStep(e.q, e.spot, rec), spot = e.spot } end
            for n, it in ipairs(NNOrder(items, here)) do
                if n == 1 then
                    it.step.why = string.format("The best next quest hub for you: %s in %s, %d quests worth about %d XP. %s",
                        it.step.place.name or "here", hub.zone or "?", #hub.quests, hub.xp,
                        hub.fit >= 1 and "This zone fits your level." or "")
                end
                steps[#steps + 1] = it.step
                if n >= math.min(room, Lev.HUB_MAX) then break end
            end
        end
    end
    Lev.lastPlan = steps
    return steps
end

---------------------------------------------------------------------------
-- Quests to drop
---------------------------------------------------------------------------
function Lev.AbandonCandidates(rec)
    rec = rec or ns.Character.GetCurrent()
    local out = {}
    if not rec or Quests.state ~= "ready" then return out end
    local prof = Profile(rec)
    local here = Quests.Here()
    local keep = rec.keepQuests or {}
    local log, order = Quests.Log()
    for _, id in ipairs(order) do
        local entry, q = log[id], Quests.byId[id]
        if q and not entry.complete and not keep[id] then
            local ok, reason = Lev.Worth(q, rec, prof)
            if not ok then
                out[#out + 1] = { id = id, name = entry.title or q.name, reason = reason }
            else
                local objs = Quests.Objectives(q)
                local far = true
                for _, o in ipairs(objs) do
                    local centre = Quests.Centre(o.spots, here)
                    local same
                    if centre and here then same = select(2, Quests.Distance(here, centre)) end
                    if same ~= false then far = false end
                end
                if #objs > 0 and far and Quests.XP(q, rec.level) < XPToLevel(rec.level) * 0.04 then
                    out[#out + 1] = { id = id, name = entry.title or q.name, reason = "it's on another continent and worth little XP" }
                end
            end
        end
    end
    return out
end

local lastAsk = 0
function Lev.AskAbandonNow()
    if Lev.Status() ~= "ready" then ns.Guide.ExplainBlocked(Lev.Status()) return end
    Lev.AskAbandon(true)
end
function Lev.AskAbandon(byHand)
    local rec = ns.Character.GetCurrent()
    if not rec or InCombatLockdown() then return end
    local prof = Profile(rec)
    if not byHand and (not prof.abandonPopup or time() - lastAsk < 600) then return end
    local c = Lev.AbandonCandidates(rec)[1]
    if not c then
        if byHand then ns.Print("Every quest in your log is worth keeping.") end
        return
    end
    lastAsk = time()
    ns.Popup.Show({
        title = "Drop This Quest?",
        text = string.format("\"%s\" isn't worth your time any more: %s.\n\nAbandoning it frees a quest log slot. Your choice.", c.name or "?", c.reason),
        dwarf = "guideAsk",
        accept = "Abandon it", onAccept = function()
            if C_QuestLog and C_QuestLog.SetSelectedQuest then
                C_QuestLog.SetSelectedQuest(c.id)
                if C_QuestLog.SetAbandonQuest then C_QuestLog.SetAbandonQuest() end
                if C_QuestLog.AbandonQuest then C_QuestLog.AbandonQuest() end
            end
            Lev.Changed()
        end,
        cancel = "Keep it", onCancel = function()
            rec.keepQuests = rec.keepQuests or {}
            rec.keepQuests[c.id] = true
        end,
    })
end

---------------------------------------------------------------------------
-- Asking before a dungeon joins the route
---------------------------------------------------------------------------
-- "yes", "no" or nil (not asked yet). A "no" is asked again 2 levels later.
function Lev.DungeonAnswer(rec, name)
    local g = ns.db.settings.guide or {}
    local v = g.craftChoice and g.craftChoice["dungeon:" .. name]
    if v == "yes" then return "yes" end
    if type(v) == "string" and v:find("^no") then
        local at = tonumber(v:match("^no:(%d+)")) or 0
        if (rec.level or 1) < at + 2 then return "no" end
        return nil
    end
    return nil
end

function Lev.AskDungeonStep(rec, opt)
    local d = opt.dungeon
    local key = "dungeon:" .. d.name
    return {
        id = "ask:" .. key, kind = "choose", choiceKey = key,
        title = "Add " .. d.name .. " to your route?",
        what = string.format("%s fits your route now: %d quest%s inside and about %d minutes with a group.", d.name, #opt.quests,
            #opt.quests == 1 and "" or "s", math.floor(opt.minutes + 0.5)),
        why = "It gives more XP per hour than the quests around you, but it needs a group.",
        how = "Add it and the route collects its quests, then helps you find a group. Not now keeps questing (asked again in 2 levels).",
        choices = { { label = "Add it", value = "yes" }, { label = "Not now", value = "no:" .. tostring(rec.level or 1) } },
        dwarf = "dungeonAsk",
        progress = function() return "" end,
        done = function() return Lev.DungeonAnswer(rec, d.name) ~= nil end,
    }
end

---------------------------------------------------------------------------
-- Re-planning when things change
---------------------------------------------------------------------------
function Lev.Changed()
    dirty = true
    if ns.Guide and ns.Guide.Invalidate then ns.Guide.Invalidate() end
    if ns.Guide and ns.Guide.Check then ns.Guide.Check() end
end

local queued
local function Queue()
    if queued then return end
    queued = true
    C_Timer.After(0.7, function()
        queued = false
        Lev.Changed()
    end)
end
for _, e in ipairs({ "QUEST_ACCEPTED", "QUEST_REMOVED", "QUEST_TURNED_IN", "QUEST_LOG_UPDATE", "PLAYER_LEVEL_UP", "ZONE_CHANGED_NEW_AREA", "GROUP_ROSTER_UPDATE" }) do
    ns.RegisterEvent(e, Queue)
end
ns.On("PROFILE_CHANGED", Queue)
ns.RegisterEvent("PLAYER_LEVEL_UP", function() C_Timer.After(5, function() ns.Try("abandon check", Lev.AskAbandon) end) end)
ns.RegisterEvent("QUEST_TURNED_IN", function() C_Timer.After(3, function() ns.Try("abandon check", Lev.AskAbandon) end) end)
