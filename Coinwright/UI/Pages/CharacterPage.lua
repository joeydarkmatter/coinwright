--[[
  Coinwright - Chapter I: The Character
  Shows who you are and the professions you know, with plain advice on
  the next training rank and on good profession pairings.
]]

local _, ns = ...
local T = ns.Theme
local P = ns.ProfessionData
local C = T.colors

local page = {
    id = "character",
    module = "workshop",
    subtitle = "Professions",
    title = "Professions",
    order = 10,
    tooltip = "Your level, faction, gold and professions, read automatically.",
}

local ROW_HEIGHT = 58

local function CreateProfessionRow(parent, width)
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(width, ROW_HEIGHT)

    local frame = row:CreateTexture(nil, "ARTWORK", nil, 0)
    frame:SetSize(40, 40)
    frame:SetPoint("TOPLEFT", 4, -4)
    frame:SetColorTexture(C.ink[1], C.ink[2], C.ink[3], 0.85)

    row.icon = row:CreateTexture(nil, "ARTWORK", nil, 1)
    row.icon:SetSize(36, 36)
    row.icon:SetPoint("CENTER", frame, "CENTER")
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    row.name = T.Text(row, 16, "title", C.ink)
    row.name:SetPoint("TOPLEFT", frame, "TOPRIGHT", 10, 1)

    row.rank = T.Text(row, 11, "body", C.inkSoft)
    row.rank:SetPoint("TOPRIGHT", row, "TOPRIGHT", -4, -4)
    row.rank:SetJustifyH("RIGHT")

    row.bar = T.SkillBar(row, width - 60, 11)
    row.bar:SetPoint("TOPLEFT", frame, "TOPRIGHT", 10, -20)

    row.hint = T.Text(row, 11, "body", C.inkSoft)
    row.hint:SetPoint("TOPLEFT", row.bar, "BOTTOMLEFT", 0, -4)
    row.hint:SetWidth(width - 60)
    return row
end

local function FillRow(row, prof, level)
    row.icon:SetTexture(prof.icon)
    row.name:SetText(prof.name)
    local role = prof.role == "gathering" and "Gathering" or "Crafting"
    row.rank:SetText(string.format("%s  ·  %s", prof.rankTitle or "", role))
    local maxRank = math.max(prof.maxRank or 0, 1)
    row.bar:SetMinMaxValues(0, maxRank)
    row.bar:SetValue(prof.rank or 0)
    local bonus = (prof.modifier or 0) > 0 and string.format(" (+%d)", prof.modifier) or ""
    row.bar.value:SetText(string.format("%d / %d%s", prof.rank or 0, prof.maxRank or 0, bonus))

    local hint, state = P.GetTrainingHint(prof.rank, prof.maxRank, level)
    row.hint:SetText(hint)
    if state == "ready" then
        row.hint:SetTextColor(unpack(C.green))
    elseif state == "waiting" then
        row.hint:SetTextColor(unpack(C.red))
    else
        row.hint:SetTextColor(unpack(C.inkSoft))
    end
    row:Show()
end

-- Short, friendly advice based on what the character knows.
local function BuildCounsel(rec)
    local lines = {}
    local primaries, known = {}, {}
    for _, prof in ipairs(rec.professions or {}) do
        known[prof.key] = true
        if prof.kind == "primary" then table.insert(primaries, prof) end
    end

    if #primaries == 0 then
        table.insert(lines, "You know no main profession yet. Herbalism, Mining and Skinning earn coin from your very first level, and trainers wait in every capital city.")
    elseif #primaries == 1 then
        table.insert(lines, string.format("You have room for one more main profession beside %s.", primaries[1].name))
    end

    local gatherers = 0
    for _, prof in ipairs(primaries) do
        if prof.role == "gathering" then gatherers = gatherers + 1 end
        local partners = P.partners[prof.key]
        if partners and #primaries < 2 then
            local missing = {}
            for _, partner in ipairs(partners) do
                if not known[partner] then table.insert(missing, partner) end
            end
            if #missing > 0 then
                table.insert(lines, string.format("%s pairs well with %s, so you can gather or make your own materials.", prof.name, table.concat(missing, " or ")))
            end
        end
    end
    if gatherers == 2 then
        table.insert(lines, "Two gathering professions: a fine way to earn steady gold by selling raw materials.")
    end
    if not known.Fishing and not known.Cooking then
        table.insert(lines, "Fishing and Cooking cost no main profession slot and sell well on the Auction House.")
    end
    if not ns.Prices.GetScanInfo() then
        table.insert(lines, "Visit an auctioneer and press Coinwright Scan to learn what your materials are worth (see the Market tab).")
    end
    if not ns.Recipes.HasAny() then
        table.insert(lines, "Open each profession window once so Coinwright can copy your recipes for craft-or-sell advice.")
    end
    return lines
end

function page:Build(content, width)
    -- Portrait with a gold ring
    self.portrait = content:CreateTexture(nil, "ARTWORK", nil, 1)
    self.portrait:SetSize(64, 64)
    self.portrait:SetPoint("TOPLEFT", 6, -4)
    local ring = content:CreateTexture(nil, "ARTWORK", nil, 2)
    ring:SetTexture(T.media .. "Ring")
    ring:SetSize(86, 86)
    ring:SetPoint("CENTER", self.portrait, "CENTER")

    self.nameText = T.Text(content, 24, "title", C.ink)
    self.nameText:SetPoint("TOPLEFT", self.portrait, "TOPRIGHT", 18, 2)

    self.descText = T.Text(content, 13, "body", C.ink)
    self.descText:SetPoint("TOPLEFT", self.nameText, "BOTTOMLEFT", 0, -4)

    self.factionIcon = content:CreateTexture(nil, "ARTWORK")
    self.factionIcon:SetSize(18, 18)
    self.factionIcon:SetPoint("TOPLEFT", self.descText, "BOTTOMLEFT", -2, -4)
    self.factionText = T.Text(content, 13, "body", C.ink)
    self.factionText:SetPoint("LEFT", self.factionIcon, "RIGHT", 4, 0)

    self.moneyText = T.Text(content, 13, "body", C.ink)
    self.moneyText:SetPoint("TOPRIGHT", content, "TOPRIGHT", -4, -6)
    self.moneyText:SetJustifyH("RIGHT")
    self.zoneText = T.Text(content, 11, "body", C.inkSoft)
    self.zoneText:SetPoint("TOPRIGHT", self.moneyText, "BOTTOMRIGHT", 0, -6)
    self.zoneText:SetJustifyH("RIGHT")

    self.primaryHeading, self.primaryLine = T.Heading(content, "Professions", width)
    self.secondaryHeading, self.secondaryLine = T.Heading(content, "Secondary Skills", width)
    self.counselHeading, self.counselLine = T.Heading(content, "Coinwright's Counsel", width)
    self.wayHeading, self.wayLine = T.Heading(content, "On the Way", width)
    self.wayText = T.Text(content, 13, "body", C.ink)
    self.wayText:SetWidth(width - 10)
    self.wayText:SetSpacing(3)
    self.altsHeading, self.altsLine = T.Heading(content, "Across Your Characters", width)
    self.altsText = T.Text(content, 13, "body", C.ink)
    self.altsText:SetWidth(width - 10)
    self.altsText:SetSpacing(3)

    self.primaryEmpty = T.Text(content, 12, "body", C.inkSoft)
    self.primaryEmpty:SetWidth(width - 10)
    self.secondaryEmpty = T.Text(content, 12, "body", C.inkSoft)
    self.secondaryEmpty:SetWidth(width - 10)

    self.counselText = T.Text(content, 12, "body", C.ink)
    self.counselText:SetWidth(width - 10)
    self.counselText:SetSpacing(3)

    self.note = T.Text(content, 10, "body", C.inkSoft)
    self.note:SetWidth(width - 10)
    self.note:SetText("Training ranks follow classic rules; WoW: Forever may differ. Data updates by itself as you play.")

    self.rows = {}
    self.width = width
end

function page:GetRow(i)
    if not self.rows[i] then
        self.rows[i] = CreateProfessionRow(self.content, self.width)
    end
    return self.rows[i]
end

function page:Refresh(content, width)
    local rec = ns.Character.GetCurrent()
    if not rec then
        self.nameText:SetText("Reading your character...")
        return
    end

    pcall(SetPortraitTexture, self.portrait, "player")

    local classColor = RAID_CLASS_COLORS and rec.classFile and RAID_CLASS_COLORS[rec.classFile]
    self.nameText:SetText(rec.name or "?")
    local className = rec.className or "?"
    if classColor and classColor.WrapTextInColorCode then
        className = classColor:WrapTextInColorCode(className)
    end
    self.descText:SetText(string.format("Level %d %s %s", rec.level or 0, rec.race or "", className))

    if rec.faction == "Horde" or rec.faction == "Alliance" then
        self.factionIcon:SetTexture("Interface\\FriendsFrame\\PlusManz-" .. rec.faction)
        self.factionIcon:Show()
    else
        self.factionIcon:Hide()
    end
    self.factionText:SetText(rec.factionName or rec.faction or "No faction yet")

    self.moneyText:SetText("Purse: " .. ns.FormatMoney(rec.money))
    self.zoneText:SetText(rec.zone and rec.zone ~= "" and ("Now in " .. rec.zone) or "")

    -- Lay out the profession rows
    local primaries, secondaries = {}, {}
    for _, prof in ipairs(rec.professions or {}) do
        table.insert(prof.kind == "primary" and primaries or secondaries, prof)
    end

    for _, row in ipairs(self.rows) do row:Hide() end
    local y = -96
    local rowIndex = 0

    local function Section(heading, line, list, emptyText, emptyMessage)
        heading:ClearAllPoints()
        heading:SetPoint("TOPLEFT", content, "TOPLEFT", 4, y)
        y = y - 30
        if #list == 0 then
            emptyText:ClearAllPoints()
            emptyText:SetPoint("TOPLEFT", content, "TOPLEFT", 8, y)
            emptyText:SetText(emptyMessage)
            emptyText:Show()
            y = y - emptyText:GetStringHeight() - 14
        else
            emptyText:Hide()
            for _, prof in ipairs(list) do
                rowIndex = rowIndex + 1
                local row = self:GetRow(rowIndex)
                row:ClearAllPoints()
                row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, y)
                FillRow(row, prof, rec.level)
                y = y - ROW_HEIGHT
            end
            y = y - 6
        end
    end

    Section(self.primaryHeading, self.primaryLine, primaries, self.primaryEmpty,
        "No main profession learned yet. Visit a profession trainer to begin.")
    Section(self.secondaryHeading, self.secondaryLine, secondaries, self.secondaryEmpty,
        "No secondary skills yet. Cooking and Fishing trainers are found in most towns.")

    -- profession stops the guide will fit into your route
    local WAY = { gather = true, craft = true, smelt = true, train = true, sell = true, learn = true, tool = true, mail = true }
    local way = {}
    if ns.Guide and ns.Guide.BuildPlan then
        local ok, plan = pcall(ns.Guide.BuildPlan)
        for _, step in ipairs(ok and plan or {}) do
            if WAY[step.kind] and #way < 6 then way[#way + 1] = "•  " .. (step.title or "?") end
        end
    end
    if #way == 0 then way[1] = "Nothing to fit in right now. Gathering, crafting and trainer stops show here when they're on your route." end
    self.wayHeading:ClearAllPoints(); self.wayHeading:SetPoint("TOPLEFT", content, "TOPLEFT", 4, y)
    y = y - 30
    self.wayText:ClearAllPoints(); self.wayText:SetPoint("TOPLEFT", content, "TOPLEFT", 8, y)
    self.wayText:SetText(table.concat(way, "\n"))
    y = y - self.wayText:GetStringHeight() - 14

    -- what your other characters already cover (Coinwright suggests the gaps)
    local alts = {}
    if ns.GoldPlan and ns.GoldPlan.OtherProfessions then
        local _, byWho = ns.GoldPlan.OtherProfessions(rec)
        local keys = {}
        for k in pairs(byWho) do keys[#keys + 1] = k end
        table.sort(keys)
        for _, k in ipairs(keys) do alts[#alts + 1] = string.format("•  %s: %s", k, table.concat(byWho[k], ", ")) end
        local ok, sug = pcall(ns.GoldPlan.Suggest, rec)
        if ok and type(sug) == "table" and sug.picks and sug.picks[1] then
            alts[#alts + 1] = "Suggested for this character (fills the gaps): " .. table.concat(sug.picks, " and ")
        end
    end
    if #alts == 0 then alts[1] = "Log in on your other characters once so Coinwright can plan professions across all of them." end
    self.altsHeading:ClearAllPoints(); self.altsHeading:SetPoint("TOPLEFT", content, "TOPLEFT", 4, y)
    y = y - 30
    self.altsText:ClearAllPoints(); self.altsText:SetPoint("TOPLEFT", content, "TOPLEFT", 8, y)
    self.altsText:SetText(table.concat(alts, "\n"))
    y = y - self.altsText:GetStringHeight() - 14

    self.counselHeading:ClearAllPoints()
    self.counselHeading:SetPoint("TOPLEFT", content, "TOPLEFT", 4, y)
    y = y - 30
    local lines = BuildCounsel(rec)
    for i, line in ipairs(lines) do lines[i] = "•  " .. line end
    self.counselText:ClearAllPoints()
    self.counselText:SetPoint("TOPLEFT", content, "TOPLEFT", 8, y)
    self.counselText:SetText(table.concat(lines, "\n"))
    y = y - self.counselText:GetStringHeight() - 14

    self.note:ClearAllPoints()
    self.note:SetPoint("TOPLEFT", content, "TOPLEFT", 8, y)
    y = y - self.note:GetStringHeight() - 10

    content:SetHeight(-y)
end

ns.Journal.RegisterPage(page)
