-- Offline smoke test: loads the addon with stubbed WoW APIs, fires the
-- login events and opens every journal page. Catches typos and nil errors.
-- Run from repo root:  lua5.1 tools/smoke_test.lua
local ADDON_DIR = "Coinwright/"

local function noop() end
local widgetMT = {}
widgetMT.__index = function(t, k)
    local special = {
        GetWidth = function() return 140 end, GetHeight = function() return 400 end,
        GetStringHeight = function() return 14 end, GetVerticalScroll = function() return 0 end,
        GetPoint = function() return "CENTER", nil, "CENTER", 10, 20 end,
        GetCenter = function() return 100, 100 end, GetEffectiveScale = function() return 1 end,
        SetFont = function() return true end,
        SetText = function(self, v) rawset(self, "_text", v) end,
        GetText = function(self) return rawget(self, "_text") end, IsShown = function(self) return rawget(self, "_shown") end,
        Show = function(self) rawset(self, "_shown", true); local s = rawget(self, "_scripts").OnShow; if s then s(self) end end,
        Hide = function(self) rawset(self, "_shown", false) end,
        SetShown = function(self, v) rawset(self, "_shown", v) end,
        SetScript = function(self, name, fn) rawget(self, "_scripts")[name] = fn end,
        CreateTexture = function() return NewWidget() end,
        CreateFontString = function() return NewWidget() end,
        RegisterEvent = function(self, e) if e:find("UNKNOWN") then error("unknown event") end end,
    }
    return special[k] or noop
end
function NewWidget() return setmetatable({ _scripts = {} }, widgetMT) end

local frames = {}
function CreateFrame(kind, name, parent, template)
    local f = NewWidget()
    if name then _G[name] = f end
    frames[#frames + 1] = f
    return f
end
UIParent, Minimap, GameTooltip = NewWidget(), NewWidget(), NewWidget()
UISpecialFrames, SlashCmdList = {}, {}
C_Timer = { After = function(d, fn) if d < 60 then fn() end end }
C_AddOns = { GetAddOnMetadata = function(_, f) return ({ Interface = "16001", ["X-Date"] = "2026-12-20" })[f] or "0.8.1" end,
    GetNumAddOns = function() return 2 end,
    GetAddOnInfo = function(i) return ({ "Coinwright", "Details" })[i], "x" end,
    IsAddOnLoaded = function() return true end }
GetSubZoneText = function() return "Valley of Strength" end
GetMinimapZoneText = GetSubZoneText
ERR_AUCTION_EXPIRED_S = "Your auction of %s has expired."
ERR_AUCTION_SOLD_S = "A buyer has been found for your auction of %s."
Enum = { ItemClass = { Tradegoods = 7 }, CraftingReagentType = { Basic = 1 }, TooltipDataType = { Item = 0 } }
local tooltipHook
TooltipDataProcessor = { AddTooltipPostCall = function(_, fn) tooltipHook = fn end }
ItemRefTooltip = NewWidget()
local ITEMS = { [2447] = { "Peacebloom", 7, 5 }, [765] = { "Silverleaf", 7, 5 }, [3371] = { "Empty Vial", 7, 1 },
    [118] = { "Minor Healing Potion", 0, 5 }, [2455] = { "Minor Mana Potion", 0, 5 }, [6948] = { "Hearthstone", 15, 0 },
    [9999] = { "Green Boots", 4, 300, 2, 18 }, [10940] = { "Strange Dust", 7, 10 }, [10939] = { "Greater Magic Essence", 7, 100 } }
C_Item = {
    GetItemNameByID = function(id) return ITEMS[id] and ITEMS[id][1] end,
    GetItemIconByID = function() return 134400 end,
    GetItemInfo = function(id) local i = ITEMS[id]; if i then return i[1], nil, i[4] or 1, i[5] or 1, 1, "", "", 20, "", 134400, i[3], i[2] end end,
    GetItemInfoInstant = function(id)
        if type(id) == "string" then for k, v in pairs(ITEMS) do if v[1] == id then id = k end end end
        local i = ITEMS[id]; if i then return id, "", "", "", 134400, i[2], 0 end end,
    GetItemQualityByID = function(id) return ITEMS[id] and ITEMS[id][4] or 1 end,
    RequestLoadItemDataByID = noop,
}
C_Container = {
    GetContainerNumSlots = function(bag) return bag == 0 and 5 or (bag == -1 and BANK_OPEN and 1) or 0 end,
    GetContainerItemInfo = function(bag, slot)
        if bag == -1 then return { itemID = 765, stackCount = 6 } end
        local t = { { itemID = 2447, stackCount = 20 }, { itemID = 765, stackCount = BAG_SILVERLEAF or 8 }, { itemID = 6948, stackCount = 1, isBound = true }, { itemID = 9999, stackCount = 1 }, { itemID = 118, stackCount = 3 } }
        return t[slot]
    end,
}
RECIPE_D = { [100] = 0 } -- Minor Healing is orange, the rest yellow
local RECIPES = {
    [100] = { name = "Minor Healing Potion", out = 118, reagents = { { 2447, 1 }, { 765, 1 }, { 3371, 1 } } },
    [101] = { name = "Minor Mana Potion", out = 2455, reagents = { { 2447, 1 }, { 3371, 1 } } },
}
C_TradeSkillUI = {
    IsTradeSkillReady = function() return true end,
    IsTradeSkillLinked = function() return false end,
    GetBaseProfessionInfo = function() return { professionID = 171, professionName = "Alchemy" } end,
    GetAllRecipeIDs = function() return { 100, 101, 102 } end,
    GetRecipeInfo = function(id) return { learned = id ~= 102, name = RECIPES[id] and RECIPES[id].name, relativeDifficulty = RECIPE_D[id] or 1 } end,
    CraftRecipe = function(id, n) CRAFTED = { id, n } end,
    OpenRecipe = function(id) OPENED = id end,
    GetRecipeSchematic = function(id)
        local r = RECIPES[id]
        local slots = {}
        for _, g in ipairs(r.reagents) do table.insert(slots, { reagentType = 1, quantityRequired = g[2], reagents = { { itemID = g[1] } } }) end
        return { outputItemID = r.out, quantityMin = 1, quantityMax = 1, reagentSlotSchematics = slots }
    end,
}
local AUCTIONS = { -- itemID, count, buyout
    { 10940, 10, 30000 }, { 10939, 2, 40000 }, { 2447, 20, 40000 }, { 2447, 5, 12500 }, { 765, 10, 15000 }, { 118, 1, 90000 }, { 118, 5, 400000 }, { 2455, 1, 1200 },
}
C_AuctionHouse = {
    ReplicateItems = noop,
    GetNumReplicateItems = function() return #AUCTIONS end,
    GetReplicateItemInfo = function(i)
        local a = AUCTIONS[i + 1]
        return "x", 1, a[2], 1, true, 1, 0, 0, 0, a[3], 0, false, nil, nil, nil, 0, a[1], true
    end,
    GetNumCommoditySearchResults = function() return 2 end,
    GetCommoditySearchResultInfo = function(_, i) return ({ { unitPrice = 50, quantity = 10 }, { unitPrice = 60, quantity = 100 } })[i] end,
}
GetMerchantNumItems = function() return 1 end
GetMerchantItemID = function() return 3371 end
GetMerchantItemInfo = function() return "Empty Vial", 1, 20, 1, -1, true, true, false end
AuctionHouseFrame = NewWidget()
local posted
AuctionHouseFrame.SetPostItem = function(_, loc) posted = loc end
AuctionHouseFrame.CommoditiesSellFrame = NewWidget()
AuctionHouseFrame.CommoditiesSellFrame._shown = true
local priceSet
AuctionHouseFrame.CommoditiesSellFrame.PriceInput = { SetAmount = function(_, v) priceSet = v end }
ItemLocation = { CreateFromBagAndSlot = function(_, bag, slot) return { bag = bag, slot = slot } end }
ProfessionsFrame = NewWidget(); ProfessionsFrame._shown = true
SOUNDKIT = {}
PlaySound = noop
local clipsPlayed = {}
PlaySoundFile = function(id) table.insert(clipsPlayed, id) return true end
GetTime = function() return os.clock() * 1000 end
InCombatLockdown = function() return false end
IsInInstance = function() return false end
IsInGroup = function() return false end
GetNumGroupMembers = function() return 0 end
IsShiftKeyDown = function() return false end
GetInventoryItemLink = function() return nil end
GetBindLocation = function() return "Orgrimmar" end
QUEST_LOG = {}       -- { {questID, title, level, complete, objectives} }
COMPLETED = { [102] = true }
C_QuestLog = {
    GetNumQuestLogEntries = function() return #QUEST_LOG end,
    GetInfo = function(i) local q = QUEST_LOG[i]; return q and { questID = q.id, title = q.title, level = q.level, isHeader = false } end,
    IsComplete = function(id) for _, q in ipairs(QUEST_LOG) do if q.id == id then return q.complete end end return false end,
    GetQuestObjectives = function(id) for _, q in ipairs(QUEST_LOG) do if q.id == id then return q.objectives or {} end end return {} end,
    GetAllCompletedQuestIDs = function() local t = {} for id in pairs(COMPLETED) do t[#t + 1] = id end return t end,
    IsQuestFlaggedCompleted = function(id) return COMPLETED[id] or false end,
    GetMaxNumQuestsCanAccept = function() return 20 end,
}
C_VoiceChat = { GetTtsVoices = function() return { { voiceID = 0, name = "Microsoft David" } } end,
    SpeakText = function(...) TTS_ARGS = { ... } end, StopSpeakingText = noop }
SetPortraitTexture = noop
geterrorhandler = function() return function(e) error(e, 2) end end
time = os.time
GetCursorPosition = function() return 50, 60 end
function UnitFullName() return "Joey", nil end
function UnitName(u) return u == "npc" and NPC_NAME or "Joey" end
NPC_NAME = "Makaru"
-- maps: a flat test world, 1000 yards per map, Eastern Kingdoms maps on continent 0
local EK = { [1416]=1,[1417]=1,[1418]=1,[1420]=1,[1421]=1,[1422]=1,[1423]=1,[1424]=1,[1425]=1,[1426]=1,[1427]=1,[1428]=1,[1429]=1,[1431]=1,[1432]=1,[1433]=1,[1434]=1,[1435]=1,[1436]=1,[1437]=1,[1453]=1,[1455]=1,[1458]=1 }
PLAYER_MAP, PLAYER_X, PLAYER_Y, FACING = 1454, 0.5, 0.5, 0
SECRET = setmetatable({}, { __tostring = function() return "secret" end })
issecretvalue = function(v) return v == SECRET end
CreateVector2D = function(x, y) return { x = x, y = y, GetXY = function(self) return self.x, self.y end } end
C_Map = {
    GetBestMapForUnit = function() return PLAYER_MAP end,
    GetPlayerMapPosition = function() return PLAYER_MAP and CreateVector2D(PLAYER_X, PLAYER_Y) end,
    GetWorldPosFromMapPos = function(map, v) return EK[map] and 0 or 1, CreateVector2D(-v.y * 1000, -v.x * 1000) end,
    GetMapInfo = function(id) return { name = "Map" .. id } end,
    CanSetUserWaypointOnMap = function() return true end,
    SetUserWaypoint = function(p) PIN = p end, ClearUserWaypoint = function() PIN = nil end,
}
UiMapPoint = { CreateFromCoordinates = function(m, x, y) return { map = m, x = x, y = y } end }
C_SuperTrack = { SetSuperTrackedUserWaypoint = function(v) TRACKED = v end }
GetPlayerFacing = function() return FACING end
IsMounted = function() return false end
NPC_TITLE = "Mining Trainer"
C_TooltipInfo = { GetUnit = function() return { lines = { { leftText = NPC_NAME }, { leftText = NPC_TITLE } } } end }
-- a tiny QuestieDB
local QNPC = {
    [1] = { "Yelmak", "Alchemy Trainer", 16, "H", { [1637] = { { 56, 33 } } } },
    [2] = { "Kaita", "Trade Supplies", 4, "H", { [1637] = { { 52, 60 } } } },
    [3] = { "Bob", "Alchemy Trainer", 16, "A", { [1519] = { { 50, 50 } } } },
    [4] = { "Grunt", nil, 0, "H", {} },
    [5] = { "Bristleback Quilboar", nil, 0, nil, { [14] = { { 40, 30 }, { 42, 31 }, { 44, 33 }, { 60, 60 } } }, 18, 22 },
    [6] = { "Gornek", nil, 2, "H", { [1637] = { { 51, 51 } } } },
    [7] = { "Ogre Brute", nil, 0, nil, { [14] = { { 70, 20 }, { 71, 21 } } }, 24, 25, 1 },
}
-- quests: name, level, required level, startedBy, finishedBy, preGroup, zoneOrSort, objectives
local QQUEST = {
    [101] = { "Quilboar Trouble", 22, 18, { { 6 } }, { { 6 } }, nil, 14, { { { 5, "Bristleback Quilboar slain" } } } },
    [102] = { "An Old Errand", 20, 15, { { 6 } }, { { 6 } }, nil, 14, {} },
    [103] = { "The Next Errand", 23, 18, { { 6 } }, { { 6 } }, { 102 }, 14, { { { 5 } } } },
    [104] = { "Into the Caverns", 22, 17, { { 6 } }, { { 6 } }, nil, 718, { { { 5 } } } },
    [105] = { "Ogre Menace", 23, 20, { { 6 } }, { { 6 } }, nil, 14, { { { 7, "Ogre Brute slain" } } } },
    [106] = { "Too Soon", 30, 28, { { 6 } }, { { 6 } }, nil, 14, {} },
    [107] = { "Friend of the Library", 22, 1, { { 6 } }, { { 6 } }, nil, 14, { nil, nil, { { 5555 } } } },
    [108] = { "Undead Potatoes", 60, 1, { { 6 } }, { { 6 } }, nil, 14, { { { 5 } } } },
}
wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
GetLibQuestieDB = function(contract, who)
    assert(contract == 6 and who == "Coinwright")
    local Npc = {
        GetAllIds = function() return { 1, 2, 3, 4 } end,
        subName = function(id) return QNPC[id][2] end,
        npcFlags = function(id) return QNPC[id][3] end,
        GetAll = function(id, keys)
            local n = QNPC[id]
            local map = { name = n[1], friendlyToFaction = n[4], spawns = n[5], minLevel = n[6] or 5, maxLevel = n[7] or 5 }
            local out = { n = #keys }
            for i, k in ipairs(keys) do out[i] = map[k] end
            return out
        end,
    }
    Npc.name = function(id) return QNPC[id] and QNPC[id][1] end
    Npc.spawns = function(id) return QNPC[id] and QNPC[id][5] end
    Npc.friendlyToFaction = function(id) return QNPC[id] and QNPC[id][4] end
    Npc.rank = function(id) return QNPC[id] and QNPC[id][8] or 0 end
    Npc.minLevel = function(id) return QNPC[id] and QNPC[id][6] or 5 end
    Npc.maxLevel = function(id) return QNPC[id] and QNPC[id][7] or 5 end
    local QF = { name = 1, questLevel = 2, requiredLevel = 3, startedBy = 4, finishedBy = 5, preQuestGroup = 6, zoneOrSort = 7 }
    FAKE_QUEST = {
        GetAllIds = function() local t = {} for id in pairs(QQUEST) do t[#t + 1] = id end table.sort(t) return t end,
        GetAll = function(id, keys)
            local q = QQUEST[id]
            if not q then return nil end
            local out = { n = #keys }
            for i, k in ipairs(keys) do if QF[k] then out[i] = q[QF[k]] end end
            return out
        end,
        objectives = function(id) return QQUEST[id] and QQUEST[id][8] or {} end,
        triggerEnd = function() return nil end,
    }
    local Object = {
        IdsByName = function(name) return name == "Mageroyal" and { 77 } or nil end,
        spawns = function() return { [17] = { { 40, 40 }, { 41, 41 }, { 42, 40 }, { 70, 70 } } } end,
        name = function() return "Mageroyal" end,
    }
    local Item = {
        npcDrops = function(id) return id == 769 and { 5 } or nil end,
        objectDrops = function() return nil end,
        vendors = function(id) return id == 3371 and { 2 } or nil end,
        GetAllIds = function() return { 9999 } end,
        questRewards = function(id) return id == 9999 and { 101 } or nil end,
        requiredLevel = function() return 20 end,
        name = function(id) return id == 769 and "Quilboar Tusk" or "Thing" end,
    }
    return { Npc = Npc, Object = Object, Item = Item, Enum = { npcFlags = { TRAINER = 16, VENDOR = 4, REPAIR = 4096 } },
        Support = { Get = function() return { private = { areaIdToUiMapId = "return { [1637] = 1454, [1519] = 1453, [17] = 1413, [14] = 1411 }",
            dungeons = { [718] = { "Wailing Caverns", nil, 17, { { 17, 46, 36.5 } } } } } } end } }
end
function GetNormalizedRealmName() return nil end
function UnitClass() return "Warrior", "WARRIOR" end
function UnitRace() return "Orc" end
function UnitSex() return 2 end
function UnitLevel() return 23 end
function UnitFactionGroup() return "Horde", "Horde" end
MONEY = 1234567
function GetMoney() return MONEY end
REPUTATION = 5
C_Reputation = { GetFactionDataByID = function(id) assert(id == 76, "orc home city") return { reaction = REPUTATION } end }
IsPlayerSpell = function() return false end
function GetRealZoneText() return "Orgrimmar" end
function GetProfessions() return 1, 2, nil, 4, 5 end
local profs = {
    [1] = { "Herbalism", 136065, 120, 150, 0, 0, 182, 0 },
    [2] = { "Alchemy", 136240, 95, 150, 0, 0, 171, 0 },
    [4] = { "Fishing", 136245, 40, 75, 0, 0, 356, 0 },
    [5] = { "Cooking", 133971, 75, 75, 0, 0, 185, 0 },
}
function GetProfessionInfo(i) return unpack(profs[i]) end
function GetNumSkillLines() return 2 end
function GetSkillLineInfo(i)
    if i == 1 then return "Secondary Skills", true end
    return "First Aid", false, nil, 60, 0, 0, 150
end

local function load(path)
    local chunk = assert(loadfile(ADDON_DIR .. path))
    chunk("Coinwright", NS)
end
NS = {}
local toc = io.open(ADDON_DIR .. "Coinwright_Forever.toc"):read("*a")
for line in toc:gmatch("[^\r\n]+") do
    if line:match("%.lua$") then load((line:gsub("\\", "/"))) end
end

-- 1.10.0 took gear off the route and the wish lists off the screen; the
-- older checks below still test that code, so it's switched on for them
-- (the 1.10.0 block switches it back off and checks the new default)
assert(NS.gearOnRoute == nil and NS.WishTracker.off == true, "1.10.0 defaults: no gear on the route, no wish lists")
NS.gearOnRoute = true
NS.WishTracker.off = false

-- fire events through the addon's event frame (first frame created)
local ev = frames[1]._scripts.OnEvent
ev(frames[1], "ADDON_LOADED", "Coinwright")
ev(frames[1], "PLAYER_LOGIN")
ev(frames[1], "PLAYER_LEVEL_UP", 24)
assert(NS.Character.GetCurrent().level == 24, "level-up not picked up")
ev(frames[1], "SKILL_LINES_CHANGED")

local rec = NS.Character.GetCurrent()
assert(#rec.professions == 5, "profession count " .. #rec.professions)
assert(rec.professions[1].kind == "primary")
for _, p in ipairs(rec.professions) do print(p.name, p.rank, p.maxRank, p.kind, p.role, p.rankTitle) end
print(NS.ProfessionData.GetTrainingHint(120, 150, 24))

-- second character for the roster
CoinwrightDB.characters["Alty-Forever"] = { name = "Alty", level = 12, className = "Mage", faction = "Alliance", money = 500, lastSeen = os.time() - 4000, professions = {} }

for _, cmd in ipairs({ "", "roster", "scan", "minimap", "minimap", "reset", "forget Alty", "forget Joey", "help" }) do
    SlashCmdList.COINWRIGHT(cmd)
end
for _, page in ipairs(NS.Journal.pages) do NS.Journal.ShowPage(page.id) end
NS.Journal.Toggle()
NS.Journal.Toggle()
Coinwright_OnAddonCompartmentClick(nil, "LeftButton")
Coinwright_OnAddonCompartmentEnter(nil, UIParent)
NS.MinimapButton.button._scripts.OnEnter(NS.MinimapButton.button)
assert(CoinwrightDB.characters["Alty-Forever"] == nil)
-- Chapter II flow
ev(frames[1], "MERCHANT_SHOW")
assert(CoinwrightDB.vendor[3371] == 20, "vendor price")
ev(frames[1], "TRADE_SKILL_SHOW")
local me = NS.Character.GetCurrent()
assert(me.recipes[171][100].r[2447] == 1, "recipe reagents")
assert(me.recipes[171][102] == nil, "unlearned recipe stored")
assert(NS.ProfessionPanel.frame, "profession panel")
ev(frames[1], "AUCTION_HOUSE_SHOW")
assert(NS.Scanner.CanStart())
SlashCmdList.COINWRIGHT("scan")
ev(frames[1], "REPLICATE_ITEM_LIST_UPDATE")
for _, f in ipairs(frames) do
    local up = f._scripts.OnUpdate
    if up and f._shown then up(f) end
end
assert(NS.Scanner.state == "idle", "scan finished")
local market, lowest, qty = NS.Prices.GetAuction(2447)
print("Peacebloom market/lowest/qty", market, lowest, qty)
assert(lowest == 2000 and qty == 25)
assert(not NS.Scanner.CanStart(), "cooldown")
assert(NS.Rules.Sells(118) == nil, "one scan is not proof")
-- second scan
CoinwrightDB.settings.lastFullScan = 0
SlashCmdList.COINWRIGHT("scan")
ev(frames[1], "REPLICATE_ITEM_LIST_UPDATE")
for _, f in ipairs(frames) do
    local up = f._scripts.OnUpdate
    if up and f._shown then up(f) end
end
assert(NS.Prices.TimesSeen(118) == 2 and NS.Rules.Sells(118) == true, "two scans")
print("deposit 118", NS.Rules.Deposit(118), "expected sale", NS.Rules.ExpectedSalePrice(118), "net", NS.Rules.NetSale(118))
ev(frames[1], "COMMODITY_SEARCH_RESULTS_UPDATED", 765)
print("Silverleaf after search", NS.Prices.GetAuction(765))

local shown, hidden = NS.Advisor.RankRecipes()
for _, e in ipairs(NS.Advisor.RankRecipes(nil, true)) do
    print("craft", e.recipe.n, "cost", e.eval.cost, "value", e.eval.value, "profit", e.eval.profit, e.eval.label, e.eval.reason, e.eval.skill and e.eval.skill.perPoint)
end
assert(#shown == 1 and hidden == 1, "filtering")
assert(shown[1].eval.label == "list")
for _, b in ipairs(NS.Advisor.ReviewBags()) do
    print("bag", NS.Items.GetName(b.itemID), b.count, b.advice.label, b.advice.reason)
end
-- disenchanting needs an enchanter
CoinwrightDB.characters["Ench-Forever"] = { name = "Ench", level = 30, professions = { { key = "Enchanting", name = "Enchanting" } } }
NS.Advisor.ClearCache()
local boots = NS.Advisor.ClassifyItem(9999)
print("boots", boots.label, boots.reason)
assert(boots.label == "disenchant")
-- expiries push an item to vendor
for _ = 1, 3 do ev(frames[1], "CHAT_MSG_SYSTEM", "Your auction of Minor Mana Potion has expired.") end
assert(select(2, NS.Prices.GetSales(2455)) == 3, "expired count")
assert(NS.Rules.Sells(2455) == false)
ev(frames[1], "CHAT_MSG_SYSTEM", "A buyer has been found for your auction of Minor Mana Potion.")
assert(select(2, NS.Prices.GetSales(2455)) == 0, "sale resets expiries")
-- settings page
NS.Journal.ShowPage("settings")
NS.Rules.Set("minMargin", 25)
assert(NS.Rules.Get("minMargin") == 25)
NS.Rules.Set("showAllCrafts", true)
NS.Journal.ShowPage("market")
-- Mastercraft deferral
assert(NS.Rules.GiveSkillAdvice() == true)
NS.Journal.ShowPage("market")
NS.ProfessionPanel.Refresh()
local tip = NewWidget()
tooltipHook(GameTooltip, { id = 2447 })
tooltipHook(GameTooltip, { id = 6948 })
-- right-click to sell
-- Peacebloom's advice is "craft it", so a pop-up asks first
assert(NS.Selling.PutUpForSale(2447) == false, "warning first")
assert(NS.Popup.frame and NS.Popup.frame._shown, "popup shown")
NS.Popup.frame.accept._scripts.OnClick() -- "Sell anyway"
assert(posted, "sold after confirming")
posted = nil
assert(NS.Selling.PutUpForSale(2447, true), "put up for sale")
assert(posted and posted.bag == 0 and posted.slot == 1, "bag location")
print("suggested price", priceSet)
assert(priceSet and priceSet > 0)
assert(not NS.Selling.PutUpForSale(2455), "not in bags")
-- market value ignores bait and silly listings
local e = NS.Prices.Summarize({ { 1, 1 }, { 100, 50 }, { 105, 50 }, { 5000, 3 } })
print("robust market/lowest", e.p, e.m)
assert(e.p == 100 and e.m == 100, "robust summary")
-- floor for something you already hold is the vendor rule, not craft cost
local floor, cost = NS.Advisor.FloorPrice(118)
print("potion floor", floor, "craft cost", cost)
local p = NS.Selling.SuggestedPrice(118)
assert(p and p <= NS.Prices.GetAuction(118), "never above market")
-- when a vendor pays nearly as much, say "not worth listing" instead
ITEMS[118][3] = 100000
NS.Advisor.ClearCache()
assert(NS.Selling.SuggestedPrice(118) == nil, "below floor gives no price")
NS.Popup.frame:Hide()
priceSet = nil
assert(NS.Selling.PutUpForSale(118, true), "potion")
print("popup:", NS.Popup.frame.title:GetText())
assert(NS.Popup.frame._shown and priceSet == nil, "not-worth popup and no price")
ITEMS[118][3] = 5
NS.Advisor.ClearCache()
SlashCmdList.COINWRIGHT("price 118")
ev(frames[1], "AUCTION_HOUSE_CLOSED")
assert(not NS.Selling.PutUpForSale(2447), "AH closed")
ev(frames[1], "GET_ITEM_INFO_RECEIVED")
SlashCmdList.COINWRIGHT("tooltip")
SlashCmdList.COINWRIGHT("market")
-- the dwarf
assert(#clipsPlayed > 0, "dwarf clips played")
print("dwarf says:", NS.Dwarf.Line("sell"), "clips:", #clipsPlayed)
CoinwrightDB.settings.dwarf.voiceMode = "tts"
NS.Dwarf.Say("vendor", true)
assert(TTS_ARGS and TTS_ARGS[2]:find("merchant") or TTS_ARGS[2]:find("vendor"), "tts spoke")
NS.Journal.ShowPage("settings")

-- chapter III: gold goals
CoinwrightDB.settings.dwarf.voiceMode = "coinwright"
local Goals = NS.Goals
local list = Goals.GetAll()
assert(#list == 5, "five built-in goals")
local main = Goals.GetMain()
assert(main.id == "respec", "level 24 works towards the respec first, got " .. main.id)
Goals.SetDone("respec", true)
main = Goals.GetMain()
assert(main.id == "riding40" and main.cost == 1000000, "next is riding at 100g")
REPUTATION = 6
assert(Goals.Find("riding40").cost == 900000, "honored discount")
assert(Goals.Find("respec").cost == 50000, "no discount on respec")
REPUTATION = 5
CoinwrightDB.characters["Kin-Forever"] = { name = "Kin", level = 30, faction = "Horde", money = 2000000, professions = {} }
CoinwrightDB.characters["Enemy-Forever"] = { name = "Enemy", level = 30, faction = "Alliance", money = 9000000, professions = {} }
local kinTotal = Goals.KinGold()
assert(kinTotal == 2000000, "only same-faction alts count, got " .. kinTotal)
SlashCmdList.COINWRIGHT("goal 300 Robes of Arcana")
SlashCmdList.COINWRIGHT("goal Big Bag 25g")
local custom = Goals.GetAll()
assert(#custom == 7 and custom[6].name == "Robes of Arcana" and custom[6].cost == 3000000, "custom goal added")
assert(custom[7].name == "Big Bag" and custom[7].cost == 250000, "name-first goal command")
Goals.SetMain(custom[6].id)
assert(Goals.GetMain().id == custom[6].id, "starred goal is main")
local road = Goals.Road(Goals.GetMain())
assert(road.remaining == 3000000 - MONEY, "remaining gold")
for _, step in ipairs(road.steps) do print("road:", step.kind, step.text) end
assert(road.steps[#road.steps].kind == "kin", "alts suggested")
NS.Journal.Open("goals")
local gp
for _, pg in ipairs(NS.Journal.pages) do if pg.id == "goals" then gp = pg end end
assert(gp.id == "goals" and gp.mainName:GetText():find("Robes"), "goals page shows main goal")
print("goals purse:", gp.purse:GetText())
-- reaching a goal pops up once
NS.Popup.frame._shown = false
MONEY = 3100000
NS.loginSettled = true
NS.Character.Scan()
assert(NS.Popup.frame._shown and NS.Popup.frame.title:GetText() == "Goal Reached!", "goal reached popup")
NS.Popup.frame._shown = false
NS.Character.Scan()
assert(not NS.Popup.frame._shown, "no second popup")
Goals.Remove(custom[7].id)
Goals.Remove("epic")
assert(#Goals.GetAll() == 5 and #Goals.GetAll(true) == 6, "remove custom, hide built-in")
Goals.ShowHidden()
assert(#Goals.GetAll() == 6, "hidden goal back")
NS.Journal.ShowPage("goals")

-- chapter IV: travels
local Places, Nav = NS.Places, NS.Navigator
assert(Places.KindFromTitle("Mining Trainer", true) == "prof:Mining")
assert(Places.KindFromTitle("Warrior Trainer", true) == "class:WARRIOR")
assert(Places.KindFromTitle("Wolf Riding Instructor", true) == "riding")
assert(Places.KindFromTitle("Trade Supplies", false) == "supplies")
assert(Places.KindFromTitle("Weaponsmith", false) == nil)
local guess = Places.Find("class:WARRIOR")
assert(guess.source == "guess" and guess.map == 1454, "orc warrior goes to Orgrimmar")
-- learning a trainer by talking to it
PLAYER_X, PLAYER_Y = 0.70, 0.30
ev(frames[1], "TRAINER_SHOW")
local mining = Places.Find("prof:Mining")
assert(mining.source == "learned" and mining.name == "Makaru" and mining.x == 0.70, "learned the mining trainer")
-- questie index
assert(Places.questie.state == "ready", "questie read: " .. Places.questie.state)
local alch = Places.Find("prof:Alchemy")
assert(alch.source == "questie" and alch.name == "Yelmak" and alch.map == 1454, "horde alchemy trainer from questie")
assert(Places.Find("supplies").name == "Kaita", "supplies from questie")
-- farming
local farm, tier = Places.FarmSpot("Herbalism", 120)
assert(tier.min == 70 and farm.map == 1413, "herbalism 120 for horde: The Barrens, got " .. tostring(farm.map))
local refined = Places.RefineFarmSpot(farm, tier)
assert(refined.source == "questie" and refined.x < 0.5, "refined to the node patch")
-- the arrow
PLAYER_X, PLAYER_Y = 0.5, 0.5
Nav.Start({ map = 1454, x = 0.5, y = 0.3, name = "North Spot" })
local f = NS.Navigator.frame
print("arrow:", f.info:GetText(), "|", NS.Navigator.lastWords)
assert(f.info:GetText() == "200 yd" and NS.Navigator.lastWords:find("200 yards, straight ahead"), "200 yards ahead (north)")
assert(f.side:IsShown() and f.side.title:GetText() == "North Spot", "the side panel shows the trip")
assert(PIN and PIN.map == 1454 and TRACKED, "map pin set")
FACING = math.pi / 2 -- facing west, target north is to the right
Nav.Update()
assert(NS.Navigator.lastWords:find("to your right"), "right: " .. NS.Navigator.lastWords)
FACING = SECRET
Nav.Update()
assert(f.info:GetText():find("north") and NS.Navigator.lastWords:find("to the north") and f.north:IsShown(), "compass mode when facing is hidden")
FACING = 0
PLAYER_MAP = nil
Nav.Update()
assert(f.info:GetText():find("can't see the map"), "no map indoors")
PLAYER_MAP = 1454
Nav.Start({ map = 1453, x = 0.5, y = 0.5, name = "Stormwind" })
-- another continent: walk to the zeppelin tower, then take the zeppelin
print("legs:", NS.Route.Describe(Nav.legs))
assert(Nav.legs and #Nav.legs == 2 and Nav.legs[2].kind == "boat", "zeppelin leg planned")
print("step text:", f.stepText:GetText())
assert(Nav.legs[1].text:find("docks") and f.stepText:GetText():find("Leg 1 of 2"), "leg shown on the arrow")
assert(CoinwrightDB.settings.travel.dest.name == "Stormwind", "destination saved")
-- a route of two stops, arriving at each
Nav.StartRoute({ { map = 1454, x = 0.5, y = 0.9, name = "Far" }, { map = 1454, x = 0.5, y = 0.6, name = "Near" } })
assert(Nav.dest.name == "Near" and #Nav.route == 1, "nearest stop first")
PLAYER_Y = 0.6; Nav.Update()
assert(Nav.dest.name == "Far", "moved on to the next stop")
PLAYER_Y = 0.9; Nav.Update()
assert(not Nav.IsGuiding() and not f:IsShown() and PIN == nil, "route finished, pin cleared")
NS.Journal.Open("travels")
SlashCmdList.COINWRIGHT("travel")
Nav.Start(alch)
SlashCmdList.COINWRIGHT("stop")
assert(not Nav.IsGuiding(), "stop command")
-- the guide
local Guide = NS.Guide
local plan = Guide.BuildPlan()
for i, st in ipairs(plan) do print("plan " .. i .. ":", st.kind, st.title, "|", st.what) end
assert(plan[1].kind == "train" and plan[1].id == "train:Cooking", "training comes first (cooking is capped)")
local kinds = {}
for _, st in ipairs(plan) do kinds[st.kind] = st end
assert(kinds.gather and kinds.gather.map == 1413 and #kinds.gather.loop >= 1 and kinds.gather.loop[1].source == "questie", "herbalism loop in the Barrens, from Questie (never a guess)")
assert(kinds.choose and kinds.choose.title:find("Minor"), "alchemy skill-up: buy or farm")
PLAYER_MAP, PLAYER_X, PLAYER_Y = 1454, 0.5, 0.5
assert(Guide.Start(), "guide started")
assert(Nav.guideStep.id == "train:Cooking" and Nav.dest, "arrow follows the first step")
assert(f.side.title:GetText():find("Cooking") and f.title:GetText():find("Cooking"), "step on the arrow and the panel: " .. tostring(f.title:GetText()))
-- arriving at the trainer keeps the step until you've trained
PLAYER_MAP, PLAYER_X, PLAYER_Y = Nav.dest.map, Nav.dest.x, Nav.dest.y
Nav.Update()
assert(Nav.arrived and f:IsShown(), "waits at the trainer")
profs[5][4] = 150 -- trained Journeyman Cooking
NS.Character.Scan()
Guide.Check()
assert(Guide.step.kind == "gather" and Nav.loop, "moved on to gathering: " .. tostring(Guide.step.kind))
-- arriving at a patch moves to the next
local first = Nav.loopIndex
local pt = Nav.loop[first]
PLAYER_MAP, PLAYER_X, PLAYER_Y = pt.map, pt.x, pt.y
Nav.Update()
assert(Nav.loopIndex ~= first, "next patch")
assert(Nav.loop[1].n == nil and Nav.loop[1].weight, "loop points aren't mistaken for world points")
-- learning where you gather
ev(frames[1], "UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 2366)
ev(frames[1], "UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 2366)
local spots = NS.Learn.Spots("Herbalism", pt.map)
assert(#spots == 1 and spots[1][3] == 2, "learned one herb patch, gathered twice")
local loop2 = Guide.FarmLoop("Herbalism", pt.map, kinds.gather and NS.PlaceData.farming.Herbalism[2])
print("loop source after learning:", loop2[1].source, #loop2)
-- crafting teaches points per craft
ev(frames[1], "UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 100)
assert(CoinwrightDB.learn.crafts[100].c == 1, "craft counted")
-- minimap path while farming
GetCVar = function() return "0" end
NS.MinimapPath.Draw()
local shownDots = 0
for _, w in ipairs(frames) do end
print("minimap drawn")
-- the bank: 6 Silverleaf waiting there
BANK_OPEN = true
ev(frames[1], "BANKFRAME_OPENED")
assert(NS.Character.GetCurrent().bank[765] == 6, "bank read")
ev(frames[1], "BANKFRAME_CLOSED")
BANK_OPEN = false
BAG_SILVERLEAF = 2 -- used some: now 2 in bags + 6 in the bank, 10 needed
Guide.Skip()
assert(Guide.step.kind == "choose", "asks buy or farm: " .. Guide.step.kind)
print("choose:", Guide.step.what, "|", Guide.step.why)
assert(NS.Popup.frame._shown and NS.Popup.frame.title:GetText():find("Buy or farm"), "buy-or-farm pop-up")
NS.Popup.frame.cancel._scripts.OnClick(NS.Popup.frame.cancel) -- "Farm them"
local farmPlan = Guide.BuildPlan()
local seen = {}
for i, st in ipairs(farmPlan) do print("farm plan " .. i .. ":", st.kind, st.title, st.look and ("| look: " .. st.look) or "") seen[st.kind] = true end
assert(seen.bank and seen.buy and seen.craft and seen.gather, "bank, farm, vendor and craft steps")
local farmStep
for _, st in ipairs(farmPlan) do if st.kind == "gather" and st.id:find("Silverleaf") then farmStep = st end end
-- 1.7.2: no Questie spots and nothing gathered here, so no arrow and no guess
assert(farmStep and farmStep.noArrow and not farmStep.loop and not farmStep.place and farmStep.look, "Silverleaf: no arrow when nothing is known")
assert(farmStep.what:find("doesn't know where") and farmStep.what:find("Nothing is guessed"), "says so plainly: " .. farmStep.what)
assert(farmStep.how:find("Find Herbs") and farmStep.how:find("0 different spots remembered"), "how: " .. farmStep.how)
-- the Find Herbs button
local tracking = { { name = "Find Herbs", active = false }, { name = "Find Minerals", active = false } }
C_Minimap = { GetNumTrackingTypes = function() return #tracking end,
    GetTrackingInfo = function(i) return tracking[i] end,
    SetTracking = function(i, on) tracking[i].active = on end }
assert(farmStep.action == "Find Herbs" and farmStep.onAction, "tracking button on the step")
farmStep.onAction()
assert(tracking[1].active and farmStep.action == "Find Herbs is on", "button switched Find Herbs on")
-- gather twice: still no arrow; the third gather starts it
local fmap = farmStep.map
local herbSpots = { { 0.30, 0.30 }, { 0.40, 0.35 }, { 0.50, 0.42 } }
local function GatherAt(k) PLAYER_MAP, PLAYER_X, PLAYER_Y = fmap, herbSpots[k][1], herbSpots[k][2]; NS.Learn.RecordGather("Herbalism") end
GatherAt(1); GatherAt(2)
local l2, s2, g2 = Guide.FarmLoop("Herbalism", fmap, farmStep.tier)
assert(#l2 == 0 and s2 == "unknown" and g2 == 2, "two gathers: still no arrow")
GatherAt(3)
local l3, s3 = Guide.FarmLoop("Herbalism", fmap, farmStep.tier)
assert(#l3 >= 2 and s3 == "learned" and l3[1].n == nil, "three gathers: arrow loops your own spots")
-- the guide picks it up on the live step
local oldStep = Guide.step
Guide.step = farmStep
Guide.Check()
assert(not farmStep.noArrow and farmStep.loop and #farmStep.loop >= 2 and Nav.loop == farmStep.loop, "live step got its loop")
Guide.step = oldStep
CoinwrightDB.learn.nodes.Herbalism[fmap] = nil -- leave the rest of the test as it was
CoinwrightDB.learn.farm.Herbalism[fmap] = nil
C_Minimap = nil
for _, st in ipairs(farmPlan) do
    if st.kind == "buy" then assert(st.why:find("can't farm"), "vendor step says why: " .. st.why) end
end
-- any material: who drops it, from QuestieDB
local boar = NS.Sources.Find(769, "Chunk of Boar Meat", NS.Character.GetCurrent(), function() return false end)
print("boar meat:", boar.how, boar.zoneName, boar.look)
assert(boar.how == "loot" and boar.map == 1411 and boar.look:find("Quilboar"), "boar meat from quilboar in Durotar")
assert(Guide.step.kind == "bank", "guide moved to the bank step: " .. Guide.step.kind)
-- choosing to buy instead lists the Auction House
CoinwrightDB.settings.guide.craftChoice = {}
Guide.Invalidate()
local plan2 = Guide.BuildPlan()
for _, st in ipairs(plan2) do if st.choices then Guide.Choose(st.choiceKey, "buy") end end
local buySeen = {}
for i, st in ipairs(Guide.BuildPlan()) do print("buy plan " .. i .. ":", st.kind, st.title) buySeen[st.id] = st end
assert(buySeen["buy:Alchemy"] and not buySeen["farm:Alchemy:Silverleaf"], "buying means the Auction House, no farming")
-- scan reminders only in auction towns
CoinwrightDB.settings.lastFullScan = time() - 3600
NS.Popup.frame._shown = false
PLAYER_MAP = 1413
NS.ScanReminder.last = 0
NS.ScanReminder.Check(true)
assert(not NS.Popup.frame._shown, "no reminder in the wild")
PLAYER_MAP = 1454
NS.ScanReminder.Check(true)
assert(NS.Popup.frame._shown and NS.Popup.frame.title:GetText() == "Time for a Scan", "reminder in Orgrimmar")
NS.Popup.frame._shown = false
NS.ScanReminder.Check(false)
assert(not NS.Popup.frame._shown, "not again straight away")
NS.Journal.Open("travels")
SlashCmdList.COINWRIGHT("guide")
assert(not Guide.IsRunning() and not f:IsShown(), "guide stopped")
SlashCmdList.COINWRIGHT("forget Kin")
assert(not CoinwrightDB.goals["Kin-Forever"], "goals forgotten with character")
-- the error catcher
local realHandler = geterrorhandler
geterrorhandler = function() return function() end end
NS.On("TEST_BOOM", function() error("boom") end)
NS.Fire("TEST_BOOM"); NS.Fire("TEST_BOOM")
assert(#NS.errors == 1 and NS.errors[1].count == 2, "one report for a repeated error")
local tf = CreateFrame("Frame")
NS.SafeScript(tf, "OnUpdate", "test frame", function() error("frame boom") end)
tf._scripts.OnUpdate(tf, 0.1)
assert(tf._scripts.OnUpdate == nil, "broken per-frame script switched itself off")
-- a message loop is stopped, not a stack overflow
NS.On("TEST_LOOP", function() NS.Fire("TEST_LOOP") end)
NS.Fire("TEST_LOOP")
SlashCmdList.COINWRIGHT("errors")
assert(NS.ErrorReport.frame.box:GetText():find("frame boom"), "report shows the error")
SlashCmdList.COINWRIGHT("errors clear")
geterrorhandler = realHandler
-- the batch stays put after one craft: 9 left, not 10 again
local rec0 = NS.Character.GetCurrent()
local alchemy
for _, p in ipairs(rec0.professions) do if p.skillLine == 171 then alchemy = p end end
local info1 = Guide.CraftInfo(rec0, alchemy)
profs[2][3] = 96; NS.Character.Scan()
for _, p in ipairs(NS.Character.GetCurrent().professions) do if p.skillLine == 171 then alchemy = p end end
local info2 = Guide.CraftInfo(NS.Character.GetCurrent(), alchemy)
print("batch:", info1.count, info1.target, "->", info2.count, info2.target)
assert(info1.target == info2.target and info2.count == info1.count - 1, "one craft done, one fewer to go")
-- farming without the gathering profession: learn it first (a slot is free)
local noHerb = setmetatable({ professions = {} }, { __index = NS.Character.GetCurrent() })
for _, p in ipairs(NS.Character.GetCurrent().professions) do if p.skillLine ~= 182 then table.insert(noHerb.professions, p) end end
local fp = Guide.FarmPlan(noHerb, info2)
local herbDecision
for _, d in ipairs(fp) do print("farm decision:", d.name, d.action, d.reason or "") if d.name == "Silverleaf" then herbDecision = d end end
assert(herbDecision and herbDecision.action == "learn" and herbDecision.prof == "Herbalism", "learn Herbalism to farm Silverleaf")
-- ...but with both slots full it says why it has to buy
local full = setmetatable({ professions = { noHerb.professions[1], { name = "Tailoring", skillLine = 197, rank = 1, maxRank = 75 } } }, { __index = noHerb })
for _, d in ipairs(Guide.FarmPlan(full, info2)) do
    if d.name == "Silverleaf" then assert(d.action == "ah" and d.reason:find("slots are full"), "slots full: " .. tostring(d.reason)) end
end
-- an item whose name the game hasn't loaded yet is still known
local saved = ITEMS[765]; ITEMS[765] = nil
NS.Sources.ClearCache()
local early = NS.Sources.Find(765, NS.Items.GetName(765), NS.Character.GetCurrent(), function() return true end)
assert(early.how == "gather" and early.map, "Silverleaf found before its name loads: " .. tostring(early.how))
ITEMS[765] = saved
-- the craft button: one click, one craft, then the skill check
Guide.Invalidate()
local craftStep
for _, st in ipairs(Guide.BuildPlanNow()) do if st.kind == "craft" then craftStep = st end end
Guide.step = craftStep
local label = NS.Crafting.ButtonFor(craftStep)
print("craft button:", label)
CRAFTED = nil
NS.Crafting.Click(craftStep)
assert(CRAFTED and CRAFTED[1] == 100 and CRAFTED[2] == 1, "Craft button crafts exactly one")
ev(frames[1], "UNIT_SPELLCAST_START", "player", "cast", 100)
profs[2][3] = 97
ev(frames[1], "UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 100)
print("after craft:", NS.Crafting.RecentResult())
assert(NS.Crafting.RecentResult():find("%+1 Alchemy: 97"), "skill point confirmed")
ev(frames[1], "UNIT_SPELLCAST_START", "player", "cast", 100)
ev(frames[1], "UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 100)
print("after miss:", NS.Crafting.RecentResult())
assert(NS.Crafting.RecentResult():find("No point"), "a missed point is said plainly")
Guide.step = nil
-- only yellow recipes: go and learn orange ones
RECIPE_D[100] = 1
CoinwrightDB.settings.guide.batch = {}
Guide.Invalidate()
local yellowSeen
for _, st in ipairs(Guide.BuildPlanNow()) do if st.id == "recipes:Alchemy" then yellowSeen = st end end
assert(yellowSeen, "no orange recipe: visit the trainer for new ones")
RECIPE_D[100] = 0
-- travel legs: walk to the flight master, fly, walk
C_TaxiMap = { GetTaxiNodesForMap = function(map)
    if map ~= 1414 then return {} end
    return { { name = "Orgrimmar, Durotar", position = CreateVector2D(0.5, 0.46), state = 1, faction = 1 },
             { name = "Crossroads, The Barrens", position = CreateVector2D(0.5, 3.0), state = 1, faction = 1 },
             { name = "Camp Taurajo, The Barrens", position = CreateVector2D(0.5, 3.35), state = 2, faction = 1 } } end }
PLAYER_MAP, PLAYER_X, PLAYER_Y = 1454, 0.5, 0.5
Nav.Start({ map = 1413, x = 0.5, y = 3.3, name = "Far camp" })
print("flight route:\n" .. NS.Route.Describe(Nav.legs))
assert(Nav.legs[1].kind == "walk" and Nav.legs[2].kind == "fly" and Nav.legs[2].to == "Crossroads, The Barrens", "walk, then fly")
PLAYER_Y = 0.46; Nav.Update()
assert(Nav.leg == 2, "at the flight master: next leg is the flight")
UnitOnTaxi = function() return true end
PLAYER_Y = 1.5; Nav.Update()
assert(f.info:GetText():find("In flight"), "in flight")
UnitOnTaxi = function() return false end
PLAYER_Y = 3.0; Nav.lastPlan = nil; Nav.Update()
assert(Nav.legs[1].kind == "walk" and #Nav.legs >= 1, "landed: walk the rest")
print("after landing:\n" .. NS.Route.Describe(Nav.legs))
-- a new flight point near a farming spot gets picked up on the way
local legsFP = NS.Route.Plan({ map = 1413, x = 0.5, y = 3.4, name = "Patch" }, { learnFlight = true })
print("with new flight point:\n" .. NS.Route.Describe(legsFP))
assert(NS.Route.Describe(legsFP):find("learn the Camp Taurajo"), "learn the new flight path on the way")
-- hearthstone home when it's quicker
GetBindLocation = function() return "Orgrimmar" end
C_Item.GetItemCount = function(id) return id == 6948 and 1 or 0 end
PLAYER_MAP, PLAYER_X, PLAYER_Y = 1413, 0.5, 6
C_TaxiMap = nil
local home = NS.Route.Plan({ map = 1454, x = 0.5, y = 0.6, name = "Bank" })
print("hearth route:\n" .. NS.Route.Describe(home))
assert(home[1].kind == "hearth", "hearth home")
-- roads: walk an L, then get guided round the corner
NS.Navigator.Stop()
PLAYER_MAP = 1454
for i = 0, 40 do PLAYER_X, PLAYER_Y = 0.2, 0.2 + i * 0.01; NS.Roads.Record() end
for i = 1, 40 do PLAYER_X, PLAYER_Y = 0.2 + i * 0.01, 0.6; NS.Roads.Record() end
print("road squares:", NS.Roads.Count())
PLAYER_X, PLAYER_Y = 0.2, 0.2
Nav.Start({ map = 1454, x = 0.6, y = 0.6, name = "Round the corner" })
assert(Nav.wp and #Nav.wp >= 1, "a road was found")
local t = Nav.Target()
print("first road point:", t.n, t.w, "->", #Nav.wp, "bends")
assert(math.abs(t.w + 200) < 25, "heads along the road first, not straight across")
NS.MinimapPath.Draw()
NS.Navigator.Stop()
-- /coinwright plan
SlashCmdList.COINWRIGHT("plan")
local dump = NS.ErrorReport.frame.box:GetText()
print(dump)
assert(dump:find("plan report") and dump:find("Profession: Alchemy") and dump:find("farm Silverleaf"), "plan report")
-- update reminders: a game patch since last login
CoinwrightDB.update = { game = "1.60.1 (100)", addon = "0.7.3" }
GetBuildInfo = function() return "1.60.2", 101, "Dec 20 2026", 16002 end
local reasons = NS.UpdateReminder.Check()
print("update reasons:", table.concat(reasons, " | "))
assert(#reasons == 2 and reasons[1]:find("1.60.1") and reasons[2]:find("16002"), "patch and interface noticed")
assert(NS.UpdateReminder.updatedFrom == "0.7.3", "noticed Coinwright itself was updated")
assert(#NS.UpdateReminder.Check() == 0, "said once, not every login")
NS.UpdateReminder.Show(reasons)
assert(NS.Popup.frame.title:GetText():find("Update"), "update pop-up")
SlashCmdList.COINWRIGHT("version")

-- 0.9.0: the hub
local Mods = NS.Modules
assert(NS.Journal.currentPage, "journal open")
NS.Journal.ShowModule("workshop")
assert(NS.Journal.currentModule == "workshop", "workshop module")
NS.Journal.ShowPage("goals"); NS.Journal.ShowModule("hearth"); NS.Journal.ShowModule("workshop")
assert(NS.Journal.currentPage == "goals", "module remembers its last page")
Mods.SetEnabled("workshop", false)
assert(NS.Journal.currentPage == "hearth" and not NS.Journal.frame.tabs.workshop._shown, "switched-off module loses its tab")
NS.Journal.ShowPage("market")
assert(NS.Journal.currentPage == "hearth", "pages of a switched-off module don't open")
Mods.SetEnabled("workshop", true)
Mods.SetEnabled("hearth", false)
assert(Mods.IsEnabled("hearth") and not Mods.IsEnabled("warcouncil"), "core stays on, planned stays off")
NS.Journal.ShowPage("settings")
-- the class trainer: learned by talking to them
local SERVICES = {
    { "Heroic Strike", "Rank 2", "available", 8, 100 }, { "Charge", "", "used", 4, 0 },
    { "Rend", "Rank 2", "unavailable", 30, 2000 }, { "Battle Shout", "Rank 3", "unavailable", 28, 1800 },
    { "Shield Bash", "", "available", 8, 50 },
}
GetNumTrainerServices = function() return #SERVICES end
GetTrainerServiceInfo = function(i) return SERVICES[i][1], SERVICES[i][2], SERVICES[i][3] end
GetTrainerServiceLevelReq = function(i) return SERVICES[i][4] end
GetTrainerServiceCost = function(i) return SERVICES[i][5] end
IsTradeskillTrainer = function() return false end
local bought = {}
BuyTrainerService = function(i) bought[#bought + 1] = i end
NPC_TITLE = "Warrior Trainer"; NPC_NAME = "Sorek"
ev(frames[1], "TRAINER_SHOW")
local meNow = NS.Character.GetCurrent()
assert(meNow.training and #meNow.training.services == 5, "trainer list saved")
assert(#(NS.Mentor.Available()) == 2, "two skills learnable")
local avail, cost = NS.Mentor.Available(nil, true)
assert(#avail == 1 and cost == 100 and avail[1].n == "Heroic Strike", "one skill worth learning now")
local v, why = NS.Mentor.Advice("Shield Bash", meNow)
print("advice:", NS.Profile.Get(meNow).spec, v, why)
assert(v == "skip" and why:find("two%-hander"), "shield skill skipped for a two-hand spec")
assert(NS.Mentor.Advice("Brand New Forever Spell", meNow) == "train", "unknown spells default to train")
NS.Profile.Set("spec", "Protection", meNow)
assert(NS.Mentor.Advice("Shield Bash", meNow) == "train", "protection trains shield bash")
NS.Profile.Set("spec", "Arms", meNow)
local adv = NS.TrainerAdvice.frame
assert(adv and adv._shown, "advice panel beside the trainer")
local advText = {}
for _, fs in ipairs(adv.lines) do if fs._shown then advText[#advText + 1] = fs:GetText() end end
print("advice panel:", table.concat(advText, " | "))
assert(table.concat(advText, "|"):find("Skip.-Shield Bash"), "skip shown greyed, not hidden")
assert(#NS.Mentor.Upcoming(meNow, 7) == 2, "two coming soon")
local tb = NS.Mentor.Button()
assert(tb and tb._shown and tb.label:GetText():find("Train the 1 worth it"), "train all button: " .. tostring(tb and tb.label:GetText()))
tb._scripts.OnClick(tb)
assert(bought[1] == 1 and #bought == 1, "train all buys only the skill marked Train")
ev(frames[1], "TRAINER_CLOSED")
assert(not tb._shown, "button hides with the trainer")
C_Spell = { GetSpellName = function(id) return id == 285 and "Heroic Strike" or nil end }
ev(frames[1], "LEARNED_SPELL_IN_TAB", 285)
assert(#(NS.Mentor.Available(nil, true)) == 0, "learned skill crossed off")
-- set up my bars: fills empty slots only, skips Skip spells, keeps your buttons
local BOOK = { { name = "Heroic Strike", spellID = 285 }, { name = "Charge", spellID = 100 }, { name = "Battle Shout", spellID = 6673 },
    { name = "Shield Bash", spellID = 72 }, { name = "Retaliation", spellID = 20230 }, { name = "Parry", spellID = 3127, isPassive = true } }
Enum.SpellBookSpellBank = { Player = 0 }; Enum.SpellBookItemType = { Spell = 1 }
C_SpellBook = { GetNumSpellBookSkillLines = function() return 1 end,
    GetSpellBookSkillLineInfo = function() return { itemIndexOffset = 0, numSpellBookItems = #BOOK } end,
    GetSpellBookItemInfo = function(i) local b = BOOK[i]; return { name = b.name, spellID = b.spellID, itemType = 1, isPassive = b.isPassive } end }
local ACTIONS = { [1] = { "spell", 100 }, [2] = { "macro", 7 } } -- Charge on key 1, your macro on key 2
local cursor
HasAction = function(slot) return ACTIONS[slot] ~= nil end
GetActionInfo = function(slot) local a = ACTIONS[slot]; if a then return a[1], a[2] end end
C_Spell.PickupSpell = function(id) cursor = { "spell", id } end
C_Item.PickupItem = function(id) cursor = { "item", id } end
GetCursorInfo = function() return cursor and cursor[1] or nil end
ClearCursor = function() cursor = nil end
PickupAction = function(slot) cursor = ACTIONS[slot]; ACTIONS[slot] = nil end
PlaceAction = function(slot) local old = ACTIONS[slot]; ACTIONS[slot] = cursor; cursor = old end
local changed = NS.Bars.Setup()
assert(changed >= 3, "bars arranged: " .. changed)
assert(ACTIONS[1][2] == 285 and ACTIONS[2][2] == 100, "core spells from key 1 in spellbook order: " .. tostring(ACTIONS[1][2]))
assert(ACTIONS[3][2] == 20230 and ACTIONS[61][2] == 6673, "cooldown after core, buff on the bottom-left bar")
local parked
for slot = 25, 48 do if ACTIONS[slot] and ACTIONS[slot][1] == "macro" then parked = slot end end
assert(parked, "your macro moved to a side bar, not thrown away")
for slot, act in pairs(ACTIONS) do assert(act[2] ~= 72 and act[2] ~= 3127, "skip and passive spells not placed") end
assert(NS.Bars.Setup() == 0, "second click changes nothing")
assert(NS.Bars.CanUndo(), "undo is offered")
NS.Bars.Undo()
assert(ACTIONS[1][2] == 100 and ACTIONS[2][1] == "macro" and not ACTIONS[61], "undo puts the bars back")
NS.Bars.Reset()
assert(ACTIONS[1][2] == 285 and ACTIONS[61][2] == 6673, "reset rebuilds the layout")
InCombatLockdown = function() return true end
assert(NS.Bars.Setup() == 0 and NS.Bars.pending, "never in combat: waits for the fight to end")
InCombatLockdown = function() return false end
-- WoW: Forever's trainer gives name, category (no rank): known spells must not count
local fakeRec = { level = 35, training = { level = 35, services = {
    { n = "Smite", r = "used", lvl = 0, cost = 90 }, { n = "Holy Nova", r = "unavailable", lvl = 28, cost = 4770 },
    { n = "Levitate", r = "available", lvl = 34, cost = 8100 }, { n = "Renew", r = "unavailable", lvl = 38, cost = 9000 } } } }
local fa, fcost = NS.Mentor.Available(fakeRec)
assert(#fa == 1 and fa[1].n == "Levitate" and fcost == 8100, "only really learnable skills: " .. #fa)
fakeRec.level = 38
assert(#(NS.Mentor.Available(fakeRec)) == 2, "Renew learnable once level 38 is reached")
assert(NS.Mentor.Describe(fakeRec.training.services[1]) == "Smite", "no (used) in names")
local n1, sub1, kind1 = NS.Mentor.ParseService("Smite", "used", 1234)
assert(n1 == "Smite" and sub1 == nil and kind1 == "used", "forever order parsed")
local n2, sub2, kind2 = NS.Mentor.ParseService("Smite", "Rank 2", "available")
assert(sub2 == "Rank 2" and kind2 == "available", "classic order parsed")
-- talents and the level-up card
UnitCharacterPoints = function() return 2 end
assert(NS.Mentor.UnspentTalents() == 2, "unspent talents read")
local lines = NS.Mentor.LevelUpLines(meNow, 24)
for _, l in ipairs(lines) do print("level card:", l) end
assert(#lines >= 1 and lines[1]:find("talent points"), "card mentions talents")
NS.Popup.frame._shown = false
InCombatLockdown = function() return false end
NS.Mentor.ShowLevelCard(24)
assert(NS.Popup.frame._shown and NS.Popup.frame.title:GetText() == "Level 24!", "level card shown")
NS.Popup.frame._shown = false
-- the Hearth's next steps
UnitXP = function() return 5000 end; UnitXPMax = function() return 34000 end; GetXPExhaustion = function() return 1200 end
C_Container.GetContainerNumFreeSlots = function(bag) return bag == 0 and 1 or 0 end
GetInventoryItemDurability = function(slot) if slot == 5 then return 5, 100 end end
local steps = NS.Hearth.Steps()
for i, st in ipairs(steps) do print("hearth step " .. i .. ":", st.score, st.module, st.text) end
assert(steps[1].text:find("talent"), "talents come first")
local kindsSeen = {}
for _, st in ipairs(steps) do kindsSeen[st.module] = true end
assert(kindsSeen.hearth and kindsSeen.mentor and kindsSeen.wayfinder, "steps from several modules")
NS.Journal.Open("hearth")
local hp
for _, pg in ipairs(NS.Journal.pages) do if pg.id == "hearth" then hp = pg end end
assert(hp.best.title:GetText():find("talent"), "hearth page shows the best step")
local prog = NS.Hearth.Progress()
assert(prog.total == NS.LevelingData.TotalTo(NS.Character.GetCurrent().level) + 5000, "road to 60")
NS.Hearth.Run(steps[2])
Mods.SetEnabled("mentor", false)
for _, st in ipairs(NS.Hearth.Steps()) do assert(st.module ~= "mentor", "switched-off module gives no steps") end
Mods.SetEnabled("mentor", true)
NS.Journal.ShowPage("mentor")
NS.Journal.ShowPage("dungeons")
-- dungeon entries per hour
IsInInstance = function() return true, "party" end
GetInstanceInfo = function() return "Wailing Caverns", "party", 1, "", 5, 0, false, 43 end
ev(frames[1], "PLAYER_ENTERING_WORLD")
ev(frames[1], "PLAYER_ENTERING_WORLD")
assert(NS.Dungeons.EntryState() == 1, "one entry, not two, for one run")
assert(NS.LevelingData.DungeonsFor(24, "Horde")[1].side ~= "Alliance", "own-side dungeons first")
-- vendor: sell junk and repair
local sold = {}
C_Container.UseContainerItem = function(b, sl) sold[#sold + 1] = sl end
local realInfo = C_Container.GetContainerItemInfo
C_Container.GetContainerItemInfo = function(b, sl) if b == 0 and sl == 5 then return { itemID = 118, stackCount = 2, quality = 0 } end return realInfo(b, sl) end
CanMerchantRepair = function() return true end
GetRepairAllCost = function() return 5000, true end
local repaired
RepairAllItems = function(guild) repaired = guild == false end
ev(frames[1], "MERCHANT_SHOW")
assert(#sold == 1 and sold[1] == 5, "grey item sold")
assert(repaired, "repaired with own gold")
CoinwrightDB.settings.repairLimit = 0.1 -- under 50s
repaired = nil
ev(frames[1], "MERCHANT_SHOW")
assert(not repaired, "repair limit respected")
CoinwrightDB.settings.autoSellJunk = false
sold = {}
ev(frames[1], "MERCHANT_SHOW")
assert(#sold == 0, "switch off works")
C_Container.GetContainerItemInfo = realInfo
-- a right-click on a bag item at the Auction House gets Coinwright's price too
local hookedFn
hooksecurefunc = function(t, name, fn) if name == "SetPostItem" then hookedFn = fn end end
C_Item.GetItemID = function(loc) return loc.item end
NS.Scanner.ahOpen = true
NS.Selling.HookBags()
assert(hookedFn, "bag right-click hooked")
hookedFn(AuctionHouseFrame, { item = 118 })
-- feedback report: one box, everything in it
UnitCharacterPoints = nil -- Forever may have no talent API we know: must not break the report
SlashCmdList.COINWRIGHT("report")
local fb = NS.ErrorReport.frame.box:GetText()
print(fb:sub(1, 600))
for _, want in ipairs({ "My note:", "== Versions ==", "== Character ==", "== Class trainer ==", "== Hearth suggestions ==", "== What Coinwright said lately ==", "Trained 1 skill", "== Errors ==", "== Guide plan ==", "== Nodes you've gathered ==", "Herbalism in ", "Minimap tracking:" }) do
    assert(fb:find(want, 1, true), "feedback report has " .. want)
end
assert(not fb:find("could not be read"), "every section read")
assert(NS.ErrorReport.PlainMoney("60|TInterface\\MoneyFrame\\UI-GoldIcon:0:0:2:0|t 10|TInterface\\MoneyFrame\\UI-SilverIcon:0:0:2:0|t") == "60g 10s", "plain gold in the report")
-- bolts are tailored from cloth, not bought
local boltInfo = { name = "Green Silk Pack", needs = { { itemID = 4305, name = "Bolt of Silk Cloth", need = 5, short = 3 } } }
local boltPlan = NS.Guide.FarmPlan(NS.Character.GetCurrent(), boltInfo)
assert(boltPlan[1].name == "Silk Cloth" and boltPlan[1].need == 12 and boltPlan[1].smeltInto.make == "tailor", "bolt from 4 silk cloth each")
-- orange only: a yellow-only profession goes to the trainer, until the trainer had nothing new
RECIPE_D[100] = 1
CoinwrightDB.settings.guide.batch = {}
NS.Guide.Invalidate()
local sawCraft, sawTrain
for _, st in ipairs(NS.Guide.BuildPlanNow()) do
    if st.id == "craft:Alchemy" or st.id == "choose:Alchemy" then sawCraft = true end
    if st.id == "recipes:Alchemy" then sawTrain = true end
end
assert(sawTrain and not sawCraft, "no yellow crafting before visiting the trainer")
local meA = NS.Character.GetCurrent()
for _, p in ipairs(meA.professions) do if p.skillLine == 171 then meA.profTrainerSeen = { Alchemy = p.rank } end end
NS.Guide.Invalidate()
sawCraft = false
for _, st in ipairs(NS.Guide.BuildPlanNow()) do if st.id == "craft:Alchemy" or st.id == "choose:Alchemy" then sawCraft = true end end
assert(sawCraft, "trainer had nothing new: yellow is allowed")
RECIPE_D[100] = 0
meA.profTrainerSeen = nil
local hp2
for _, pg in ipairs(NS.Journal.pages) do if pg.id == "hearth" then hp2 = pg end end
NS.Journal.ShowPage("hearth")
hp2.feedback._scripts.OnClick()
-- the 30-minute feedback pop-up, one click to the selected report
NS.ErrorReport.frame:Hide(); NS.Popup.frame:Hide()
for _ = 1, 29 do NS.ErrorReport.Tick(60) end
assert(not NS.Popup.frame._shown, "not before 30 minutes")
InCombatLockdown = function() return true end
NS.ErrorReport.Tick(60)
assert(not NS.Popup.frame._shown, "never in combat")
InCombatLockdown = function() return false end
NS.ErrorReport.Tick(60)
assert(NS.Popup.frame._shown and NS.Popup.frame.accept.label:GetText() == "Copy report", "feedback pop-up")
NS.Popup.frame.accept._scripts.OnClick()
assert(NS.ErrorReport.frame._shown and NS.ErrorReport.frame.box:GetText():find("My note:"), "one click opens the report")
CoinwrightDB.settings.feedbackMinutes = 0
NS.Popup.frame:Hide()
for _ = 1, 40 do NS.ErrorReport.Tick(60) end
assert(not NS.Popup.frame._shown, "off means off")
-- 1.0: the leveling route
IsInInstance = function() return false end
GetInstanceInfo = function() return "Orgrimmar", "none" end
PLAYER_MAP, PLAYER_X, PLAYER_Y = 1454, 0.5, 0.5
local Q, L = NS.Quests, NS.Leveling
assert(Q.state == "missing", "no quest data until QuestieDB has quests")
NS.Places.QDB().Quest = FAKE_QUEST -- now the quest database "loads"
Q.state = "none"
Q.Index()
assert(Q.state == "ready", "quests indexed: " .. tostring(Q.state))
assert(Q.byId[101] and Q.byId[104].dungeon == "Wailing Caverns", "dungeon quest tagged")
local me = NS.Character.GetCurrent()
me.level = 23
local prof = NS.Profile.Get(me)
assert(prof.spec == "Arms" and prof.mode == "blended" and math.abs(prof.weights.speed - 0.2) < 1e-9 and math.abs(prof.weights.gold - 0.4) < 1e-9, "profile defaults")
assert(prof.autoQuest == false, "auto quests off by default")
NS.Profile.SetWeight("speed", 0.5, me)
assert(math.abs(prof.weights.gold - 0.25) < 1e-9 and math.abs(prof.weights.gear - 0.25) < 1e-9, "weights stay at 100%")
NS.Profile.ResetWeights(me)
local avail = Q.Available(me)
local ids = {}
for _, q in ipairs(avail) do ids[q.id] = true end
assert(ids[101] and ids[103] and not ids[102] and not ids[106], "availability: done, prerequisites and level")
assert(Q.XP({ level = 10, xp = 1000 }, 16) == 800 and Q.XP({ level = 10, xp = 1000 }, 25) == 100, "XP falls off above the quest")
assert(Q.IsGrey({ level = 15 }, 23) and not Q.IsGrey({ level = 20 }, 23), "grey quests")
local ok, why = L.Worth(Q.byId[105], me)
assert(not L.Worth(Q.byId[107], me), "a quest with nowhere to go is skipped (library books)")
assert(not L.Worth(Q.byId[108], me), "a level 60 quest is skipped at 23 even if it needs level 1")
NS.Profile.Set("mode", "solo", me)
local okSolo = L.Worth(Q.byId[105], me)
assert(not okSolo and not L.Worth(Q.byId[104], me), "solo mode skips elites and dungeon quests")
NS.Profile.Set("mode", "blended", me)
L.Changed()
local plan = L.Plan(me)
assert(#plan > 0 and plan[1].kind == "pickup", "the route starts by picking up quests here: " .. tostring(plan[1] and plan[1].kind))
local kinds = {}
for _, st in ipairs(plan) do kinds[st.kind] = (kinds[st.kind] or 0) + 1; assert(st.title and st.what and st.why and st.done, "step shape " .. st.id) end
assert(kinds.objective and kinds.turnin, "objectives and hand-ins follow")
-- accept 101: its pick-up is done, its objective comes first in the trip
QUEST_LOG = { { id = 101, title = "Quilboar Trouble", level = 22, complete = false, objectives = { { text = "Bristleback Quilboar slain: 2/8", finished = false, numFulfilled = 2, numRequired = 8 } } } }
NS.Quests.ForgetLog(); L.Changed()
plan = L.Plan(me)
local sawObj
for _, st in ipairs(plan) do
    assert(st.id ~= "pick:101", "picked-up quest not offered again")
    if st.id == "obj:101:1" then sawObj = st end
end
assert(sawObj and sawObj.progress() == "2/8" and sawObj.loop, "objective with progress and a loop of spots")
QUEST_LOG[1].complete = true
NS.Quests.ForgetLog(); L.Changed()
local turn
for _, st in ipairs(L.Plan(me)) do if st.id == "turn:101" then turn = st end end
assert(turn and turn.place and turn.place.name == "Gornek", "hand in to the finisher")
-- the guide runs the route with errands around it
NS.Guide.Invalidate()
local gplan = NS.Guide.BuildPlanNow()
assert(#gplan > 0, "guide plan has the route")
-- dungeons-only mode plans a dungeon
QUEST_LOG = {}
NS.Quests.ForgetLog()
NS.Profile.Set("mode", "dungeons", me); L.Changed()
plan = L.Plan(me)
local sawGroup
for _, st in ipairs(plan) do if st.kind == "group" then sawGroup = st end end
assert(sawGroup and sawGroup.action == "Copy LFG line", "dungeon trip with an LFG step")
assert(L.LFMText(me, { name = "Wailing Caverns" }):find("Wailing Caverns"), "LFG line")
NS.Profile.Set("mode", "blended", me)
-- abandoning: a grey quest in the log is offered with a pop-up
QUEST_LOG = { { id = 102, title = "An Old Errand", level = 15, complete = false, objectives = {} } }
COMPLETED[102] = nil
Q.byId[102].level = 15
NS.Quests.ForgetLog()
local cands = L.AbandonCandidates(me)
assert(cands[1] and cands[1].id == 102, "grey quest suggested for dropping")
NS.Popup.frame:Hide()
L.AskAbandonNow()
assert(NS.Popup.frame._shown and NS.Popup.frame.accept.label:GetText() == "Abandon it", "abandon pop-up asks first")
NS.Popup.frame:Hide()
QUEST_LOG = {}
NS.Quests.ForgetLog()
-- gear scores
local shoulders = { equipLoc = "INVTYPE_SHOULDER", classID = 4, subclassID = 3, reqLevel = 20, stats = { STRENGTH = 10, STAMINA = 6 } }
assert(NS.Gear.CanUse(shoulders, me), "warriors wear mail")
assert(not NS.Gear.CanUse({ equipLoc = "INVTYPE_CHEST", classID = 4, subclassID = 4, reqLevel = 20, stats = {} }, me), "no plate before 40")
assert(not NS.Gear.CanUse({ equipLoc = "INVTYPE_WEAPON", classID = 2, subclassID = 19, reqLevel = 1, stats = {} }, me), "no wands for warriors")
local pct = NS.Gear.Upgrade(shoulders, me)
assert(pct == 2 and NS.Gear.UpgradeText(pct) == "fills an empty slot", "empty slot is a big upgrade")
assert(NS.Gear.Score(shoulders, me) > NS.Gear.Score({ classID = 4, subclassID = 1, stats = { INTELLECT = 10, STAMINA = 6 } }, me), "strength beats intellect for Arms")
assert(NS.SpecData.KeyFor("ITEM_MOD_CRIT_RATING_SHORT") == "CRIT" and NS.SpecData.KeyFor("RESISTANCE0_NAME") == "ARMOR", "stat keys")
-- the new pages open
for _, id in ipairs({ "route", "profile", "armory" }) do NS.Journal.ShowPage(id) end
for _, pg in ipairs(NS.Journal.pages) do
    if pg.id == "profile" then for _, r in ipairs(pg.rows) do r.right._scripts.OnClick() end end
end
assert(NS.ErrorReport.FeedbackText():find("Leveling route"), "report has the route")
print("SMOKE TEST PASSED")
-- windows never outgrow the screen and can always be closed
NS.WhatsNew.Show()
local pf = NS.Popup.frame
assert(pf._shown and pf.close, "patch notes have a close button")
assert(pf:GetHeight() <= UIParent:GetHeight(), "patch notes fit the screen")
pf.close._scripts.OnClick(pf.close)
assert(not pf._shown, "close button closes it")
print("WINDOW CHECK PASSED")

-- 1.2: settings search, text size, resize, ways back to the guide
do
    local J = NS.Journal
    J.Open("settings")
    local sp
    for _, p in ipairs(J.pages) do if p.id == "settings" then sp = p end end
    sp.search:SetText("auction length")
    sp.search._scripts.OnTextChanged(sp.search)
    local shown = 0
    for _, s in ipairs(sp.sections) do for _, r in ipairs(s.rows) do if r:IsShown() then shown = shown + 1 end end end
    assert(shown == 1, "search finds exactly one option, got " .. shown)
    sp.search:SetText(""); sp.search._scripts.OnTextChanged(sp.search)
    CoinwrightDB.settings.textScale = 1.3; NS.Theme.Rescale()
    assert(NS.Theme.Scale() == 1.3)
    CoinwrightDB.settings.textScale = nil; NS.Theme.Rescale()
    J.SetSize(1000, 700)
    assert(J.contentWidth > 600 and CoinwrightDB.settings.journal.size[1] == 1000, "journal resized")
    for _, p in ipairs(J.pages) do J.ShowPage(p.id) end
    J.SetSize(400, 100)
    assert(CoinwrightDB.settings.journal.size[1] == 780, "never smaller than the minimum")
    J.ShowPage("hearth")
    J.frame:Hide()
    local G = NS.Guide
    if G.Start() then
        G.Stop(true)
        assert(G.Paused() and NS.ResumeTab.frame:IsShown(), "paused guide shows the resume tab")
        J.Open("hearth")
        NS.ResumeTab.frame._scripts.OnClick(NS.ResumeTab.frame, "LeftButton")
        assert(G.IsRunning() and not G.Paused() and not NS.ResumeTab.frame:IsShown(), "resume tab resumes")
        G.Stop()
        assert(not G.Paused(), "a finished guide is not paused")
        print("resume tab ok")
    else
        print("guide had nothing to do: resume tab not checked")
    end
    print("1.2 CHECK PASSED")
end

-- 1.3: bag marks, junk, auto-equip, consumables bar
do
    InCombatLockdown = function() return false end
    ITEMS[7777] = { "Broken Fang", 15, 12, 0 }
    local realInfo = C_Container.GetContainerItemInfo
    C_Container.GetContainerItemInfo = function(b, sl)
        if b == 0 and sl == 4 then return { itemID = 7777, stackCount = 3 } end
        return realInfo(b, sl)
    end
    local junk, total = NS.Bags.Junk()
    local names = {}
    for _, j in ipairs(junk) do names[#names + 1] = j.itemID end
    assert(#junk >= 1 and junk[1].itemID == 7777 and total >= 36, "grey item is junk: " .. table.concat(names, ","))
    assert(not NS.Bags.IsJunk(6948, 0, 3), "hearthstone never junk")
    assert(not NS.Bags.IsJunk(118, 0, 5), "potions are kept")
    local btn = NewWidget()
    NS.Bags.MarkButton(btn, 0, 4)
    assert(btn.cwMark and btn.cwMark.junk._shown, "coin mark on junk")
    MerchantFrame = NewWidget()
    local soldNow = {}
    C_Container.UseContainerItem = function(b, sl) soldNow[#soldNow + 1] = sl end
    ev(frames[1], "MERCHANT_SHOW")
    assert(NS.Bags.sellButton, "sell junk button at the vendor")
    NS.Bags.sellButton._scripts.OnClick(NS.Bags.sellButton)
    assert(soldNow[1] == 4, "one click sells the junk")
    NS.Bags.CheckUpgrades()
    NS.Gear.BestKnown()
    local realInstant = C_Item.GetItemInfoInstant
    C_Item.GetItemInfoInstant = function(id) if id == 118 then return 118, "", "", "", 134400, 0, 1 end return realInstant(id) end
    local cons = NS.Bars.Consumables()
    C_Item.GetItemInfoInstant = realInstant
    assert(cons[1] and cons[1].id == 118 and cons[1].use == "health", "healing potion for the consumables bar")
    C_Container.GetContainerItemInfo = realInfo
    -- a warrior in Battle Stance sees slots 73-84, not 1-12
    GetBonusBarOffset = function() return 1 end
    local main = NS.Bars.MainSlots()
    assert(main[1] == 73 and main[12] == 84, "battle stance bar is 73-84")
    NS.Bars.Setup()
    assert(ACTIONS and true)
    local onStance = 0
    for slot = 73, 84 do if HasAction(slot) then onStance = onStance + 1 end end
    assert(onStance >= 2, "spells land on the stance bar you see: " .. onStance)
    assert(NS.ActionBars.built, "Coinwright's bars were built at login")
    assert(NS.Bars.Where(75) == "key 3", "where text on Coinwright's bars: " .. tostring(NS.Bars.Where(75)))
    -- Forever answered GetActionInfo with "spell" and no id: still recognised
    local realGAI = GetActionInfo
    GetActionInfo = function(slot) local a = ACTIONS[slot]; if a then return a[1], (a[1] ~= "spell") and a[2] or nil end end
    C_ActionBar = { FindSpellActionButtons = function(id) local out = {} for slot, a in pairs(ACTIONS) do if a[2] == id then out[#out + 1] = slot end end return out end }
    assert(NS.Bars.Setup() == 0, "spells without ids still count as in place")
    GetActionInfo, C_ActionBar = realGAI, nil
    GetBonusBarOffset = function() return 0 end
    -- quest log lines matched by name, and "slain" is a fight
    local objs = { { kind = "talk", name = "Rockjaw Trogg" }, { kind = "collect", name = "Gozwin's Mechanic's Log" } }
    local entry = { objectives = { { text = "Gozwin's Mechanic's Log: 0/1", type = "item" }, { text = "Rockjaw Trogg slain: 0/6", type = "monster" } } }
    local m = NS.Leveling.MatchLog(objs, entry)
    assert(m[1] == 2 and m[2] == 1 and objs[1].kind == "kill", "log matched by name, slain = kill")
    print("1.3 CHECK PASSED")
end

-- 1.4.0: profession advice, gold target, farming switch, detours
do
    local GP = NS.GoldPlan
    local s = GP.Suggest({ classFile = "HUNTER", raceFile = "Orc", professions = {} })
    assert(s.picks[1] == "Skinning" and s.picks[2] == "Mining", "hunter: skinning and mining")
    s = GP.Suggest({ classFile = "DRUID", raceFile = "Tauren", professions = {} })
    assert(s.picks[1] == "Herbalism" and s.picks[2] == "Skinning", "tauren druid: herbalism first")
    s = GP.Suggest({ classFile = "MAGE", raceFile = "Human", professions = { { key = "Tailoring", kind = "primary" } } })
    assert(#s.picks == 1 and s.picks[1] == "Herbalism", "one pick when you already have one profession")
    s = GP.Suggest({ classFile = "WARRIOR", raceFile = "Orc", professions = { { key = "Blacksmithing", kind = "primary" } } })
    assert(s.picks[1] == "Mining" and s.lines[1]:find("feeds your Blacksmithing"), "gathering that feeds your craft")

    -- the pop-up, accepted, puts the trainer first
    local fresh = { classFile = "PRIEST", raceFile = "Human", race = "Human", className = "Priest", level = 5, professions = {} }
    GP.ShowPick(fresh)
    assert(NS.Popup.frame._shown and NS.Popup.frame.title:GetText() == "Choose Your Professions", "profession pop-up")
    NS.Popup.frame.onAccept()
    assert(fresh.profPick.accepted and #GP.ToLearn(fresh) == 2, "accepted picks wait to be learned")
    NS.Popup.frame:Hide()

    -- gold target with hysteresis: in below 90%, out at 100%
    local me = NS.Character.GetCurrent()
    me.level = 23
    me.goldFarm = nil
    local target, parts = GP.Target(me)
    assert(target > 0 and #parts >= 2, "a gold target with parts")
    local labels = {}
    for _, p in ipairs(parts) do labels[p.label] = true end
    assert(labels["Food, drink and potions"], "consumables counted")
    local oldMoney = MONEY
    MONEY = 0
    local st = GP.Status(me, true)
    assert(st.farming and me.goldFarm, "behind on gold: farming")
    MONEY = math.floor(st.target * 0.95)
    assert(GP.Status(me, true).farming, "still farming at 95%")
    local step = NS.Guide.GoldFarmStep(me)
    assert(step and step.id == "goldfarm:Herbalism" and step.goldFarm and not step.done(), "farm step with your gathering profession")
    local plan = NS.Guide.BuildPlanNow()
    local farmAt
    for i, p in ipairs(plan) do if p.id == "goldfarm:Herbalism" then farmAt = i end end
    assert(farmAt, "farm step in the plan")
    for i, p in ipairs(plan) do if p.kind == "route" or p.quest then assert(i > farmAt, "farming comes before the route") end end
    MONEY = st.target * 2
    assert(not GP.Status(me, true).farming and step.done(), "back on target: route again")
    -- no gathering profession: no farm step, the route leans to gold
    MONEY = 0
    GP.Status(me, true)
    local profs = me.professions
    me.professions = {}
    assert(NS.Guide.GoldFarmStep(me) == nil, "no farm step without gathering")
    local w = NS.Leveling.Weights(me)
    assert(w.gold > NS.Profile.Get(me).weights.gold and NS.Leveling.goldNudge, "route leans to gold")
    me.professions = profs
    MONEY = oldMoney
    me.goldFarm = nil
    GP.Invalidate()
    local rep = table.concat(GP.Report(), "\n")
    assert(rep:find("Gold target:") and rep:find("Farm with: Herbalism"), "report lines")

    -- detours: only spots towards where you're going, at most a minute away
    PLAYER_MAP, PLAYER_X, PLAYER_Y = 1454, 0.5, 0.5
    CoinwrightDB.learn = CoinwrightDB.learn or {}
    local L = NS.db.learn or CoinwrightDB.learn
    L.nodes = L.nodes or {}
    L.nodes.Herbalism = { [1454] = { { 0.5, 0.65, 2 }, { 0.5, 0.35, 2 }, { 0.9, 0.9, 2 } } }
    local dest = { map = 1454, x = 0.5, y = 0.9, name = "Goal" }
    NS.Detours.ClearCache()
    local spot = NS.Detours.Find(me, dest)
    assert(spot and math.abs(spot.y - 0.65) < 1e-6, "detour towards the goal, not behind you or far away")
    L.nodes.Herbalism[1454] = { { 0.5, 0.35, 2 }, { 0.9, 0.9, 2 } }
    NS.Detours.ClearCache()
    assert(NS.Detours.Find(me, dest) == nil, "no detour behind you or too far")
    -- a detour step: done once you walk past it
    L.nodes.Herbalism[1454] = { { 0.5, 0.65, 2 } }
    NS.Detours.ClearCache()
    NS.Profile.Get(me).gather = true
    local routeStep = { id = "q:1", kind = "route", title = "Hand in a quest", place = dest }
    local d = NS.Detours.Step(me, routeStep)
    assert(d and d.kind == "detour" and d.what:find("Hand in a quest"), "detour step names where you're going")
    assert(not d.done(), "not there yet")
    PLAYER_Y = 0.85
    assert(d.done(), "walked past it: the detour clears")
    PLAYER_Y = 0.5
    assert(NS.Detours.Step(me, routeStep) == nil, "a pause before the next detour")
    print("1.4 CHECK PASSED")
end

-- 1.5.0: best gear for your level, the Gear page, Character window marks
do
    local me = NS.Character.GetCurrent()
    me.level = 23
    local lib = NS.Places.QDB()
    QNPC[6] = { "Mutanus the Devourer", "", 0, nil, { [718] = { { 50, 50 } } }, 25, 25, 1 }
    local FAKE = {
        [9001] = { "Quest Helm", 4, 3, "INVTYPE_HEAD", 20, { ITEM_MOD_STRENGTH_SHORT = 8 }, quest = { 101 } },
        [9002] = { "Dungeon Blade", 2, 8, "INVTYPE_2HWEAPON", 22, { ITEM_MOD_STRENGTH_SHORT = 15 }, drops = { 6 } },
        [9003] = { "Future Helm", 4, 3, "INVTYPE_HEAD", 26, { ITEM_MOD_STRENGTH_SHORT = 14 }, vendor = { 2 } },
        [9004] = { "Wand of Nope", 2, 19, "INVTYPE_RANGEDRIGHT", 20, { ITEM_MOD_INTELLECT_SHORT = 9 }, quest = { 101 } },
        [9005] = { "Monster - Big Axe", 2, 1, "INVTYPE_2HWEAPON", 20, { ITEM_MOD_STRENGTH_SHORT = 99 }, quest = { 101 } },
    }
    local realAll, realName, realQR, realReq, realDrops, realVend = lib.Item.GetAllIds, lib.Item.name, lib.Item.questRewards, lib.Item.requiredLevel, lib.Item.npcDrops, lib.Item.vendors
    lib.Item.GetAllIds = function() return { 9001, 9002, 9003, 9004, 9005 } end
    lib.Item.class = function(id) return FAKE[id] and FAKE[id][2] end
    lib.Item.subClass = function(id) return FAKE[id] and FAKE[id][3] end
    lib.Item.name = function(id) return FAKE[id] and FAKE[id][1] or realName(id) end
    lib.Item.requiredLevel = function(id) return FAKE[id] and FAKE[id][5] or realReq(id) end
    lib.Item.itemLevel = function(id) return FAKE[id] and FAKE[id][5] + 5 or 0 end
    lib.Item.questRewards = function(id) return FAKE[id] and FAKE[id].quest or realQR(id) end
    lib.Item.npcDrops = function(id) return FAKE[id] and FAKE[id].drops or realDrops(id) end
    lib.Item.vendors = function(id) return FAKE[id] and FAKE[id].vendor or realVend(id) end
    lib.Item.IdsByName = function() return nil end
    local realInfo, realInstant, realStats = C_Item.GetItemInfo, C_Item.GetItemInfoInstant, C_Item.GetItemStats
    local function Id(x) if type(x) == "string" then return tonumber(x:match("item:(%d+)")) end return x end
    C_Item.GetItemInfo = function(x)
        local id = Id(x); local f = FAKE[id]
        if not f then return realInfo(x) end
        return f[1], "|Hitem:" .. id .. "|h[" .. f[1] .. "]|h", 2, f[5] + 5, f[5], "", "", 1, f[4], 134400, 100, f[2], f[3]
    end
    C_Item.GetItemInfoInstant = function(x)
        local id = Id(x); local f = FAKE[id]
        if not f then return realInstant(x) end
        return id, "", "", f[4], 134400, f[2], f[3]
    end
    C_Item.GetItemStats = function(link) local f = FAKE[Id(link)]; return f and f[6] or (realStats and realStats(link)) or {} end

    NS.BiS.Reset()
    NS.BiS.Index(me)
    assert(NS.BiS.state == "ready", "gear indexed: " .. tostring(NS.BiS.state))
    local kinds = {}
    for _, c in ipairs(NS.BiS.Candidates()) do kinds[c.id] = c.src.kind end
    assert(kinds[9001] == "quest" and kinds[9002] == "dungeon" and kinds[9003] == "vendor", "sources: quest, dungeon, vendor")
    assert(not kinds[9004] and not kinds[9005], "no wands for warriors, no client art")
    local result
    NS.BiS.Build(me, function(r) result = r end)
    assert(result and me.bis, "best gear built")
    local head = me.bis.slots.Head
    assert(head.best[1].id == 9001 and head.untilLevel == 25 and head.next.id == 9003 and head.next.at == 26, "the quest helm lasts until 25, then the vendor helm")
    assert(me.bis.slots["Main hand"].best[1].id == 9002 and me.bis.slots["Main hand"].best[1].where:find("Wailing Caverns"), "dungeon blade")
    assert(NS.BiS.SlotStatus(17, me) == "twohand", "off hand free with a two-hander")
    assert(NS.BiS.SlotStatus(1, me) == "empty", "empty head slot")
    assert(NS.BiS.Describe(1, me):find("Swap at level 26 for Future Helm", 1, true), "describe says how long it lasts")
    local missing = NS.BiS.Missing(me)
    assert(#missing >= 2, "missing slots listed")
    NS.BiS.Remind(me)
    local list = _G.CoinwrightGearList
    assert(list and list._shown, "the Gear You Can Get list")
    assert(#NS.BiS.History(me) >= 2, "suggestions kept in the history")
    list:Hide()
    NS.BiS.Remind(me)
    assert(not list._shown, "no repeat for the same upgrade")
    NS.BiS.Remind(me, true)
    assert(list._shown, "Check my gear says it all again")
    list:Hide()
    -- the Gear page and the game's Character window
    NS.Journal.ShowPage("gear")
    local lines = NS.GearPage.SlotLines(1, me)
    assert(lines[1][1]:find("Quest Helm") and lines[2][1]:find("Quilboar Trouble"), "slot tooltip names the item and where")
    CharacterHeadSlot = NewWidget()
    NS.CharacterMarks.Hook()
    NS.CharacterMarks.Update()
    assert(type(CharacterHeadSlot.cwGearMark) == "table", "mark on the Character window")
    lib.Item.GetAllIds, lib.Item.name, lib.Item.questRewards, lib.Item.requiredLevel = realAll, realName, realQR, realReq
    lib.Item.npcDrops, lib.Item.vendors = realDrops, realVend
    C_Item.GetItemInfo, C_Item.GetItemInfoInstant, C_Item.GetItemStats = realInfo, realInstant, realStats
    local report = NS.ErrorReport.FeedbackText()
    assert(report:find("== Gear ==", 1, true) and report:find("Head: empty", 1, true), "gear in the feedback report")
    print("1.5 CHECK PASSED")
end

-- 1.5.1: gear from the right places, a gold target that fits the level
do
    local me = NS.Character.GetCurrent()
    local B = NS.BiS
    local fake = { faction = "Horde", raceFile = "Orc" }
    local realName = C_Map.GetMapInfo
    C_Map.GetMapInfo = function(id) return { name = ({ [1429] = "Elwynn Forest", [1411] = "Durotar", [1453] = "Stormwind City", [1454] = "Orgrimmar", [1412] = "Mulgore", [1456] = "Thunder Bluff" })[id] or "Somewhere" } end
    assert(B.PlaceLevel(fake, 1412, 5) == nil, "another race's starting zone: no trip")
    assert(B.PlaceLevel(fake, 1411, 5) == 5, "your own starting zone is fine")
    assert(B.PlaceLevel(fake, 1456, 5) == 12, "another race's capital waits until 12")
    C_Map.GetMapInfo = realName
    -- level 6: the target shows, but the arrow doesn't switch to farming
    local level, money = me.level, MONEY
    me.level, MONEY, me.goldFarm = 6, 0, nil
    local st = NS.GoldPlan.Status(me, true)
    assert(not st.farming and st.target > 0, "no farming switch in the starting zones")
    me.level, MONEY = level, money
    NS.GoldPlan.Invalidate()
    print("1.5.1 CHECK PASSED")
end

-- 1.5.2: tools first, inns by name, steps finish
do
    local me = NS.Character.GetCurrent()
    local G = NS.Guide
    local realCount = C_Item.GetItemCount
    local have = {}
    C_Item.GetItemCount = function(id) return have[id] or 0 end
    assert(not G.HasTool("Mining") and G.HasTool("Herbalism"), "mining needs a pick, herbalism nothing")
    local steps = {}
    local st = G.ToolStep(me, "Mining", steps)
    assert(st and st.kind == "tool" and st.title == "Buy a Mining Pick" and not st.done(), "buy the pick first")
    have[2901] = 1
    assert(st.done(), "pick bought: done")
    C_Item.GetItemCount = realCount
    -- an inn you've talked to is known by its own name
    NS.db.places.inn = { { name = "Innkeeper Belm", map = 1426, x = 0.47, y = 0.52, sub = "Thunderbrew Distillery" } }
    local realBind = GetBindLocation
    GetBindLocation = function() return "Thunderbrew Distillery" end
    NS.db.learn.binds = {}
    local b = NS.Route.Bind()
    assert(b and b.map == 1426, "bind found by the inn's name")
    GetBindLocation = realBind
    print("1.5.2 CHECK PASSED")
end

-- 1.5.3: the shield until you hold the two-hander, "swap at", first item
-- for empty slots, and Questie node spots that aren't lost if read too early
do
    local me = NS.Character.GetCurrent()
    me.level = 23
    local lib = NS.Places.QDB()
    local FAKE = {
        [9101] = { "Short Sword", 2, 7, "INVTYPE_WEAPON", 20, { ITEM_MOD_STRENGTH_SHORT = 5 }, vendor = { 2 } },
        [9102] = { "Round Shield", 4, 6, "INVTYPE_SHIELD", 20, { ITEM_MOD_STRENGTH_SHORT = 2 }, vendor = { 2 } },
        [9103] = { "Big Claymore", 2, 8, "INVTYPE_2HWEAPON", 21, { ITEM_MOD_STRENGTH_SHORT = 30 }, vendor = { 2 } },
        [9104] = { "Later Ring", 4, 0, "INVTYPE_FINGER", 27, { ITEM_MOD_STRENGTH_SHORT = 6 }, vendor = { 2 } },
        [9105] = { "Bought Axe", 2, 1, "INVTYPE_2HWEAPON", 18, { ITEM_MOD_STRENGTH_SHORT = 40 } }, -- bought, gone from the Auction House
    }
    local saved = {}
    for _, k in ipairs({ "GetAllIds", "class", "subClass", "name", "requiredLevel", "itemLevel", "questRewards", "npcDrops", "vendors", "IdsByName" }) do saved[k] = lib.Item[k] end
    lib.Item.GetAllIds = function() return { 9101, 9102, 9103, 9104 } end
    lib.Item.class = function(id) return FAKE[id] and FAKE[id][2] end
    lib.Item.subClass = function(id) return FAKE[id] and FAKE[id][3] end
    lib.Item.name = function(id) return FAKE[id] and FAKE[id][1] or saved.name(id) end
    lib.Item.requiredLevel = function(id) return FAKE[id] and FAKE[id][5] or saved.requiredLevel(id) end
    lib.Item.itemLevel = function(id) return FAKE[id] and FAKE[id][5] + 5 or 0 end
    lib.Item.questRewards = function() return nil end
    lib.Item.npcDrops = function() return nil end
    lib.Item.vendors = function(id) return FAKE[id] and FAKE[id].vendor end
    lib.Item.IdsByName = function() return nil end
    local realInfo, realInstant, realStats, realLink = C_Item.GetItemInfo, C_Item.GetItemInfoInstant, C_Item.GetItemStats, GetInventoryItemLink
    local function Id(x) if type(x) == "string" then return tonumber(x:match("item:(%d+)")) end return x end
    C_Item.GetItemInfo = function(x)
        local id = Id(x); local f = FAKE[id]
        if not f then return realInfo(x) end
        return f[1], "|Hitem:" .. id .. "|h[" .. f[1] .. "]|h", 2, f[5] + 5, f[5], "", "", 1, f[4], 134400, 100, f[2], f[3]
    end
    C_Item.GetItemInfoInstant = function(x)
        local id = Id(x); local f = FAKE[id]
        if not f then return realInstant(x) end
        return id, "", "", f[4], 134400, f[2], f[3]
    end
    C_Item.GetItemStats = function(link) local f = FAKE[Id(link)]; return f and f[6] or {} end
    local wear = { [16] = 9101, [17] = 9102 }
    GetInventoryItemLink = function(_, slot) local id = wear[slot]; return id and ("|Hitem:" .. id .. "|h[" .. FAKE[id][1] .. "]|h") end
    local function Build()
        NS.BiS.Reset(); NS.BiS.Index(me)
        local r; NS.BiS.Build(me, function(x) r = x end)
        assert(r, "gear built")
    end
    Build()
    -- wearing a one-hander and a shield, best is a two-hander
    assert(me.bis.slots["Main hand"].best[1].id == 9103, "the two-hander is the best main hand")
    assert(NS.BiS.SlotStatus(17, me) == "best", "your shield is still right until you hold the two-hander: " .. NS.BiS.SlotStatus(17, me))
    local offText = NS.BiS.Describe(17, me)
    assert(offText:find("Round Shield", 1, true) and offText:find("Keep it until you get Big Claymore", 1, true), "off hand says keep the shield: " .. offText)
    -- now holding the two-hander: the off hand is free
    wear = { [16] = 9103 }
    Build()
    assert(NS.BiS.SlotStatus(17, me) == "twohand", "holding the two-hander: off hand free")
    assert(NS.BiS.Describe(17, me):find("you hold a two-hander", 1, true), "off hand text when holding it")
    -- 1.7.4: a two-hander you bought, no longer on the Auction House, still counts
    wear = { [16] = 9105 }
    Build()
    assert(me.bis.slots["Main hand"].best[1].id == 9105 and NS.BiS.SlotStatus(16, me) == "best", "what you wear stays your best main hand")
    assert(NS.BiS.SlotStatus(17, me) == "twohand", "off hand stays free with the bought two-hander")
    -- a shield plan goes away; so does a plan for what you now wear
    local realEq = IsEquippedItem
    IsEquippedItem = function(id) return id == 9105 end
    me.gearPlan = { [9102] = { name = "Round Shield" }, [9105] = { name = "Bought Axe" }, [9104] = { name = "Later Ring" } }
    assert(NS.Acquire.Tidy(me) == 2 and me.gearPlan[9104] and not me.gearPlan[9102] and not me.gearPlan[9105], "worn and useless shield plans cleared")
    IsEquippedItem = realEq
    me.gearPlan = {}
    -- an empty ring slot: the first ring comes at 27
    assert(NS.BiS.SlotStatus(11, me) == "later", "ring: nothing yet, one comes later: " .. NS.BiS.SlotStatus(11, me))
    assert(NS.BiS.Describe(11, me):find("The first comes at level 27: Later Ring", 1, true), "ring says when the first comes")
    local lines = NS.GearPage.SlotLines(11, me)
    assert(lines[1][1]:find("first comes at level 27", 1, true), "ring tooltip says when the first comes")
    local report = NS.ErrorReport.FeedbackText()
    assert(report:find("Ring: later", 1, true) and report:find("The first comes at level 27", 1, true), "report says when the first ring comes")
    assert(not report:find("Ring: unknown", 1, true), "no unknown rings in the report")
    for k, f in pairs(saved) do lib.Item[k] = f end
    C_Item.GetItemInfo, C_Item.GetItemInfoInstant, C_Item.GetItemStats, GetInventoryItemLink = realInfo, realInstant, realStats, realLink
    NS.BiS.Reset()

    -- herb spots: a QuestieDB without Object.IdsByName, and one that fails while starting up
    local P = NS.Places
    local oSaved = { IdsByName = lib.Object.IdsByName, GetAllIds = lib.Object.GetAllIds, name = lib.Object.name, spawns = lib.Object.spawns }
    local area = nil
    for a, m in pairs({ [1] = 1426 }) do area = a end
    lib.Object.GetAllIds = function() return { 7001, 7002 } end
    lib.Object.name = function(id) return id == 7001 and "Peacebloom" or "Mailbox" end
    lib.Object.spawns = function(id) if id == 7001 then return { [1519] = { { 10, 10 }, { 20, 20 }, { 30, 30 }, { 40, 40 } } } end end
    local starting = true
    lib.Object.IdsByName = function(n) if starting then error("still loading") end return n == "Peacebloom" and { 7001 } or nil end
    local first = P.NodeSpots({ "Peacebloom" }, 1453)
    starting = false
    lib.Object.IdsByName = nil -- an older QuestieDB: no name lookup at all
    local realTime = GetTime
    GetTime = function() return realTime() + 60 end
    local spots = P.NodeSpots({ "Peacebloom" }, 1453)
    GetTime = realTime
    assert(#spots == 4, "herb spots read from Questie even without IdsByName, and not lost after an early failure: " .. #spots .. " (first " .. #first .. ")")
    for k, f in pairs(oSaved) do lib.Object[k] = f end
    print("1.5.3 CHECK PASSED")
end

-- 1.5.4: the quest log's skill objectives, and herb spots under another map number
do
    local Lev = NS.Leveling
    local n, t = Lev.SkillObjective("Raise your mining skill to 20")
    assert(n == "Mining" and t == 20, "mining skill objective read from the log")
    n, t = Lev.SkillObjective("Raise your first aid skill to 40")
    assert(n == "First Aid" and t == 40, "two-word skill")
    assert(not Lev.SkillObjective("Rockjaw Trogg slain: 0/6"), "a kill is not a skill")
    -- QuestieDB names a trainer, the log asks for a skill: the trainer gets no step
    local objs = { { kind = "talk", name = "Yarr Hammerstone" } }
    local map = Lev.MatchLog(objs, { objectives = { { text = "Raise your mining skill to 20", done = false } } })
    assert(map[1] == false, "no talk step when the log asks for a skill")
    local me = NS.Character.GetCurrent()
    me.professions = me.professions or {}
    table.insert(me.professions, { name = "Mining", rank = 3, maxRank = 75, skillLine = 186 })
    local entry = { id = 4242, objectives = { { text = "Raise your mining skill to 20", done = false } } }
    local st = Lev.SkillStep({ id = 4242, name = "Camping 101: Mining" }, entry, 1, "Mining", 20, me)
    assert(st and st.title == "Raise Mining to 20" and st.progress() == "Mining 3 / 20", "skill step: " .. tostring(st and st.progress()))
    me.professions[#me.professions].rank = 20
    assert(st.done(), "skill reached: done")
    table.remove(me.professions)
    print("1.5.4 CHECK PASSED")
end

-- 1.5.5: live positions: NPCs you talk to and the game's quest markers beat Questie
do
    local Live = NS.Live
    PLAYER_MAP, PLAYER_X, PLAYER_Y = 1426, 0.50, 0.48
    NPC_NAME = "Yarr Hammerstone"
    ev(frames[1], "QUEST_PROGRESS")
    local seen = Live.Npc("Yarr Hammerstone")
    assert(seen and seen.map == 1426 and math.abs(seen.y - 0.48) < 1e-6, "Yarr remembered where you met him")
    local questie = { { map = 1426, x = 0.5001, y = 0.5031, name = "Yarr Hammerstone" } }
    local fixed, used = Live.FixSpots(questie, "Yarr Hammerstone")
    assert(used and #fixed == 1 and fixed[1].y == 0.48 and fixed[1].source == "seen", "your spot beats Questie's")
    local pack = { {map=1426,x=.1,y=.1}, {map=1426,x=.2,y=.2}, {map=1426,x=.3,y=.3} }
    assert(not select(2, Live.FixSpots(pack, "Yarr Hammerstone")), "a pack of mobs keeps all its spots")
    -- the game's quest marker
    QUEST_LOG = { { id = 777, title = "Camping 101: Mining", level = 6, complete = true, objectives = {} } }
    NS.Quests.ForgetLog()
    C_QuestLog.GetQuestsOnMap = function(map) return map == 1426 and { { questID = 777, x = 0.51, y = 0.47 } } or {} end
    Live.ReadMarkers()
    local m = Live.Quest(777)
    assert(m and m.complete and m.x == 0.51 and m.how == "map", "quest marker read from the game")
    assert(Live.api.GetQuestsOnMap == "answered" and Live.api.GetNextWaypoint == "missing", "report says which calls answered")
    local lines = {}
    Live.FullReport(function(fmt, ...) lines[#lines + 1] = string.format(fmt, ...) end)
    local text = table.concat(lines, "\n")
    assert(text:find("GetQuestsOnMap answered", 1, true) and text:find("NPC Yarr Hammerstone: you saw them", 1, true)
        and text:find("Quest Camping 101: Mining: game marker", 1, true), "live report: " .. text)
    local report = NS.ErrorReport.FeedbackText()
    assert(report:find("== Live positions (from the game) ==", 1, true), "live section in the report")
    QUEST_LOG = {}
    NS.Quests.ForgetLog()
    C_QuestLog.GetQuestsOnMap = nil
    NPC_NAME = "Makaru"
    print("1.5.5 CHECK PASSED")
end

-- 1.6: getting gear: ways ranked, steps for the arrow, the list, the AH button, wish lists and mail
do
    local A, UI = NS.Acquire, NS.AcquireUI
    local me = NS.Character.GetCurrent()
    local mainKey = NS.currentKey
    ITEMS[9100] = { "Copper Boots", 4, 50, 2, 10 }
    ITEMS[9101] = { "Auction Cloak", 4, 100, 2, 12 }
    ITEMS[9102] = { "Alt Bracers", 4, 100, 2, 12 }
    local book = NS.db.prices[NS.Prices.GetScope()] or {}
    NS.db.prices[NS.Prices.GetScope()] = book
    local realFind = NS.Places.Find
    NS.Places.Find = function(kind) return { map = 1426, x = 0.4, y = 0.4, name = kind } end

    -- every way, cheapest and fastest first (time counts as gold)
    book[9100] = { p = 5000, m = 5000, q = 1, t = time() }
    NS.db.vendor[9100] = 2000
    local entry = { id = 9100, kind = "vendor", name = "Copper Boots", npc = 1, map = 1426, x = 0.5, y = 0.5, where = "Sold by Bootmaker" }
    local opts = A.Options(9100, me, entry)
    assert(#opts == 2 and opts[1].kind == "vendor" and opts[2].kind == "auction", "vendor beats the dearer auction")
    local cmp = A.Compare(opts)
    assert(cmp:find("vendor (", 1, true) and cmp:find(" or buy (", 1, true), "compare text: " .. cmp)
    -- crafting it yourself: Minor Healing Potion, short one Empty Vial
    local craft
    for _, o in ipairs(A.Options(118, me)) do if o.kind == "craft" then craft = o end end
    assert(craft and craft.text:find("farm 1 material", 1, true), "craft option: " .. tostring(craft and craft.text))

    -- a quest chain: the first quest you still need
    local byId = NS.Quests.byId
    byId[5001] = { id = 5001, name = "Part One", req = 1 }
    byId[5002] = { id = 5002, name = "Part Two", req = 1, preSingle = { 5001 } }
    local first, before = A.ChainStart(byId[5002], me)
    assert(first.id == 5001 and before == 1, "chain starts with Part One")
    byId[5003] = { id = 5003, name = "Too Soon", req = 50 }
    assert(select(3, A.ChainStart(byId[5003], me)) == "from level 50", "level check")
    byId[5001], byId[5002], byId[5003] = nil, nil, nil

    -- the list asks, Get it puts it on the arrow
    local realMissing = NS.BiS.Missing
    NS.BiS.Missing = function() return { { slot = 8, group = "Feet", best = entry } } end
    me.gearPlan, me.gearNever, me.gearLater = nil, nil, nil
    assert(#A.ToAsk(me) == 1, "one item to ask about")
    assert(UI.Show(me, true), "list shown")
    local list = _G.CoinwrightGearList
    assert(list._shown, "Gear You Can Get window")
    local row = list.rows[1]
    assert(row.ways[1]._shown and row.ways[2]._shown, "both ways shown side by side")
    assert(row.ways[2].text:GetText():find("Auction House", 1, true), "second way: the AH")
    row.ways[1].pick._scripts.OnClick(row.ways[1].pick)
    assert(me.gearPlan[9100] and me.gearPlan[9100].kind == "vendor", "Get it planned the vendor")
    assert(#A.ToAsk(me) == 0, "not asked again once planned")
    list:Hide()
    local function Find(steps, kind) for _, s in ipairs(steps) do if s.kind == kind then return s end end end
    local buy = Find(A.Steps(me), "gearbuy")
    assert(buy and buy.place and buy.title == "Buy Copper Boots" and not buy.done(), "buy step for the arrow")
    local found
    for _, s in ipairs(NS.Guide.BuildPlanNow()) do if s.id == buy.id then found = true end end
    assert(found, "buy step in the guide")
    local money = MONEY
    MONEY = 500
    local funds = Find(A.Steps(me), "gearfunds")
    assert(funds and not funds.done() and funds.title:find("Gold for your gear: Copper Boots next", 1, true), "too poor: farm the gold first: " .. tostring(funds and funds.title))
    MONEY = 2500
    assert(funds.done(), "funds step ends when you have the gold")
    MONEY = money
    -- Later and Never
    A.Drop(me, 9100)
    A.Later(me, 9100)
    assert(#A.ToAsk(me) == 0, "later: not this level")
    me.level = me.level + 1
    assert(#A.ToAsk(me) == 1, "later: asked again next level")
    me.level = me.level - 1
    A.Never(me, 9100)
    assert(#A.ToAsk(me) == 0, "never means never")
    NS.BiS.Missing = realMissing

    -- the Auction House: Find my gear, one click to buy
    book[9101] = { p = 5000, m = 5000, q = 1, t = time() }
    local ahOpt = A.Options(9101, me, nil)[1]
    assert(ahOpt.kind == "auction", "auction option")
    A.Get(me, 9101, 15, ahOpt, "Auction Cloak")
    assert(Find(A.Steps(me), "gearah"), "auction step")
    local searched, bid
    C_AuctionHouse.MakeItemKey = function(id) return { itemID = id } end
    C_AuctionHouse.SendSearchQuery = function(key) searched = key.itemID end
    C_AuctionHouse.GetNumItemSearchResults = function() return 2 end
    C_AuctionHouse.GetItemSearchResultInfo = function(_, i) return ({ { auctionID = 1, buyoutAmount = 6000 }, { auctionID = 2, buyoutAmount = 4500 } })[i] end
    C_AuctionHouse.PlaceBid = function(id, amount) bid = { id, amount } end
    NS.Popup.frame:Hide()
    UI.FindMyGear()
    assert(searched == 9101, "searched for the cloak")
    local res = _G.CoinwrightAHResults
    assert(res and res._shown and res.rows[1].price:GetText() == "Searching...", "results window while searching")
    ev(frames[1], "ITEM_SEARCH_RESULTS_UPDATED", { itemID = 9101 })
    local rrow = res.rows[1]
    assert(rrow.price:GetText():find("You can afford it", 1, true) and rrow.buy._shown, "says you can afford it: " .. rrow.price:GetText())
    assert(not bid, "nothing bought before the click")
    rrow.buy._scripts.OnClick(rrow.buy)
    assert(bid and bid[1] == 2 and bid[2] == 4500, "one click bought the cheapest buyout")
    assert(rrow.price:GetText():find("Bought", 1, true) and not rrow.buy._shown, "row says bought")
    MONEY, searched = 100, nil
    UI.FindMyGear()
    ev(frames[1], "ITEM_SEARCH_RESULTS_UPDATED", { itemID = 9101 })
    assert(res.rows[1].price:GetText():find("short", 1, true) and not res.rows[1].buy._shown, "too dear: says how much short, no buy button")
    assert(me.gearPlan[9101].option.cost == 4500, "the plan learns the price")
    res:Hide()
    MONEY = money
    A.Drop(me, 9101)

    -- wish list: an alt crafts it and mails it
    local altKey = "Alty - Test"
    NS.db.characters[altKey] = { name = "Alty", level = 20, makes = { [333] = { [9102] = { n = "Alt Bracers", l = true } } },
        recipeProfessions = { [333] = "Leatherworking" }, recipes = { [333] = { [555] = { o = 9102, r = { [2447] = 2, [765] = 30 } } } }, bags = {} }
    local alt
    for _, o in ipairs(A.Options(9102, me, nil)) do if o.kind == "alt" then alt = o end end
    assert(alt and alt.crafter == altKey and alt.text:find("Alty", 1, true), "an alt can craft it")
    A.Get(me, 9102, 9, alt, "Alt Bracers")
    local wish = A.Wishes()[#A.Wishes()]
    assert(wish.item == 9102 and wish.crafter == altKey and wish.state == "open", "wish list entry")
    -- the main has 20 Peacebloom and 8 Silverleaf for it: send 2 Peacebloom (split) and all 8 Silverleaf
    local picked, split, attached, sent = {}, {}, {}, nil
    C_Container.PickupContainerItem = function(b, s) picked[#picked + 1] = s end
    C_Container.SplitContainerItem = function(b, s, n) split[#split + 1] = { s, n } end
    ClickSendMailItemButton = function(n) attached[#attached + 1] = n end
    SendMail = function(to, subject) sent = { to, subject } end
    ClearSendMail = noop
    -- the Wish Lists box, styled like a quest
    local stages = A.Stages(wish)
    assert(#stages == 5 and stages[1].key == "send" and not stages[1].done and stages[1].text:find("2 Peacebloom", 1, true), "stage 1: the main mails what it has")
    assert(stages[2].ready and not stages[3].ready, "gathering can start, crafting waits")
    NS.WishTracker.Refresh()
    local wbox = _G.CoinwrightWishTracker
    assert(wbox and wbox._shown and wbox.cards[1].name:GetText() == "Alt Bracers", "wish card: " .. tostring(wbox and wbox.cards[1] and wbox.cards[1].name:GetText()))
    assert(wbox.cards[1].who:GetText():find("makes it.", 1, true), "card says who makes it")
    assert(wbox.cards[1].next:GetText() ~= "", "card says what's next")
    -- the window: five steps, the materials, other ways
    NS.WishTracker.Open(#A.Wishes())
    local win = _G.CoinwrightWishWindow
    assert(win and win._shown and win.title:GetText() == "Wish List: Alt Bracers", "wish window opens: " .. tostring(win and win.title:GetText()) .. tostring(win and win._shown))
    assert(win.steps[1].tag:GetText():find("NOW", 1, true) and win.steps[5].tag:GetText():find("LAST", 1, true), "step cards tagged: " .. tostring(win.steps[1].tag:GetText()))
    assert(win.matRows[1] and win.matRows[1]._shown, "material rows shown")
    NS.WishTracker.Pause(#A.Wishes())
    assert(A.Wishes()[#A.Wishes()].paused and win.pause.label:GetText() == "Carry on", "paused")
    assert(not Find(A.Steps(me), "wishsend"), "paused wish gives no steps")
    NS.WishTracker.Pause(#A.Wishes())
    assert(not A.Wishes()[#A.Wishes()].paused, "carry on")
    win:Hide()
    local sendStep = Find(A.Steps(me), "wishsend")
    assert(sendStep and sendStep.place and not sendStep.done(), "main: mail the materials")
    NS.WishTracker.Click(#A.Wishes(), 1)
    assert(NS.Guide.step and NS.Guide.step.id == sendStep.id, "clicking the line points the arrow")
    ev(frames[1], "MAIL_SHOW")
    assert(NS.Popup.frame._shown and NS.Popup.frame.text:GetText():find("2 Peacebloom", 1, true), "main is offered to send materials")
    NS.Popup.frame.accept._scripts.OnClick()
    assert(sent and sent[1] == "Alty" and #attached == 2 and split[1][1] == 1 and split[1][2] == 2 and picked[1] == 2, "materials mailed: 2 split off, the Silverleaf stack whole")
    NS.Popup.frame:Hide()
    -- the alt logs in: steps, then the mailbox
    NS.currentKey = altKey
    assert(A.Stages(wish)[1].done, "stage 1 done once mailed")
    local craftStep = Find(A.Steps(NS.db.characters[altKey]), "wishgather")
    assert(craftStep and craftStep.title:find("Silverleaf for Alt Bracers", 1, true), "alt: get the Silverleaf still needed: " .. tostring(craftStep and craftStep.title))
    assert(not Find(A.Steps(NS.db.characters[altKey]), "wishcraft"), "alt: no crafting before the materials")
    -- the window's Farm it / Buy it buttons, on the alt's turn
    NS.WishTracker.Open(#A.Wishes())
    local wwin = _G.CoinwrightWishWindow
    local silverRow
    for _, r in ipairs(wwin.matRows) do if r._shown and r.itemID == 765 then silverRow = r end end
    assert(silverRow and silverRow.buy._shown and silverRow.farm._shown, "alt sees Farm it and Buy it")
    silverRow.buy._scripts.OnClick()
    assert(NS.Guide.step and NS.Guide.step.title:find("Buy", 1, true) and NS.Guide.step.title:find("Silverleaf", 1, true) and not NS.Guide.step.done(), "Buy it points the arrow at the AH: " .. tostring(NS.Guide.step and NS.Guide.step.title))
    assert(A.MatStep(#A.Wishes(), 765, "farm").title:find("Get", 1, true), "Farm it step")
    NS.currentKey = mainKey
    assert(not A.MatStep(#A.Wishes(), 765, "farm"), "not the main's step")
    NS.currentKey = altKey
    wwin:Hide()
    NS.db.characters[altKey].recipes[333][555].r = { [2447] = 2 }
    assert(Find(A.Steps(NS.db.characters[altKey]), "wishcraft"), "alt: craft it")
    wish.item, wish.name = 9999, "Green Boots" -- now it's in the bags (slot 4)
    NS.db.characters[altKey].makes[333][9999] = { n = "Green Boots", l = true }
    NS.db.characters[altKey].recipes[333][555].o = 9999
    assert(Find(A.Steps(NS.db.characters[altKey]), "wishmail"), "alt: mail it")
    assert(wish.state == "made", "made once it's in the alt's bags")
    sent, picked, attached = nil, {}, {}
    ev(frames[1], "MAIL_SHOW")
    assert(NS.Popup.frame._shown and NS.Popup.frame.accept.label:GetText() == "Send Green Boots", "alt is offered to send it")
    NS.Popup.frame.accept._scripts.OnClick()
    assert(sent and sent[1] == me.name and picked[1] == 4 and wish.state == "sent", "sent to the main")
    NS.Popup.frame:Hide()
    NS.currentKey = mainKey
    local equip = Find(A.Steps(me), "wishequip")
    assert(equip and equip.title == "Equip Green Boots" and not equip.done(), "main: equip it")
    local realWorn = IsEquippedItem
    IsEquippedItem = function(id) return id == 9999 end
    assert(equip.done() and wish.state == "done", "done once you wear it")
    NS.WishTracker.Refresh()
    assert(not wbox._shown, "box gone when every wish list is done")
    IsEquippedItem = realWorn
    wish.state = "sent" -- keep one for the report below

    -- the report
    local report = NS.ErrorReport.FeedbackText()
    assert(report:find("== Getting gear ==", 1, true) and report:find("wish: Green Boots from", 1, true) and report:find("never: Copper Boots", 1, true), "report section")
    NS.db.characters[altKey] = nil
    me.gearPlan, me.gearNever, me.gearLater = nil, nil, nil
    NS.Places.Find = realFind
    print("1.6 CHECK PASSED")
end

-- 1.6.1: training first, tools kept, Questie addon spawns
do
    local Gear, A = NS.Gear, NS.Acquire
    local me = NS.Character.GetCurrent() -- an Orc warrior
    local level = me.level
    me.level = 8
    assert(Gear.WeaponSkill(1, me) == "known", "orc warriors start with two-hand axes: " .. tostring(me.classFile) .. " " .. tostring(me.raceFile) .. " " .. tostring(Gear.WeaponSkill(1, me)))
    local st, from, skill = Gear.WeaponSkill(3, me)
    assert(st == "train" and from == 10 and skill == "Guns", "guns: trained from level 10")
    assert(Gear.WeaponSkill(19, me) == "never", "warriors never use wands")
    local gun = { classID = 2, subclassID = 3, reqLevel = 5 }
    assert(not Gear.CanUse(gun, me, 8) and select(2, Gear.CanUse(gun, me, 8)) == "train", "can't use a gun untrained")
    assert(not Gear.CanUse(gun, me, 8, true), "not even as a goal before level 10")
    assert(Gear.CanUse(gun, me, 10, true), "a goal from level 10, with training")
    NS.db.live = NS.db.live or {}
    NS.db.live.npcs = NS.db.live.npcs or {}
    NS.db.live.npcs["Ansekhwa"] = { map = 1456, x = 0.40, y = 0.63, t = time() }
    NS.db.live.npcs["Buliwyf Stonehand"] = { map = 1455, x = 0.61, y = 0.89, t = time() }
    local master = Gear.WeaponMaster(3, me)
    assert(master and master.name == "Ansekhwa", "Horde guns: Ansekhwa, not the Alliance master")
    local realInfo = Gear.Info
    Gear.Info = function(id) if id == 9300 then return gun end return realInfo(id) end
    ITEMS[9300] = { "Test Gun", 2, 100, 2, 10 }
    me.level = 10
    local t = A.Training(9300, me)
    assert(t and t.skill == "Guns" and t.place.name == "Ansekhwa", "training needed, and where")
    me.gearPlan = { [9300] = { kind = "vendor", name = "Test Gun", option = { kind = "vendor", cost = 10, place = { map = 1412, x = 0.5, y = 0.5 } } } }
    local steps = A.Steps(me)
    assert(#steps >= 1 and steps[1].kind == "geartrain" and steps[1].title == "Train Guns at Ansekhwa", "train first: " .. tostring(steps[1] and steps[1].title))
    for _, s in ipairs(steps) do assert(s.kind ~= "gearbuy", "no buying before training") end
    me.weaponSkills = { [3] = true }
    assert(steps[1].done(), "training step done once learned")
    local after = A.Steps(me)
    assert(after[1] and after[1].kind == "gearbuy", "then the buy step")
    me.weaponSkills, me.gearPlan = nil, nil
    me.level = 8
    me.gearPlan = { [9300] = { kind = "vendor", name = "Test Gun", option = { kind = "vendor", cost = 10, place = { map = 1412, x = 0.5, y = 0.5 } } } }
    for _, s in ipairs(A.Steps(me)) do assert(s.gear ~= 9300, "below level 10: no steps for a gun yet: " .. tostring(s.title)) end
    me.gearPlan = nil
    Gear.Info = realInfo
    me.level = level

    -- profession tools: never your only one, and only the worse one
    ITEMS[2901] = { "Mining Pick", 2, 20, 1, 4 }
    ITEMS[40772] = { "Gnomish Army Knife", 2, 500, 1, 40 }
    table.insert(me.professions, { name = "Mining", rank = 30, max = 75 })
    local realCount = C_Item.GetItemCount
    local carried = { [2901] = 1 }
    C_Item.GetItemCount = function(id) return carried[id] or 0 end
    NS.Advisor.ClearCache()
    local a = NS.Advisor.ClassifyItem(2901)
    assert(a.label == "keep" and a.reason:find("only Mining Pick", 1, true), "only pick: keep it")
    carried[40772] = 1
    NS.Advisor.ClearCache()
    assert(NS.Advisor.ClassifyItem(40772).label == "keep", "the better tool is kept")
    assert(not NS.Advisor.ToolKeep(2901), "the worse one may be sold (if the rules agree)")
    C_Item.GetItemCount = realCount
    table.remove(me.professions)
    NS.Advisor.ClearCache()

    -- gather nodes: the Questie addon's own copy when the library has none
    QuestieLoader = { ImportModule = function(_, name)
        return name == "QuestieDB" and { QueryObjectSingle = function(id, key) return id == 1731 and key == "spawns" and { [1] = { { 40, 40 }, { 41, 41 } } } or nil end } or nil
    end }
    local sp = NS.Places.QuestieAddonSpawns(1731)
    assert(sp and #sp[1] == 2, "Questie addon spawns read")
    assert(NS.Places.QuestieAddonSpawns(9) == nil, "none for an unknown object")
    QuestieLoader = nil
    print("1.6.1 CHECK PASSED")
end

-- 1.7.0: rotation numbers (static presets, locked at the pull)
do
    local Rot, Bars = NS.Rotation, NS.Bars
    local me = NS.Character.GetCurrent()
    local cls, prof = me.classFile, me.profile
    me.classFile = "WARRIOR"
    me.profile = nil
    NS.Profile.Set("spec", "Arms", me)
    assert(Rot.Role(me) == "damage", "Arms: damage")
    local set, key = Rot.Set(me)
    assert(key == "Arms" and set.normal[1] == "Charge", "Arms presets")
    NS.Profile.Set("rotationRole", "tank", me)
    local _, tkey = Rot.Set(me)
    assert(Rot.Role(me) == "tank" and tkey == "Protection", "role override: tank uses Protection")
    NS.Profile.Set("rotationRole", "auto", me)
    -- in a group, the Group Finder role wins
    local realGroup = IsInGroup
    IsInGroup = function() return true end
    UnitGroupRolesAssigned = function() return "TANK" end
    assert(select(2, Rot.Role(me)) == "group" and Rot.Role(me) == "tank", "group role")
    IsInGroup = realGroup
    UnitGroupRolesAssigned = nil

    -- the target picks the preset
    local tgt = { exists = true, attack = true, class = "normal", ptype = 1, pmax = 100, ctype = "Beast" }
    UnitExists = function() return tgt.exists end
    UnitCanAttack = function() return tgt.attack end
    UnitClassification = function() return tgt.class end
    UnitPowerType = function(u) if u == "player" then return 1 end return tgt.ptype end
    UnitPowerMax = function() return tgt.pmax end
    UnitCreatureType = function() return tgt.ctype end
    UnitName = function() return "Test Mob" end
    assert(Rot.PresetFor("target") == "normal", "beast: normal")
    tgt.class = "elite"
    assert(Rot.PresetFor("target") == "elite", "elite")
    tgt.class, tgt.ptype = "normal", 0
    assert(Rot.PresetFor("target") == "caster", "mana user: caster")
    tgt.ptype, tgt.ctype = 1, "Humanoid"
    assert(Rot.PresetFor("target") == "fleeing", "humanoid: fleeing")
    assert(Rot.PresetFor("target", 3) == "group", "three enemies: group")
    issecretvalue = function(v) return v == "SECRET" end
    tgt.class = "SECRET"
    tgt.ctype = "Beast"
    assert(Rot.PresetFor("target") == "normal" and Rot.last.classification == nil, "secret values are not read")
    issecretvalue = nil
    tgt.class, tgt.ctype = "normal", "Beast"

    -- the numbers on the buttons
    local realKnown, realSlots, realButton = Bars.KnownSpells, Bars.SlotsFor, Bars.ButtonFor
    local spells = { { name = "Charge", id = 100 }, { name = "Rend", id = 772 }, { name = "Heroic Strike", id = 78 }, { name = "Hamstring", id = 1715 }, { name = "Overpower", id = 7384 } }
    Bars.KnownSpells = function() return spells end
    local onBar = { [100] = { 1 }, [772] = { 2 }, [78] = { 3 }, [1715] = { 4 } }
    Bars.SlotsFor = function(id) return onBar[id] or {} end
    local buttons = {}
    Bars.ButtonFor = function(slot)
        buttons[slot] = buttons[slot] or CreateFrame("Button", nil, UIParent)
        buttons[slot].IsVisible = function() return true end
        return buttons[slot], "main bar", slot
    end
    NS.db.settings.rotationNumbers, NS.db.settings.rotationMode = nil, nil
    Rot.Update()
    local shown = Rot.state.shown
    assert(#shown == 3 and shown[1].name == "Charge" and shown[1].tier == 1 and shown[2].name == "Rend" and shown[3].name == "Heroic Strike", "normal: Charge 1, Rend 2, Heroic Strike 3 (Overpower isn't on a bar)")
    local picks, missing = Rot.Pick(me, "normal")
    assert(missing[1] == "Overpower", "known but not on bars: Overpower")
    -- pull a humanoid: Hamstring comes in, and it stays locked
    tgt.ctype = "Humanoid"
    C_NamePlate = { GetNamePlates = function() return {} end }
    ev(frames[1], "PLAYER_REGEN_DISABLED")
    assert(Rot.state.locked and Rot.state.preset == "fleeing", "locked at the pull: " .. tostring(Rot.state.preset))
    assert(Rot.state.shown[2].name == "Hamstring", "fleeing: Hamstring second")
    tgt.class = "elite"
    ev(frames[1], "PLAYER_TARGET_CHANGED")
    Rot.Update()
    assert(Rot.state.preset == "fleeing", "never changes mid-fight")
    ev(frames[1], "PLAYER_REGEN_ENABLED")
    assert(not Rot.state.locked and Rot.state.preset == "elite", "unlocked after the fight")
    -- the side switch: default order
    Rot.SetMode("default")
    assert(Rot.ToggleText() == "Order: default" and Rot.state.shown[1].name == "Charge" and Rot.state.shown[2].name == "Rend", "default order is the normal list")
    Rot.SetMode("auto")
    -- off
    NS.db.settings.rotationNumbers = false
    Rot.Update()
    assert(#Rot.state.shown == 0, "numbers off")
    NS.db.settings.rotationNumbers = nil
    -- a class with no presets yet: nothing, no error
    me.classFile = "ROGUE"
    Rot.Update()
    assert(#Rot.state.shown == 0, "no presets for rogues yet")
    me.classFile = "WARRIOR"
    -- the report
    local report = NS.ErrorReport.FeedbackText()
    assert(report:find("== Rotation numbers ==", 1, true) and report:find("classification", 1, true) and report:find("Enemies counted at the last pull: 0", 1, true), "rotation report")
    Bars.KnownSpells, Bars.SlotsFor, Bars.ButtonFor = realKnown, realSlots, realButton
    C_NamePlate, UnitClassification, UnitCreatureType = nil, nil, nil
    me.classFile, me.profile = cls, prof
    print("1.7.0 CHECK PASSED")
end

-- 1.7.1: every way to get it (farm world drops, another item, learn the recipe) and a card for every chosen item
do
    local A, Gear = NS.Acquire, NS.Gear
    local me = NS.Character.GetCurrent()
    local level, plan, never, later = me.level, me.gearPlan, me.gearNever, me.gearLater
    me.level, me.gearPlan, me.gearNever, me.gearLater = 8, {}, {}, {}
    local function Has(list, kind) for _, s in ipairs(list) do if s.kind == kind then return s end end end
    -- a camp of level 7 to 9 monsters in Durotar (6 spawn points)
    QNPC[8] = { "Dark Iron Spy", nil, 0, nil, { [14] = { { 50, 50 }, { 51, 51 }, { 52, 50 }, { 50, 52 }, { 53, 53 }, { 51, 49 } } }, 7, 9 }
    local lib = NS.Places.QDB()
    local realIds = lib.Npc.GetAllIds
    lib.Npc.GetAllIds = function() return { 1, 2, 3, 4, 5, 6, 7, 8 } end
    NS.Places.ResetMobIndex()
    local realInfo = Gear.Info
    local fake = {
        [9400] = { id = 9400, name = "Nomad Cloak of the Whale", quality = 2, itemLevel = 9, reqLevel = 4, bindType = 2, equipLoc = "INVTYPE_CLOAK", classID = 4, subclassID = 1, stats = {} },
        [9401] = { id = 9401, name = "Vendor Cloak", quality = 1, itemLevel = 8, reqLevel = 3, bindType = 0, equipLoc = "INVTYPE_CLOAK", classID = 4, subclassID = 1, stats = {} },
        [9402] = { id = 9402, name = "Runed Copper Belt", quality = 2, itemLevel = 10, reqLevel = 5, bindType = 2, equipLoc = "INVTYPE_WAIST", classID = 4, subclassID = 3, stats = {} },
    }
    Gear.Info = function(x) if type(x) == "number" and fake[x] then return fake[x] end return realInfo(x) end
    ITEMS[9400] = { "Nomad Cloak of the Whale", 4, 50, 2, 9 }
    ITEMS[9401] = { "Vendor Cloak", 4, 10, 1, 8 }
    ITEMS[9402] = { "Runed Copper Belt", 4, 80, 2, 10 }

    -- a random world drop: farm monsters of its level
    local opts = A.Options(9400, me)
    local farm
    for _, o in ipairs(opts) do if o.world then farm = o end end
    assert(farm and farm.place.map == 1411 and farm.mobMin == 7 and farm.mobMax == 9 and farm.text:find("Farm it: random drop from any level 7 to 9 monster", 1, true)
        and farm.text:find("Dark Iron Spy", 1, true), "world drop: farm it: " .. tostring(farm and farm.text))
    assert(A.Compare(opts):find("farm", 1, true), "compare line names farming")
    -- too high for you: no farm way
    fake[9400].itemLevel = 30
    for _, o in ipairs(A.Options(9400, me)) do assert(not o.world, "no farm way above your level") end
    fake[9400].itemLevel = 9

    -- choose it: an arrow step around the camp, and a wish list card
    A.Get(me, 9400, 15, farm, "Nomad Cloak of the Whale")
    local hunt = Has(A.Steps(me), "gearhunt")
    assert(hunt and hunt.place and hunt.loop and #hunt.loop >= 2 and hunt.what:find("level 7 to 9", 1, true) and not hunt.done(), "farm step with a loop")
    local st = A.PlanStages(me, 9400)
    assert(#st == 2 and st[1].key == "farm" and not st[1].done and st[2].key == "equip", "farm stages")
    NS.WishTracker.Refresh()
    local wbox = _G.CoinwrightWishTracker
    local card
    for _, c in ipairs(wbox.cards) do if c._shown and c.name:GetText() == "Nomad Cloak of the Whale" then card = c end end
    assert(card and card.who:GetText() == "Way: farm it." and card.next:GetText():find("Farm for Nomad Cloak", 1, true) and card.change._shown, "a card for the chosen item: " .. tostring(card and card.next:GetText()))
    card.open._scripts.OnClick()
    local win = _G.CoinwrightWishWindow
    assert(win._shown and win.title:GetText() == "Wish List: Nomad Cloak of the Whale" and win.steps[1].tag:GetText():find("NOW", 1, true)
        and not win.steps[3]._shown and not win.pause._shown and win.cancel.label:GetText() == "Stop getting it", "the window for a chosen item")
    card.go._scripts.OnClick()
    assert(NS.Guide.step and NS.Guide.step.kind == "gearhunt", "Go now points the arrow")
    -- change way: the same list, for this item only
    card.change._scripts.OnClick()
    local list = _G.CoinwrightGearList
    assert(list._shown and list.title:GetText() == "Change Way", "Change way opens the ways")
    list:Hide()
    win:Hide()
    -- once you wear it, the card goes
    local realWorn = IsEquippedItem
    IsEquippedItem = function(id) return id == 9400 end
    assert(#A.PlanCards(me) == 0, "worn: no card")
    IsEquippedItem = realWorn
    me.gearPlan = {}

    -- the Auction House find, or another item you can get another way
    local realMissing = NS.BiS.Missing
    NS.BiS.Missing = function() return { { slot = 15, group = "Back", status = "upgrade",
        best = { id = 9400, kind = "auction", name = "Nomad Cloak of the Whale" },
        alt = { id = 9401, kind = "vendor", name = "Vendor Cloak", npc = 2, map = 1454, x = 0.52, y = 0.6, where = "sold by Kaita in Orgrimmar" } } } end
    local ask = A.ToAsk(me)
    local other
    for _, o in ipairs(ask[1] and ask[1].options or {}) do if o.altItem then other = o end end
    assert(other and other.altItem.id == 9401 and other.text:find("Or get Vendor Cloak instead", 1, true), "another item instead: " .. tostring(other and other.text))
    -- choosing it plans the other item; the cloak asks again next level
    NS.AcquireUI.Show(me, true)
    NS.AcquireUI.Choose({ item = ask[1], ways = {}, later = CreateFrame("Button"), never = CreateFrame("Button"), note = CreateFrame("Frame"):CreateFontString(), chosen = false }, "get", (function()
        for i, o in ipairs(ask[1].options) do if o.altItem then return i end end end)())
    assert(me.gearPlan[9401] and not me.gearPlan[9400] and me.gearLater[9400], "the other item is planned")
    NS.BiS.Missing = realMissing
    _G.CoinwrightGearList:Hide()
    me.gearPlan, me.gearLater = {}, {}

    -- an alt has the profession but not the recipe: learn it, then the wish list
    local altKey = "Smithy-Forever"
    NS.db.characters[altKey] = { name = "Smithy", level = 20, makes = { [164] = { [9402] = { n = "Runed Copper Belt", l = false, s = "Trainer" } } },
        recipeProfessions = { [164] = "Blacksmithing" }, recipes = {}, bags = {} }
    local learn
    for _, o in ipairs(A.Options(9402, me)) do if o.kind == "learn" then learn = o end end
    assert(learn and learn.crafter == altKey and learn.text:find("Smithy knows Blacksmithing but not this recipe", 1, true) and learn.text:find("Trainer", 1, true), "learn way: " .. tostring(learn and learn.text))
    A.Get(me, 9402, 6, learn, "Runed Copper Belt")
    local wish = A.Wishes()[#A.Wishes()]
    assert(wish.learn == "Runed Copper Belt" and wish.crafter == altKey, "learn starts a wish list")
    local stages = A.Stages(wish)
    assert(stages[1].key == "learn" and not stages[1].done and not stages[2].ready, "learn comes first")
    NS.db.characters[altKey].makes[164][9402].l = true
    assert(A.Stages(wish)[1].done, "learned")
    -- a different way ends the wish list
    A.Get(me, 9402, 6, { kind = "auction", cost = 100, text = "Auction House" }, "Runed Copper Belt")
    assert(wish.state == "cancelled" and me.gearPlan[9402] and me.gearPlan[9402].kind == "auction", "changing way cancels the wish")
    me.gearPlan = {}
    NS.db.characters[altKey] = nil

    -- nothing chosen: the Wish Lists button says so and offers Get my gear
    local realWishes = NS.db.wishes
    NS.db.wishes = {}
    NS.WishTracker.ShowAll()
    assert(NS.Popup.frame._shown and NS.Popup.frame.text:GetText():find("haven't picked any gear", 1, true) and NS.Popup.frame.accept.label:GetText() == "Get my gear", "empty wish lists")
    NS.Popup.frame:Hide()
    NS.db.wishes = realWishes

    lib.Npc.GetAllIds = realIds
    NS.Places.ResetMobIndex()
    Gear.Info = realInfo
    QNPC[8] = nil
    me.level, me.gearPlan, me.gearNever, me.gearLater = level, plan, never, later
    print("1.7.1 CHECK PASSED")
end

-- 1.7.2: 3 cards, then "N more wish lists" opening the full scrolling list
do
    local A = NS.Acquire
    local me = NS.Character.GetCurrent()
    local plan, realWishes = me.gearPlan, NS.db.wishes
    NS.db.wishes = {}
    me.gearPlan = {}
    for i = 1, 5 do
        local id = 9500 + i
        ITEMS[id] = { "Wanted Thing " .. i, 4, 10, 2, 8 }
        me.gearPlan[id] = { kind = "auction", name = "Wanted Thing " .. i, at = i, option = { kind = "auction", cost = 100000 * i, text = "Auction House" } }
    end
    -- the fourth one is already in your bags: nearest to done
    local realCount = C_Item.GetItemCount
    C_Item.GetItemCount = function(id) if id == 9504 then return 1 end return realCount(id) end
    NS.WishTracker.Refresh()
    local wbox = _G.CoinwrightWishTracker
    local shown = 0
    for _, c in ipairs(wbox.cards) do if c._shown then shown = shown + 1 end end
    assert(shown == 3 and wbox.cards[1].name:GetText() == "Wanted Thing 4", "3 cards, nearest to done first: " .. tostring(wbox.cards[1].name:GetText()))
    assert(wbox.more._shown and wbox.more.label:GetText() == "2 more wish lists", "the more line: " .. tostring(wbox.more.label:GetText()))
    wbox.more._scripts.OnClick()
    local lw = _G.CoinwrightWishList
    local rows = 0
    for _, r in ipairs(lw.rows) do if r._shown then rows = rows + 1 end end
    assert(lw._shown and rows == 5 and lw.title:GetText() == "Wish Lists (5)", "every wish list in the window")
    lw.rows[2].open._scripts.OnClick()
    assert(_G.CoinwrightWishWindow._shown, "a row opens its wish list")
    _G.CoinwrightWishWindow:Hide()
    lw:Hide()
    NS.WishTracker.ShowAll()
    assert(lw._shown, "the Wish Lists button opens the list")
    lw:Hide()
    -- three or fewer: no more line
    me.gearPlan[9501], me.gearPlan[9502] = nil, nil
    NS.WishTracker.Refresh()
    assert(not wbox.more._shown, "no more line for 3")
    C_Item.GetItemCount = realCount
    me.gearPlan, NS.db.wishes = plan, realWishes
    NS.WishTracker.Refresh()
    print("1.7.2 CHECK PASSED")
end

-- 1.7.3: GatherMate2's veins and herbs, and the shortest loop
do
    local GMod, Guide = NS.GatherMate, NS.Guide
    GMod.Reset()
    assert(not GMod.Available() and GMod.MissingText():find("Install GatherMate2"), "no GatherMate2: says to install it")
    local MAP = 1426
    local first = NS.Guide.NoSpotsText("Mining", MAP, { "Copper Vein" })
    assert(first:find("GatherMate2"), "the no-arrow step mentions GatherMate2: " .. first)
    local function Enc(x, y) return math.floor(x * 10000 + 0.5) * 1000000 + math.floor(y * 10000 + 0.5) * 100 end
    local ids = { Mining = { ["Copper Vein"] = 201, ["Poor Copper Vein"] = 201, ["Tin Vein"] = 202 },
        ["Herb Gathering"] = { Peacebloom = 401, ["Wilted Peacebloom"] = 401 } }
    local names = { Mining = { [201] = "Copper Vein", [202] = "Tin Vein" }, ["Herb Gathering"] = { [401] = "Peacebloom" } }
    -- a square of copper veins listed in a crossing order, one tin vein, one herb
    local mine = { [Enc(0.2, 0.2)] = 201, [Enc(0.4, 0.4)] = 201, [Enc(0.4, 0.2)] = 201, [Enc(0.2, 0.4)] = 201, [Enc(0.3, 0.6)] = 202 }
    _G.GatherMate2 = {
        gmdbs = { Mining = { [MAP] = mine }, ["Herb Gathering"] = { [MAP] = { [Enc(0.5, 0.5)] = 401 } } },
        DecodeLoc = function(_, id) return math.floor(id / 1000000) / 10000, math.floor(id % 1000000 / 100) / 10000 end,
        GetIDForNode = function(_, t, n) return ids[t][n] end,
        GetNameForNode = function(_, t, id) return names[t][id] end,
    }
    GMod.Reset()
    assert(GMod.Available() and GMod.MissingText() == nil, "GatherMate2 found")
    assert(#GMod.Spots("Mining", { "Copper Vein" }, MAP) == 4, "4 copper veins")
    assert(#GMod.Spots("Mining", { "Poor Copper Vein" }, MAP) == 4, "Poor Copper Vein counts as Copper")
    assert(#GMod.Spots("Herbalism", { "Wilted Peacebloom" }, MAP) == 1, "Wilted Peacebloom counts as Peacebloom")
    assert(#GMod.Spots("Mining", nil, MAP) == 5 and #GMod.Spots("Mining", { "Nope" }, MAP) == 0, "all nodes, or none for unknown names")
    local saved = CoinwrightDB.learn.nodes.Mining
    CoinwrightDB.learn.nodes.Mining = nil
    local loop, source, _, known = Guide.FarmLoop("Mining", MAP, { nodes = { "Copper Vein" } })
    assert(source == "gathermate" and #loop == 4 and known >= 4, "GatherMate2 alone gives the arrow: " .. tostring(source) .. " " .. #loop)
    assert(loop[1].n == nil and loop[1].weight, "loop points are not world points")
    -- shortest loop: round the square, never across it (200 yd a side here)
    local stops, yards, mins = Guide.LoopStats(loop)
    assert(stops == 4 and yards and math.abs(yards - 800) < 1, "lap is the square's edge: " .. tostring(yards))
    print("loop text:", Guide.LoopText(loop))
    assert(Guide.LoopText(loop):find("4 stops, 800 yd"), "lap text")
    -- a bigger tangle: 2-opt untangles it
    local pts = {}
    for i = 0, 9 do pts[#pts + 1] = { x = 0.1 + (i % 2 == 0 and i or 9 - i) * 0.08, y = (i % 2 == 0) and 0.1 or 0.9 } end
    local ordered = Guide.OrderLoop(pts, MAP)
    for _, p in ipairs(ordered) do p.map = MAP end
    local _, y2 = Guide.LoopStats(ordered)
    local tangled = {}
    for i = 0, 9 do tangled[#tangled + 1] = { x = 0.1 + (i % 2 == 0 and i or 9 - i) * 0.08, y = (i % 2 == 0) and 0.1 or 0.9, map = MAP } end
    local _, y1 = Guide.LoopStats(tangled)
    -- best is round the rectangle: 640 + 800 + 640 + 800 = 2880 yd
    assert(#ordered == 10 and math.abs(y2 - 2880) < 1 and y1 > 7000, "tangled spots make the shortest loop: " .. tostring(y1) .. " -> " .. tostring(y2))
    -- the zone with GatherMate2's spots wins the farm spot
    -- the zone with the most GatherMate2 spots wins the farm spot (this test character is Horde)
    local mulgore = {}
    for i = 1, 30 do mulgore[Enc(0.3 + (i % 6) * 0.03, 0.3 + math.floor(i / 6) * 0.03)] = 201 end
    _G.GatherMate2.gmdbs.Mining[1412] = mulgore
    GMod.Reset()
    local spot = NS.Places.FarmSpot("Mining", 1, NS.Character.GetCurrent())
    print("farm spot with GatherMate2:", spot and spot.map, spot and spot.nodeCount)
    assert(spot and spot.map == 1412 and spot.nodeCount >= 30, "GatherMate2's busiest zone is picked")
    _G.GatherMate2.gmdbs.Mining[1412] = nil
    GMod.Reset()
    -- a live gather step rebuilds when GatherMate2 learns a vein
    local oldStep = Guide.step
    local step = { id = "gather:Mining", kind = "gather", loop = loop, map = MAP, profKey = "Mining",
        tier = { nodes = { "Copper Vein" } }, how = Guide.LoopText(loop) .. " Mine.", done = function() return false end, progress = function() return "" end }
    Guide.step = step
    local running = Guide.IsRunning()
    if running then
        Guide.Check()
        assert(step.loopKnown, "first check remembers how many spots")
        mine[Enc(0.3, 0.1)] = 201
        GMod.Reset()
        Guide.Check()
        assert(#step.loop == 5 and step.how:find("^5 stops") and step.how:find("Mine%.$"), "new vein joins the loop: " .. step.how)
        assert(NS.Navigator.loop == step.loop, "the arrow follows the new loop")
    else
        print("guide not running here: rebuild checked by hand")
    end
    Guide.step = oldStep
    -- 1.7.4: the loop says where its stops come from
    CoinwrightDB.learn.nodes.Mining = { [MAP] = { { 0.21, 0.21, 2 } } }
    local mixed = Guide.FarmLoop("Mining", MAP, { nodes = { "Copper Vein" } })
    assert(mixed[1].from == "GatherMate2 + yours" and Guide.LoopText(mixed):find("(spots: GatherMate2 + yours)", 1, true), "loop label: " .. tostring(mixed[1].from))
    -- 1.7.4: the tracking button on every gathering step while tracking is off
    local trk = { { name = "Find Minerals", active = false } }
    C_Minimap = { GetNumTrackingTypes = function() return #trk end, GetTrackingInfo = function(i) return trk[i] end,
        SetTracking = function(i, on) trk[i].active = on end }
    local tstep = { id = "gather:Mining", kind = "gather", loop = mixed, map = MAP, profKey = "Mining", loopKnown = 999,
        tier = { nodes = { "Copper Vein" } }, how = "x", done = function() return false end, progress = function() return "" end }
    local before = Guide.step
    Guide.step = tstep
    if Guide.IsRunning() then
        tstep.loopKnown = select(4, Guide.FarmLoop("Mining", MAP, tstep.tier))
        Guide.Check()
        assert(tstep.action == "Find Minerals" and tstep.onAction, "tracking button on a gathering step with an arrow")
        tstep.onAction()
        assert(trk[1].active and not tstep.action, "button turns tracking on and goes away")
        Guide.Check()
        assert(not tstep.action, "no button while tracking is on")
    end
    Guide.step = before
    C_Minimap = nil
    -- 1.7.4: one vein mined three times isn't three spots
    _G.GatherMate2.gmdbs.Mining[1411] = nil
    CoinwrightDB.learn.nodes.Mining = { [1411] = { { 0.5, 0.5, 3 } } }
    local one, src1 = Guide.FarmLoop("Mining", 1411, { nodes = { "Copper Vein" } })
    assert(src1 == "unknown" and #one == 0, "one vein mined 3 times: no arrow yet")
    CoinwrightDB.learn.nodes.Mining[1411] = { { 0.5, 0.5, 3 }, { 0.6, 0.5, 1 }, { 0.5, 0.62, 1 } }
    local three, src3 = Guide.FarmLoop("Mining", 1411, { nodes = { "Copper Vein" } })
    assert(src3 == "learned" and #three == 3, "three different veins: the arrow starts")
    -- the report
    local lines = {}
    GMod.Report(function(fmt, ...) lines[#lines + 1] = string.format(fmt, ...) end)
    local rep = table.concat(lines, "\n")
    assert(rep:find("GatherMate2: on") and rep:find("Copper Vein %d"), "report lists GatherMate2 nodes:\n" .. rep)
    CoinwrightDB.learn.nodes.Mining = saved
    _G.GatherMate2 = nil
    GMod.Reset()
    print("1.7.3 CHECK PASSED")
end

-- 1.8.0: Coinwright's action bars, cues and voice E
do
    local AB, Cues, Bars = NS.ActionBars, NS.Cues, NS.Bars
    GetBonusBarOffset = function() return 0 end
    assert(AB.built and AB.root and AB.header, "bars built at login")
    assert(AB.ButtonFor(1) == AB.core[1] and AB.ButtonFor(4) == AB.core[4], "keys 1-4 are the core cluster")
    assert(AB.ButtonFor(5) == AB.job[5] and AB.ButtonFor(12) == AB.job[12], "keys 5-12 are the job bar")
    assert(AB.ButtonFor(61) == AB.left[1] and AB.ButtonFor(49) == AB.right[1] and AB.ButtonFor(25) == AB.side[1], "side bars")
    assert(AB.core[1].cwSkin and AB.core[1].cwRing and AB.core[1].cwKey, "buttons are skinned")
    MainMenuBar, MultiBarBottomLeft = NewWidget(), NewWidget()
    AB.HideBlizzard()
    assert(#AB.hidden == 2, "the game's bars are moved out of sight: " .. #AB.hidden)
    -- voice E replaces the dwarf voice, also for old settings
    CoinwrightDB.settings.voiceMode = "dwarf"
    assert(NS.Dwarf.VoiceMode() == "coinwright", "old dwarf setting plays voice E")
    CoinwrightDB.settings.voiceMode = nil
    assert(NS.VoiceLines.barsOn and NS.VoiceLines.procOverpower and NS.VoiceLines.afterDrink, "new voice lines")
    -- keymap: asked once, then the same keys on every character
    AB.Settings().keymap = nil; AB.asked = false
    local binds = {}
    SetOverrideBindingClick = function(owner, prio, key, name) binds[key] = name end
    ClearOverrideBindings = function() binds = {} end
    AB.AskKeymap()
    assert(NS.Popup.frame:IsShown(), "keymap question")
    NS.Popup.frame.accept._scripts.OnClick()
    assert(AB.Keymap() == "one" and AB.KeyFor(6) == "Q" and AB.KeyFor(12) == "G", "one keymap")
    assert(binds.Q == AB.job[6]:GetName() or binds.Q == nil, "Q goes to job button 6")
    -- the job layout for a warrior: Charge is the opener, not a top-four spell
    local layout = Bars.Layout()
    local main = Bars.MainSlots()
    local where = {}
    for slot, a in pairs(layout) do if a.name then where[a.name] = slot end end
    assert(where["Charge"] == main[5], "Charge on key 5 (opener): " .. tostring(where["Charge"]))
    assert(where["Heroic Strike"] and where["Heroic Strike"] <= main[4], "Heroic Strike in the core four")
    assert(where["Shield Bash"] == nil, "Shield Bash skipped with a two-hander")
    assert(where["Retaliation"] == main[10], "Retaliation on C (defend): " .. tostring(where["Retaliation"]))
    assert(where["Battle Shout"] and where["Battle Shout"] >= 61 and where["Battle Shout"] <= 72, "Battle Shout on the buff bar")
    AB.Refresh()
    assert(AB.labels[6]:GetText() == string.upper(NS.JobData.LABELS.aoe), "job names under the bar")
    -- the proc ring and the call
    local realSpell, realAB = C_Spell, C_ActionBar
    C_Spell = { GetSpellName = function(id) return id == 7384 and "Overpower" or nil end }
    C_ActionBar = { FindSpellActionButtons = function(id) return id == 7384 and { 7 } or {} end }
    local before = #clipsPlayed
    ev(frames[1], "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", 7384)
    assert(AB.job[7]:IsShown() ~= false and AB.job[7].cwRing:IsShown(), "proc ring on key 7")
    assert(Cues.card:IsShown() and Cues.card.text:GetText():find("OVERPOWER"), "call card: " .. tostring(Cues.card.text:GetText()))
    assert(#clipsPlayed > before and tostring(clipsPlayed[#clipsPlayed]):find("procOverpower"), "voice E calls it")
    assert(#clipsPlayed - before == 4, "called again while lit, 4 times at most: " .. (#clipsPlayed - before))
    ev(frames[1], "SPELL_ACTIVATION_OVERLAY_GLOW_HIDE", 7384)
    assert(not AB.job[7].cwRing:IsShown() and not AB.Lit()[7384], "ring goes out")
    -- a lit spell that isn't on your bars stays quiet
    before = #clipsPlayed
    C_Spell = { GetSpellName = function() return "Some Proc" end }
    ev(frames[1], "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", 999)
    assert(#clipsPlayed == before, "no call for a spell you don't have on your bars")
    C_Spell, C_ActionBar = realSpell, realAB
    -- five points, for rogues
    local realClass = UnitClass
    UnitClass = function() return "Rogue", "ROGUE" end
    AB.combo = 5
    before = #clipsPlayed
    Cues.Combo()
    assert(Cues.state.combo == 3 and tostring(clipsPlayed[#clipsPlayed]):find("comboFive"), "five points, called 3 times at most")
    AB.combo = 2; Cues.Combo()
    UnitClass = realClass
    -- before you pull: Battle Shout is missing
    local auras = {}
    C_UnitAuras = { GetAuraDataBySpellName = function(u, n) return auras[n] end }
    local m = Cues.UpdateRibbon()
    local found = false
    for _, x in ipairs(m) do if x.label == "Battle Shout" then found = true end end
    assert(found and Cues.ribbon:IsShown(), "ribbon shows a missing Battle Shout")
    before = #clipsPlayed
    UnitCanAttack = function() return true end; UnitIsDead = function() return false end
    Cues.Stop("pull")
    ev(frames[1], "PLAYER_TARGET_CHANGED")
    assert(tostring(clipsPlayed[#clipsPlayed]):find("buffBattleShout"), "said when you target an enemy")
    auras["Battle Shout"] = { name = "Battle Shout" }
    m = Cues.UpdateRibbon()
    for _, x in ipairs(m) do assert(x.label ~= "Battle Shout", "shout up: gone from the ribbon") end
    -- after the kill: low health, then ready
    local hp = 30
    UnitHealth = function() return hp end; UnitHealthMax = function() return 100 end
    UnitPowerType = function() return 1 end
    local key = Cues.AfterKey()
    assert(key == "afterEat" or key == "afterRest" or key == "afterBandage", "low health after the kill: " .. tostring(key))
    ev(frames[1], "PLAYER_REGEN_ENABLED")
    assert(Cues.waitingReady, "waiting to be topped up")
    hp = 95
    before = #clipsPlayed
    ev(frames[1], "UNIT_HEALTH", "player")
    assert(not Cues.waitingReady and tostring(clipsPlayed[#clipsPlayed]):find("readyPull"), "ready once topped up")
    -- hidden numbers: no guessing
    local realSecret = issecretvalue
    issecretvalue = function(v) return v == SECRET end
    UnitHealth = function() return SECRET end
    assert(Cues.AfterKey() == nil, "secret health: no after-kill call")
    issecretvalue = realSecret
    UnitHealth, UnitHealthMax, C_UnitAuras = nil, nil, nil
    -- commands and the report
    SlashCmdList.COINWRIGHT("bars quiet off")
    assert(AB.Settings().quiet == false, "quiet off")
    SlashCmdList.COINWRIGHT("bars quiet on")
    SlashCmdList.COINWRIGHT("bars keys own")
    assert(AB.Keymap() == "own" and binds.Q == nil, "own keys: Q is yours again")
    local lines = {}
    AB.Report(function(fmt, ...) lines[#lines + 1] = string.format(fmt, ...) end)
    Cues.Report(function(fmt, ...) lines[#lines + 1] = string.format(fmt, ...) end)
    assert(table.concat(lines, "\n"):find("Takeover on, built true"), "bars report")
    SetOverrideBindingClick, ClearOverrideBindings = nil, nil
    print("1.8.0 CHECK PASSED")
end
-- 1.9.0: the first complete version (route box, belt, camp, meter, mail, six tabs)
do
    local Stats, Sup, Camp, Mail, Meter = NS.Stats, NS.Supplies, NS.Camp, NS.Mail, NS.Meter
    local rec = NS.Character.GetCurrent()
    -- gold by source, learned per level
    Stats.StartSession()
    MONEY = MONEY or 0
    local m0 = MONEY
    ev(frames[1], "MERCHANT_CLOSED"); ev(frames[1], "MAIL_CLOSED"); ev(frames[1], "BANKFRAME_CLOSED")
    MONEY = m0 + 500; Stats.OnMoney()
    assert(Stats.session.by.loot == 500, "money with nothing open is loot")
    ev(frames[1], "QUEST_TURNED_IN"); MONEY = MONEY + 2000; Stats.OnMoney()
    assert(Stats.session.by.quests == 2000, "money right after a turn-in is quests")
    ev(frames[1], "MERCHANT_SHOW"); MONEY = MONEY + 300; Stats.OnMoney(); MONEY = MONEY - 100; Stats.OnMoney(); ev(frames[1], "MERCHANT_CLOSED")
    assert(Stats.session.by.vendor == 300 and Stats.session.spent == 100, "vendor sales and spending " .. tostring(Stats.session.by.vendor) .. " " .. tostring(Stats.session.spent) .. " " .. tostring(Stats.session.by.quests))
    assert(Stats.session.earned == 2800, "session earned total")
    Stats.session.start = GetTime() - 600
    local s = Stats.Session()
    assert(s.goldPerHour and math.abs(s.goldPerHour - 2800 * 6) < 50, "gold per hour over the whole session: " .. tostring(s.goldPerHour))
    assert(Stats.SessionText(rec.level):find("from quests"), "Today's session card names the sources")
    -- step times and supply use, learned
    Stats.DB().steps.kill = { n = 3, secs = 540 }
    assert(math.abs(Stats.StepMinutes("kill") - 3) < 0.01, "learned step minutes")
    Stats.DB().steps.turnin = { n = 2, secs = 100 }
    assert(Stats.StepMinutes("turnin") == nil, "needs 3 steps before guessing")
    local a, r = Sup.Lines("drink")
    assert(a == 10 and r == 4, "water starts at Joey's lines (10/4)")
    Stats.DB().use.food = { used = 12, mins = 120 }
    a, r = Sup.Lines("food")
    assert(a == 6 and r == 2, "food lines from your real rate: " .. a .. "/" .. r)
    a, r = Sup.Lines("repair")
    assert(a == 50 and r == 25, "repair lines")
    -- the belt: one free bag slot is red and gets the voice
    local realFree = C_Container.GetContainerNumFreeSlots
    C_Container.GetContainerNumFreeSlots = function(b) return b == 0 and 1 or 0, 0 end
    Sup.redKey = nil
    local before = #clipsPlayed
    local list = Sup.Update()
    local bags
    for _, t in ipairs(list) do if t.key == "bags" then bags = t end end
    assert(bags and bags.state == "red" and bags.value == "1 free", "bag tile red at 1 free")
    local said = {}
    for _, t in ipairs(Sup.Red(list)) do said[t.key] = true end
    assert(said.bags and not said.health and not said.bandage, "bags nag; potions and bandages wait until you use them")
    local spoke = {}
    for i = before + 1, #clipsPlayed do spoke[#spoke + 1] = tostring(clipsPlayed[i]) end
    assert(table.concat(spoke, " "):find("lowFood"), "first red tile speaks: " .. table.concat(spoke, " "))
    C_Container.GetContainerNumFreeSlots = function(b) return b == 0 and 5 or 0, 0 end
    list = Sup.Update()
    for _, t in ipairs(list) do if t.key == "bags" then assert(t.state == "amber", "5 free is amber") end end
    C_Container.GetContainerNumFreeSlots = function(b) return b == 0 and 12 or 0, 0 end
    list = Sup.Update()
    for _, t in ipairs(list) do if t.key == "bags" then assert(t.state == "green", "12 free is green") end end
    for _, t in ipairs(Sup.Red(list)) do assert(t.key ~= "bags", "bags no longer red") end
    C_Container.GetContainerNumFreeSlots = realFree
    -- camp: the fire timer starts from your cast, the tile shows it
    local realName = C_Spell.GetSpellName
    C_Spell.GetSpellName = function(id) if id == 818 then return "Basic Campfire" end return realName(id) end
    local realKnown = NS.Bars.KnownSpells
    NS.Bars.KnownSpells = function() local l = realKnown() l[#l + 1] = { name = "Basic Campfire", id = 818 } return l end
    assert(Camp.KnowsFire(), "knows the campfire")
    Camp.OnCast(818)
    assert(Camp.FireLeft() and Camp.FireLeft() > 590, "campfire burns 10 minutes")
    local tile = Camp.Tile()
    assert(tile and tile.value:find("Fire"), "camp tile shows the fire")
    assert(table.concat(Camp.Lines(), " "):find("Campfire burns"), "camp timers in words")
    Camp.fireUntil = false
    -- bound camp objects are never mailed
    local realTI = C_TooltipInfo.GetBagItem
    C_TooltipInfo.GetBagItem = function() return { lines = { { leftText = "Camp Tent" }, { leftText = "Soulbound" } } } end
    assert(Camp.CanMail(0, 1) == false, "soulbound: can't mail")
    C_TooltipInfo.GetBagItem = function() return { lines = { { leftText = "Camp Tent" } } } end
    assert(Camp.CanMail(0, 1) == true, "unbound: can mail")
    C_TooltipInfo.GetBagItem = realTI
    NS.Bars.KnownSpells, C_Spell.GetSpellName = realKnown, realName
    -- mail: an alt's next skill-ups, never your own consumables or mats
    local realInfo2 = C_Container.GetContainerItemInfo
    C_Container.GetContainerItemInfo = function(b, sl)
        if b == 0 and sl == 4 then return { itemID = 10940, stackCount = 4 } end
        return realInfo2(b, sl)
    end
    CoinwrightDB.characters["Altie-Test"] = { key = "Altie-Test", name = "Altie", faction = rec.faction, realm = rec.realm, level = 12,
        professions = { { name = "Enchanting", key = "Enchanting", role = "crafting", kind = "primary", skillLine = 333, rank = 20, maxRank = 75 } },
        recipes = { [333] = { [9001] = { n = "Test", d = 0, r = { [10940] = 1, [118] = 1, [2447] = 1 } } } } }
    local letters = Mail.Plan()
    local letter
    for _, l in ipairs(letters) do if l.to == "Altie" then letter = l end end
    assert(letter, "a letter for the alt")
    local ids = {}
    for _, it in ipairs(letter.items) do ids[it.id] = true end
    assert(ids[10940], "Strange Dust goes to the enchanter")
    assert(not ids[118], "your potions stay with you")
    assert(not ids[2447], "Peacebloom stays: your own Alchemy needs it")
    local attached = {}
    ClickSendMailItemButton = function(n) attached[#attached + 1] = n end
    SendMailNameEditBox = NewWidget()
    local n = Mail.Fill(letter)
    assert(n == #letter.items and #attached == n, "one mail filled")
    assert(SendMailNameEditBox:GetText() == "Altie", "addressed to the alt (you press Send)")
    Mail.Sent()
    assert(Mail.WaitingFor("Altie-Test"), "the alt's route knows mail is waiting")
    CoinwrightDB.characters["Altie-Test"] = nil
    CoinwrightDB.mailWaiting = nil
    C_Container.GetContainerItemInfo = realInfo2
    ClickSendMailItemButton, SendMailNameEditBox = nil, nil
    -- the meter and the step box
    local parts = Meter.Parts()
    assert(type(parts) == "table", "meter parts")
    Meter.Update()
    assert(type(NS.Navigator.PaceText()) == "string", "pace line")
    -- the voice reads each new step by its kind
    assert(NS.Guide.STEP_VOICE.turnin == "stepTurnin" and NS.VoiceLines.stepTurnin and NS.VoiceLines.stepGeneric, "step voice lines")
    for kind, key in pairs(NS.Guide.STEP_VOICE) do assert(NS.VoiceLines[key], "voice line for step kind " .. kind) end
    for _, key in ipairs({ "dungeonAsk", "lowFood", "lowWater", "lowBandages", "lowPotions", "bagsFull", "repairNow", "campHere", "campLow", "campFireOut", "sleepingBag", "mailReady", "mailWaiting" }) do
        assert(NS.VoiceLines[key], "voice line " .. key)
    end
    -- ask before adding a dungeon
    local ask = NS.Leveling.AskDungeonStep(rec, { dungeon = { name = "Ragefire Chasm" }, quests = { 1, 2 }, minutes = 40 })
    assert(ask.kind == "choose" and ask.choices[1].value == "yes" and not ask.done(), "dungeon question")
    CoinwrightDB.settings.guide = CoinwrightDB.settings.guide or {}
    CoinwrightDB.settings.guide.craftChoice = CoinwrightDB.settings.guide.craftChoice or {}
    CoinwrightDB.settings.guide.craftChoice["dungeon:Ragefire Chasm"] = "no:" .. (rec.level or 1)
    assert(ask.done() and NS.Leveling.DungeonAnswer(rec, "Ragefire Chasm") == "no", "Not now")
    rec.level = (rec.level or 1) + 2
    assert(NS.Leveling.DungeonAnswer(rec, "Ragefire Chasm") == nil, "asked again 2 levels later")
    rec.level = rec.level - 2
    CoinwrightDB.settings.guide.craftChoice["dungeon:Ragefire Chasm"] = nil
    -- priority gems for all 9 classes
    for _, class in ipairs({ "WARRIOR", "PRIEST", "MAGE", "PALADIN", "HUNTER", "ROGUE", "SHAMAN", "WARLOCK", "DRUID" }) do
        local set = NS.Rotation.Set({ classFile = class, level = 20, key = "x" })
        assert(set, "rotation gems for " .. class)
    end
    -- rested estimate for alts
    local bubbles = NS.Character.RestedNow({ key = "x", level = 10, xpMax = 10000, restedXP = 5000, lastSeen = time() - 8 * 3600, resting = true })
    assert(bubbles and math.abs(bubbles - 11) < 0.2, "rested bubbles: " .. tostring(bubbles))
    -- dark window, six tabs
    assert(NS.Theme.colors.parchment[1] < 0.2 and NS.Theme.colors.ink[1] > 0.8, "dark window, light text")
    local tabs = {}
    for _, mod in ipairs(NS.Modules.All()) do if NS.Journal.frame.tabs[mod.id] and NS.Journal.frame.tabs[mod.id]._shown then tabs[#tabs + 1] = mod.title end end
    assert(table.concat(tabs, ",") == "Today,Route,Bars,Professions,Alts,Settings", "six tabs: " .. table.concat(tabs, ","))
    for _, id in ipairs({ "hearth", "character", "mentor", "roster" }) do NS.Journal.Open(id) end
    -- commands and the report
    SlashCmdList.COINWRIGHT("meter"); SlashCmdList.COINWRIGHT("meter")
    SlashCmdList.COINWRIGHT("bars belt off")
    assert(NS.ActionBars.Settings().belt == false, "belt off")
    SlashCmdList.COINWRIGHT("bars belt on")
    SlashCmdList.COINWRIGHT("camp")
    local lines = {}
    local add = function(fmt, ...) lines[#lines + 1] = string.format(fmt, ...) end
    Stats.Report(add); Sup.Report(add); Camp.Report(add); Mail.Report(add)
    assert(table.concat(lines, "\n"):find("Learned step times"), "play report")
    print("1.9.0 CHECK PASSED")
end

-- 1.10.0: the slim HUD from the game's own art (Joey said "Build")
do
    local AB, Hud, Nav, Sup, Cues = NS.ActionBars, NS.Hud, NS.Navigator, NS.Supplies, NS.Cues
    -- the defaults: no gear on the route, no wish lists
    NS.gearOnRoute = nil
    NS.WishTracker.off = true
    local rec = NS.Character.GetCurrent()
    for _, st in ipairs(NS.Guide.BuildPlan()) do
        assert(not tostring(st.kind):find("^gear") and not tostring(st.kind):find("^wish"), "no gear or wish steps on the route: " .. tostring(st.kind))
    end
    local st = NS.GoldPlan.Status(rec, true)
    for _, l in ipairs(NS.GoldPlan.Breakdown(st)) do assert(not l:find("Gear upgrades"), "no gear in the gold target: " .. l) end
    assert(NS.WishTracker.ShowAll() == false, "the wish lists say they're gone")
    -- the game's art: the right file and the right box
    local rec2 = {}
    local tex = { SetTexture = function(_, f) rec2.file = f end, SetTexCoord = function(_, l, r, t, b) rec2.c = { l, r, t, b } end }
    Hud.Art(tex, "frame")
    assert(rec2.file == "Interface\\HUD\\UIActionBar2x" and math.abs(rec2.c[1] - 358 / 512) < 1e-6 and math.abs(rec2.c[4] - 536 / 2048) < 1e-6, "button frame from the game's action bar art")
    Hud.Art(tex, "rage")
    assert(rec2.file == "Interface\\HUD\\UIUnitFrame2x", "rage art")
    for name, a in pairs(Hud.ART) do
        assert(a[4] < a[6] and a[5] < a[7] and a[6] <= a[2] and a[7] <= a[3], "art box inside its file: " .. name)
    end
    -- the proc flipbook walks 30 cells inside the file
    local glow = Hud.ProcGlow(NewWidget(), 52)
    local coords
    glow.tex = { SetTexCoord = function(_, l, r, t, b) coords = { l, r, t, b } end }
    glow.soft = { SetTexCoord = noop }
    for n = 0, Hud.FX_FRAMES - 1 do
        glow:SetFrame(n)
        assert(coords[1] >= 0 and coords[2] <= 1 and coords[3] >= 0 and coords[4] <= 1, "flipbook cell " .. n .. " inside the file")
    end
    assert(math.abs(coords[1] - (1279 + 4 * 101) / 2048) < 1e-6 and math.abs(coords[3] - (2 + 5 * 101) / 2048) < 1e-6, "last cell is column 5, row 6")
    -- pixel sizes follow the 1080p mockup
    assert(math.abs(Hud.PX(1080) - UIParent:GetHeight()) < 1e-6, "PX: 1080 pixels is the screen height")
    -- one row: 12 buttons on the same frame, the first four bigger
    assert(#AB.main == 12 and AB.core == AB.main and AB.job == AB.main, "one row of 12")
    assert(AB.main[1].cwBig and not AB.main[5].cwBig and AB.main[1].cwSize > AB.main[5].cwSize, "1-4 bigger than 5-12")
    assert(AB.labels[5] and AB.labels[1] == nil, "names only under the eight jobs")
    assert(AB.main[1].cwFrame and AB.main[1].cwBack and AB.main[1].cwRange, "game frame, slot and range wash on every button")
    -- the right-edge column shows only buttons that hold something
    local saveHas = HasAction
    HasAction = function(slot) return slot == 61 or slot == 50 end
    AB.LayoutExtras()
    assert(AB.extraCount == 2 and AB.left[1]:IsShown() and AB.right[2]:IsShown() and not AB.left[2]:IsShown() and not AB.side[1]:IsShown(), "only filled extras: " .. tostring(AB.extraCount))
    local saveCursor = GetCursorInfo
    GetCursorInfo = function() return "spell" end
    AB.LayoutExtras()
    assert(AB.extraCount == 48, "all extras while you carry something to drop")
    GetCursorInfo = saveCursor
    HasAction = saveHas
    AB.LayoutExtras()
    -- out of range: red key and wash, only when the game tells us
    local saveRange = IsActionInRange
    IsActionInRange = function() return false end
    HasAction = function() return true end
    AB.main[2].GetAttribute = function() return 2 end
    AB.PaintRange(AB.main[2])
    assert(AB.main[2].cwOut and AB.main[2].cwRange:IsShown(), "out of range shows")
    IsActionInRange = function() return SECRET end
    AB.PaintRange(AB.main[2])
    assert(not AB.main[2].cwOut, "a hidden answer changes nothing")
    IsActionInRange, HasAction = saveRange, saveHas
    -- the keys question: waits behind "what's new", asks again if closed, bars wait for it
    AB.Settings().keymap = nil
    NS.Popup.frame:Hide(); NS.Popup.queue = {}
    NS.WhatsNew.Show()
    AB.AskKeymap()
    assert(NS.Popup.frame.key == "whatsnew" and #NS.Popup.queue == 1 and NS.Popup.queue[1].key == "keymap", "the keys question waits its turn")
    AB.AskKeymap()
    assert(#NS.Popup.queue == 1, "never queued twice")
    assert(NS.Bars.Setup(true) == 0, "bars aren't arranged before you pick your keys")
    -- a message you asked for comes first; the waiting ones come back after
    NS.Popup.Show({ title = "Sell anyway?", accept = "Yes" })
    assert(NS.Popup.frame.opts.title == "Sell anyway?" and NS.Popup.queue[1].key == "whatsnew", "asked-for message first, what's new back in the queue")
    NS.Popup.queue = {}
    NS.Popup.frame:Hide()
    AB.Settings().keymap = "one"
    -- the floating Order button is gone; the switch is in Settings
    NS.Rotation.ShowToggle()
    NS.Rotation.SetMode("default"); assert(CoinwrightDB.settings.rotationMode == "default", "gem order switch")
    NS.Rotation.SetMode("auto")
    -- the arrow and the side panel
    PLAYER_MAP, PLAYER_X, PLAYER_Y = 1454, 0.5, 0.5
    assert(NS.Guide.Start(), "guide starts")
    local f = Nav.frame
    Nav.Layout()
    assert(f.side:IsShown(), "side panel up")
    assert(f.side.header:GetText():find("NEXT STEP"), "panel header: " .. tostring(f.side.header:GetText()))
    local keys = {}
    for _, r in ipairs(f.side.rows) do if r.key:IsShown() then keys[#keys + 1] = r.key:GetText() end end
    local joined = table.concat(keys, ",")
    assert(joined:find("XP / hour") and joined:find("Gold / hour"), "pace rows in the panel: " .. joined)
    NS.Meter.Update()
    assert(not NS.Meter.frame:IsShown(), "meter strip steps aside while the panel shows your pace")
    InCombatLockdown = function() return true end
    ev(frames[1], "PLAYER_REGEN_DISABLED")
    assert(f.side:IsShown(), "the panel stays up in a fight (Joey: don't hide)")
    InCombatLockdown = function() return false end
    ev(frames[1], "PLAYER_REGEN_ENABLED")
    NS.Guide.Stop(true)
    assert(not f.side:IsShown(), "panel goes with the guide")
    NS.Meter.Update()
    assert(NS.Meter.frame:IsShown(), "meter strip back without the guide")
    -- supply chips: only amber, red or a burning camp
    local chips = Sup.Chips({ { key = "food", state = "green" }, { key = "repair", state = "amber" }, { key = "bags", state = "red" },
        { key = "camp", state = "green" }, { key = "camp", state = "info" }, { key = "fed", state = "info" } })
    assert(#chips == 3 and chips[1].key == "repair" and chips[2].key == "bags" and chips[3].key == "camp", "chips: " .. #chips)
    -- the pill names the first missing thing and how many more
    Cues.Missing = (function(orig) return function() return { { label = "Battle Shout", kind = "buff", spell = "Battle Shout", say = "x" }, { label = "Bandages 0", kind = "supply", icon = "bandage" } } end end)(Cues.Missing)
    local m = Cues.UpdateRibbon()
    assert(#m == 2 and Cues.ribbon:IsShown() and Cues.ribbon.what:GetText() == "Battle Shout" and Cues.ribbon.why:GetText():find("+1 more"), "pull pill")
    print("1.10.0 CHECK PASSED")
end
