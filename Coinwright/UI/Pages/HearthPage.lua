--[[
  Coinwright - The Hearth (home page)
  Who you are, your road to level 60, and Coinwright's one best next step,
  with a short list of what else is worth doing today.
]]

local _, ns = ...
local T = ns.Theme
local C = T.colors

local page = {
    id = "hearth",
    module = "hearth",
    title = "Today",
    subtitle = "Today",
    order = 1,
    voice = "greeting",
}

local function StepRow(parent, width, big)
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(width, big and 90 or 56)
    row.shade = row:CreateTexture(nil, "BACKGROUND")
    row.shade:SetAllPoints()
    row.shade:SetColorTexture(C.ink[1], C.ink[2], C.ink[3], big and 0.12 or 0.06)
    local size = big and 40 or 28
    local frame = row:CreateTexture(nil, "ARTWORK", nil, 0)
    frame:SetSize(size + 4, size + 4)
    frame:SetPoint("TOPLEFT", 6, -6)
    frame:SetColorTexture(C.ink[1], C.ink[2], C.ink[3], 0.85)
    row.icon = row:CreateTexture(nil, "ARTWORK", nil, 1)
    row.icon:SetSize(size, size)
    row.icon:SetPoint("CENTER", frame, "CENTER")
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.button = ns.Widgets.Button(row, "", big and 130 or 104, function() ns.Hearth.Run(row.step) end)
    row.button:SetHeight(big and 26 or 22)
    row.button:SetPoint("TOPRIGHT", -6, -6)
    row.title = T.Text(row, big and 16 or 13, big and "title" or "body", C.ink)
    row.title:SetPoint("TOPLEFT", frame, "TOPRIGHT", 8, -1)
    row.title:SetPoint("RIGHT", row.button, "LEFT", -6, 0)
    row.why = T.Text(row, big and 12 or 11, "body", C.inkSoft)
    row.why:SetPoint("TOPLEFT", row.title, "BOTTOMLEFT", 0, -4)
    row.why:SetWidth(width - size - 30)
    row.big = big
    function row:Set(step)
        self.step = step
        self.icon:SetTexture(step.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
        self.title:SetText(step.text)
        self.why:SetText(step.why or "")
        local label = step.button or (step.place and "Guide me")
        self.button:SetShown(label ~= nil)
        self.button.label:SetText(label or "")
        local h = 12 + self.title:GetStringHeight() + 4 + self.why:GetStringHeight() + 10
        self:SetHeight(math.max(self.big and 60 or 42, h))
    end
    return row
end

function page:Build(content, width)
    self.width = width
    self.nameText = T.Text(content, 22, "title", C.ink)
    self.nameText:SetPoint("TOPLEFT", 4, -2)
    self.descText = T.Text(content, 12, "body", C.inkSoft)
    self.descText:SetPoint("TOPLEFT", self.nameText, "BOTTOMLEFT", 0, -2)
    self.money = T.Text(content, 13, "body", C.ink)
    self.money:SetPoint("TOPRIGHT", -4, -6)
    self.money:SetJustifyH("RIGHT")

    self.levelBar = T.SkillBar(content, width - 8, 20)
    self.levelBar:SetPoint("TOPLEFT", 4, -50)
    self.roadBar = T.SkillBar(content, width - 8, 20)
    self.roadBar:SetPoint("TOPLEFT", self.levelBar, "BOTTOMLEFT", 0, -6)
    self.paceText = T.Text(content, 11, "body", C.inkSoft)
    self.paceText:SetPoint("TOPLEFT", self.roadBar, "BOTTOMLEFT", 0, -4)
    self.paceText:SetWidth(width - 8)
    self.sessionHeading = T.Heading(content, "This Session", width)
    self.sessionText = T.Text(content, 13, "body", C.ink)
    self.sessionText:SetWidth(width - 8)
    self.sessionText:SetSpacing(3)

    -- Your guide: always here, so a closed guide is one click away.
    local card = CreateFrame("Frame", nil, content, "BackdropTemplate")
    card:SetSize(width - 4, 62)
    card:SetPoint("TOPLEFT", 2, -104)
    if card.SetBackdrop then
        card:SetBackdrop({ edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        card:SetBackdropBorderColor(0.75, 0.55, 0.12, 1)
    end
    card.shade = card:CreateTexture(nil, "BACKGROUND")
    card.shade:SetPoint("TOPLEFT", 3, -3); card.shade:SetPoint("BOTTOMRIGHT", -3, 3)
    card.shade:SetColorTexture(0.16, 0.45, 0.16, 0.14)
    card.icon = card:CreateTexture(nil, "ARTWORK")
    card.icon:SetSize(40, 40)
    card.icon:SetPoint("LEFT", 10, 0)
    card.icon:SetTexture("Interface\\Icons\\INV_Misc_Map_01")
    card.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    card.button = ns.Widgets.Button(card, "", 150, function() ns.Guide.Toggle() end)
    card.button:SetHeight(28)
    card.button:SetPoint("RIGHT", -10, 0)
    card.title = T.Text(card, 16, "title", C.ink)
    card.title:SetPoint("TOPLEFT", 60, -12)
    card.title:SetPoint("RIGHT", card.button, "LEFT", -8, 0)
    card.status = T.Text(card, 12, "body", C.inkSoft)
    card.status:SetPoint("TOPLEFT", card.title, "BOTTOMLEFT", 0, -3)
    card.status:SetPoint("RIGHT", card.button, "LEFT", -8, 0)
    self.guideCard = card

    self.bestHeading = T.Heading(content, "Coinwright Says", width)
    self.bestHeading:SetPoint("TOPLEFT", 4, -180)
    self.best = StepRow(content, width, true)
    self.best:SetPoint("TOPLEFT", 0, -210)
    self.quiet = T.Text(content, 13, "body", C.ink)
    self.quiet:SetPoint("TOPLEFT", 8, -214)
    self.quiet:SetWidth(width - 16)

    self.moreHeading, self.moreLine = T.Heading(content, "Also Worth Doing", width)
    self.rows = {}
    self.feedback = ns.Widgets.Button(content, "Send feedback to Claude", 220, function() ns.ErrorReport.ShowFeedback() end)
    self.feedback:SetHeight(24)
end

local function DwarfQuote()
    local line = ns.Dwarf.Line("greeting")
    return line and ("\"" .. line .. "\"") or "Nothing pressing. Off you go adventuring!"
end

function page:Refresh(content, width)
    width = self.width
    local rec = ns.Character.GetCurrent()
    if not rec then return end
    self.nameText:SetText(rec.name or "")
    self.descText:SetText(string.format("Level %d %s %s  ·  %s", rec.level or 1, rec.race or "", rec.className or "", rec.zone or ""))
    self.money:SetText(ns.FormatMoney(rec.money))

    local p = ns.Hearth.Progress(rec)
    local D = ns.LevelingData
    if (rec.level or 1) >= D.maxLevel then
        self.levelBar:SetMinMaxValues(0, 1); self.levelBar:SetValue(1)
        self.levelBar.value:SetText("Level 60 reached")
        self.roadBar:SetMinMaxValues(0, 1); self.roadBar:SetValue(1)
        self.roadBar.value:SetText("Next: dungeons, raids and PvP")
        self.paceText:SetText("")
    else
        self.levelBar:SetMinMaxValues(0, math.max(1, p.max))
        self.levelBar:SetValue(p.xp)
        local rested = p.rested > 0 and string.format("  ·  rested %d", p.rested) or ""
        self.levelBar.value:SetText(string.format("Level %d: %d / %d XP%s", p.level, p.xp, p.max, rested))
        self.roadBar:SetMinMaxValues(0, p.totalMax)
        self.roadBar:SetValue(p.total)
        self.roadBar.value:SetText(string.format("Road to 60: %.1f%%", p.total / p.totalMax * 100))
        if p.perHour then
            self.paceText:SetText(string.format("This session: %d XP an hour. Next level in about %d minutes at this pace.", math.floor(p.perHour), math.ceil(p.minutesToNext)))
        else
            self.paceText:SetText("Play a few minutes and I'll work out how fast you're levelling.")
        end
    end

    local card = self.guideCard
    local G = ns.Guide
    if G.IsRunning() then
        card.title:SetText("Your guide is running")
        card.status:SetText("Now: " .. (G.step and G.step.title or "?"))
        card.button.label:SetText("Pause guide")
    elseif G.Paused() then
        card.title:SetText("Your guide is paused")
        card.status:SetText("You stopped at: " .. (G.Paused().title or "?") .. ". Press Resume to carry on.")
        card.button.label:SetText("Resume guide")
    else
        card.title:SetText("Your guide")
        card.status:SetText("Step-by-step: where to go, what to do and why. Just follow the arrow.")
        card.button.label:SetText("Start guide")
    end

    -- lay the top out by the real text heights, so bigger text never overlaps
    local function H(fs, min) return math.max(min or 0, fs:GetStringHeight() or 14) end
    local y = -2 - H(self.nameText) - 2 - H(self.descText) - 8
    self.levelBar:ClearAllPoints(); self.levelBar:SetPoint("TOPLEFT", 4, y)
    y = y - 20 - 6 - 20 - 4 - H(self.paceText) - 12
    if ns.Stats then
        self.sessionText:SetText(ns.Stats.SessionText(rec.level))
        self.sessionHeading:ClearAllPoints(); self.sessionHeading:SetPoint("TOPLEFT", 4, y)
        y = y - H(self.sessionHeading) - 12
        self.sessionText:ClearAllPoints(); self.sessionText:SetPoint("TOPLEFT", 6, y)
        y = y - H(self.sessionText) - 14
    end
    card:ClearAllPoints(); card:SetPoint("TOPLEFT", 2, y)
    local cardH = math.max(62, 12 + H(card.title) + 3 + H(card.status) + 12, (card.button:GetHeight() or 28) + 20)
    card:SetHeight(cardH)
    y = y - cardH - 14
    self.bestHeading:ClearAllPoints(); self.bestHeading:SetPoint("TOPLEFT", 4, y)
    y = y - H(self.bestHeading) - 14
    local top = y
    self.best:ClearAllPoints(); self.best:SetPoint("TOPLEFT", 0, top)
    self.quiet:ClearAllPoints(); self.quiet:SetPoint("TOPLEFT", 8, top - 4)

    local steps = ns.Hearth.Steps(rec)
    if steps[1] then
        self.best:Set(steps[1])
        self.best:Show()
        self.quiet:Hide()
        y = top - self.best:GetHeight() - 16
    else
        self.best:Hide()
        self.quiet:SetText(DwarfQuote())
        self.quiet:Show()
        y = top - H(self.quiet) - 20
    end

    for _, row in ipairs(self.rows) do row:Hide() end
    if #steps > 1 then
        self.moreHeading:ClearAllPoints()
        self.moreHeading:SetPoint("TOPLEFT", 4, y)
        self.moreHeading:Show()
        self.moreLine:Show()
        y = y - H(self.moreHeading) - 14
        for i = 2, math.min(#steps, 7) do
            local row = self.rows[i - 1]
            if not row then
                row = StepRow(content, width, false)
                self.rows[i - 1] = row
            end
            row:Set(steps[i])
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", 0, y)
            row:Show()
            y = y - row:GetHeight() - 6
        end
    else
        self.moreHeading:Hide()
        self.moreLine:Hide()
    end
    self.feedback:ClearAllPoints()
    self.feedback:SetPoint("TOP", content, "TOPLEFT", width / 2, y - 12)
    content:SetHeight(-y + 56)
end

ns.Journal.RegisterPage(page)
for _, msg in ipairs({ "TRAINING_UPDATED", "GOALS_CHANGED", "GUIDE_CHANGED", "DUNGEONS_UPDATED" }) do
    ns.On(msg, function() if ns.Journal.currentPage == "hearth" then ns.Journal.Refresh() end end)
end
