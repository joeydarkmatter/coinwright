--[[
  Coinwright - Mentor page
  Your class trainer's list (learned when you talk to them) and the
  talent builds community guides recommend for your class.
]]

local _, ns = ...
local T = ns.Theme
local C = T.colors

local page = {
    id = "mentor",
    module = "mentor",
    title = "Training",
    subtitle = "Training",
    order = 1,
}

local function Line(self, content, text, size, color, indent)
    self.used = self.used + 1
    local fs = self.lines[self.used]
    if not fs then
        fs = T.Text(content, 12, "body", C.ink)
        self.lines[self.used] = fs
    end
    T.SetFont(fs, "body", size or 12)
    fs:SetTextColor(unpack(color or C.ink))
    fs:SetWidth(self.width - 8 - (indent or 0))
    fs:ClearAllPoints()
    fs:SetPoint("TOPLEFT", 4 + (indent or 0), self.y)
    fs:SetText(text)
    fs:Show()
    self.y = self.y - fs:GetStringHeight() - 5
    return fs
end

local function Heading(self, key, text)
    local h = self.headings[key]
    if not h then
        h = T.Heading(self.content, text, self.width)
        self.headings[key] = h
    end
    h:ClearAllPoints()
    h:SetPoint("TOPLEFT", 4, self.y - 6)
    self.y = self.y - 36
end

function page:Build(content, width)
    self.content, self.width = content, width
    self.lines, self.headings = {}, {}
    self.trainerButton = ns.Widgets.Button(content, "Guide me to my trainer", 200, function() ns.Mentor.GoToTrainer() end)
    self.trainerButton:SetHeight(24)
    self.barsButton = ns.Widgets.Button(content, "Set up my bars", 150, function() ns.Bars.Setup() end)
    self.barsButton:SetHeight(24)
    self.undoButton = ns.Widgets.Button(content, "Undo", 80, function() ns.Bars.Undo() end)
    self.undoButton:SetHeight(24)
    self.resetButton = ns.Widgets.Button(content, "Reset to defaults", 160, function()
        ns.Popup.Show({
            title = "Reset your bars?",
            text = "This empties your main bar and the two bottom bars, then puts every spell and consumable back in Coinwright's recommended layout. Your own buttons move to the side bars where there's room.\n\nYou can Undo it afterwards.",
            accept = "Reset my bars", onAccept = function() ns.Bars.Reset() end,
            cancel = "Keep them",
        })
    end)
    self.resetButton:SetHeight(24)
    self.talentButton = ns.Widgets.Button(content, "Open talents", 140, function() ns.Mentor.OpenTalents() end)
    self.talentButton:SetHeight(24)
end

function page:Refresh(content)
    local M, D = ns.Mentor, ns.LevelingData
    local rec = ns.Character.GetCurrent()
    if not rec then return end
    for _, fs in ipairs(self.lines) do fs:Hide() end
    self.used, self.y = 0, -2

    if ns.ActionBars and ns.ActionBars.KeyList then
        Heading(self, "keys", "Your Keys")
        local km = ns.ActionBars.Keymap()
        Line(self, content, km == "one" and "One keymap: the same key does the same job on every character." or
            km == "own" and "Your own keys. /cw bars keys one switches to the same keys on every character." or
            "Coinwright will ask once which keys you want.", 12, C.inkSoft)
        local ok, list = pcall(ns.ActionBars.KeyList)
        for _, k in ipairs(ok and list or {}) do
            Line(self, content, string.format("%s   %s:  %s", k.key, k.job, k.name or "(empty)"), 14, k.name and C.ink or C.inkSoft, 10)
        end
    end
    Heading(self, "trainer", "Your Class Trainer")
    if not M.HasTrainerList(rec) then
        Line(self, content, "I haven't met your class trainer yet. Talk to them once and I'll copy their whole list: from then on I'll tell you what's new on every level and what it costs.")
    else
        local new = M.Available(rec)
        local _, cost = M.Available(rec, true)
        if #new > 0 then
            Line(self, content, string.format("Ready to learn now (%s for the ones worth it, marked Train):", ns.FormatMoney(cost)), 13, C.green)
            for _, s in ipairs(new) do
                local advice, verdict = M.AdviceLine(s.n, rec)
                Line(self, content, string.format("%s  ·  level %d  ·  %s", M.Describe(s), s.lvl, ns.FormatMoney(s.cost)), 12,
                    verdict == "train" and C.ink or C.inkSoft, 10)
                Line(self, content, advice, 10, verdict == "train" and C.green or C.inkSoft, 20)
            end
        else
            Line(self, content, "Nothing new to learn right now.", 13, C.inkSoft)
        end
        local soon = M.Upcoming(rec, 4)
        if #soon > 0 then
            Line(self, content, "Coming soon:", 13, C.ink)
            for _, s in ipairs(soon) do
                local advice = M.AdviceLine(s.n, rec)
                Line(self, content, string.format("Level %d: %s  ·  %s  ·  %s", s.lvl, M.Describe(s), ns.FormatMoney(s.cost), advice), 12, C.inkSoft, 10)
            end
        end
        local t = rec.training
        Line(self, content, string.format("List read from %s %s ago.", t.trainer or "your trainer", (time() - (t.t or time())) < 86400 and "less than a day" or "a while"), 10, C.inkSoft)
    end
    self.trainerButton:ClearAllPoints()
    self.trainerButton:SetPoint("TOPLEFT", 4, self.y - 4)
    self.y = self.y - 44

    Heading(self, "bars", "Your Action Bars")
    Line(self, content, "Coinwright keeps your bars in the recommended layout: core spells from key 1, then cooldowns and utility; buffs on the bottom-left bar; food, drink, potions and bandages on the bottom-right bar. Your hearthstone stays in your bags. It rearranges by itself whenever you learn a spell (after the fight), and your key bindings are never changed.", 12, C.ink)
    self.barsButton:ClearAllPoints()
    self.barsButton:SetPoint("TOPLEFT", 4, self.y - 4)
    self.undoButton:ClearAllPoints()
    self.undoButton:SetPoint("LEFT", self.barsButton, "RIGHT", 8, 0)
    self.undoButton:SetDimmed(not ns.Bars.CanUndo())
    self.resetButton:ClearAllPoints()
    self.resetButton:SetPoint("LEFT", self.undoButton, "RIGHT", 8, 0)
    self.y = self.y - 44
    Line(self, content, "Undo puts back your bars from before the last change. Reset to defaults builds the layout again from scratch.", 12, C.inkSoft)

    Heading(self, "talents", "Talents")
    local level = rec.level or 1
    if level < D.talentLevel - 1 then
        Line(self, content, string.format("Your first talent point comes at level %d (level 9 with the Legacy perk Talented).", D.talentLevel))
    else
        local spare = M.UnspentTalents()
        if spare and spare > 0 then
            Line(self, content, string.format("You have %d talent point%s to spend.", spare, spare == 1 and "" or "s"), 13, C.green)
        elseif spare == 0 then
            Line(self, content, "All your talent points are spent.", 12, C.inkSoft)
        end
    end
    local b = M.Builds(rec)
    if b then
        Line(self, content, string.format("Leveling: %s (%s)%s", b.leveling[1], b.leveling[2], b.leveling[3] and (", " .. b.leveling[3]) or ""), 12, C.ink)
        local raid = {}
        for _, r in ipairs(b.raid) do raid[#raid + 1] = string.format("%s %s", r[1], r[2]) end
        Line(self, content, "Raids: " .. table.concat(raid, ";  "), 12, C.ink)
        Line(self, content, string.format("PvP: %s (%s)", b.pvp[1], b.pvp[2]), 12, C.ink)
        Line(self, content, "Numbers are points in each tree, left to right. From WoW: Forever community guides, " .. D.asOf .. ". Class tuning changes on Tuesdays, so take them as a starting point.", 10, C.inkSoft)
    end
    if level >= D.dualSpec.level - 5 then
        Line(self, content, string.format("Dual spec: from level %d at your class trainer for %s. Keep one spec to level or quest and one for dungeons.", D.dualSpec.level, ns.FormatMoney(D.dualSpec.cost)), 12, C.ink)
    end
    self.talentButton:ClearAllPoints()
    self.talentButton:SetPoint("TOPLEFT", 4, self.y - 4)
    self.y = self.y - 36
    content:SetHeight(-self.y + 20)
end

ns.Journal.RegisterPage(page)
ns.On("TRAINING_UPDATED", function() if ns.Journal.currentPage == "mentor" then ns.Journal.Refresh() end end)
ns.On("BARS_CHANGED", function() if ns.Journal.currentPage == "mentor" then ns.Journal.Refresh() end end)
