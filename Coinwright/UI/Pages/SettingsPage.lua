--[[
  Coinwright - Settings
  Six sections, each option with a plain title and one sentence on what
  it does. A search box at the top filters the list as you type, and
  every section has its own "Reset" back to the recommended values.
]]

local _, ns = ...
local T = ns.Theme
local C = T.colors
local Rules = ns.Rules

local page = {
    id = "settings",
    module = "settings",
    title = "Settings",
    order = 60,
    tooltip = "Every option, in plain words, with a search box.",
    voice = "settings",
}

local function S() return ns.db.settings end
local function DwarfSettings() return ns.db.settings.dwarf end
local function Money(v) return ns.FormatMoney(v) end
local function Pct(v) return v .. "%" end

local function VoiceIndex()
    local voices = ns.Dwarf.GetVoices()
    local current = ns.Dwarf.GetVoice()
    for i, v in ipairs(voices) do
        if current and v.voiceID == current.voiceID then return i end
    end
    return 1
end

-- Shorthand for options stored straight in ns.db.settings.
local function Setting(key, default)
    return function() local v = S()[key]; if v == nil then return default end return v end,
           function(v) S()[key] = v end, default
end
local function Rule(key)
    return function() return Rules.Get(key) end, function(v) Rules.Set(key, v) end, Rules.DEFAULTS[key]
end
local function ProfileFlag(key)
    return function() local p = ns.Profile.Get(); return p and p[key] end,
           function(v) ns.Profile.Set(key, v) end
end

local function Toggle(title, desc, get, set, default)
    return { kind = "toggle", title = title, desc = desc, get = get, set = set, default = default }
end
local function Stepper(def)
    def.kind = "stepper"
    if def.rule then
        def.get, def.set = Rule(def.rule)
        def.default = Rules.DEFAULTS[def.rule]
    end
    return def
end

local SECTIONS = {
    {
        title = "Guide & route",
        rows = {
            Toggle("Resume-guide tab", "When you close or pause the guide, a green tab on the left edge of the screen takes you straight back to your step.",
                function() return S().resumeTabOn ~= false end,
                function(v) S().resumeTabOn = v; ns.ResumeTab.Update() end, true),
            { kind = "info", title = "Resume key", desc = "Press this key to pause or resume the guide. Change it under Esc > Options > Keybindings > AddOns > Coinwright.",
              text = function() return ns.ResumeTab.KeyText() end },
            Toggle("Map pin", "The travel arrow also puts a pin on the world map where it is taking you.",
                function() return S().travel.pin end, function(v) S().travel.pin = v end, true),
            Toggle("Accept and hand in quests for me", "Talking to a quest giver accepts the route's quests and hands in finished ones. Hold Shift to do it yourself. This character only.",
                ProfileFlag("autoQuest")),
            Toggle("Farm when behind on gold", "Coinwright works out the gold you'll want at your level (spells, gear, food and potions, profession ranks, riding). Below 90% of it, the arrow takes you farming with your gathering profession until you're back to 100%.",
                function() return S().goldFarm ~= false end, function(v) S().goldFarm = v; ns.GoldPlan.Invalidate(); ns.Guide.Invalidate() end, true),
            { kind = "info", title = "Gold target now", desc = "Your gold plus junk, against what you'll want at this level.",
              text = function() return ns.GoldPlan.Line() end },
            Toggle("Detour for herbs and ore", "On the way to a step, the arrow bends through herb and ore spots up to about a minute away, only when they lie towards where you're going. This character only.",
                ProfileFlag("gather")),
            Toggle("Profession advice pop-up", "From level 5, suggests the best professions for your class and race, and takes you to the trainer if you accept.",
                function() return S().profAdvice ~= false end, function(v) S().profAdvice = v end, true),
            { kind = "button", title = "Suggest my professions", desc = "Shows the profession advice again, with the reasons.",
              label = "Suggest", run = function() ns.GoldPlan.ShowPick(nil, true) end },
            Toggle("Suggest quests to abandon", "A pop-up names quests in your log that are no longer worth your time. Nothing is ever abandoned without your click. This character only.",
                ProfileFlag("abandonPopup")),
        },
    },
    {
        title = "Looks & text",
        rows = {
            { kind = "slider", title = "Text size", desc = "Makes every Coinwright text bigger or smaller. 130% is the recommended size.",
              min = T.MIN_SCALE, max = T.MAX_SCALE, step = 0.05, default = T.DEFAULT_SCALE,
              get = function() return T.Scale() end,
              set = function(v) S().textScale = v; T.Rescale(); ns.Fire("TEXT_SCALE_CHANGED") end,
              fmt = function(v) return math.floor(v * 100 + 0.5) .. "%" end },
            Stepper({ title = "Font", desc = "Both are made to be easy to read, also with dyslexia. Pick the one that feels clearest to you.",
                cycle = { "lexend", "atkinson" }, default = "lexend",
                get = function() return S().fontSet or "lexend" end,
                set = function(v) S().fontSet = v; T.Rescale(); ns.Fire("TEXT_SCALE_CHANGED") end,
                fmt = function(v) return T.fontSets[v] and T.fontSets[v].name or v end }),
            Toggle("Speaking badge", "A small badge in your class colour shows beside what Coinwright says and pulses while it talks.",
                function() return DwarfSettings().portrait ~= false end,
                function(v) DwarfSettings().portrait = v; ns.Portrait.UpdateAll() end, true),
            Toggle("Spoken lines as text", "What Coinwright says also shows as text in chat and on cards.",
                function() return DwarfSettings().text end, function(v) DwarfSettings().text = v end, true),
            Toggle("Coinwright's action bars", "Coinwright's bars replace the game's: four big buttons under your character, the job bar at the bottom, all in your class colour. Takes effect after /reload.",
                function() return ns.ActionBars.Settings().takeover ~= false end,
                function(v) ns.ActionBars.Settings().takeover = v; ns.Print("Type /reload to switch bars.") end, true),
            Toggle("Same keys on every character", "1-4 your top four, 5 opener, Q area, E big hit, R interrupt, F escape, C defend, T bandage, G eat or drink. Off: your own keys.",
                function() return ns.ActionBars.Keymap() == "one" end,
                function(v) ns.ActionBars.SetKeymap(v and "one" or "own") end, false),
            Toggle("Quiet bars", "Out of combat the bars fade. Mouse over them or start a fight and they come back.",
                function() return ns.ActionBars.Settings().quiet ~= false end,
                function(v) ns.ActionBars.Settings().quiet = v; ns.ActionBars.Quiet() end, true),
            Toggle("Spoken cues", "Procs, five combo points, missing buffs and low supplies before a pull, and drink or eat after the kill. Repeated until it's done.",
                function() return ns.Cues.On() end,
                function(v) ns.ActionBars.Settings().cues = v; if not v and ns.Cues.ribbon then ns.Cues.ribbon:Hide() end end, true),
            Toggle("Meter on screen", "A small strip with your XP and gold per hour this session, time to your next level and your gold target.",
                function() return not (S().meter and S().meter.shown == false) end,
                function(v) S().meter = S().meter or {}; S().meter.shown = v; ns.Meter.Update() end, true),
            Toggle("Supply belt", "Tiles above your bars between fights: food, water, bandages, potions, repair, bag space, rested XP, Well Fed, camp and Hearthstone. Red ones are said out loud once a minute until fixed.",
                function() return ns.Supplies.On() end,
                function(v) ns.ActionBars.Settings().belt = v; ns.Supplies.Update() end, true),
            Toggle("Read each new step", "The voice says what kind of step is next (\"Next up: hand it in\") when a step starts.",
                function() return S().readSteps ~= false end, function(v) S().readSteps = v end, true),
            Toggle("Read the step's words", "Also reads the step's title with the game's own text-to-speech voice (a different voice from Coinwright's).",
                function() return S().readStepWords == true end, function(v) S().readStepWords = v end, false),
            Toggle("Minimap button", "The coin by the minimap. Left-click opens the journal, or resumes a paused guide.",
                function() return not S().minimap.hide end,
                function(v) S().minimap.hide = not v; ns.MinimapButton.UpdateVisibility() end, true),
        },
    },
    {
        title = "Pop-ups & sounds",
        rows = {
            Stepper({ title = "Coinwright's voice", desc = "Coinwright's own recorded voice (voice E, American English), your computer reading aloud, or silent.",
                cycle = { "coinwright", "tts", "off" }, default = "coinwright",
                get = function() return ns.Dwarf.VoiceMode() end,
                set = function(v) DwarfSettings().voiceMode = v; ns.Dwarf.Say("greeting", true) end,
                fmt = function(v) return ({ coinwright = "Voice E", tts = "Read aloud", off = "Silent" })[v] or v end }),
            Stepper({ title = "Read-aloud voice", desc = "Which of your computer's voices reads aloud (only used with \"Read aloud\").",
                step = 1, min = 1, max = 20, default = 1,
                get = VoiceIndex,
                set = function(i)
                    local voices = ns.Dwarf.GetVoices()
                    local v = voices[math.min(i, #voices)]
                    if v then DwarfSettings().voice = v.voiceID end
                    ns.Dwarf.Say("greeting", true)
                end,
                fmt = function(i)
                    local v = ns.Dwarf.GetVoices()[i]
                    return v and (v.name or ("Voice " .. i)):gsub("^Microsoft ", ""):sub(1, 14) or "none"
                end }),
            Stepper({ title = "Read-aloud speed", desc = "Lower is deeper and slower.", step = 1, min = -10, max = 10, default = -2,
                get = function() return DwarfSettings().rate or -2 end,
                set = function(v) DwarfSettings().rate = v; ns.Dwarf.Say("greeting", true) end,
                fmt = tostring }),
            Toggle("Level-up card", "When you level up, a card shows what's new at your trainer.", Setting("levelCard", true)),
            Toggle("Game patch reminder", "After a game patch, reminds you to check for a new Coinwright.",
                function() return S().updateReminders ~= false end, function(v) S().updateReminders = v end, true),
            Stepper({ title = "Feedback reminder", desc = "How often a pop-up offers to copy a report for Claude. Never in combat.",
                cycle = { 30, 60, 120, 0, 15 }, default = 30,
                get = function() return S().feedbackMinutes or 0 end,
                set = function(v) S().feedbackMinutes = v end,
                fmt = function(v) return v == 0 and "off" or (v .. " min") end }),
        },
    },
    {
        title = "Gold & auction house",
        rows = {
            Stepper({ rule = "minMargin", title = "List it: lowest profit margin", desc = "\"List it!\" needs at least this much profit over the cost of the materials.", step = 5, min = 0, max = 300, fmt = Pct }),
            Stepper({ rule = "minProfit", title = "List it: lowest profit per item", desc = "\"List it!\" also needs at least this much profit on each item.", step = 1000, min = 0, max = 10000000, fmt = Money }),
            Stepper({ rule = "vendorMultiple", title = "List it: beat the vendor by", desc = "Only list when the auction price is this many times what a vendor pays.", step = 0.25, min = 1, max = 5, fmt = function(v) return string.format("%.2fx", v) end }),
            Stepper({ rule = "thinMargin", title = "Thin margin shown from", desc = "Crafts with a margin between this and the List-it margin are marked \"Thin\".", step = 1, min = 0, max = 50, fmt = Pct }),
            Stepper({ rule = "maxExpires", title = "Vendor after expired auctions", desc = "After this many auctions expire unsold, Coinwright says to vendor the item.", step = 1, min = 1, max = 20, fmt = tostring }),
            Stepper({ rule = "deMargin", title = "Disenchant when it beats selling by", desc = "Say \"Disenchant\" when the enchanting materials are worth this much more than the item.", step = 5, min = 0, max = 200, fmt = Pct }),
            Stepper({ rule = "batchGold", title = "Hide crafts earning less per batch", desc = "Crafts whose whole batch earns less than this are hidden from the Market page.", step = 1, min = 0, max = 500, fmt = function(v) return v == 0 and "off" or (v .. "g") end }),
            Stepper({ rule = "batchSize", title = "Batch size", desc = "How many you usually craft at once.", step = 1, min = 1, max = 50, fmt = tostring }),
            Stepper({ rule = "postHours", title = "Auction length", desc = "Your usual auction length (it changes the deposit).", cycle = { 2, 8, 24 }, fmt = function(v) return v .. " hours" end }),
            Stepper({ rule = "undercut", title = "Undercut by", desc = "How much below the cheapest listing Coinwright suggests posting.", step = 1, min = 0, max = 10000, fmt = Money }),
            Toggle("Show crafts not worth it", "The Market page also lists crafts that lose money, greyed out.", Rule("showAllCrafts")),
            Toggle("Fill in the sell price", "When you right-click an item to sell at the Auction House, Coinwright's price is filled in.", Setting("fillPrice", true)),
            Toggle("Prices on tooltips", "Item tooltips show Coinwright's price and advice.", Setting("tooltip", true)),
            Toggle("Scan reminders", "In Auction House towns, reminds you to scan prices every 15 minutes.", Setting("scanReminders", true)),
            Toggle("Let Mastercraft lead levelling", "If Mastercraft is installed, its profession levelling advice is used instead of Coinwright's.", Rule("deferMastercraft")),
        },
    },
    {
        title = "Bags & gear",
        rows = {
            Toggle("Put on upgrades by myself", "When an upgrade for your spec reaches your bags, Coinwright puts it on (out of combat) and says why. Bind on Equip items always ask first.",
                function() return S().autoEquip ~= false end, function(v) S().autoEquip = v end, true),
            Toggle("Gear reminders", "When you level up or change spec, a pop-up names the slots where something better is out there, and where it comes from. The Gear page keeps the history.",
                function() return S().gearReminders ~= false end, function(v) S().gearReminders = v end, true),
            Toggle("Marks on the Character window", "The game's own Character window (C) shows Coinwright's marks on each slot, and its tooltips say what's better.",
                function() return S().characterMarks ~= false end, function(v) S().characterMarks = v; ns.CharacterMarks.Update() end, true),
            { kind = "button", title = "Check my gear", desc = "Compares every slot with the best items Coinwright can find for your level, and says what's missing.",
              label = "Check", run = function() ns.BiS.Check() end },
            Toggle("Marks on bag icons", "A coin on junk and a green arrow with the percent on upgrades, in the game's own bags.",
                function() return S().bagMarks ~= false end, function(v) S().bagMarks = v; ns.Bags.Refresh() end, true),
        },
    },
    {
        title = "Trainer, vendors & bars",
        rows = {
            Toggle("Train / Later / Skip advice", "Beside the class trainer, each spell gets a verdict and a one-line reason.",
                function() return S().trainerAdvice ~= false end, function(v) S().trainerAdvice = v end, true),
            Toggle("Train button", "Adds a button to the class trainer that buys only the spells marked Train.", Setting("trainAllButton", true)),
            Toggle("Sell grey junk", "Grey items are sold when you open a vendor.", Setting("autoSellJunk", true)),
            Toggle("Repair at vendors", "Your gear is repaired when you open a vendor that can.", Setting("autoRepair", true)),
            Stepper({ title = "Repair only below", desc = "Ask first when a repair costs more than this (always = never ask).", step = 5, min = 0, max = 500, default = 0,
                get = function() return S().repairLimit or 0 end, set = function(v) S().repairLimit = v end,
                fmt = function(v) return v == 0 and "always" or (v .. "g") end }),
            Toggle("Keep my bars arranged", "Each time you learn a spell (after the fight), your bars are rearranged in the recommended layout, and the consumables bar follows your bags. Undo is on the Bars page.",
                function() return S().autoBars ~= false end, function(v) S().autoBars = v end, true),
            Toggle("Rotation numbers", "Coloured number gems on your action buttons in the order to use them: 1 Gold, 2 Purple (when Gold is on cooldown), 3 Blue, 4 Green. They follow your target before the fight and stay fixed during it.",
                function() return S().rotationNumbers ~= false end,
                function(v) S().rotationNumbers = v; if v then ns.Rotation.Update() else ns.Rotation.Clear() end end, true),
            Toggle("Gems follow your target", "On: the gem order changes for an elite, a caster, several enemies or one that runs away, and stays fixed for the fight. Off: always the normal order. (This was the floating \"Order\" button.)",
                function() return S().rotationMode ~= "default" end, function(v) ns.Rotation.SetMode(v and "auto" or "default") end, true),
            { kind = "button", title = "Set up my bars", desc = "Arrange your bars now: your top four on 1-4, then the eight jobs; buffs, food and potions go to the column at the right edge. Out of combat only.",
              label = "Set up", run = function() ns.Bars.Setup() end },
            { kind = "button", title = "Undo bar changes", desc = "Puts back your bars from before the last change.",
              label = "Undo", run = function() ns.Bars.Undo() end },
        },
    },
    { title = "Modules", modules = true, rows = {} },
}

-- Modules become rows when the page is built (they're registered by then).
local function ModuleRows(section)
    section.rows = {}
    for _, module in ipairs(ns.Modules.All()) do
        if not module.core and not module.hidden then
            local id = module.id
            table.insert(section.rows, {
                kind = module.planned and "info" or "toggle",
                title = module.title,
                desc = module.plain or "",
                text = module.planned and function() return "coming soon" end or nil,
                get = function() return ns.Modules.IsEnabled(id) end,
                set = function(v) ns.Modules.SetEnabled(id, v) end,
                default = true,
            })
        end
    end
end

local function Cycle(def, dir)
    local v = def.get()
    for i, c in ipairs(def.cycle) do
        if c == v then return def.cycle[(i - 1 + dir) % #def.cycle + 1] end
    end
    return def.cycle[1]
end

local function ResetSection(section)
    for _, def in ipairs(section.rows) do
        if def.set and def.default ~= nil then def.set(def.default) end
    end
    ns.Fire("RULES_CHANGED")
    page:Refresh()
end

local CONTROL = 190

local function BuildRow(content, width, def)
    local row = CreateFrame("Frame", nil, content)
    row:SetSize(width, 40)
    row.shade = row:CreateTexture(nil, "BACKGROUND")
    row.shade:SetAllPoints()
    row.shade:SetColorTexture(C.ink[1], C.ink[2], C.ink[3], 0.06)
    row.title = T.Text(row, 13, "bold", C.ink)
    row.title:SetPoint("TOPLEFT", 8, -6)
    row.title:SetWidth(width - CONTROL - 16)
    row.title:SetText(def.title)
    row.desc = T.Text(row, 11, "body", C.inkSoft)
    row.desc:SetPoint("TOPLEFT", row.title, "BOTTOMLEFT", 0, -2)
    row.desc:SetWidth(width - CONTROL - 16)
    row.desc:SetText(def.desc or "")
    row.def = def

    if def.kind == "toggle" then
        row.button = ns.Widgets.Button(row, "", 70, function()
            def.set(not def.get())
            ns.Fire("RULES_CHANGED")
            page:Refresh()
        end)
        row.button:SetHeight(22)
        row.button:SetPoint("RIGHT", -6, 0)
    elseif def.kind == "button" then
        row.button = ns.Widgets.Button(row, def.label, 100, def.run)
        row.button:SetHeight(22)
        row.button:SetPoint("RIGHT", -6, 0)
    elseif def.kind == "stepper" then
        local function Step(dir)
            local v
            if def.cycle then v = Cycle(def, dir)
            else v = math.max(def.min, math.min(def.max, def.get() + dir * def.step)) end
            def.set(v)
            ns.Fire("RULES_CHANGED")
            page:Refresh()
        end
        local plus = ns.Widgets.Button(row, "+", 26, function() Step(1) end)
        plus:SetHeight(22)
        plus:SetPoint("RIGHT", -6, 0)
        row.value = T.Text(row, 12, "body", C.ink)
        row.value:SetPoint("RIGHT", plus, "LEFT", -4, 0)
        row.value:SetWidth(110)
        row.value:SetJustifyH("CENTER")
        local minus = ns.Widgets.Button(row, "-", 26, function() Step(-1) end)
        minus:SetHeight(22)
        minus:SetPoint("RIGHT", row.value, "LEFT", -4, 0)
    elseif def.kind == "slider" then
        local slider = CreateFrame("Slider", nil, row)
        slider:SetOrientation("HORIZONTAL")
        slider:SetSize(120, 14)
        slider:SetPoint("RIGHT", -60, 0)
        slider:SetMinMaxValues(def.min, def.max)
        slider:SetValueStep(def.step)
        if slider.SetObeyStepOnDrag then slider:SetObeyStepOnDrag(true) end
        local track = slider:CreateTexture(nil, "BACKGROUND")
        track:SetPoint("LEFT"); track:SetPoint("RIGHT")
        track:SetHeight(4)
        track:SetColorTexture(C.ink[1], C.ink[2], C.ink[3], 0.35)
        local thumb = slider:CreateTexture(nil, "OVERLAY")
        thumb:SetSize(12, 18)
        thumb:SetColorTexture(0.75, 0.55, 0.12, 1)
        slider:SetThumbTexture(thumb)
        row.value = T.Text(row, 12, "bold", C.ink)
        row.value:SetPoint("LEFT", slider, "RIGHT", 8, 0)
        row.slider = slider
        slider:SetScript("OnValueChanged", function(_, v)
            if page.syncing then return end
            v = math.floor(v / def.step + 0.5) * def.step
            row.value:SetText(def.fmt(v))
            row.pending = v
        end)
        -- Apply when the mouse lets go, so the page doesn't re-flow mid-drag.
        slider:SetScript("OnMouseUp", function()
            if row.pending then def.set(row.pending); row.pending = nil; page:Layout() end
        end)
    elseif def.kind == "info" then
        row.value = T.Text(row, 11, "bold", C.ink)
        row.value:SetPoint("RIGHT", -8, 0)
        row.value:SetWidth(CONTROL - 10)
        row.value:SetJustifyH("RIGHT")
    end
    return row
end

function page:Build(content, width)
    self.content, self.width = content, width
    local intro = T.Text(content, 12, "body", C.inkSoft)
    intro:SetPoint("TOPLEFT", 4, -2)
    intro:SetWidth(width - 230)
    intro:SetText("Type to find an option. Every option says what it does.")
    local search = CreateFrame("EditBox", nil, content, "InputBoxTemplate")
    search:SetSize(200, 22)
    search:SetPoint("TOPRIGHT", -8, 0)
    search:SetAutoFocus(false)
    search:SetScript("OnTextChanged", function(box) page.filter = (box:GetText() or ""):lower(); page:Layout() end)
    search:SetScript("OnEscapePressed", function(box) box:SetText(""); box:ClearFocus() end)
    self.search = search
    self.searchHint = T.Text(search, 11, "body", C.inkSoft)
    self.searchHint:SetPoint("LEFT", 4, 0)
    self.searchHint:SetText("Search settings...")

    self.sections = {}
    for _, section in ipairs(SECTIONS) do
        if section.modules then ModuleRows(section) end
        local s = { def = section, rows = {} }
        s.heading, s.line = T.Heading(content, section.title, width)
        s.reset = ns.Widgets.Button(content, "Reset", 70, function() ResetSection(section) end)
        s.reset:SetHeight(20)
        for _, def in ipairs(section.rows) do
            table.insert(s.rows, BuildRow(content, width, def))
        end
        table.insert(self.sections, s)
    end

    self.none = T.Text(content, 12, "body", C.inkSoft)
    self.none:SetWidth(width - 16)
    self.feedback = ns.Widgets.Button(content, "Send feedback to Claude", 220, function() ns.ErrorReport.ShowFeedback() end)
    self.note = T.Text(content, 10, "body", C.inkSoft)
    self.note:SetWidth(width - 16)
    self.note:SetText("The recommended money numbers suit a level 60 economy. Lower the profit per item while you are levelling if too few crafts show.")
end

local function Matches(def, filter)
    if not filter or filter == "" then return true end
    return ((def.title or "") .. " " .. (def.desc or "")):lower():find(filter, 1, true) ~= nil
end

-- Places the visible rows top to bottom (after a search or a text size change).
function page:Layout()
    local content, filter = self.content, self.filter
    if not content then return end
    self.searchHint:SetShown((self.search:GetText() or "") == "")
    local y = -34
    local any = false
    for _, s in ipairs(self.sections) do
        local shown = {}
        for _, row in ipairs(s.rows) do
            if Matches(row.def, filter) then shown[#shown + 1] = row else row:Hide() end
        end
        local visible = #shown > 0
        s.heading:SetShown(visible); s.line:SetShown(visible); s.reset:SetShown(visible and not s.def.modules)
        if visible then
            any = true
            s.heading:ClearAllPoints()
            s.heading:SetPoint("TOPLEFT", 4, y - 6)
            s.reset:ClearAllPoints()
            s.reset:SetPoint("TOPRIGHT", -6, y - 6)
            y = y - 38
            for i, row in ipairs(shown) do
                local h = 12 + (row.title:GetStringHeight() or 14) + 2 + (row.desc:GetStringHeight() or 12)
                row:SetHeight(math.max(40, h))
                row.shade:SetShown(i % 2 == 1)
                row:ClearAllPoints()
                row:SetPoint("TOPLEFT", 0, y)
                row:Show()
                y = y - row:GetHeight() - 2
            end
            y = y - 8
        end
    end
    self.none:SetShown(not any)
    if not any then
        self.none:ClearAllPoints()
        self.none:SetPoint("TOPLEFT", 8, y - 6)
        self.none:SetText("No option matches \"" .. (filter or "") .. "\". Try a shorter word.")
        y = y - 30
    end
    self.feedback:ClearAllPoints()
    self.feedback:SetPoint("TOPLEFT", 8, y - 6)
    self.note:ClearAllPoints()
    self.note:SetPoint("TOPLEFT", 8, y - 40)
    content:SetHeight(-y + 80)
end

function page:Refresh()
    self.syncing = true
    for _, s in ipairs(self.sections or {}) do
        for _, row in ipairs(s.rows) do
            local def = row.def
            if def.kind == "toggle" then
                row.button.label:SetText(def.get() and "On" or "Off")
            elseif def.kind == "stepper" then
                row.value:SetText(def.fmt(def.get()))
            elseif def.kind == "slider" then
                local v = def.get()
                row.slider:SetValue(v)
                row.value:SetText(def.fmt(v))
            elseif def.kind == "info" then
                row.value:SetText(def.text and def.text() or "")
            end
        end
    end
    self.syncing = false
    self:Layout()
end

ns.Journal.RegisterPage(page)
ns.On("RULES_CHANGED", function()
    if ns.Journal.currentPage == "settings" then page:Refresh() end
end)
