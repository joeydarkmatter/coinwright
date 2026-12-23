--[[
  Coinwright - Dungeons page (Wayfinder)
  Every dungeon by level, the ones that fit you highlighted, and your
  dungeon entries this hour.
]]

local _, ns = ...
local T = ns.Theme
local C = T.colors

local page = {
    id = "dungeons",
    module = "wayfinder",
    subtitle = "Dungeons",
    title = "Dungeons",
    order = 45,
}

function page:Build(content, width)
    self.width = width
    self.heading = T.Heading(content, "Dungeons by Level", width)
    self.heading:SetPoint("TOPLEFT", 4, -2)
    self.entries = T.Text(content, 12, "body", C.ink)
    self.entries:SetPoint("TOPLEFT", 4, -34)
    self.entries:SetWidth(width - 8)
    self.tip = T.Text(content, 11, "body", C.inkSoft)
    self.tip:SetPoint("TOPLEFT", self.entries, "BOTTOMLEFT", 0, -4)
    self.tip:SetWidth(width - 8)
    self.tip:SetText("Forever dungeon quests pay much more XP than classic ones, and quests can't be shared: everyone picks up their own before you go in. There's no dungeon finder, so ask in chat for a group.")
    self.rows = {}
end

function page:Refresh(content)
    local D = ns.LevelingData
    local rec = ns.Character.GetCurrent() or {}
    local level = rec.level or 1
    local used, limit, wait = ns.Dungeons.EntryState(rec)
    self.entries:SetText(string.format("Dungeon entries this hour: %d of %d%s", used, limit,
        wait > 0 and string.format(" (next one frees up in %d min)", math.ceil(wait / 60)) or ""))
    local y = -34 - self.entries:GetStringHeight() - 4 - self.tip:GetStringHeight() - 12
    for _, fs in ipairs(self.rows) do fs:Hide() end
    for i, d in ipairs(D.dungeons) do
        local fs = self.rows[i]
        if not fs then
            fs = T.Text(content, 12, "body", C.ink)
            fs:SetWidth(self.width - 8)
            self.rows[i] = fs
        end
        local fits = level >= d.min - 1 and level <= d.max
        local enemy = d.side and rec.faction and d.side ~= rec.faction
        local extra = {}
        if d.new then extra[#extra + 1] = "new" end
        if enemy then extra[#extra + 1] = "deep in " .. d.side .. " land" end
        fs:SetText(string.format("%s%d-%d   %s  ·  %s%s", fits and "> " or "   ", d.min, d.max, d.name, d.zone,
            #extra > 0 and ("  (" .. table.concat(extra, ", ") .. ")") or ""))
        fs:SetTextColor(unpack(fits and C.green or (level > d.max and C.inkSoft or C.ink)))
        fs:ClearAllPoints()
        fs:SetPoint("TOPLEFT", 4, y)
        fs:Show()
        y = y - 18
    end
    content:SetHeight(-y + 20)
end

ns.Journal.RegisterPage(page)
ns.On("DUNGEONS_UPDATED", function() if ns.Journal.currentPage == "dungeons" then ns.Journal.Refresh() end end)
