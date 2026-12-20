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
    local ok, name, _, quality, _, reqLevel, _, _, _, equipLoc, _, _, classID, subclassID = pcall(C_Item.GetItemInfo, link)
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
        reqLevel = reqLevel or 0, quality = quality, stats = stats }
end

-- Can this class wear or wield it (now, or at `level`)?
function Gear.CanUse(info, rec, level)
    if not info then return false end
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
        for _, sub in ipairs(S.weapons[class] or {}) do
            if sub == info.subclassID then return true end
        end
        return false, "type"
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
    local bestSlot, bestOld
    if info.equipLoc == "INVTYPE_2HWEAPON" then
        local main, off = Worn(16), Worn(17)
        bestSlot, bestOld = 16, Gear.Score(main, rec) + Gear.Score(off, rec)
    else
        for _, slot in ipairs(slots) do
            local old = Gear.Score(Worn(slot), rec)
            if not bestOld or old < bestOld then bestSlot, bestOld = slot, old end
        end
        -- a one-hander against a two-hander you hold: compare with half of it
        if bestSlot == 16 or bestSlot == 17 then
            local main = Worn(16)
            if main and main.equipLoc == "INVTYPE_2HWEAPON" then bestOld = Gear.Score(main, rec) * (bestSlot == 16 and 0.6 or 0.4) end
        end
    end
    bestOld = bestOld or 0
    local pct
    if bestOld <= 0 then pct = score > 0 and 1 or 0 else pct = (score - bestOld) / bestOld end
    return pct, bestSlot, score, bestOld, info
end

function Gear.UpgradeText(pct)
    if not pct then return nil end
    if pct >= 1 then return "big upgrade (empty slot)" end
    return string.format("%+d%%", math.floor(pct * 100 + 0.5))
end

---------------------------------------------------------------------------
-- Wanted items: upgrades the Auction House scans have seen
---------------------------------------------------------------------------
Gear.WANT_PCT = 0.08 -- at least this much better to pop up

local function WantedList(rec)
    rec.wanted = rec.wanted or {}
    return rec.wanted
end

function Gear.Wanted(rec)
    rec = rec or ns.Character.GetCurrent()
    if not rec then return {} end
    local list = {}
    for id, w in pairs(WantedList(rec)) do
        local pct = Gear.Upgrade(id, rec)
        if pct and pct >= Gear.WANT_PCT then
            w.pct = pct
            list[#list + 1] = w
        else
            if pct then rec.wanted[id] = nil end -- no longer an upgrade
        end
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
                local pct = Gear.Upgrade(info, rec, level + 2)
                if pct and pct >= Gear.WANT_PCT then
                    local market, lowest = ns.Prices.GetAuction(id)
                    local w = WantedList(rec)[id] or {}
                    w.id, w.name, w.link, w.price, w.seen, w.pct = id, info.name, info.link, lowest or market, time(), pct
                    w.slot = Gear.slotNames[select(2, Gear.Upgrade(info, rec, level + 2)) or 0]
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
            if #found > 0 then Gear.ShowFound(found) end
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
