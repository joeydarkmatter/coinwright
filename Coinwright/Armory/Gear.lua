--[[
  Coinwright - Armory: gear scores for your spec
  Scores every item with your profile's stat weights and compares it with
  what you're wearing in that slot:
    Gear.Upgrade(item)   -> percent better (or worse), slot, details
    Gear.Wanted          items the Auction House scans saw that would be
                         an upgrade for you now (world drops included)
  Tooltips show the upgrade for your spec, the last Auction House price,
  and who can craft it.

  Item stats come from the game itself (C_Item.GetItemStats). An item the
  game hasn't loaded yet is asked for and scored a moment later.
]]

local _, ns = ...
local S = ns.SpecData

local Gear = {}
ns.Gear = Gear

-- equip location -> inventory slots it can go in
local SLOTS = {
    INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 }, INVTYPE_CHEST = { 5 }, INVTYPE_ROBE = { 5 },
    INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 }, INVTYPE_FEET = { 8 }, INVTYPE_WRIST = { 9 }, INVTYPE_HAND = { 10 },
    INVTYPE_FINGER = { 11, 12 }, INVTYPE_TRINKET = { 13, 14 }, INVTYPE_CLOAK = { 15 },
    INVTYPE_WEAPON = { 16, 17 }, INVTYPE_2HWEAPON = { 16 }, INVTYPE_WEAPONMAINHAND = { 16 },
    INVTYPE_WEAPONOFFHAND = { 17 }, INVTYPE_SHIELD = { 17 }, INVTYPE_HOLDABLE = { 17 },
    INVTYPE_RANGED = { 18 }, INVTYPE_RANGEDRIGHT = { 18 }, INVTYPE_THROWN = { 18 }, INVTYPE_RELIC = { 18 },
}
Gear.SLOTS = SLOTS
Gear.slotNames = { [1] = "Head", [2] = "Neck", [3] = "Shoulders", [5] = "Chest", [6] = "Waist", [7] = "Legs",
    [8] = "Feet", [9] = "Wrists", [10] = "Hands", [11] = "Ring", [12] = "Ring", [13] = "Trinket", [14] = "Trinket",
    [15] = "Back", [16] = "Main hand", [17] = "Off hand", [18] = "Ranged" }
local DUAL_WIELD = { WARRIOR = 20, ROGUE = 10, HUNTER = 20, SHAMAN = 40 } -- level you can dual wield from

---------------------------------------------------------------------------
-- Reading an item
---------------------------------------------------------------------------
local function Link(item)
    if type(item) == "string" then return item end
    if C_Item and C_Item.GetItemInfo then
        local ok, _, link = pcall(C_Item.GetItemInfo, item)
        if ok then return link end
    end
end

local function Request(id)
    if id and C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
end

-- { id, link, name, equipLoc, classID, subclassID, reqLevel, quality, stats = { STRENGTH = 5 } } or nil
function Gear.Info(item)
    if not item then return nil end
    local link = Link(item)
    if not link then Request(type(item) == "number" and item or nil) return nil end
    local ok, name, _, quality, itemLevel, reqLevel, _, _, _, equipLoc, _, _, classID, subclassID, bindType = pcall(C_Item.GetItemInfo, link)
    if not ok or not name then return nil end
    if not SLOTS[equipLoc or ""] then return nil end
    local stats = {}
    local getStats = (C_Item and C_Item.GetItemStats) or GetItemStats
    if getStats then
        local okS, raw = pcall(getStats, link)
        for key, value in pairs(okS and raw or {}) do
            local short = S.KeyFor(key)
            if short and type(value) == "number" then stats[short] = (stats[short] or 0) + value end
        end
    end
    local id = tonumber(link:match("item:(%d+)"))
    return { id = id, link = link, name = name, equipLoc = equipLoc, classID = classID, subclassID = subclassID,
        reqLevel = reqLevel or 0, itemLevel = itemLevel, bindType = bindType, quality = quality, stats = stats }
end

-- A red "Requires ..." line on the item's tooltip (a profession, a
-- reputation, a skill) means you can't use it. Read once per item.
local blockedCache = {}
function Gear.Blocked(link)
    if not link or not (C_TooltipInfo and C_TooltipInfo.GetHyperlink) then return false end
    local id = tonumber(link:match("item:(%d+)")) or link
    if blockedCache[id] ~= nil then return blockedCache[id] end
    local ok, data = pcall(C_TooltipInfo.GetHyperlink, link)
    local blocked = false
    for _, line in ipairs(ok and data and data.lines or {}) do
        local text, c = line.leftText, line.leftColor
        if type(text) == "string" and text:find("^Requires ") and not text:find("^Requires Level") then
            local r, g = c and (c.r or c[1]), c and (c.g or c[2])
            if r and g and r > 0.9 and g < 0.3 then blocked = text break end
        end
    end
    blockedCache[id] = blocked
    return blocked
end

---------------------------------------------------------------------------
-- Weapon skills: known, can be trained (where, from what level), or never
---------------------------------------------------------------------------
local function ClassCan(class, sub)
    for _, s in ipairs(S.weapons[class] or {}) do if s == sub then return true end end
    return false
end

-- Returns "known", "train" (plus trainLevel and the skill name) or "never".
function Gear.WeaponSkill(sub, rec)
    rec = rec or ns.Character.GetCurrent() or {}
    local skill = S.weaponSkill[sub or -1]
    if not skill then return "known" end -- not a weapon type with a skill (fishing poles...)
    local class = rec.classFile or ""
    if not ClassCan(class, sub) then return "never", nil, skill[1] end
    local start = S.weaponStart[class] or {}
    local race = rec.raceFile or (rec.race and rec.race:gsub(" ", "")) or ""
    if race == "Undead" then race = "Scourge" end
    for _, s in ipairs(start[race] or start.any or {}) do if s == sub then return "known", nil, skill[1] end end
    if rec.weaponSkills and rec.weaponSkills[sub] then return "known", nil, skill[1] end
    if rec.key == nil or rec.key == ns.currentKey or rec == ns.Character.GetCurrent() then
        local ok, known = pcall(IsPlayerSpell or function() return false end, skill[2])
        if ok and known then return "known", nil, skill[1] end
    end
    return "train", S.weaponTrainLevel[sub] or 10, skill[1]
end

-- The nearest weapon master who teaches it: a place for the arrow.
function Gear.WeaponMaster(sub, rec)
    rec = rec or ns.Character.GetCurrent() or {}
    local names = {}
    for _, m in ipairs(S.weaponMasters) do
        local teaches = false
        for _, s in ipairs(m[3]) do if s == sub then teaches = true end end
        -- what you saw in their window beats the guide's list
        local seen = ns.db and ns.db.live and ns.db.live.weaponMasters and ns.db.live.weaponMasters[m[1]]
        if seen then teaches = seen[S.weaponSkill[sub][1]] ~= nil end
        if teaches and (not rec.faction or m[2] == rec.faction) then names[m[1]] = true end
    end
    return ns.Places.FindNamed and ns.Places.FindNamed(names, rec, "Weapon Master") or nil
end

-- Remembers what a weapon master teaches, and what you already know there.
function Gear.ReadWeaponMaster(npcName, services)
    ns.db.live = ns.db.live or {}
    ns.db.live.weaponMasters = ns.db.live.weaponMasters or {}
    local list = {}
    local rec = ns.Character.GetCurrent()
    for _, sv in ipairs(services) do
        list[sv.name] = sv.category
        if sv.category == "used" and rec then
            for sub, skill in pairs(S.weaponSkill) do
                if skill[1] == sv.name then rec.weaponSkills = rec.weaponSkills or {}; rec.weaponSkills[sub] = true end
            end
        end
    end
    ns.db.live.weaponMasters[npcName] = list
end

-- Can this class wear or wield it (now, or at `level`)?
-- A weapon whose skill can still be trained: false, "train" (allowTrain:
-- true, "train" once you're old enough to train it).
function Gear.CanUse(info, rec, level, allowTrain)
    if not info then return false end
    if info.link and Gear.Blocked(info.link) then return false, "requirement" end
    rec = rec or ns.Character.GetCurrent() or {}
    level = level or rec.level or 1
    if (info.reqLevel or 0) > level then return false, "level" end
    local class = rec.classFile or ""
    if info.classID == 4 then
        local from = (S.armor[class] or {})[info.subclassID or 0]
        if not from then return false, "type" end
        if from > level then return false, "level" end
        return true
    elseif info.classID == 2 then
        local status, from = Gear.WeaponSkill(info.subclassID, rec)
        if status == "never" then return false, "type" end
        if status == "train" then
            if allowTrain and level >= from then return true, "train" end
            return false, "train"
        end
        return true
    end
    return true
end

function Gear.Score(info, rec)
    if not info then return 0 end
    local weights = ns.Profile.StatWeights(rec)
    local total = 0
    for stat, value in pairs(info.stats or {}) do total = total + value * (weights[stat] or 0) end
    -- a small nudge for your class's best armor type
    if info.classID == 4 and info.subclassID == S.bestArmor[(rec or ns.Character.GetCurrent() or {}).classFile or ""] then
        total = total * 1.03
    end
    return total
end

---------------------------------------------------------------------------
-- Comparing with what you wear
---------------------------------------------------------------------------
local function Worn(slot)
    local link = GetInventoryItemLink and GetInventoryItemLink("player", slot)
    return link and Gear.Info(link)
end

function Gear.CanDualWield(rec)
    local from = DUAL_WIELD[rec.classFile or ""]
    return from and (rec.level or 1) >= from
end

-- Percent better than what you wear (0.18 = +18%), the slot, and the
-- scores. Returns nil if it isn't gear you can use.
function Gear.Upgrade(item, rec, level)
    rec = rec or ns.Character.GetCurrent()
    if not rec then return nil end
    local info = type(item) == "table" and item or Gear.Info(item)
    if not info or not Gear.CanUse(info, rec, level) then return nil end
    local score = Gear.Score(info, rec)
    local slots = SLOTS[info.equipLoc]
    if info.equipLoc == "INVTYPE_WEAPON" and not Gear.CanDualWield(rec) then slots = { 16 } end
    local bestSlot, bestOld, empty
    if info.equipLoc == "INVTYPE_2HWEAPON" then
        local main, off = Worn(16), Worn(17)
        bestSlot, bestOld = 16, Gear.Score(main, rec) + Gear.Score(off, rec)
        empty = not main and not off
    else
        for _, slot in ipairs(slots) do
            local worn = Worn(slot)
            local old = Gear.Score(worn, rec)
            if not bestOld or old < bestOld or (old == bestOld and not worn) then bestSlot, bestOld, empty = slot, old, worn == nil end
        end
        -- a one-hander against a two-hander you hold: compare with half of it
        if bestSlot == 16 or bestSlot == 17 then
            local main = Worn(16)
            if main and main.equipLoc == "INVTYPE_2HWEAPON" then bestOld = Gear.Score(main, rec) * (bestSlot == 16 and 0.6 or 0.4) end
        end
    end
    bestOld = bestOld or 0
    local pct
    -- 2 = the slot is empty; 1 = what you wear there has nothing for your spec
    if bestOld <= 0 then pct = score > 0 and (empty and 2 or 1) or 0 else pct = (score - bestOld) / bestOld end
    return pct, bestSlot, score, bestOld, info
end

function Gear.UpgradeText(pct)
    if not pct then return nil end
    if pct >= 2 then return "fills an empty slot" end
    if pct >= 1 then return "a big upgrade (what you wear there has no stats for you)" end
    return string.format("%+d%%", math.floor(pct * 100 + 0.5))
end

---------------------------------------------------------------------------
-- Wanted items: upgrades the Auction House scans have seen
---------------------------------------------------------------------------
Gear.WANT_PCT = 0.08 -- at least this much better to pop up

local function WantedList(rec)
    if rec.wantedRules ~= 2 then rec.wanted, rec.wantedRules = {}, 2 end -- 1.0.1 kept junk: start over
    rec.wanted = rec.wanted or {}
    return rec.wanted
end

-- The best wanted item per slot (rings and trinkets: two), best first.
function Gear.Wanted(rec)
    rec = rec or ns.Character.GetCurrent()
    if not rec then return {} end
    local bySlot = {}
    for id, w in pairs(WantedList(rec)) do
        local pct, slot, score = Gear.Upgrade(id, rec, (rec.level or 1) + 2)
        if pct and pct >= Gear.WANT_PCT then
            w.pct, w.score = pct, score or w.score
            local key = Gear.slotNames[slot or w.slotId or 0] or "?"
            bySlot[key] = bySlot[key] or {}
            table.insert(bySlot[key], w)
        elseif pct then
            rec.wanted[id] = nil -- no longer an upgrade
        end
    end
    local list = {}
    for key, items in pairs(bySlot) do
        table.sort(items, function(a, b) return (a.score or 0) > (b.score or 0) end)
        local keep = (key == "Ring" or key == "Trinket") and 2 or 1
        for i = 1, math.min(keep, #items) do list[#list + 1] = items[i] end
    end
    table.sort(list, function(a, b) return (a.pct or 0) > (b.pct or 0) end)
    return list
end

-- After a full scan: every listed item that's gear you could wear within
-- two levels and beats what you have.
local checking
function Gear.CheckScan()
    local rec = ns.Character.GetCurrent()
    if not rec or checking or not ns.db then return end
    local book = ns.db.prices and ns.db.prices[ns.Prices.GetScope()]
    if not book then return end
    checking = true
    local lib = ns.Places.QDB and ns.Places.QDB()
    local level = rec.level or 1
    local ids = {}
    for id in pairs(book) do
        local okI, _, _, _, equipLoc, _, classID = pcall(C_Item.GetItemInfoInstant, id)
        if okI and SLOTS[equipLoc or ""] and (classID == 2 or classID == 4) then
            local req = lib and lib.Item and select(2, pcall(lib.Item.requiredLevel, id))
            if type(req) ~= "number" or (req <= level + 2 and req >= level - 12) then ids[#ids + 1] = id end
        end
    end
    local found, i, tries = {}, 1, 0
    local function Step()
        local stop = math.min(i + 40, #ids)
        local waiting = false
        for n = i, stop do
            local id = ids[n]
            local info = Gear.Info(id)
            if info then
                local pct, slot, score, old = Gear.Upgrade(info, rec, level + 2)
                -- an empty slot only counts for gear with real stats for your spec
                if pct and old <= 0 and score < math.max(4, level * 0.8) then pct = nil end
                if pct and pct >= Gear.WANT_PCT then
                    local market, lowest = ns.Prices.GetAuction(id)
                    local w = WantedList(rec)[id] or {}
                    w.id, w.name, w.link, w.price, w.seen, w.pct = id, info.name, info.link, lowest or market, time(), pct
                    w.slot, w.slotId, w.score = Gear.slotNames[slot or 0], slot, score
                    w.reqLevel = info.reqLevel
                    local isNew = not WantedList(rec)[id]
                    WantedList(rec)[id] = w
                    if isNew then found[#found + 1] = w end
                end
            else
                waiting = true
            end
        end
        if waiting and tries < 3 then
            tries = tries + 1
            C_Timer.After(2, function() ns.Try("wanted gear", Step) end) -- item data is loading; look again
            return
        end
        tries = 0
        i = stop + 1
        if i <= #ids then
            C_Timer.After(0.1, function() ns.Try("wanted gear", Step) end)
        else
            checking = false
            local best, money = {}, GetMoney and GetMoney() or 0
            local isNew = {}
            for _, w in ipairs(found) do isNew[w.id] = true end
            for _, w in ipairs(Gear.Wanted(rec)) do
                if isNew[w.id] and (not w.price or w.price <= money) then best[#best + 1] = w end
            end
            if #best > 0 then Gear.ShowFound(best) end
            ns.Fire("WANTED_UPDATED")
        end
    end
    if not ns.Try("wanted gear", Step) then checking = false end
end

function Gear.CraftText(id)
    local who = ns.Recipes.WhoMakes and ns.Recipes.WhoMakes(id) or {}
    if #who == 0 then return nil end
    local w = who[1]
    if w.learned then return string.format("%s can craft it (%s)", w.char or "your alt", w.prof) end
    return string.format("%s can make it once %s learns the recipe", w.prof, w.char or "your alt")
end

function Gear.ShowFound(found)
    if InCombatLockdown() then
        local f = CreateFrame("Frame")
        f:RegisterEvent("PLAYER_REGEN_ENABLED")
        f:SetScript("OnEvent", function(self) self:UnregisterAllEvents(); Gear.ShowFound(found) end)
        return
    end
    table.sort(found, function(a, b) return a.pct > b.pct end)
    local lines = {}
    for n, w in ipairs(found) do
        if n > 5 then lines[#lines + 1] = string.format("...and %d more on the Armory page.", #found - 5) break end
        local craft = Gear.CraftText(w.id)
        lines[#lines + 1] = string.format("%s (%s, %s) for %s%s", w.name, w.slot or "?", Gear.UpgradeText(w.pct),
            w.price and ns.FormatMoney(w.price) or "?", craft and ("\n   " .. craft) or "")
    end
    ns.Popup.Show({
        title = "Upgrades on the Auction House",
        text = "The scan found gear that beats what you wear, for your " .. (ns.Profile.Get().spec or "spec") .. ":\n\n" .. table.concat(lines, "\n")
            .. "\n\nBuying is your choice: search the name at the Auction House.",
        dwarf = "guideAsk",
        accept = "Show me", onAccept = function() ns.Journal.Open("armory") end,
        cancel = "Later",
    })
end

ns.On("PRICES_UPDATED", function(itemID)
    if itemID == nil then C_Timer.After(2, function() ns.Try("wanted gear", Gear.CheckScan) end) end
end)
ns.On("PROFILE_CHANGED", function(key)
    local rec = ns.Character.GetCurrent()
    if rec and (key == "spec" or key == "statWeights") then rec.wanted = {} end
end)

---------------------------------------------------------------------------
-- Tooltip lines
---------------------------------------------------------------------------
function Gear.AddTooltip(tooltip, itemID)
    if not itemID or not ns.db then return end
    local rec = ns.Character.GetCurrent()
    if not rec then return end
    local pct, slot, _, _, info = Gear.Upgrade(itemID, rec, (rec.level or 1) + 2)
    local craft = Gear.CraftText(itemID)
    if not info and not craft then return end
    local spec = ns.Profile.Get(rec).spec or "your spec"
    if pct then
        local soon = info and (info.reqLevel or 0) > (rec.level or 1)
        if pct >= 0.01 then
            tooltip:AddLine(string.format("Coinwright: %s for %s%s", Gear.UpgradeText(pct), spec,
                soon and (" at level " .. info.reqLevel) or ""), 0.3, 1, 0.3)
        else
            tooltip:AddLine(string.format("Coinwright: not an upgrade for %s (%s)", spec, Gear.UpgradeText(pct)), 0.7, 0.7, 0.7)
        end
        if pct >= 0.01 and Gear.Why then
            local why = Gear.Why(info, rec, slot)
            if why then tooltip:AddLine("  Why: " .. why, 0.8, 1, 0.8, true) end
        end
        if Gear.PctOfBest then
            local share, best = Gear.PctOfBest(info, rec)
            if share and best then
                local same = best.id == info.id
                tooltip:AddLine(same and string.format("  The best %s Coinwright knows for your %s at level %d (%s).", Gear.SlotName(info):lower(), spec, rec.level or 1, best.where)
                    or string.format("  %d%% of the best %s Coinwright knows for your %s at level %d: %s (%s).", math.floor(share * 100 + 0.5),
                        Gear.SlotName(info):lower(), spec, rec.level or 1, best.name, best.where), 0.8, 0.9, 1, true)
            end
        end
        local w = rec.wanted and rec.wanted[itemID]
        if w and w.price then
            tooltip:AddLine(string.format("  Wanted: last seen on the Auction House for %s", ns.FormatMoney(w.price)), 0.9, 0.8, 0.4)
        end
    elseif info then
        local _, why = Gear.CanUse(info, rec, 60)
        if why == "type" then tooltip:AddLine("Coinwright: your class can't use this", 0.7, 0.7, 0.7) end
    end
    if craft then tooltip:AddLine("  " .. craft, 0.6, 0.8, 1) end
    if tooltip.Show then tooltip:Show() end
end

-- At a weapon master: read what they teach, and which skills you know.
ns.RegisterEvent("TRAINER_SHOW", function()
    C_Timer.After(0.3, function()
        ns.Try("weapon master", function()
            local name = UnitName and UnitName("npc")
            local isMaster = false
            for _, m in ipairs(S.weaponMasters) do if m[1] == name then isMaster = true end end
            if not isMaster or not GetNumTrainerServices then return end
            local services = {}
            for i = 1, GetNumTrainerServices() or 0 do
                local sname, category = GetTrainerServiceInfo(i)
                if sname then services[#services + 1] = { name = sname, category = category } end
            end
            Gear.ReadWeaponMaster(name, services)
            ns.Fire("GEAR_PLAN_CHANGED")
            if ns.Guide and ns.Guide.Invalidate then ns.Guide.Invalidate() end
        end)
    end)
end)
-- Learning a weapon skill anywhere ticks it off.
for _, ev in ipairs({ "LEARNED_SPELL_IN_SKILL_LINE", "LEARNED_SPELL_IN_TAB" }) do ns.RegisterEvent(ev, function(_, spellID)
    local rec = ns.Character.GetCurrent()
    if not rec then return end
    for sub, skill in pairs(S.weaponSkill) do
        if skill[2] == spellID then rec.weaponSkills = rec.weaponSkills or {}; rec.weaponSkills[sub] = true end
    end
end) end
