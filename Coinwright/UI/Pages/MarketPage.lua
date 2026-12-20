--[[
  Coinwright - Chapter II: The Market
  Auction House scan status, what the materials in your bags are worth
  (and whether to craft them or sell them raw), and your most
  profitable crafts.
]]

local _, ns = ...
local T = ns.Theme
local C = T.colors
local Advisor = ns.Advisor

local page = {
    id = "market",
    module = "ledger",
    subtitle = "Market",
    title = "Market",
    order = 20,
    tooltip = "Auction House prices, craft-or-sell advice and your best crafts.",
}

local Rules = ns.Rules
local MAX_BAG_ROWS = 14
local MAX_CRAFT_ROWS = 15
local ROW_STEP = 44

local function ScanStatusText()
    local Scanner = ns.Scanner
    if Scanner.state == "waiting" then
        return "Asking the Auction House for every listing..."
    elseif Scanner.state == "processing" then
        return string.format("Reading listings... %d%%", math.floor((Scanner.progress or 0) * 100))
    end
    local info = ns.Prices.GetScanInfo()
    if not info then
        return "No Auction House scan yet. Visit an auctioneer and press Scan."
    end
    return string.format("%d items priced from %d auctions, scanned %s.", info.items or 0, info.auctions or 0, Advisor.Age(info.t))
end

local function ScanHintText()
    local ok, reason = ns.Scanner.CanStart()
    if ok then return "The Auction House is open: ready to scan." end
    return reason or ""
end

function page:Build(content, width)
    self.width = width
    self.scanHeading = T.Heading(content, "Auction House", width)
    self.scanHeading:SetPoint("TOPLEFT", 4, -2)

    self.scanStatus = T.Text(content, 12, "body", C.ink)
    self.scanStatus:SetPoint("TOPLEFT", 8, -32)
    self.scanStatus:SetWidth(width - 200)

    self.scanHint = T.Text(content, 11, "body", C.inkSoft)
    self.scanHint:SetPoint("TOPLEFT", self.scanStatus, "BOTTOMLEFT", 0, -4)
    self.scanHint:SetWidth(width - 200)

    self.scanButton = ns.Widgets.Button(content, "Scan Auction House", 180, function()
        ns.Scanner.Start()
    end)
    self.scanButton:SetPoint("TOPRIGHT", -4, -32)

    self.bagHeading = T.Heading(content, "Materials in Your Bags", width)
    self.sellHint = T.Text(content, 11, "body", C.inkSoft)
    self.sellHint:SetJustifyH("RIGHT")
    self.sellHint:SetText("Right-click a row to sell it at the Auction House")
    self.dwarfLine = T.Text(content, 13, "title", C.highlight)
    self.dwarfLine:SetWidth(width - 10)
    self.bagEmpty = T.Text(content, 12, "body", C.inkSoft)
    self.bagEmpty:SetWidth(width - 10)
    self.bagRows = ns.Widgets.RowPool(content, width)

    self.craftHeading = T.Heading(content, "Crafts Worth Selling", width)
    self.showAll = ns.Widgets.Button(content, "Show all", 110, function()
        Rules.Set("showAllCrafts", not Rules.Get("showAllCrafts"))
    end)
    self.showAll.label:SetFont(T.fonts.title, 12, "")
    self.showAll:SetHeight(22)
    self.hiddenText = T.Text(content, 11, "body", C.inkSoft)
    self.hiddenText:SetWidth(width - 10)
    self.mastercraft = T.Text(content, 11, "body", C.inkSoft)
    self.mastercraft:SetWidth(width - 10)
    self.craftEmpty = T.Text(content, 12, "body", C.inkSoft)
    self.craftEmpty:SetWidth(width - 10)
    self.craftRows = ns.Widgets.RowPool(content, width)

    self.note = T.Text(content, 10, "body", C.inkSoft)
    self.note:SetWidth(width - 10)
    self.note:SetText("Prices assume you undercut the cheapest listing, pay the 5% cut, and lose a deposit when a listing expires. Materials cost the cheaper of the Auction House or a vendor you have visited. Change the rules on the Settings tab. Hover an icon to see the item.")
end

function page:UpdateScanStatus()
    self.scanStatus:SetText(ScanStatusText())
    self.scanHint:SetText(ScanHintText())
    self.scanButton:SetDimmed(not ns.Scanner.CanStart())
end

function page:Refresh(content, width)
    self:UpdateScanStatus()

    local y = -32 - math.max(40, self.scanStatus:GetStringHeight() + self.scanHint:GetStringHeight() + 12) - 12

    -- Materials in bags
    self.bagHeading:ClearAllPoints()
    self.bagHeading:SetPoint("TOPLEFT", content, "TOPLEFT", 4, y)
    self.sellHint:ClearAllPoints()
    self.sellHint:SetPoint("TOPRIGHT", content, "TOPRIGHT", -4, y - 5)
    y = y - 30
    self.bagRows:Reset()
    local bags = Advisor.ReviewBags()

    -- Coinwright's verdict on your bags, in his own words
    local ready = 0
    for _, entry in ipairs(bags) do
        if entry.advice.label == "sell" then ready = ready + 1 end
    end
    local quote
    if #bags > 0 then
        local key = ready > 0 and "marketReady" or "marketNone"
        local line
        if GetTime() - (self.lastSay or -999) > 60 then
            self.lastSay = GetTime()
            line = ns.Dwarf.Say(key)
            self.lastLine = line
        else
            line = self.lastKey == key and self.lastLine or ns.Dwarf.Line(key)
            self.lastLine = line
        end
        self.lastKey = key
        if line then
            quote = "\"" .. line .. "\""
            if ready > 0 then quote = quote .. string.format("  (%d ready)", ready) end
        end
    end
    if quote then
        self.dwarfLine:ClearAllPoints()
        self.dwarfLine:SetPoint("TOPLEFT", content, "TOPLEFT", 8, y)
        self.dwarfLine:SetText(quote)
        self.dwarfLine:Show()
        y = y - self.dwarfLine:GetStringHeight() - 8
    else
        self.dwarfLine:Hide()
    end
    if #bags == 0 then
        self.bagEmpty:ClearAllPoints()
        self.bagEmpty:SetPoint("TOPLEFT", content, "TOPLEFT", 8, y)
        self.bagEmpty:SetText(ns.Prices.GetScanInfo()
            and "No crafting materials in your bags right now."
            or "Scan the Auction House to see what your materials are worth.")
        self.bagEmpty:Show()
        y = y - self.bagEmpty:GetStringHeight() - 14
    else
        self.bagEmpty:Hide()
        for i = 1, math.min(#bags, MAX_BAG_ROWS) do
            local entry = bags[i]
            local a = entry.advice
            local row = self.bagRows:Next()
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, y)
            row:SetItem(entry.itemID)
            row.title:SetText(string.format("%s  x%d", ns.Items.GetName(entry.itemID), entry.count))
            row.onRightClick = ns.Selling.PutUpForSale
            row.value:SetText(Rules.Badge(a.label) .. "  " .. ns.FormatMoney(math.floor(entry.total)))
            row.detail:SetText(a.reason or "")
            row:SetPerfect(a.label == "sell")
            y = y - ROW_STEP
        end
        y = y - 6
    end

    -- Best crafts
    self.craftHeading:ClearAllPoints()
    self.craftHeading:SetPoint("TOPLEFT", content, "TOPLEFT", 4, y)
    y = y - 30
    self.craftRows:Reset()
    local showAll = Rules.Get("showAllCrafts")
    local crafts, hidden = Advisor.RankRecipes(nil, showAll)
    self.showAll:ClearAllPoints()
    self.showAll:SetPoint("TOPRIGHT", content, "TOPRIGHT", -4, y + 28)
    self.showAll.label:SetText(showAll and "Worthwhile only" or "Show all")
    self.showAll:SetShown(hidden > 0 or showAll)

    if not Rules.GiveSkillAdvice() then
        self.mastercraft:ClearAllPoints()
        self.mastercraft:SetPoint("TOPLEFT", content, "TOPLEFT", 8, y)
        self.mastercraft:SetText("Mastercraft is guiding your levelling, so Coinwright sticks to the gold side.")
        self.mastercraft:Show()
        y = y - self.mastercraft:GetStringHeight() - 8
    else
        self.mastercraft:Hide()
    end

    if #crafts == 0 then
        self.craftEmpty:ClearAllPoints()
        self.craftEmpty:SetPoint("TOPLEFT", content, "TOPLEFT", 8, y)
        if not ns.Recipes.HasAny() then
            self.craftEmpty:SetText("Open each of your profession windows once so Coinwright can copy your recipes.")
        elseif hidden > 0 then
            self.craftEmpty:SetText(string.format("None of your %d crafts pass the selling rules right now. Press Show all to see them anyway.", hidden))
        else
            self.craftEmpty:SetText("No prices for your crafts yet. Scan the Auction House.")
        end
        self.craftEmpty:Show()
        y = y - self.craftEmpty:GetStringHeight() - 14
    else
        self.craftEmpty:Hide()
        for i = 1, math.min(#crafts, MAX_CRAFT_ROWS) do
            local entry = crafts[i]
            local eval = entry.eval
            local row = self.craftRows:Next()
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, y)
            row:SetItem(entry.recipe.o)
            row.onRightClick = ns.Selling.PutUpForSale
            row.title:SetText(entry.recipe.n or ns.Items.GetName(entry.recipe.o))
            row.value:SetText(Rules.Badge(eval.label) .. "  " .. Advisor.FormatProfit(eval.profit))
            row:SetPerfect(eval.label == "list")
            if eval.profit then
                row.detail:SetText(string.format("Costs %s, you keep %s. %s", ns.FormatMoney(math.floor(eval.cost)),
                    ns.FormatMoney(math.floor(eval.value)), eval.reason or ""))
            else
                row.detail:SetText(eval.reason or "")
            end
            y = y - ROW_STEP
        end
        y = y - 6
    end
    if hidden > 0 and not showAll and #crafts > 0 then
        self.hiddenText:ClearAllPoints()
        self.hiddenText:SetPoint("TOPLEFT", content, "TOPLEFT", 8, y)
        self.hiddenText:SetText(string.format("%d more crafts hidden: thin, losing gold, or under %dg per batch of %d.",
            hidden, Rules.Get("batchGold"), Rules.Get("batchSize")))
        self.hiddenText:Show()
        y = y - self.hiddenText:GetStringHeight() - 10
    else
        self.hiddenText:Hide()
    end

    self.note:ClearAllPoints()
    self.note:SetPoint("TOPLEFT", content, "TOPLEFT", 8, y)
    y = y - self.note:GetStringHeight() - 10
    content:SetHeight(-y)
end

ns.Journal.RegisterPage(page)

-- Redraw at most a few times a second, and only while the page is open.
local queued = false
local function QueueRefresh()
    if queued or ns.Journal.currentPage ~= "market" then return end
    queued = true
    C_Timer.After(0.3, function()
        queued = false
        if ns.Journal.currentPage == "market" then ns.Journal.Refresh() end
    end)
end
for _, message in ipairs({ "PRICES_UPDATED", "RECIPES_UPDATED", "ITEMS_LOADED", "RULES_CHANGED" }) do
    ns.On(message, QueueRefresh)
end
ns.RegisterEvent("BAG_UPDATE_DELAYED", QueueRefresh)
ns.On("SCAN_STATE", function()
    if page.scanStatus and ns.Journal.frame and ns.Journal.frame:IsShown() then page:UpdateScanStatus() end
end)
