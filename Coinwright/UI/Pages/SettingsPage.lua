--[[
  Coinwright - Settings
  Which hub modules are on, then every selling rule and option.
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
    tooltip = "Adjust the selling rules and other options.",
    voice = "settings",
}

local function Money(v) return ns.FormatMoney(v) end

-- Steppers read the selling rules unless they bring their own get/set.
local function GetValue(def)
    if def.get then return def.get() end
    return Rules.Get(def.key)
end
local function SetValue(def, v)
    if def.set then
        def.set(v)
        ns.Fire("RULES_CHANGED")
    else
        Rules.Set(def.key, v)
    end
end

local function DwarfSettings() return ns.db.settings.dwarf end
local function VoiceIndex()
    local voices = ns.Dwarf.GetVoices()
    local current = ns.Dwarf.GetVoice()
    for i, v in ipairs(voices) do
        if current and v.voiceID == current.voiceID then return i end
    end
    return 1
end

local STEPPERS = {
    { key = "minMargin", label = "List it: lowest profit margin", step = 5, min = 0, max = 300, fmt = function(v) return v .. "%" end },
    { key = "minProfit", label = "List it: lowest profit per item", step = 1000, min = 0, max = 10000000, fmt = Money },
    { key = "vendorMultiple", label = "List it: must beat the vendor price by", step = 0.25, min = 1, max = 5, fmt = function(v) return string.format("%.2fx", v) end },
    { key = "thinMargin", label = "Thin: lowest margin still shown", step = 1, min = 0, max = 50, fmt = function(v) return v .. "%" end },
    { key = "maxExpires", label = "Vendor it after this many expired auctions", step = 1, min = 1, max = 20, fmt = tostring },
    { key = "deMargin", label = "Disenchant when it beats selling by", step = 5, min = 0, max = 200, fmt = function(v) return v .. "%" end },
    { key = "batchGold", label = "Hide crafts earning less per batch than", step = 1, min = 0, max = 500, fmt = function(v) return v == 0 and "off" or (v .. "g") end },
    { key = "batchSize", label = "Batch size (how many you craft at once)", step = 1, min = 1, max = 50, fmt = tostring },
    { key = "postHours", label = "Your usual auction length", cycle = { 2, 8, 24 }, fmt = function(v) return v .. " hours" end },
    { key = "repairLimit", label = "Repair by myself only below (0 = always)", step = 5, min = 0, max = 500,
      get = function() return ns.db.settings.repairLimit or 0 end,
      set = function(v) ns.db.settings.repairLimit = v end,
      fmt = function(v) return v == 0 and "always" or (v .. "g") end },
    { key = "feedbackMinutes", label = "Feedback pop-up for Claude every", cycle = { 30, 60, 120, 0, 15 },
      get = function() return ns.db.settings.feedbackMinutes or 0 end,
      set = function(v) ns.db.settings.feedbackMinutes = v end,
      fmt = function(v) return v == 0 and "off" or (v .. " min") end },
    { key = "undercut", label = "Undercut the cheapest listing by", step = 1, min = 0, max = 10000, fmt = Money },
    { key = "voiceMode", label = "Coinwright's voice", cycle = { "coinwright", "game", "tts", "off" },
      get = function() return ns.Dwarf.VoiceMode() end,
      set = function(v) DwarfSettings().voiceMode = v; ns.Dwarf.Say("greeting", true) end,
      fmt = function(v) return ({ coinwright = "His own", game = "Game clips", tts = "Read aloud", off = "Silent" })[v] or v end },
    { key = "voice", label = "Read-aloud voice (from your computer)", step = 1, min = 1, max = 20,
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
      end },
    { key = "rate", label = "Speaking speed (lower is deeper and slower)", step = 1, min = -10, max = 10,
      get = function() return DwarfSettings().rate or -2 end,
      set = function(v) DwarfSettings().rate = v; ns.Dwarf.Say("greeting", true) end,
      fmt = tostring },
}

local TOGGLES = {
    { label = "Sell grey junk when I open a vendor",
      get = function() return ns.db.settings.autoSellJunk end,
      set = function(v) ns.db.settings.autoSellJunk = v end },
    { label = "Repair my gear when I open a vendor",
      get = function() return ns.db.settings.autoRepair end,
      set = function(v) ns.db.settings.autoRepair = v end },
    { label = "Show the level-up card (what's new at your trainer)",
      get = function() return ns.db.settings.levelCard end,
      set = function(v) ns.db.settings.levelCard = v end },
    { label = "Add a Train all button to the class trainer",
      get = function() return ns.db.settings.trainAllButton end,
      set = function(v) ns.db.settings.trainAllButton = v end },
    { label = "Show Train / Later / Skip advice beside the class trainer",
      get = function() return ns.db.settings.trainerAdvice ~= false end,
      set = function(v) ns.db.settings.trainerAdvice = v end },
    { label = "Coinwright talks like a dwarf",
      get = function() return DwarfSettings().text end,
      set = function(v) DwarfSettings().text = v end },

    { label = "Let Mastercraft give levelling advice (when installed)",
      get = function() return Rules.Get("deferMastercraft") end,
      set = function(v) Rules.Set("deferMastercraft", v) end },
    { label = "Show crafts that are not worth it on the Market page",
      get = function() return Rules.Get("showAllCrafts") end,
      set = function(v) Rules.Set("showAllCrafts", v) end },
    { label = "Fill in Coinwright's price when you right-click to sell",
      get = function() return ns.db.settings.fillPrice end,
      set = function(v) ns.db.settings.fillPrice = v end },
    { label = "Show Coinwright prices on item tooltips",
      get = function() return ns.db.settings.tooltip end,
      set = function(v) ns.db.settings.tooltip = v end },
    { label = "Remind me to scan in Auction House towns (every 15 min)",
      get = function() return ns.db.settings.scanReminders end,
      set = function(v) ns.db.settings.scanReminders = v end },
    { label = "Remind me to check for a Coinwright update after a game patch",
      get = function() return ns.db.settings.updateReminders ~= false end,
      set = function(v) ns.db.settings.updateReminders = v end },
    { label = "Travel arrow also puts a pin on the world map",
      get = function() return ns.db.settings.travel.pin end,
      set = function(v) ns.db.settings.travel.pin = v end },
    { label = "Show the minimap button",
      get = function() return not ns.db.settings.minimap.hide end,
      set = function(v) ns.db.settings.minimap.hide = not v; ns.MinimapButton.UpdateVisibility() end },
}

local function SmallButton(parent, text, onClick)
    local b = ns.Widgets.Button(parent, text, 26, onClick)
    b:SetHeight(22)
    return b
end

function page:Build(content, width)
    -- Hub modules: one switch each; planned ones are listed as coming soon
    local mh = T.Heading(content, "Modules", width)
    mh:SetPoint("TOPLEFT", 4, -2)
    local y = -32
    self.modules = {}
    for _, module in ipairs(ns.Modules.All()) do
        if not module.core then
            local label = T.Text(content, 12, "body", module.planned and C.inkSoft or C.ink)
            label:SetPoint("TOPLEFT", 8, y - 4)
            label:SetWidth(width - 110)
            label:SetText(string.format("%s  ·  %s", module.title, module.plain or ""))
            if module.planned then
                local soon = T.Text(content, 11, "body", C.inkSoft)
                soon:SetPoint("TOPRIGHT", -8, y - 5)
                soon:SetJustifyH("RIGHT")
                soon:SetText("coming soon")
            else
                local button = ns.Widgets.Button(content, "", 70, nil)
                button:SetHeight(22)
                button:SetPoint("TOPRIGHT", -4, y)
                button:SetScript("OnClick", function()
                    ns.Modules.SetEnabled(module.id, not ns.Modules.IsEnabled(module.id))
                    page:Refresh()
                end)
                table.insert(self.modules, { id = module.id, button = button })
            end
            y = y - 28
        end
    end

    local heading = T.Heading(content, "Selling Rules", width)
    heading:SetPoint("TOPLEFT", 4, y - 8)
    y = y - 40
    self.rows = {}
    for _, def in ipairs(STEPPERS) do
        local label = T.Text(content, 12, "body", C.ink)
        label:SetPoint("TOPLEFT", 8, y - 4)
        label:SetWidth(width - 170)
        label:SetText(def.label)

        local plus = SmallButton(content, "+", function()
            local v = GetValue(def)
            if def.cycle then
                for i, c in ipairs(def.cycle) do
                    if c == v then v = def.cycle[i % #def.cycle + 1] break end
                end
                if v == GetValue(def) then v = def.cycle[1] end
            else
                v = math.min(def.max, v + def.step)
            end
            SetValue(def, v)
        end)
        plus:SetPoint("TOPRIGHT", -4, y)
        local value = T.Text(content, 12, "body", C.ink)
        value:SetPoint("RIGHT", plus, "LEFT", -6, 0)
        value:SetWidth(90)
        value:SetJustifyH("CENTER")
        local minus = SmallButton(content, "-", function()
            local v = GetValue(def)
            if def.cycle then
                for i, c in ipairs(def.cycle) do
                    if c == v then v = def.cycle[(i - 2) % #def.cycle + 1] break end
                end
            else
                v = math.max(def.min, v - def.step)
            end
            SetValue(def, v)
        end)
        minus:SetPoint("RIGHT", value, "LEFT", -6, 0)
        table.insert(self.rows, { def = def, value = value })
        y = y - 28
    end

    local heading2 = T.Heading(content, "Options", width)
    heading2:SetPoint("TOPLEFT", 4, y - 8)
    y = y - 40
    self.toggles = {}
    for _, def in ipairs(TOGGLES) do
        local label = T.Text(content, 12, "body", C.ink)
        label:SetPoint("TOPLEFT", 8, y - 4)
        label:SetWidth(width - 110)
        label:SetText(def.label)
        local button = ns.Widgets.Button(content, "", 70, nil)
        button:SetHeight(22)
        button:SetPoint("TOPRIGHT", -4, y)
        button:SetScript("OnClick", function()
            def.set(not def.get())
            ns.Fire("RULES_CHANGED")
            page:Refresh()
        end)
        table.insert(self.toggles, { def = def, button = button })
        y = y - 28
    end

    local reset = ns.Widgets.Button(content, "Reset to recommended", 200, function()
        ns.db.settings.rules = {}
        Rules.Set("minMargin", Rules.DEFAULTS.minMargin)
    end)
    reset:SetPoint("TOPLEFT", 8, y - 10)
    local feedback = ns.Widgets.Button(content, "Send feedback to Claude", 220, function() ns.ErrorReport.ShowFeedback() end)
    feedback:SetPoint("TOPRIGHT", -4, y - 10)
    y = y - 48

    local note = T.Text(content, 10, "body", C.inkSoft)
    note:SetPoint("TOPLEFT", 8, y)
    note:SetWidth(width - 16)
    note:SetText("The recommended numbers suit a level 60 economy. Lower the profit per item while you are levelling if too few crafts show.")
    content:SetHeight(-y + 40)
end

function page:Refresh()
    for _, row in ipairs(self.rows or {}) do
        row.value:SetText(row.def.fmt(GetValue(row.def)))
    end
    for _, t in ipairs(self.toggles or {}) do
        t.button.label:SetText(t.def.get() and "On" or "Off")
    end
    for _, m in ipairs(self.modules or {}) do
        m.button.label:SetText(ns.Modules.IsEnabled(m.id) and "On" or "Off")
    end
end

ns.Journal.RegisterPage(page)
ns.On("RULES_CHANGED", function()
    if ns.Journal.currentPage == "settings" then page:Refresh() end
end)
