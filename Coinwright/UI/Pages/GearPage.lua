--[[
  Coinwright - Gear page (Armory)
  Like the game's character window: your character in 3D with the gear
  slots around it. Each slot has a mark:
    green tick   the best Coinwright can find for your level
    gold arrow   something better is out there (hover to see what and where)
    red          an empty slot that could hold something
  Below: your stats (the ones your spec wants most are starred), every
  slot in plain words with how long the best item lasts and what comes
  next, the "Check my gear" button, and the history of suggestions.
]]

local _, ns = ...
local T = ns.Theme
local C = T.colors

local page = {
    id = "gear",
    module = "hearth",
    title = "Armory",
    subtitle = "Gear",
    order = 24,
}

local ICON, STEP = 40, 46
local LEFT = { 1, 2, 3, 15, 5, 9 }
local RIGHT = { 10, 6, 7, 8, 11, 12, 13, 14 }
local BOTTOM = { 16, 17, 18 }
local EMPTY = {
    [1] = "Head", [2] = "Neck", [3] = "Shoulder", [5] = "Chest", [6] = "Waist", [7] = "Legs", [8] = "Feet", [9] = "Wrists",
    [10] = "Hands", [11] = "Finger", [12] = "Finger", [13] = "Trinket", [14] = "Trinket", [15] = "Chest",
    [16] = "MainHand", [17] = "SecondaryHand", [18] = "Ranged",
}

local function Safe(fn, ...)
    if type(fn) ~= "function" then return nil end
    local r = { pcall(fn, ...) }
    if not r[1] then return nil end
    return select(2, unpack(r))
end

local function Readable(v) return v ~= nil and not (issecretvalue and issecretvalue(v)) end

-- Colour and symbol per status.
local MARK = {
    best = { 0.2, 0.75, 0.2, "Interface\\RaidFrame\\ReadyCheck-Ready" },
    upgrade = { 0.95, 0.7, 0.1, "Interface\\PetBattles\\BattleBar-AbilityBadge-Strong" },
    empty = { 0.85, 0.2, 0.15, "Interface\\RaidFrame\\ReadyCheck-NotReady" },
}

-- Lines for a slot's tooltip (also used on the game's own Character window).
function page.SlotLines(slot, rec)
    rec = rec or ns.Character.GetCurrent()
    local lines = {}
    local BiS = ns.BiS
    if not rec or not rec.bis then
        lines[1] = { "Coinwright: press \"Check my gear\" on the Gear page to compare this slot.", 0.8, 0.8, 0.8 }
        return lines
    end
    local st = BiS.SlotStatus(slot, rec)
    local e, best = BiS.ForSlot(slot, rec)
    if st == "best" then
        lines[#lines + 1] = { string.format("Coinwright: the best I can find for your %s at level %d.", rec.bis.spec or "spec", rec.bis.level or 1), 0.3, 1, 0.3 }
    elseif st == "twohand" then
        lines[#lines + 1] = { (e and e.holdingTwo) and "Coinwright: free, because you hold a two-hander."
            or "Coinwright: nothing needed here: your best main hand is a two-hander.", 0.8, 0.8, 0.8 }
    elseif best then
        lines[#lines + 1] = { string.format("Coinwright: better for your %s: %s", rec.bis.spec or "spec", best.name or "?"), 1, 0.82, 0.2 }
        lines[#lines + 1] = { "  From: " .. (best.where or "?"), 0.9, 0.9, 0.9 }
    elseif e and e.firstAt then
        lines[#lines + 1] = { string.format("Coinwright: nothing for this slot yet. The first comes at level %d:", e.firstAt), 0.8, 0.8, 0.8 }
        lines[#lines + 1] = { string.format("  %s (%s)", e.first.name or "?", e.first.where or "?"), 0.9, 0.9, 0.9 }
    else
        lines[#lines + 1] = { string.format("Coinwright: nothing for this slot within the next %d levels.", BiS.AHEAD), 0.8, 0.8, 0.8 }
    end
    local swap = e and BiS.SwapText(e)
    if swap then lines[#lines + 1] = { "  " .. swap, 0.75, 0.85, 1 } end
    if e and e.twoHandMain and not e.holdingTwo and st ~= "twohand" then
        lines[#lines + 1] = { string.format("  Your best main hand is the two-hander %s. Once you hold it, this slot stays empty.", e.twoHandMain.name or "?"), 0.75, 0.85, 1 }
    end
    return lines
end

local function SlotButton(parent, slot)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(ICON, ICON)
    b.slot = slot
    local bg = b:CreateTexture(nil, "BACKGROUND")
    bg:SetPoint("TOPLEFT", -3, 3)
    bg:SetPoint("BOTTOMRIGHT", 3, -3)
    bg:SetColorTexture(0.25, 0.2, 0.12, 1)
    b.ring = bg
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.mark = b:CreateTexture(nil, "OVERLAY")
    b.mark:SetSize(18, 18)
    b.mark:SetPoint("BOTTOMRIGHT", 4, -4)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        local has = GetInventoryItemLink and GetInventoryItemLink("player", self.slot)
        if has then GameTooltip:SetInventoryItem("player", self.slot)
        else GameTooltip:SetText((ns.Gear.slotNames[self.slot] or "Slot") .. ": empty") end
        for _, l in ipairs(page.SlotLines(self.slot)) do GameTooltip:AddLine(l[1], l[2], l[3], l[4], true) end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return b
end

local function Paint(b, rec)
    local tex = GetInventoryItemTexture and GetInventoryItemTexture("player", b.slot)
    b.icon:SetTexture(tex or ("Interface\\PaperDoll\\UI-PaperDoll-Slot-" .. (EMPTY[b.slot] or "Chest")))
    local st = ns.BiS.SlotStatus(b.slot, rec)
    local m = MARK[st]
    if m then
        b.ring:SetColorTexture(m[1], m[2], m[3], 1)
        b.mark:SetTexture(m[4])
        b.mark:Show()
    else
        b.ring:SetColorTexture(0.25, 0.2, 0.12, 1)
        b.mark:Hide()
    end
end

function page:Build(content, width)
    self.width, self.content = width, content
    self.heading = T.Heading(content, "Your Gear", width)
    self.heading:SetPoint("TOPLEFT", 4, -2)
    self.note = T.Text(content, 11, "body", C.inkSoft)
    self.note:SetPoint("TOPLEFT", 4, -32)
    self.note:SetWidth(width - 8)

    self.doll = CreateFrame("Frame", nil, content)
    self.doll:SetSize(width - 8, #RIGHT * STEP + STEP + 8)
    local back = self.doll:CreateTexture(nil, "BACKGROUND")
    back:SetPoint("TOPLEFT", ICON + 14, 0)
    back:SetPoint("BOTTOMRIGHT", -(ICON + 14), STEP + 4)
    back:SetColorTexture(0.12, 0.09, 0.06, 1)
    self.model = CreateFrame("DressUpModel", nil, self.doll)
    self.model:SetPoint("TOPLEFT", back, "TOPLEFT", 2, -2)
    self.model:SetPoint("BOTTOMRIGHT", back, "BOTTOMRIGHT", -2, 2)
    -- drag to turn the character
    self.model:EnableMouse(true)
    local drag = { facing = 0 }
    self.model:SetScript("OnMouseDown", function() drag.x = GetCursorPosition() end)
    self.model:SetScript("OnMouseUp", function() drag.x = nil end)
    self.model:SetScript("OnUpdate", function(m)
        if type(drag.x) ~= "number" then return end
        local x = GetCursorPosition()
        if type(x) ~= "number" then return end
        drag.facing = drag.facing + (x - drag.x) * 0.02
        drag.x = x
        if m.SetFacing then m:SetFacing(drag.facing) end
    end)

    self.slots = {}
    for i, slot in ipairs(LEFT) do
        local b = SlotButton(self.doll, slot)
        b:SetPoint("TOPLEFT", 4, -(i - 1) * STEP - 3)
        self.slots[#self.slots + 1] = b
    end
    for i, slot in ipairs(RIGHT) do
        local b = SlotButton(self.doll, slot)
        b:SetPoint("TOPRIGHT", -4, -(i - 1) * STEP - 3)
        self.slots[#self.slots + 1] = b
    end
    for i, slot in ipairs(BOTTOM) do
        local b = SlotButton(self.doll, slot)
        b:SetPoint("BOTTOM", self.doll, "BOTTOM", (i - 2) * STEP, 4)
        self.slots[#self.slots + 1] = b
    end

    self.check = ns.Widgets.Button(content, "Check my gear", 170, function() ns.BiS.Check() end)
    self.getGear = ns.Widgets.Button(content, "Get my gear", 170, function()
        if not (ns.AcquireUI and ns.AcquireUI.Show(nil, true)) then
            ns.Print("Coinwright: nothing new to get. Items you chose are already in the arrow; \"Never\" ones stay off the list.")
        end
    end)
    self.wishes = ns.Widgets.Button(content, "Wish Lists", 150, function() ns.WishTracker.ShowAll() end)
    self.wishes:Hide() -- 1.10.0: the wish lists are gone
    self.stats = T.Text(content, 12, "body", C.ink)
    self.stats:SetWidth(width - 16)
    self.list = T.Text(content, 12, "body", C.ink)
    self.list:SetWidth(width - 16)
    self.history = T.Text(content, 11, "body", C.inkSoft)
    self.history:SetWidth(width - 16)
end

-- Your stats, with the ones your spec weighs most starred.
local STAT_NAMES = { "Strength", "Agility", "Stamina", "Intellect", "Spirit" }
local STAT_KEYS = { "STRENGTH", "AGILITY", "STAMINA", "INTELLECT", "SPIRIT" }
function page.StatsText(rec)
    local weights = ns.Profile.StatWeights(rec)
    -- rank the five main stats (crit, hit and the rest are counted per percent, so they're listed apart)
    local ranked = {}
    for _, k in ipairs(STAT_KEYS) do if (weights[k] or 0) > 0 then ranked[#ranked + 1] = { k, weights[k] } end end
    table.sort(ranked, function(a, b) return a[2] > b[2] end)
    local top = {}
    for i = 1, math.min(2, #ranked) do top[ranked[i][1]] = true end
    local parts = {}
    for i, name in ipairs(STAT_NAMES) do
        local v = Safe(UnitStat, "player", i)
        if Readable(v) and v then
            parts[#parts + 1] = string.format("%s%s %d", top[STAT_KEYS[i]] and "* " or "", name, v)
        end
    end
    local _, armor = Safe(UnitArmor, "player")
    if Readable(armor) and armor then parts[#parts + 1] = string.format("Armor %d", armor) end
    local base, pos, neg = Safe(UnitAttackPower, "player")
    if Readable(base) and base and (weights.ATTACK_POWER or 0) > 0 then parts[#parts + 1] = string.format("Attack power %d", base + (pos or 0) + (neg or 0)) end
    local crit = Safe(GetCritChance)
    if Readable(crit) and crit and (weights.STRENGTH or 0) + (weights.AGILITY or 0) > 0 then parts[#parts + 1] = string.format("Crit %.1f%%", crit) end
    local spellCrit = Safe(GetSpellCritChance, 2)
    if Readable(spellCrit) and spellCrit and (weights.INTELLECT or 0) > 0 then parts[#parts + 1] = string.format("Spell crit %.1f%%", spellCrit) end
    local names = {}
    for i = 1, math.min(2, #ranked) do names[#names + 1] = ns.SpecData.statNames[ranked[i][1]] or ranked[i][1]:lower() end
    local extra = {}
    for _, k in ipairs({ "CRIT", "HIT", "SPELL_POWER", "HEALING", "DPS" }) do
        if (weights[k] or 0) > 0 then extra[#extra + 1] = (ns.SpecData.statNames[k] or k:lower()):lower() end
    end
    return table.concat(parts, "   "), string.format("For %s, %s matter most (starred)%s.", ns.Profile.Get(rec).spec or "your spec",
        table.concat(names, " and "), #extra > 0 and ("; gear with " .. table.concat(extra, ", ") .. " counts a lot too") or "")
end

function page:Refresh()
    local rec = ns.Character.GetCurrent()
    if not rec then return end
    local BiS = ns.BiS
    local good, total = BiS.Count(rec)
    local stateText
    if not rec.bis then
        stateText = BiS.state == "missing" and "Install Questie (CurseForge) so I can read the quest and dungeon items."
            or "Press \"Check my gear\" and I'll compare every slot with the best items I can find for your level."
    else
        stateText = string.format("%d of %d slots are the best I can find for your %s at level %d. Green tick: best. Gold arrow: something better is out there (hover it). Red: empty.",
            good, total, rec.bis.spec or "spec", rec.bis.level or 1)
    end
    self.note:SetText(stateText .. " \"Best\" is Coinwright's own list from quest, dungeon, vendor and Auction House items, scored with your stat weights.")
    local y = -32 - self.note:GetStringHeight() - 10

    self.doll:ClearAllPoints()
    self.doll:SetPoint("TOPLEFT", 4, y)
    for _, b in ipairs(self.slots) do Paint(b, rec) end
    if self.model.SetUnit then self.model:SetUnit("player") end
    y = y - self.doll:GetHeight() - 8

    self.check:ClearAllPoints()
    self.check:SetPoint("TOPLEFT", 8, y)
    self.getGear:ClearAllPoints()
    self.getGear:SetPoint("LEFT", self.check, "RIGHT", 10, 0)
    self.wishes:ClearAllPoints()
    self.wishes:SetPoint("LEFT", self.getGear, "RIGHT", 10, 0)
    y = y - 44

    local stats, why = page.StatsText(rec)
    self.stats:SetText("Your stats\n" .. stats .. "\n" .. why)
    self.stats:ClearAllPoints()
    self.stats:SetPoint("TOPLEFT", 8, y)
    y = y - self.stats:GetStringHeight() - 12

    local lines = { "Slot by slot" }
    if rec.bis then
        for _, g in ipairs(BiS.GROUPS) do
            for n, slot in ipairs(g.slots) do
                local st = BiS.SlotStatus(slot, rec)
                local text = BiS.Describe(slot, rec)
                if text and (n == 1 or st ~= "best") then
                    local tag = st == "best" and "|cff8ef0b5[best]|r " or st == "upgrade" and "|cfff2c14e[upgrade]|r "
                        or st == "empty" and "|cffff8a8a[empty]|r " or st == "later" and "[later] " or ""
                    lines[#lines + 1] = tag .. text
                end
            end
        end
    else
        lines[#lines + 1] = "Not checked yet."
    end
    self.list:SetText(table.concat(lines, "\n"))
    self.list:ClearAllPoints()
    self.list:SetPoint("TOPLEFT", 8, y)
    y = y - self.list:GetStringHeight() - 12

    local h = { "Suggestions so far" }
    for i, e in ipairs(BiS.History(rec)) do
        if i > 15 then break end
        h[#h + 1] = string.format("Level %d, %s: %s (%s)", e.level or 0, e.group or "?", e.name or "?", e.where or "?")
    end
    if #h == 1 then h[2] = "None yet. Every upgrade I suggest is kept here." end
    self.history:SetText(table.concat(h, "\n"))
    self.history:ClearAllPoints()
    self.history:SetPoint("TOPLEFT", 8, y)
    y = y - self.history:GetStringHeight() - 12
    self.content:SetHeight(-y + 20)
end

ns.Journal.RegisterPage(page)
ns.GearPage = page
ns.On("BIS_UPDATED", function() if ns.Journal.currentPage == "gear" then ns.Journal.Refresh() end end)
ns.RegisterEvent("PLAYER_EQUIPMENT_CHANGED", function() if ns.Journal.currentPage == "gear" then ns.Journal.Refresh() end end)
