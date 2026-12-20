--[[
  Coinwright - Armory page
  What you wear, scored for your spec, and the wanted list: upgrades the
  Auction House scans have seen (world drops included), with the price
  and who can craft them.
]]

local _, ns = ...
local T = ns.Theme
local C = T.colors
local Gear = ns.Gear

local page = {
    id = "armory",
    module = "armory",
    title = "Armory",
    subtitle = "Auction finds",
    order = 25,
}

local ORDER = { 1, 2, 3, 15, 5, 9, 10, 6, 7, 8, 11, 12, 13, 14, 16, 17, 18 }

function page:Build(content, width)
    self.width, self.content = width, content
    self.heading = T.Heading(content, "Your Gear", width)
    self.heading:SetPoint("TOPLEFT", 4, -2)
    self.note = T.Text(content, 11, "body", C.inkSoft)
    self.note:SetPoint("TOPLEFT", 4, -32)
    self.note:SetWidth(width - 8)
    self.rows = {}
    self.scan = ns.Widgets.Button(content, "Check the last scan again", 210, function() Gear.CheckScan() end)
end

local function Line(self, i)
    local fs = self.rows[i]
    if not fs then
        fs = T.Text(self.content, 12, "body", C.ink)
        fs:SetWidth(self.width - 16)
        self.rows[i] = fs
    end
    return fs
end

function page:Refresh(content)
    local rec = ns.Character.GetCurrent()
    if not rec then return end
    local prof = ns.Profile.Get(rec)
    self.note:SetText(string.format("Scored for %s with your stat weights (Profile page). Item tooltips show the same numbers: \"+12%% for %s\" means 12%% better than what you wear in that slot.",
        prof.spec or "your spec", prof.spec or "your spec"))
    local y = -32 - self.note:GetStringHeight() - 10
    for _, fs in ipairs(self.rows) do fs:Hide() end
    local n = 0
    local function Add(text, colour, gap)
        n = n + 1
        local fs = Line(self, n)
        fs:SetText(text)
        fs:SetTextColor(unpack(colour or C.ink))
        fs:ClearAllPoints()
        fs:SetPoint("TOPLEFT", 8, y - (gap or 0))
        fs:Show()
        y = y - (gap or 0) - fs:GetStringHeight() - 3
    end
    for _, slot in ipairs(ORDER) do
        local link = GetInventoryItemLink and GetInventoryItemLink("player", slot)
        local info = link and Gear.Info(link)
        Add(string.format("%-10s %s%s", Gear.slotNames[slot] or slot, info and info.name or "|cff8a6a3aempty|r",
            info and string.format("  (score %d)", math.floor(Gear.Score(info, rec) + 0.5)) or ""))
    end

    Add("Wanted from the Auction House", C.title or C.ink, 12)
    local wanted = Gear.Wanted(rec)
    if #wanted == 0 then
        local info = ns.Prices.GetScanInfo and ns.Prices.GetScanInfo()
        Add(info and "Nothing on the Auction House beats your gear right now. Every full scan is checked again."
            or "Scan the Auction House once (Market tab) and Coinwright looks for upgrades in it.", C.inkSoft)
    end
    for i, w in ipairs(wanted) do
        if i > 20 then break end
        local craft = Gear.CraftText(w.id)
        Add(string.format("%s  %s, %s for %s%s%s", w.name or "?", w.slot or "?", Gear.UpgradeText(w.pct),
            w.price and ns.FormatMoney(w.price) or "?", ((w.reqLevel or 0) > (rec.level or 1) and (" (level " .. w.reqLevel .. ")") or "")
                .. ((w.price and w.price > (GetMoney and GetMoney() or 0)) and "  |cff8a2a1acan't afford yet|r" or ""),
            craft and ("\n      " .. craft) or ""), C.green)
    end
    self.scan:ClearAllPoints()
    self.scan:SetPoint("TOPLEFT", 8, y - 8)
    y = y - 44
    Add("Quest rewards and dungeon drops that are upgrades show up in the route itself and on their tooltips.", C.inkSoft)
    self.content:SetHeight(-y + 20)
end

ns.Journal.RegisterPage(page)
ns.On("WANTED_UPDATED", function() if ns.Journal.currentPage == "armory" then ns.Journal.Refresh() end end)
