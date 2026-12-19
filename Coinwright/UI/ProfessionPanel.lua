--[[
  Coinwright - Profession window panel
  A "Coinwright" bookmark on the side of your profession window. Click it
  to open a parchment panel listing that profession's recipes by profit.
]]

local _, ns = ...
local T = ns.Theme
local C = T.colors
local Advisor = ns.Advisor

local Panel = {}
ns.ProfessionPanel = Panel

local WIDTH = 330
local ROW_STEP = 44
local MAX_ROWS = 40

local function FindHost()
    if ProfessionsFrame and ProfessionsFrame:IsShown() then return ProfessionsFrame end
    if TradeSkillFrame and TradeSkillFrame:IsShown() then return TradeSkillFrame end
end

local function CurrentSkillLine()
    local TS = C_TradeSkillUI
    local base = TS and TS.GetBaseProfessionInfo and TS.GetBaseProfessionInfo()
    return base and base.professionID, base and base.professionName
end

function Panel.Create(host)
    if Panel.frame then return end

    -- Bookmark tab sticking out of the profession window
    local tab = ns.Widgets.Button(host, "Coinwright", 110, function() Panel.Toggle() end)
    tab:SetPoint("BOTTOMRIGHT", host, "TOPRIGHT", -30, -2)
    tab:SetScript("OnEnter", function(self)
        self.label:SetTextColor(unpack(C.tabHover))
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Coinwright", 0.83, 0.63, 0.09)
        GameTooltip:AddLine("Show which of these recipes make the most gold.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    tab:SetScript("OnLeave", function(self)
        self.label:SetTextColor(unpack(C.tabText))
        GameTooltip:Hide()
    end)
    Panel.tab = tab

    local f = CreateFrame("Frame", "CoinwrightProfessionPanel", host)
    f:SetWidth(WIDTH)
    f:SetPoint("TOPLEFT", host, "TOPRIGHT", 2, 0)
    f:SetPoint("BOTTOMLEFT", host, "BOTTOMRIGHT", 2, 0)
    f:EnableMouse(true)
    f:Hide()

    local base = f:CreateTexture(nil, "BACKGROUND", nil, -7)
    base:SetPoint("TOPLEFT", 14, -2)
    base:SetPoint("BOTTOMRIGHT", -14, 2)
    base:SetColorTexture(unpack(C.parchment))
    local paper = f:CreateTexture(nil, "BACKGROUND", nil, -6)
    paper:SetAllPoints()
    paper:SetTexture(T.media .. "Parchment")

    f.title = T.Text(f, 20, "title", C.gold)
    f.title:SetPoint("TOP", 0, -14)
    f.title:SetJustifyH("CENTER")

    f.status = T.Text(f, 11, "body", C.inkSoft)
    f.status:SetPoint("TOP", f.title, "BOTTOM", 0, -4)
    f.status:SetWidth(WIDTH - 50)
    f.status:SetJustifyH("CENTER")

    local holder = CreateFrame("Frame", nil, f)
    holder:SetPoint("TOPLEFT", 26, -62)
    holder:SetPoint("BOTTOMRIGHT", -26, 20)
    local _, child = T.ScrollArea(holder, WIDTH - 52)
    f.content = child
    f.rows = ns.Widgets.RowPool(child, WIDTH - 52)

    f:SetScript("OnShow", function() Panel.Refresh() end)
    Panel.frame = f
    if ns.db.settings.professionPanel then f:Show() end
end

function Panel.Toggle()
    if not Panel.frame then return end
    Panel.frame:SetShown(not Panel.frame:IsShown())
    ns.db.settings.professionPanel = Panel.frame:IsShown()
end

function Panel.Refresh()
    local f = Panel.frame
    if not f or not f:IsShown() then return end
    local skillLine, name = CurrentSkillLine()
    f.title:SetText((name or "Profession") .. " Ledger")
    local info = ns.Prices.GetScanInfo()
    f.status:SetText(info and ("Prices from " .. Advisor.Age(info.t)) or "No prices yet: scan the Auction House first.")

    f.rows:Reset()
    local y = 0
    local list = skillLine and Advisor.RankRecipes(skillLine, true) or {}
    for i = 1, math.min(#list, MAX_ROWS) do
        local entry, eval = list[i], list[i].eval
        local row = f.rows:Next()
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", f.content, "TOPLEFT", 0, y)
        row:SetItem(entry.recipe.o)
        row.onRightClick = ns.Selling.PutUpForSale
        row.title:SetText(entry.recipe.n or "?")
        row.value:SetText(ns.Rules.Badge(eval.label) .. " " .. Advisor.FormatProfit(eval.profit))
        row:SetPerfect(eval.label == "list")
        if eval.skill and eval.label ~= "list" then
            row.detail:SetText(string.format("%s: %s per skill point%s", ns.Rules.Badge("skill"),
                ns.FormatMoney(math.floor(eval.skill.perPoint)), eval.skill.chance < 1 and " (yellow: not every craft gives one)" or ""))
        else
            row.detail:SetText(eval.reason or "")
        end
        y = y - ROW_STEP
    end
    if #list == 0 then
        local row = f.rows:Next()
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", f.content, "TOPLEFT", 0, 0)
        row.itemID = nil
        row.onRightClick = nil
        row:SetPerfect(false)
        row.icon:SetTexture("Interface\\Icons\\INV_Misc_Book_09")
        row.title:SetText("Reading your recipes...")
        row.value:SetText("")
        row.detail:SetText("Recipes that make items will appear here.")
        y = -ROW_STEP
    end
    f.content:SetHeight(-y)
end

ns.RegisterEvent("TRADE_SKILL_SHOW", function()
    -- The window is created a moment after this event.
    C_Timer.After(0.2, function()
        local host = FindHost()
        if host then
            Panel.Create(host)
            Panel.Refresh()
        end
    end)
end)

local queued = false
local function QueueRefresh()
    if queued then return end
    queued = true
    C_Timer.After(0.3, function()
        queued = false
        Panel.Refresh()
    end)
end
ns.On("RECIPES_UPDATED", QueueRefresh)
ns.On("PRICES_UPDATED", QueueRefresh)
ns.On("ITEMS_LOADED", QueueRefresh)
