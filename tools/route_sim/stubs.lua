-- Offline smoke test: loads the addon with stubbed WoW APIs, fires the
-- login events and opens every journal page. Catches typos and nil errors.
-- Run from repo root:  lua5.1 tools/smoke_test.lua
local ADDON_DIR = (os.getenv("COINWRIGHT_DIR") or "/home/user/coinwright") .. "/Coinwright/"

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

frames = {}
function CreateFrame(kind, name, parent, template)
    local f = NewWidget()
    if name then _G[name] = f end
    frames[#frames + 1] = f
    return f
end
UIParent, Minimap, GameTooltip = NewWidget(), NewWidget(), NewWidget()
UISpecialFrames, SlashCmdList = {}, {}
TIMERS = {}
C_Timer = { After = function(d, fn) if d < 60 then TIMERS[#TIMERS+1] = fn end end, NewTicker = function() return { Cancel = function() end } end }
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
function GetNormalizedRealmName() return nil end
function UnitClass() return P.className, P.classFile, P.classId end
function UnitRace() return P.race, P.raceFile, P.raceId end
function UnitSex() return 2 end
function UnitLevel() return SIM_LEVEL end
function UnitFactionGroup() return P.faction, P.faction end
MONEY = 0
function GetMoney() return MONEY end
REPUTATION = 5
C_Reputation = { GetFactionDataByID = function(id) assert(id == 76, "orc home city") return { reaction = REPUTATION } end }
IsPlayerSpell = function() return false end
function GetRealZoneText() return "Somewhere" end
function GetProfessions() return nil end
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

