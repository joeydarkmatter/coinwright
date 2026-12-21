--[[
  Coinwright - Chapter IV: Travels
  Your trainers, supplies and the best farming spots for your skill, each
  with a Guide me button that starts the travel arrow.
]]

local _, ns = ...
local T = ns.Theme
local C = T.colors
local Places, Nav = ns.Places, ns.Navigator

local page = {
    id = "travels",
    module = "wayfinder",
    subtitle = "Guide & Travel",
    title = "Travels",
    order = 40,
    tooltip = "Guides you to trainers, supplies and farming spots.",
    voice = "travels",
}

local ROW_HEIGHT = 46

local function SmallButton(parent, text, width, onClick)
    local b = ns.Widgets.Button(parent, text, width, onClick)
    b:SetHeight(22)
    T.SetFont(b.label, "title", 12)
    return b
end

local function CreateRow(parent, width)
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(width, ROW_HEIGHT)
    row.shade = row:CreateTexture(nil, "BACKGROUND")
    row.shade:SetAllPoints()
    row.shade:SetColorTexture(C.ink[1], C.ink[2], C.ink[3], 0.07)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(30, 30)
    row.icon:SetPoint("LEFT", 6, 0)
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.name = T.Text(row, 13, "title", C.ink)
    row.name:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 8, 0)
    row.name:SetPoint("RIGHT", row, "RIGHT", -110, 0)
    row.name:SetWordWrap(false)
    row.detail = T.Text(row, 11, "body", C.inkSoft)
    row.detail:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -3)
    row.detail:SetPoint("RIGHT", row, "RIGHT", -110, 0)
    row.detail:SetWordWrap(false)
    row.go = SmallButton(row, "Guide me", 96, function()
        local place = row.place
        if row.refine then place = row.refine(place) end
        if place then Nav.Start(place) end
    end)
    row.go:SetPoint("RIGHT", -6, 0)
    row:EnableMouse(true)
    row:SetScript("OnEnter", function(self)
        if not self.place then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(self.name:GetText() or "", 1, 0.82, 0.3)
        if self.place.note then GameTooltip:AddLine(self.place.note, 1, 1, 1, true) end
        if self.extra then GameTooltip:AddLine(self.extra, 0.8, 0.8, 0.8, true) end
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return row
end

local SOURCE_TEXT = {
    learned = "you've been here",
    questie = "from QuestieDB",
    guess = "rough spot",
}

local function Where(place)
    local d, same, _, cont = Places.Measure(place)
    local parts = { place.title and place.name or nil, Places.MapName(place.map) }
    if d then
        parts[#parts + 1] = d >= 1000 and string.format("%.1fk yd", d / 1000) or string.format("%d yd", d)
    elseif same == false then
        parts[#parts + 1] = "in " .. Places.ContinentName(cont)
    end
    parts[#parts + 1] = SOURCE_TEXT[place.source]
    local out = {}
    for _, p in ipairs(parts) do if p then out[#out + 1] = p end end
    return table.concat(out, "  ·  ")
end

-- Every trainer this character could use, with why.
local function TrainerEntries(rec)
    local list = {}
    local classPlace = Places.Find("class:" .. (rec.classFile or ""), rec)
    if classPlace then
        local level = rec.level or 1
        local ready = level % 2 == 0 and (rec.classTrainedAt or 0) < level
        list[#list + 1] = { label = (rec.className or "Class") .. " trainer", place = classPlace,
            icon = "Interface\\Icons\\INV_Misc_Book_09", ready = ready,
            why = ready and "New spells are likely waiting for you." or "New spells come every even level." }
    end
    for _, prof in ipairs(rec.professions or {}) do
        local info = ns.ProfessionData.Get(prof.skillLine) or ns.ProfessionData.FindByName(prof.name)
        local key = info and info.key or prof.name
        local place = key and Places.Find("prof:" .. key, rec)
        if place then
            local hint, state = ns.ProfessionData.GetTrainingHint(prof.rank, prof.maxRank, rec.level)
            list[#list + 1] = { label = (prof.name or key) .. " trainer", place = place, icon = prof.icon or (info and info.icon),
                ready = state == "ready", why = hint }
        end
    end
    local goal = ns.Goals and ns.Goals.Find("riding40")
    if (rec.level or 1) >= 38 and not (goal and goal.done) then
        local place = Places.Find("riding", rec)
        if place then
            list[#list + 1] = { label = "Riding trainer", place = place, icon = "Interface\\Icons\\Ability_Mount_RidingHorse",
                ready = (rec.level or 1) >= 40, why = (rec.level or 1) >= 40 and "You're old enough to ride! Riding costs 100g." or "Riding unlocks at level 40." }
        end
    end
    return list
end

function page:Build(content, width)
    self.width = width
    self.planHeading = T.Heading(content, "Coinwright's Plan for You", width)
    self.guideButton = SmallButton(content, "Start the guide", 140, function()
        ns.Guide.Toggle()
    end)
    self.planIntro = T.Text(content, 11, "body", C.inkSoft)
    self.planIntro:SetWidth(width - 16)
    self.stepTexts = {}
    self.otherHeading = T.Heading(content, "Or Go Somewhere Yourself", width)
    self.dwarfLine = T.Text(content, 13, "title", C.highlight)
    self.dwarfLine:SetWidth(width - 16)
    self.status = T.Text(content, 12, "body", C.ink)
    self.status:SetWidth(width - 140)
    self.stop = SmallButton(content, "Stop guiding", 120, function() Nav.Stop(true) end)

    self.trainHeading = T.Heading(content, "Your Trainers", width)
    self.tour = SmallButton(content, "Visit all ready", 130, function()
        local stops = {}
        for _, e in ipairs(TrainerEntries(ns.Character.GetCurrent() or {})) do
            if e.ready then stops[#stops + 1] = e.place end
        end
        if #stops == 0 then
            ns.Print("None of your trainers has anything new for you right now.")
        else
            Nav.StartRoute(stops)
        end
    end)
    self.trainRows = ns.Widgets.RowPool(content, width, CreateRow)

    self.supplyHeading = T.Heading(content, "Supplies", width)
    self.supplyRows = ns.Widgets.RowPool(content, width, CreateRow)

    self.farmHeading = T.Heading(content, "Farming Spots for Your Skill", width)
    self.farmEmpty = T.Text(content, 12, "body", C.inkSoft)
    self.farmEmpty:SetWidth(width - 16)
    self.farmRows = ns.Widgets.RowPool(content, width, CreateRow)

    self.note = T.Text(content, 10, "body", C.inkSoft)
    self.note:SetWidth(width - 16)
end

local function Place(fs, y, x)
    fs:ClearAllPoints()
    fs:SetPoint("TOPLEFT", fs:GetParent(), "TOPLEFT", x or 8, y)
end

local function FillRow(row, content, y, e)
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, y)
    row.place, row.refine, row.extra = e.place, e.refine, e.extra
    row.icon:SetTexture(e.icon or "Interface\\Icons\\INV_Misc_Map_01")
    row.name:SetText((e.ready and "|cff2a6619*|r " or "") .. e.label)
    row.detail:SetText((e.why and (e.why .. "  ·  ") or "") .. Where(e.place))
    row.shade:SetColorTexture(C.ink[1], C.ink[2], C.ink[3], e.ready and 0.15 or 0.07)
end

function page:Refresh(content, width)
    local rec = ns.Character.GetCurrent() or {}
    Places.IndexQuestie()
    local y = -4

    local pick = ns.Dwarf.lastPick
    local line = (pick and pick.key == "travels" and ns.Dwarf.Enabled() and pick.text) or self.lastLine or ns.Dwarf.Line("travels")
    self.lastLine = line
    if line then
        Place(self.dwarfLine, y)
        self.dwarfLine:SetText("\"" .. line .. "\"")
        self.dwarfLine:Show()
        y = y - self.dwarfLine:GetStringHeight() - 10
    else
        self.dwarfLine:Hide()
    end

    -- The plan
    Place(self.planHeading, y, 4)
    self.guideButton:ClearAllPoints()
    self.guideButton:SetPoint("TOPRIGHT", content, "TOPRIGHT", -4, y + 2)
    self.guideButton.label:SetText(ns.Guide.IsRunning() and "Stop the guide" or "Start the guide")
    y = y - 30
    local plan = ns.Guide.BuildPlan()
    local patches, zones = ns.Learn.Summary()
    Place(self.planIntro, y)
    self.planIntro:SetText(#plan == 0
        and "Nothing to do right now: your skills are trained, your bags are sorted. Check back after you level up."
        or string.format("Press Start and just follow the arrow: I'll tell you what to do at each stop and move on by myself when it's done. I learn as you play%s.",
            patches > 0 and string.format(" (I know %d gathering patches in %d zone%s from your trips so far)", patches, zones, zones == 1 and "" or "s") or ""))
    y = y - self.planIntro:GetStringHeight() - 8
    for _, fs in ipairs(self.stepTexts) do fs:Hide() end
    self.choiceButtons = self.choiceButtons or {}
    for _, b in ipairs(self.choiceButtons) do b:Hide() end
    local usedButtons = 0
    for i, step in ipairs(plan) do
        local fs = self.stepTexts[i]
        if not fs then
            fs = T.Text(content, 12, "body", C.ink)
            fs:SetWidth(width - 24)
            fs:SetSpacing(2)
            self.stepTexts[i] = fs
        end
        local current = ns.Guide.IsRunning() and ns.Guide.step and ns.Guide.step.id == step.id
        local progress = step.progress and step.progress() or ""
        fs:SetText(string.format("%s|cff9e6b0d%d. %s|r%s\n%s\n|cff6b4a25Why:|r %s\n|cff6b4a25How:|r %s",
            current and "|cff2a6619>> |r" or "", i, step.title, progress ~= "" and ("  (" .. progress .. ")") or "",
            step.what, step.why or "", step.how or ""))
        Place(fs, y, 12)
        fs:Show()
        y = y - fs:GetStringHeight() - 10
        for c, choice in ipairs(step.choices or {}) do
            usedButtons = usedButtons + 1
            local b = self.choiceButtons[usedButtons]
            if not b then
                b = SmallButton(content, "", 130, function(btn) ns.Guide.Choose(btn.choiceKey, btn.value) end)
                b:SetScript("OnClick", function(btn) ns.Guide.Choose(btn.choiceKey, btn.value) end)
                self.choiceButtons[usedButtons] = b
            end
            b.choiceKey, b.value = step.choiceKey, choice.value
            b.label:SetText(choice.label)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", content, "TOPLEFT", 24 + (c - 1) * 140, y)
            b:Show()
        end
        if step.choices then y = y - 30 end
    end
    y = y - 6
    Place(self.otherHeading, y, 4)
    y = y - 30

    Place(self.status, y)
    if Nav.IsGuiding() then
        local d = Nav.dest
        self.status:SetText("Guiding you to |cff2a6619" .. (d.name or d.title or "?") .. "|r in " .. Places.MapName(d.map)
            .. (#Nav.route > 0 and string.format(", then %d more stop%s.", #Nav.route, #Nav.route == 1 and "" or "s") or "."))
        self.stop:ClearAllPoints()
        self.stop:SetPoint("TOPRIGHT", content, "TOPRIGHT", -4, y + 2)
        self.stop:Show()
    else
        self.status:SetText("Press Guide me and a gilded arrow will point the way. Drag the arrow anywhere you like.")
        self.stop:Hide()
    end
    y = y - math.max(24, self.status:GetStringHeight() + 10)

    -- Trainers
    Place(self.trainHeading, y, 4)
    self.tour:ClearAllPoints()
    self.tour:SetPoint("TOPRIGHT", content, "TOPRIGHT", -4, y + 2)
    y = y - 30
    self.trainRows:Reset()
    for _, e in ipairs(TrainerEntries(rec)) do
        FillRow(self.trainRows:Next(), content, y, e)
        y = y - ROW_HEIGHT - 4
    end
    y = y - 8

    -- Supplies
    Place(self.supplyHeading, y, 4)
    y = y - 30
    self.supplyRows:Reset()
    local supplies = Places.Find("supplies", rec)
    if supplies then
        FillRow(self.supplyRows:Next(), content, y, { label = "Trade supplies vendor", place = supplies,
            icon = "Interface\\Icons\\INV_Fabric_Linen_01", why = "Thread, vials, flux and dyes" })
        y = y - ROW_HEIGHT - 4
    end
    y = y - 8

    -- Farming
    Place(self.farmHeading, y, 4)
    y = y - 30
    self.farmRows:Reset()
    local any = false
    for _, prof in ipairs(rec.professions or {}) do
        local info = ns.ProfessionData.Get(prof.skillLine) or ns.ProfessionData.FindByName(prof.name)
        if info and ns.PlaceData.farming[info.key] then
            local place, tier = Places.FarmSpot(info.key, prof.rank, rec)
            if place then
                any = true
                FillRow(self.farmRows:Next(), content, y, {
                    label = string.format("%s %d: %s", prof.name or info.key, prof.rank or 0, place.name),
                    place = place, icon = prof.icon or info.icon,
                    why = table.concat(tier.nodes, ", "),
                    refine = function(p)
                        -- spots you've gathered, or Questie's; never a guess (Joey, 1.7.2)
                        local loop = ns.Guide.FarmLoop(info.key, p.map, tier)
                        if loop[1] then return loop[1] end
                        local r = Places.RefineFarmSpot(p, tier)
                        if r and r.source == "questie" then return r end
                        local first, how = ns.Guide.NoSpotsText(info.key, p.map, tier.nodes)
                        ns.Print(first .. " " .. how)
                        return nil
                    end,
                    extra = string.format("Good from skill %d to %d.", tier.min, tier.max),
                })
                y = y - ROW_HEIGHT - 4
            end
        end
    end
    if any then
        self.farmEmpty:Hide()
    else
        Place(self.farmEmpty, y)
        self.farmEmpty:SetText("Learn a gathering skill (Herbalism, Mining, Skinning or Fishing) and I'll show you where to go.")
        self.farmEmpty:Show()
        y = y - self.farmEmpty:GetStringHeight() - 10
    end
    y = y - 8

    Place(self.note, y)
    local q = Places.questie.state
    local qText = q == "ready" and "QuestieDB is installed, so most spots are exact."
        or q == "reading" and "Reading NPC spots from QuestieDB..."
        or "Tip: install the free QuestieDB addon from CurseForge for exact trainer and herb spots."
    self.note:SetText(string.format("Coinwright remembers every trainer and trade-supplies vendor you talk to (%d so far), so spots get better as you play. %s Rough spots take you to the right town or zone; then ask a guard. Your next destination is saved if you log out.",
        Places.LearnedCount(), qText))
    y = y - self.note:GetStringHeight() - 10
    content:SetHeight(-y)
end

ns.Journal.RegisterPage(page)

local function QueueRefresh()
    if ns.Journal.currentPage ~= "travels" or page.queued then return end
    page.queued = true
    C_Timer.After(0.5, function()
        page.queued = false
        if ns.Journal.currentPage == "travels" then ns.Journal.Refresh() end
    end)
end
for _, message in ipairs({ "TRAVEL_CHANGED", "PLACES_UPDATED", "CHARACTER_UPDATED", "GUIDE_CHANGED", "LEARNED" }) do
    ns.On(message, QueueRefresh)
end
ns.RegisterEvent("ZONE_CHANGED_NEW_AREA", QueueRefresh)
