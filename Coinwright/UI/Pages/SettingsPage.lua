--[[
  Coinwright - Settings
  Every selling rule, adjustable with - and + buttons.
]]

local _, ns = ...
local T = ns.Theme
local C = T.colors
local Rules = ns.Rules

local page = {
    id = "settings",
    title = "Settings",
    order = 60,
    tooltip = "Adjust the selling rules and other options.",
}

local function Money(v) return ns.FormatMoney(v) end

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
    { key = "undercut", label = "Undercut the cheapest listing by", step = 1, min = 0, max = 10000, fmt = Money },
}

local TOGGLES = {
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
    local heading = T.Heading(content, "Selling Rules", width)
    heading:SetPoint("TOPLEFT", 4, -2)
    local y = -32
    self.rows = {}
    for _, def in ipairs(STEPPERS) do
        local label = T.Text(content, 12, "body", C.ink)
        label:SetPoint("TOPLEFT", 8, y - 4)
        label:SetWidth(width - 170)
        label:SetText(def.label)

        local plus = SmallButton(content, "+", function()
            local v = Rules.Get(def.key)
            if def.cycle then
                for i, c in ipairs(def.cycle) do
                    if c == v then v = def.cycle[i % #def.cycle + 1] break end
                end
                if v == Rules.Get(def.key) then v = def.cycle[1] end
            else
                v = math.min(def.max, v + def.step)
            end
            Rules.Set(def.key, v)
        end)
        plus:SetPoint("TOPRIGHT", -4, y)
        local value = T.Text(content, 12, "body", C.ink)
        value:SetPoint("RIGHT", plus, "LEFT", -6, 0)
        value:SetWidth(90)
        value:SetJustifyH("CENTER")
        local minus = SmallButton(content, "-", function()
            local v = Rules.Get(def.key)
            if def.cycle then
                for i, c in ipairs(def.cycle) do
                    if c == v then v = def.cycle[(i - 2) % #def.cycle + 1] break end
                end
            else
                v = math.max(def.min, v - def.step)
            end
            Rules.Set(def.key, v)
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
    y = y - 48

    local note = T.Text(content, 10, "body", C.inkSoft)
    note:SetPoint("TOPLEFT", 8, y)
    note:SetWidth(width - 16)
    note:SetText("The recommended numbers suit a level 60 economy. Lower the profit per item while you are levelling if too few crafts show.")
    content:SetHeight(-y + 40)
end

function page:Refresh()
    for _, row in ipairs(self.rows or {}) do
        row.value:SetText(row.def.fmt(Rules.Get(row.def.key)))
    end
    for _, t in ipairs(self.toggles or {}) do
        t.button.label:SetText(t.def.get() and "On" or "Off")
    end
end

ns.Journal.RegisterPage(page)
ns.On("RULES_CHANGED", function()
    if ns.Journal.currentPage == "settings" then page:Refresh() end
end)
