--[[
  Coinwright - The Roster
  Every character Coinwright has met on this account, with professions
  and gold. Log in once on each alt and it appears here.
]]

local _, ns = ...
local T = ns.Theme
local C = T.colors

local page = {
    id = "roster",
    module = "roster",
    title = "Your characters",
    subtitle = "Alts",
    order = 50,
    tooltip = "All your characters, their professions and their gold.",
    voice = "roster",
}

local ROW_HEIGHT = 54

local function CreateRow(parent, width)
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(width, ROW_HEIGHT)

    row.shade = row:CreateTexture(nil, "BACKGROUND")
    row.shade:SetAllPoints()
    row.shade:SetColorTexture(C.ink[1], C.ink[2], C.ink[3], 0.08)

    row.faction = row:CreateTexture(nil, "ARTWORK")
    row.faction:SetSize(22, 22)
    row.faction:SetPoint("TOPLEFT", 6, -6)

    row.name = T.Text(row, 16, "title", C.ink)
    row.name:SetPoint("TOPLEFT", row.faction, "TOPRIGHT", 6, 0)

    row.desc = T.Text(row, 12, "body", C.ink)
    row.desc:SetPoint("LEFT", row.name, "RIGHT", 8, -1)

    row.money = T.Text(row, 12, "body", C.ink)
    row.money:SetPoint("TOPRIGHT", -6, -8)
    row.money:SetJustifyH("RIGHT")

    row.profs = T.Text(row, 11, "body", C.ink)
    row.profs:SetPoint("TOPLEFT", row.faction, "BOTTOMLEFT", 2, -6)
    row.profs:SetWidth(width - 120)
    row.profs:SetWordWrap(false)

    row.next = T.Text(row, 12, "body", C.inkSoft)
    row.next:SetPoint("TOPLEFT", row.profs, "BOTTOMLEFT", 0, -4)
    row.next:SetWidth(width - 20)

    row.seen = T.Text(row, 10, "body", C.inkSoft)
    row.seen:SetPoint("BOTTOMRIGHT", -6, 8)
    row.seen:SetJustifyH("RIGHT")
    return row
end

local function TimeAgo(stamp)
    if not stamp then return "" end
    local diff = time() - stamp
    if diff < 120 then return "seen just now" end
    if diff < 7200 then return string.format("seen %d min ago", math.floor(diff / 60)) end
    if diff < 172800 then return string.format("seen %d hours ago", math.floor(diff / 3600)) end
    return string.format("seen %d days ago", math.floor(diff / 86400))
end

function page:Build(content, width)
    self.total = T.Text(content, 14, "title", C.ink)
    self.total:SetPoint("TOPLEFT", 4, -4)
    self.help = T.Text(content, 11, "body", C.inkSoft)
    self.help:SetPoint("TOPLEFT", self.total, "BOTTOMLEFT", 0, -4)
    self.help:SetWidth(width - 8)
    self.help:SetText("Log in once on each character and Coinwright remembers it. To remove one, type /coinwright forget Name")
    self.rows = {}
    self.width = width
end

function page:Refresh(content, width)
    local list = ns.Character.GetAll()
    local total = 0
    for _, rec in ipairs(list) do total = total + (rec.money or 0) end
    self.total:SetText(string.format("Treasury of %d character%s: %s", #list, #list == 1 and "" or "s", ns.FormatMoney(total)))

    for _, row in ipairs(self.rows) do row:Hide() end
    local y = -4 - (self.total:GetStringHeight() or 18) - 4 - (self.help:GetStringHeight() or 14) - 12
    for i, rec in ipairs(list) do
        local row = self.rows[i]
        if not row then
            row = CreateRow(content, self.width)
            self.rows[i] = row
        end
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, y)

        if rec.faction == "Horde" or rec.faction == "Alliance" then
            row.faction:SetTexture("Interface\\FriendsFrame\\PlusManz-" .. rec.faction)
        else
            row.faction:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
        end
        local isMe = rec.key == ns.currentKey
        row.name:SetText(rec.name .. (isMe and "  (you)" or ""))
        local cc = rec.classFile and ((C_ClassColor and C_ClassColor.GetClassColor and C_ClassColor.GetClassColor(rec.classFile)) or (RAID_CLASS_COLORS and RAID_CLASS_COLORS[rec.classFile]))
        if cc and cc.r then row.name:SetTextColor(cc.r, cc.g, cc.b) else row.name:SetTextColor(unpack(C.ink)) end
        local gearText = ""
        if rec.bis and rec.bis.slots and ns.BiS then
            local good, total = 0, 0
            for _, e in pairs(rec.bis.slots) do
                if e.status ~= "unknown" and e.status ~= "twohand" and e.status ~= "later" and e.status ~= "none" then total = total + 1; if e.status == "best" then good = good + 1 end end
            end
            gearText = string.format(", gear: %d of %d slots best at level %d", good, total, rec.bis.level or 0)
        end
        local bubbles = ns.Character.RestedNow(rec)
        local restText = bubbles and (bubbles >= 0.1 and string.format(", rested %.1f bubbles%s", bubbles, bubbles >= 29.9 and " (full)" or "") or ", no rested XP") or ""
        row.desc:SetText(string.format("Level %d %s%s%s", rec.level or 0, rec.className or "", restText, gearText))
        row.money:SetText(ns.FormatMoney(rec.money))

        local profs = {}
        for _, prof in ipairs(rec.professions or {}) do
            table.insert(profs, string.format("%s %d", prof.name, prof.rank or 0))
        end
        row.profs:SetText(#profs > 0 and table.concat(profs, ",  ") or "No professions yet")
        row.seen:SetText(isMe and "" or TimeAgo(rec.lastSeen))
        local nextBits = {}
        if rec.nextStep then nextBits[#nextBits + 1] = (isMe and "Now: " or "Next: ") .. rec.nextStep .. (rec.nextStepZone and (" (" .. rec.nextStepZone .. ")") or "") end
        local waiting = ns.Mail and ns.Mail.WaitingFor(rec.key)
        if waiting then nextBits[#nextBits + 1] = "|cff9cc7ffMail waiting from " .. (waiting.from or "?") .. "|r" end
        row.next:SetText(table.concat(nextBits, "   ·   "))
        row.shade:SetColorTexture(C.ink[1], C.ink[2], C.ink[3], isMe and 0.18 or 0.08)
        local h = math.max(ROW_HEIGHT, 6 + math.max(22, row.name:GetStringHeight() or 20) + 6 + (row.profs:GetStringHeight() or 16) + 10
            + ((row.next:GetText() or "") ~= "" and ((row.next:GetStringHeight() or 14) + 4) or 0))
        row:SetHeight(h)
        row:Show()
        y = y - h - 6
    end
    content:SetHeight(-y)
end

ns.Journal.RegisterPage(page)
