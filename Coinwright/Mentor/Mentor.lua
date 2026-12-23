--[[
  Coinwright - Mentor: talents and training
  Learns your class trainer's list the first time you talk to them (no
  data to keep up to date by hand), then tells you on every level what's
  new, what it costs and where the trainer is. Adds a "Train all" button
  to the trainer window: one click by you, as Blizzard's rules require.

  Saved per character: CoinwrightDB.characters[key].training =
    { t = time, trainer = "Name", services = { { n, r, lvl, cost, used } } }
]]

local _, ns = ...
local D = ns.LevelingData

local Mentor = {}
ns.Mentor = Mentor

local function Safe(fn, ...)
    if type(fn) ~= "function" then return nil end
    local r = { pcall(fn, ...) }
    if not r[1] then return nil end
    return unpack(r, 2, table.maxn(r))
end

local function SpellName(spellID)
    if C_Spell and C_Spell.GetSpellName then
        local name = Safe(C_Spell.GetSpellName, spellID)
        if name then return name end
    end
    return (Safe(_G.GetSpellInfo, spellID))
end

---------------------------------------------------------------------------
-- Reading the trainer
---------------------------------------------------------------------------
local FILTERS = { "available", "unavailable", "used" }

local function IsClassTrainer()
    local tradeskill = Safe(_G.IsTradeskillTrainer)
    return not tradeskill
end

-- Reads the services the open trainer offers. With allFilters, every
-- filter is switched on while reading and your choices are put back
-- after (only the ones that had to change, so the window doesn't flicker).
-- Without it, only what the window shows now is read.
function Mentor.ReadTrainer(allFilters)
    if type(GetNumTrainerServices) ~= "function" then return nil end
    local changed = {}
    if allFilters then
        for _, f in ipairs(FILTERS) do
            local on = Safe(_G.GetTrainerServiceTypeFilter, f)
            if on ~= nil and not on then
                changed[#changed + 1] = f
                Safe(_G.SetTrainerServiceTypeFilter, f, 1)
            end
        end
        Safe(_G.ExpandTrainerSkillLine, 0)
    end
    local list = {}
    local count = Safe(GetNumTrainerServices) or 0
    for i = 1, count do
        local name, sub, kind = Mentor.ParseService(Safe(_G.GetTrainerServiceInfo, i))
        if name and kind ~= "header" then
            local lvl = Safe(_G.GetTrainerServiceLevelReq, i) or 0
            local cost = Safe(_G.GetTrainerServiceCost, i) or 0
            table.insert(list, { n = name, r = sub, lvl = lvl, cost = cost, kind = kind,
                used = kind == "used", ok = kind == "available", index = i })
        end
    end
    for _, f in ipairs(changed) do Safe(_G.SetTrainerServiceTypeFilter, f, 0) end
    return list
end

-- GetTrainerServiceInfo's returns differ between game versions: Classic
-- gives name, rank, category; WoW: Forever gives name, category, ...
-- Find the category wherever it is, and a rank only if there is one.
local CATEGORIES = { available = true, unavailable = true, used = true, header = true }
function Mentor.ParseService(name, ...)
    if not name then return nil end
    local kind, sub
    for i = 1, math.min(select("#", ...), 4) do
        local v = select(i, ...)
        if type(v) == "string" and CATEGORIES[v] then kind = kind or v
        elseif i == 1 and type(v) == "string" and v ~= "" then sub = v end
    end
    return name, sub, kind or "available"
end

local function Record(rec)
    rec = rec or ns.Character.GetCurrent()
    local t = rec and rec.training
    if t and not t.fixed then
        for _, s in ipairs(t.services or {}) do
            if s.r and CATEGORIES[s.r] then
                s.kind, s.r = s.r, nil
                s.used = s.used or s.kind == "used"
            end
        end
        t.level = t.level or rec.level
        t.fixed = true
    end
    return t
end

function Mentor.Learn()
    local rec = ns.Character.GetCurrent()
    if not rec or not IsClassTrainer() then return end
    local list = Mentor.ReadTrainer(true)
    if not list or #list == 0 then return end
    local saved = {}
    for _, s in ipairs(list) do
        saved[#saved + 1] = { n = s.n, r = s.r, lvl = s.lvl, cost = s.cost, used = s.used, kind = s.kind }
    end
    rec.training = { t = time(), trainer = UnitName("npc"), services = saved, level = rec.level }
    ns.Fire("TRAINING_UPDATED")
    return list
end

-- What you can learn now ({ list, totalCost }) and what's coming.
-- worthOnly: only the ones advised "Train" for your spec
function Mentor.Available(rec, worthOnly)
    local t = Record(rec)
    rec = rec or ns.Character.GetCurrent() or {}
    local out, total = {}, 0
    if not t then return out, 0 end
    local level, readAt = rec.level or 1, t.level or 0
    for _, s in ipairs(t.services) do
        if Mentor.CanLearnNow(s, level, readAt) and (not worthOnly or Mentor.Advice(s.n, rec) == "train") then
            out[#out + 1] = s
            total = total + (s.cost or 0)
        end
    end
    table.sort(out, function(a, b) return a.lvl < b.lvl end)
    return out, total
end

-- Learnable now: the trainer said "available", or it was only waiting
-- for a level you've reached since. "Unavailable" below the level you had
-- when the list was read means something else blocks it (a talent you
-- don't have, an earlier rank), so it isn't counted.
function Mentor.CanLearnNow(s, level, readAt)
    if s.used or s.kind == "used" or s.r == "used" then return false end
    if s.lvl > level then return false end
    local kind = s.kind or (CATEGORIES[s.r or ""] and s.r) or "available"
    if kind == "available" then return true end
    return kind == "unavailable" and s.lvl > (readAt or 0)
end

function Mentor.Upcoming(rec, levels)
    local t = Record(rec)
    rec = rec or ns.Character.GetCurrent() or {}
    local out = {}
    if not t then return out end
    local level = rec.level or 1
    for _, s in ipairs(t.services) do
        if not s.used and s.kind ~= "used" and s.lvl > level and s.lvl <= level + (levels or 2) then out[#out + 1] = s end
    end
    table.sort(out, function(a, b) return a.lvl < b.lvl end)
    return out
end

function Mentor.HasTrainerList(rec) return Record(rec) ~= nil end

-- Names of the spells in your spellbook (cached briefly).
local knownNames, knownAt = nil, 0
local function KnowsName(name)
    if not ns.Bars or not name then return false end
    if not knownNames or (GetTime and GetTime() - knownAt > 5) then
        knownNames = {}
        for _, sp in ipairs(ns.Bars.KnownSpells()) do if sp.name then knownNames[sp.name] = true end end
        knownAt = GetTime and GetTime() or 0
    end
    return knownNames[name] == true
end

function Mentor.Describe(s)
    if s.r and not CATEGORIES[s.r] then return s.n .. " (" .. s.r .. ")" end
    -- Forever's trainer gives no rank: a spell you already have is a stronger rank
    if KnowsName(s.n) then return s.n .. " (stronger rank; you have it)" end
    return s.n
end

-- A spell you just learned crosses it off the list.
local function MarkLearned(spellID)
    local t = Record()
    local name = spellID and SpellName(spellID)
    if not t or not name then return end
    local best
    for _, s in ipairs(t.services) do
        if not s.used and s.n == name and (not best or s.lvl < best.lvl) then best = s end
    end
    if best then
        best.used = true
        ns.Fire("TRAINING_UPDATED")
    end
end

---------------------------------------------------------------------------
-- Talent points
---------------------------------------------------------------------------
function Mentor.UnspentTalents()
    local readers = {
        function() return GetUnspentTalentPoints() end,
        function() return (UnitCharacterPoints("player")) end,
    }
    for i = 1, #readers do
        local v = Safe(readers[i])
        if type(v) == "number" and ns.IsReadable(v) then return v end
    end
end

function Mentor.Builds(rec)
    rec = rec or ns.Character.GetCurrent() or {}
    return D.builds[rec.classFile or ""]
end

function Mentor.OpenTalents()
    if InCombatLockdown and InCombatLockdown() then return end
    if PlayerSpellsUtil and PlayerSpellsUtil.ToggleClassTalentOrSpecFrame then
        if Safe(PlayerSpellsUtil.ToggleClassTalentOrSpecFrame) ~= nil then return end
    end
    Safe(_G.TalentFrame_LoadUI)
    Safe(_G.ToggleTalentFrame)
end

function Mentor.GoToTrainer(rec)
    rec = rec or ns.Character.GetCurrent() or {}
    local place = ns.Places.Find("class:" .. (rec.classFile or ""), rec)
    if place then ns.Navigator.Start(place) end
    return place
end

---------------------------------------------------------------------------
-- Advice: Train / Later / Skip for your spec
---------------------------------------------------------------------------
local VERDICT_TEXT = { train = "Train", later = "Later", skip = "Skip" }
Mentor.VERDICT_TEXT = VERDICT_TEXT

-- verdict ("train"/"later"/"skip"), reason, bar slot kind
function Mentor.Advice(name, rec)
    rec = rec or ns.Character.GetCurrent() or {}
    local class = ns.TrainingData and ns.TrainingData.spells[rec.classFile or ""]
    local e = class and name and class[name]
    if not e then return "train", "Coinwright has no advice for this one yet, so it's safest to learn it", "utility", true end
    local spec = ns.Profile and ns.Profile.Get(rec).spec
    local o = spec and e[spec]
    if o then return o[1], o[2], e[1] end
    return e[2], e[3], e[1]
end

function Mentor.AdviceLine(name, rec)
    local v, why = Mentor.Advice(name, rec)
    return VERDICT_TEXT[v] .. ": " .. why, v
end

---------------------------------------------------------------------------
-- The "Train all" button on the trainer window
---------------------------------------------------------------------------
local button

local function TrainAll()
    local list = Mentor.ReadTrainer() or {}
    -- last to first, so a learned skill leaving the list can't shift the
    -- position of the ones still to buy
    table.sort(list, function(a, b) return a.index > b.index end)
    local money, bought, spent = GetMoney(), 0, 0
    local left = 0
    for _, s in ipairs(list) do
        if s.ok and Mentor.Advice(s.n) ~= "train" then
            left = left + 1
        elseif s.ok and (s.cost or 0) <= money - spent then
            Safe(_G.BuyTrainerService, s.index)
            bought, spent = bought + 1, spent + (s.cost or 0)
        end
    end
    if bought > 0 then
        ns.Print(string.format("Trained %d skill%s for %s.%s", bought, bought == 1 and "" or "s", ns.FormatMoney(spent),
            left > 0 and string.format(" Left %d marked Later or Skip (see the list beside the trainer).", left) or ""))
        ns.Dwarf.Say("trainReady", true)
    else
        ns.Print("Nothing new you can afford here right now.")
    end
    C_Timer.After(0.5, function() Mentor.Learn(); Mentor.UpdateButton() end)
end

function Mentor.UpdateButton()
    if not button then return end
    local list = Mentor.ReadTrainer() or {}
    local n, cost = 0, 0
    for _, s in ipairs(list) do
        if s.ok and Mentor.Advice(s.n) == "train" then n, cost = n + 1, cost + (s.cost or 0) end
    end
    button.label:SetText(n > 0 and string.format("Train the %d worth it  (%s)", n, ns.FormatMoney(cost)) or "Nothing worth training now")
    button:SetDimmed(n == 0)
end

local function ShowButton()
    if not ns.db.settings.trainAllButton or not IsClassTrainer() then return end
    if not button then
        button = ns.Widgets.Button(UIParent, "", 230, TrainAll)
        button:SetFrameStrata("DIALOG")
    end
    button:ClearAllPoints()
    local host = _G.ClassTrainerFrame
    if host and host.IsShown and host:IsShown() then
        button:SetParent(host)
        button:SetPoint("TOP", host, "BOTTOM", 0, -4)
    else
        button:SetParent(UIParent)
        button:SetPoint("TOP", UIParent, "TOP", 0, -120)
    end
    button:SetFrameStrata("DIALOG")
    Mentor.UpdateButton()
    button:Show()
end
Mentor.ShowButton = ShowButton
function Mentor.Button() return button end

ns.RegisterEvent("TRAINER_SHOW", function()
    C_Timer.After(0.2, function()
        if not IsClassTrainer() then return end
        Mentor.Learn()
        ShowButton()
        if ns.TrainerAdvice then ns.TrainerAdvice.Show() end
    end)
end)
ns.RegisterEvent("TRAINER_UPDATE", function()
    if button and button:IsShown() then Mentor.UpdateButton() end
    if ns.TrainerAdvice then ns.TrainerAdvice.Refresh() end
end)
ns.RegisterEvent("TRAINER_CLOSED", function()
    if button then button:Hide() end
    if ns.TrainerAdvice then ns.TrainerAdvice.Hide() end
end)
for _, event in ipairs({ "LEARNED_SPELL_IN_SKILL_LINE", "LEARNED_SPELL_IN_TAB" }) do
    ns.RegisterEvent(event, function(_, spellID) MarkLearned(spellID) end)
end

---------------------------------------------------------------------------
-- The level-up card
---------------------------------------------------------------------------
function Mentor.LevelUpLines(rec, level)
    local lines = {}
    local new, cost = {}, 0
    for _, s in ipairs((Mentor.Available(rec, true))) do
        new[#new + 1] = Mentor.Describe(s)
        cost = cost + (s.cost or 0)
    end
    if #new > 0 then
        lines[#lines + 1] = string.format("|cff8ef0b5New at your class trainer:|r %s, %s in all.", table.concat(new, ", "), ns.FormatMoney(cost))
    elseif not Mentor.HasTrainerList(rec) and level >= 2 then
        lines[#lines + 1] = "Visit your class trainer: there may be new skills. I'll read their list and tell you what's new from then on."
    end
    if level >= D.talentLevel then
        local spare = Mentor.UnspentTalents()
        local b = Mentor.Builds(rec)
        local tip = b and string.format(" For leveling, most guides pick %s (%s).", b.leveling[1], b.leveling[2]) or ""
        lines[#lines + 1] = (spare and spare > 1 and string.format("You have %d talent points to spend.", spare)
            or "A new talent point to spend.") .. tip
    end
    for _, d in ipairs(D.dungeons) do
        if d.min - 1 == level and (not d.side or d.side == rec.faction) then
            lines[#lines + 1] = string.format("You're ready for |cffd8c8a8%s|r in %s (levels %d to %d).", d.name, d.zone, d.min, d.max)
        end
    end
    if level == D.dualSpec.level then
        lines[#lines + 1] = "Level 40! Riding and dual spec are now on sale. Your Ledger has the saving plan."
    elseif level == D.maxLevel then
        lines[#lines + 1] = "Level 60! Time to get ready for dungeons and raids."
    end
    return lines
end

local pendingLevel
local function ShowCard()
    local level = pendingLevel
    pendingLevel = nil
    if not level or not ns.db.settings.levelCard then return end
    local rec = ns.Character.GetCurrent()
    if not rec then return end
    local lines = Mentor.LevelUpLines(rec, level)
    if #lines == 0 then return end
    local place = ns.Places.Find("class:" .. (rec.classFile or ""), rec)
    local wantsTrainer = #(Mentor.Available(rec, true)) > 0 or not Mentor.HasTrainerList(rec)
    ns.Popup.Show({
        title = "Level " .. level .. "!",
        text = table.concat(lines, "\n\n"),
        dwarf = "levelUp",
        accept = (place and wantsTrainer) and "Guide me to my trainer" or "Thanks",
        onAccept = (place and wantsTrainer) and function() Mentor.GoToTrainer(rec) end or nil,
        cancel = (place and wantsTrainer) and "Later" or nil,
    })
end
Mentor.ShowLevelCard = function(level) pendingLevel = level; ShowCard() end

ns.RegisterEvent("PLAYER_LEVEL_UP", function(_, newLevel)
    pendingLevel = newLevel
    C_Timer.After(3, function()
        if InCombatLockdown and InCombatLockdown() then return end -- shown when combat ends
        ShowCard()
    end)
end)
ns.RegisterEvent("PLAYER_REGEN_ENABLED", function()
    if pendingLevel then C_Timer.After(1, ShowCard) end
end)

---------------------------------------------------------------------------
-- Next steps for the Hearth
---------------------------------------------------------------------------
local M = ns.Modules.Get("mentor")
function M.NextSteps(rec)
    local steps = {}
    local level = rec.level or 1
    local spare = level >= D.talentLevel - 1 and Mentor.UnspentTalents()
    if spare and spare > 0 then
        local b = Mentor.Builds(rec)
        steps[#steps + 1] = { score = 95, icon = "Interface\\Icons\\Ability_Marksmanship",
            text = string.format("Spend %d talent point%s", spare, spare == 1 and "" or "s"),
            why = b and string.format("For leveling, most guides pick %s (%s). See the Mentor tab.", b.leveling[1], b.leveling[2])
                or "Pick talents that help you kill faster while leveling.",
            button = "Open talents", action = Mentor.OpenTalents }
    end
    local new, cost = Mentor.Available(rec, true)
    if #new > 0 then
        local short = (rec.money or 0) < cost
        steps[#steps + 1] = { score = short and 55 or 90, icon = "Interface\\Icons\\INV_Misc_Book_09",
            text = string.format("Train %d new skill%s (%s)", #new, #new == 1 and "" or "s", ns.FormatMoney(cost)),
            why = short and "You're a bit short of gold for all of them: train the ones you use most first."
                or "Your class trainer has new skills for your level. New skills make leveling faster.",
            button = "Guide me", action = function() Mentor.GoToTrainer(rec) end }
    elseif not Mentor.HasTrainerList(rec) and level >= 2 then
        steps[#steps + 1] = { score = 70, icon = "Interface\\Icons\\INV_Misc_Book_09",
            text = "Visit your class trainer",
            why = "There may be new skills for you. Once you've talked to them, I'll know their whole list and tell you what's new on every level.",
            button = "Guide me", action = function() Mentor.GoToTrainer(rec) end }
    end
    return steps
end
