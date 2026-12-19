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
        SetFont = function() return true end, IsShown = function(self) return rawget(self, "_shown") end,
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
C_Timer = { After = function(_, fn) fn() end }
C_AddOns = { GetAddOnMetadata = function() return "0.1.1" end }
SOUNDKIT = {}
PlaySound = noop
SetPortraitTexture = noop
geterrorhandler = function() return function(e) error(e, 2) end end
time = os.time
GetCursorPosition = function() return 50, 60 end
function UnitFullName() return "Joey", nil end
function UnitName() return "Joey" end
function GetNormalizedRealmName() return nil end
function UnitClass() return "Warrior", "WARRIOR" end
function UnitRace() return "Orc" end
function UnitSex() return 2 end
function UnitLevel() return 23 end
function UnitFactionGroup() return "Horde", "Horde" end
function GetMoney() return 1234567 end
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
print("SMOKE TEST PASSED")
