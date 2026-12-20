--[[
  Coinwright - Chapter III: Goals & Treasury
  What you're saving for, how close you are (with your alts' gold too),
  and the quickest way Coinwright sees to earn the rest.
]]

local _, ns = ...
local T = ns.Theme
local C = T.colors
local Goals = ns.Goals

local page = {
    id = "goals",
    module = "ledger",
    subtitle = "Goals",
    title = "Goals",
    order = 30,
    tooltip = "Gold goals: riding, epic mount, respecs and your own.",
    voice = "goals",
}

local ROW_HEIGHT = 62
local function Money(c) return ns.FormatMoney(math.floor(c or 0)) end

local function SmallButton(parent, text, width, onClick)
    local b = ns.Widgets.Button(parent, text, width, onClick)
    b:SetHeight(22)
    b.label:SetFont(T.fonts.title, 12, "")
    return b
end

local function StatusText(g, money, level)
    if g.done then return "|cff2a6619Done!|r" end
    if level < g.level then
        return string.format("Needs level %d (you're %d). %s to go.", g.level, level, Money(math.max(0, g.cost - money)))
    end
    if money >= g.cost then return "|cff2a6619You can afford it now!|r" end
    return string.format("%s to go.", Money(g.cost - money))
end

local function CreateGoalRow(parent, width)
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(width, ROW_HEIGHT)
    row.shade = row:CreateTexture(nil, "BACKGROUND")
    row.shade:SetAllPoints()

    row.name = T.Text(row, 15, "title", C.ink)
    row.name:SetPoint("TOPLEFT", 8, -6)
    row.cost = T.Text(row, 12, "body", C.ink)
    row.cost:SetPoint("TOPRIGHT", -8, -8)
    row.cost:SetJustifyH("RIGHT")

    row.bar = T.SkillBar(row, width - 250, 12)
    row.bar:SetPoint("TOPLEFT", 8, -28)
    row.status = T.Text(row, 11, "body", C.inkSoft)
    row.status:SetPoint("TOPLEFT", row.bar, "BOTTOMLEFT", 0, -5)
    row.status:SetWidth(width - 250)
    row.status:SetWordWrap(false)

    row.remove = SmallButton(row, "Hide", 64, function() Goals.Remove(row.goalId) end)
    row.remove:SetPoint("TOPRIGHT", -6, -26)
    row.done = SmallButton(row, "Done", 64, function() Goals.SetDone(row.goalId, not row.isDone) end)
    row.done:SetPoint("RIGHT", row.remove, "LEFT", -4, 0)
    row.star = SmallButton(row, "Main", 72, function() Goals.SetMain(row.goalId) end)
    row.star:SetPoint("RIGHT", row.done, "LEFT", -4, 0)

    row:EnableMouse(true)
    row:SetScript("OnEnter", function(self)
        if not self.note then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(self.goalName or "", 1, 0.82, 0.3)
        GameTooltip:AddLine(self.note, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return row
end

local function EditBox(parent, width, numeric)
    local e = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    e:SetSize(width, 22)
    e:SetAutoFocus(false)
    e:SetFontObject("ChatFontNormal")
    if numeric then e:SetNumeric(true); e:SetMaxLetters(7) else e:SetMaxLetters(40) end
    e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    return e
end

function page:Build(content, width)
    self.width = width

    self.purseHeading = T.Heading(content, "Your Purse", width)
    self.purseHeading:SetPoint("TOPLEFT", 4, -2)
    self.purse = T.Text(content, 13, "body", C.ink)
    self.purse:SetPoint("TOPLEFT", 8, -32)
    self.purse:SetWidth(width - 16)
    self.purse:SetSpacing(3)

    self.dwarfLine = T.Text(content, 13, "title", C.highlight)
    self.dwarfLine:SetWidth(width - 16)

    self.mainHeading = T.Heading(content, "Saving For", width)
    self.mainName = T.Text(content, 18, "title", C.ink)
    self.mainCost = T.Text(content, 13, "body", C.ink)
    self.mainCost:SetJustifyH("RIGHT")
    self.mainBar = T.SkillBar(content, width - 24, 16)
    self.mainStatus = T.Text(content, 12, "body", C.inkSoft)
    self.mainStatus:SetWidth(width - 16)
    self.roadTitle = T.Text(content, 14, "title", C.gold)
    self.roadTitle:SetText("The fastest road there")
    self.road = T.Text(content, 12, "body", C.ink)
    self.road:SetWidth(width - 30)
    self.road:SetSpacing(4)

    self.listHeading = T.Heading(content, "All Your Goals", width)
    self.rows = ns.Widgets.RowPool(content, width, CreateGoalRow)
    self.hiddenText = T.Text(content, 11, "body", C.inkSoft)
    self.showHidden = SmallButton(content, "Bring them back", 140, function() Goals.ShowHidden() end)

    self.addHeading = T.Heading(content, "Add Your Own Goal", width)
    self.nameLabel = T.Text(content, 12, "body", C.ink)
    self.nameLabel:SetText("Saving for")
    self.nameBox = EditBox(content, 190)
    self.goldLabel = T.Text(content, 12, "body", C.ink)
    self.goldLabel:SetText("Gold")
    self.goldBox = EditBox(content, 60, true)
    local function Add()
        local goal = Goals.Add(self.nameBox:GetText(), self.goldBox:GetText())
        if goal then
            self.nameBox:SetText("")
            self.goldBox:SetText("")
            self.nameBox:ClearFocus()
            self.goldBox:ClearFocus()
        else
            ns.Print("Give your goal a name and a gold amount, e.g. Saving for: Robes of Arcana, Gold: 120")
        end
    end
    self.nameBox:SetScript("OnEnterPressed", function() self.goldBox:SetFocus() end)
    self.nameBox:SetScript("OnTabPressed", function() self.goldBox:SetFocus() end)
    self.goldBox:SetScript("OnEnterPressed", Add)
    self.addButton = SmallButton(content, "Add goal", 90, Add)
    self.addHelp = T.Text(content, 11, "body", C.inkSoft)
    self.addHelp:SetWidth(width - 16)
    self.addHelp:SetText("Or type  /coinwright goal 120 Robes of Arcana  in chat. Star a goal with Main and Coinwright works towards it first.")

    self.note = T.Text(content, 10, "body", C.inkSoft)
    self.note:SetWidth(width - 16)
end

local function Place(fs, y, x)
    fs:ClearAllPoints()
    fs:SetPoint("TOPLEFT", fs:GetParent(), "TOPLEFT", x or 8, y)
end

function page:Refresh(content, width)
    local rec = ns.Character.GetCurrent() or {}
    local money = Goals.Purse()
    local level = rec.level or 1
    local kinTotal, kin = Goals.KinGold()

    -- Purse
    local purse = string.format("%s carries %s.", rec.name or "You", Money(money))
    if kinTotal > 0 then
        purse = purse .. string.format("\nYour %d other %s character%s %s more, for %s in all.",
            #kin, rec.faction or "", #kin == 1 and " holds" or "s hold", Money(kinTotal), Money(money + kinTotal))
    end
    if Goals.IsHonored() then
        purse = purse .. "\n|cff2a6619Honored with your home city: 10% off riding and mounts.|r"
    end
    self.purse:SetText(purse)
    local y = -32 - self.purse:GetStringHeight() - 10

    local main = Goals.GetMain()
    local line
    if main and not main.done and money >= main.cost and level >= main.level then
        line = ns.Dwarf.Line("goalReached")
    else
        local pick = ns.Dwarf.lastPick
        line = (pick and pick.key == "goals" and ns.Dwarf.Enabled() and pick.text) or self.lastLine or ns.Dwarf.Line("goals")
    end
    self.lastLine = line
    if line then
        Place(self.dwarfLine, y)
        self.dwarfLine:SetText("\"" .. line .. "\"")
        self.dwarfLine:Show()
        y = y - self.dwarfLine:GetStringHeight() - 12
    else
        self.dwarfLine:Hide()
    end

    -- Main goal and the road to it
    Place(self.mainHeading, y, 4)
    y = y - 30
    local showMain = main ~= nil
    for _, w in ipairs({ self.mainName, self.mainCost, self.mainBar, self.mainStatus }) do w:SetShown(showMain) end
    if main then
        Place(self.mainName, y)
        self.mainName:SetText((main.main and "|cffb8860b*|r " or "") .. main.name)
        self.mainCost:ClearAllPoints()
        self.mainCost:SetPoint("TOPRIGHT", content, "TOPRIGHT", -12, y - 3)
        self.mainCost:SetText(Money(main.cost) .. (main.discounted and "  (Honored price)" or ""))
        y = y - 26
        local p = Goals.Progress(main, money)
        Place(self.mainBar, y, 12)
        self.mainBar:SetValue(p)
        self.mainBar:SetStatusBarColor(unpack(p >= 1 and { 0.3, 0.65, 0.2 } or C.goldBar))
        self.mainBar.value:SetText(string.format("%d%%", math.floor(p * 100)))
        y = y - 22
        Place(self.mainStatus, y)
        local status = StatusText(main, money, level)
        if not main.done and money < main.cost and money + kinTotal >= main.cost then
            status = status .. " Your alts' gold would cover it."
        end
        self.mainStatus:SetText(status)
        y = y - self.mainStatus:GetStringHeight() - 10

        local road = Goals.Road(main)
        if road.remaining > 0 then
            Place(self.roadTitle, y)
            self.roadTitle:Show()
            y = y - 22
            local lines = {}
            for _, step in ipairs(road.steps) do lines[#lines + 1] = "•  " .. step.text end
            if #lines == 0 then
                lines[1] = ns.Prices.GetScanInfo()
                    and "•  Nothing in your bags or recipes passes the selling rules right now. Gather or farm materials, or check the Market page after your next scan."
                    or "•  Scan the Auction House and open your profession windows, and I'll find ye the quickest gold."
            end
            Place(self.road, y, 14)
            self.road:SetText(table.concat(lines, "\n"))
            self.road:Show()
            y = y - self.road:GetStringHeight() - 14
        else
            self.roadTitle:Hide()
            self.road:Hide()
        end
    else
        self.roadTitle:Hide()
        self.road:Hide()
        Place(self.mainStatus, y)
        self.mainStatus:SetText("Every goal is done! Add a new one below.")
        self.mainStatus:Show()
        y = y - 24
    end

    -- All goals
    Place(self.listHeading, y, 4)
    y = y - 30
    self.rows:Reset()
    local all = Goals.GetAll()
    for _, g in ipairs(all) do
        local row = self.rows:Next()
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, y)
        row.goalId, row.goalName, row.note, row.isDone = g.id, g.name, g.note, g.done
        row.name:SetText((g.main and "|cffb8860b*|r " or "") .. g.name)
        row.name:SetTextColor(unpack(g.done and C.inkSoft or C.ink))
        row.cost:SetText(Money(g.cost))
        local p = g.done and 1 or Goals.Progress(g, money)
        row.bar:SetValue(p)
        row.bar:SetStatusBarColor(unpack(p >= 1 and { 0.3, 0.65, 0.2 } or C.goldBar))
        row.bar.value:SetText(string.format("%d%%", math.floor(p * 100)))
        row.status:SetText(StatusText(g, money, level))
        row.done.label:SetText(g.done and "Undo" or "Done")
        row.remove.label:SetText(g.custom and "Remove" or "Hide")
        row.star.label:SetText(g.main and "Unstar" or "Main")
        row.star:SetShown(not g.done)
        row.shade:SetColorTexture(C.ink[1], C.ink[2], C.ink[3], g.main and 0.16 or 0.07)
        y = y - ROW_HEIGHT - 6
    end
    local hidden = #Goals.GetAll(true) - #all
    if hidden > 0 then
        Place(self.hiddenText, y - 4)
        self.hiddenText:SetText(string.format("%d goal%s hidden.", hidden, hidden == 1 and "" or "s"))
        self.hiddenText:Show()
        self.showHidden:ClearAllPoints()
        self.showHidden:SetPoint("TOPLEFT", content, "TOPLEFT", 120, y)
        self.showHidden:Show()
        y = y - 30
    else
        self.hiddenText:Hide()
        self.showHidden:Hide()
    end

    -- Add your own
    y = y - 6
    Place(self.addHeading, y, 4)
    y = y - 34
    Place(self.nameLabel, y - 4)
    self.nameBox:ClearAllPoints()
    self.nameBox:SetPoint("TOPLEFT", content, "TOPLEFT", 84, y)
    self.goldLabel:ClearAllPoints()
    self.goldLabel:SetPoint("TOPLEFT", content, "TOPLEFT", 284, y - 4)
    self.goldBox:ClearAllPoints()
    self.goldBox:SetPoint("TOPLEFT", content, "TOPLEFT", 318, y)
    self.addButton:ClearAllPoints()
    self.addButton:SetPoint("TOPLEFT", content, "TOPLEFT", 388, y)
    y = y - 30
    Place(self.addHelp, y)
    y = y - self.addHelp:GetStringHeight() - 12

    Place(self.note, y)
    self.note:SetText("Prices are what WoW: Forever guides agreed on in December 2026: riding 100g at level 40, fast riding 1,000g at 60, epic mount 200g. Being Honored with your race's home city takes 10% off. Blizzard hasn't published a price list, so check your trainer. Hover a goal for details.")
    y = y - self.note:GetStringHeight() - 10
    content:SetHeight(-y)
end

ns.Journal.RegisterPage(page)

local function QueueRefresh()
    if ns.Journal.currentPage ~= "goals" or page.queued then return end
    page.queued = true
    C_Timer.After(0.3, function()
        page.queued = false
        if ns.Journal.currentPage == "goals" then ns.Journal.Refresh() end
    end)
end
for _, message in ipairs({ "GOALS_CHANGED", "CHARACTER_UPDATED", "PRICES_UPDATED", "RECIPES_UPDATED", "RULES_CHANGED" }) do
    ns.On(message, QueueRefresh)
end
