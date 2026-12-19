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
    title = "Market",
    order = 20,
    tooltip = "Auction House prices, craft-or-sell advice and your best crafts.",
}

local MAX_BAG_ROWS = 12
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
    self.bagEmpty = T.Text(content, 12, "body", C.inkSoft)
    self.bagEmpty:SetWidth(width - 10)
    self.bagRows = ns.Widgets.RowPool(content, width)

    self.craftHeading = T.Heading(content, "Your Most Profitable Crafts", width)
    self.craftEmpty = T.Text(content, 12, "body", C.inkSoft)
    self.craftEmpty:SetWidth(width - 10)
    self.craftRows = ns.Widgets.RowPool(content, width)

    self.note = T.Text(content, 10, "body", C.inkSoft)
    self.note:SetWidth(width - 10)
    self.note:SetText("Profit is after the Auction House's 5% cut. Materials are priced at the cheaper of the Auction House or a vendor you have visited. Hover an icon to see the item.")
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
    y = y - 30
    self.bagRows:Reset()
    local bags = Advisor.ReviewBags()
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
            local use = entry.use
            local row = self.bagRows:Next()
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, y)
            row:SetItem(entry.itemID)
            row.title:SetText(string.format("%s  x%d", ns.Items.GetName(entry.itemID), entry.count))
            row.value:SetText(ns.FormatMoney(math.floor(entry.total)))
            if use.verdict == "craft" then
                local extra = use.raw and (use.best.perUnit - use.raw) * entry.count
                row.detail:SetText(string.format("|cff1f6b12Craft %s|r%s%s", use.best.name,
                    use.best.key ~= ns.currentKey and (" on " .. use.best.crafter) or "",
                    extra and ("  (" .. Advisor.FormatProfit(extra) .. " more than selling raw)") or ""))
            elseif use.verdict == "sell" then
                row.detail:SetText("|cff6b4a12Sell raw|r" .. (use.best and ("  (crafting " .. use.best.name .. " earns less)") or ""))
            else
                row.detail:SetText("No price yet. Scan the Auction House.")
            end
            y = y - ROW_STEP
        end
        y = y - 6
    end

    -- Best crafts
    self.craftHeading:ClearAllPoints()
    self.craftHeading:SetPoint("TOPLEFT", content, "TOPLEFT", 4, y)
    y = y - 30
    self.craftRows:Reset()
    local crafts = Advisor.RankRecipes()
    if #crafts == 0 then
        self.craftEmpty:ClearAllPoints()
        self.craftEmpty:SetPoint("TOPLEFT", content, "TOPLEFT", 8, y)
        self.craftEmpty:SetText("Open each of your profession windows once so Coinwright can copy your recipes.")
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
            row.title:SetText(entry.recipe.n or ns.Items.GetName(entry.recipe.o))
            row.value:SetText(Advisor.FormatProfit(eval.profit))
            if eval.profit then
                row.detail:SetText(string.format("Costs %s, sells for %s%s%s", ns.FormatMoney(math.floor(eval.cost)),
                    ns.FormatMoney(math.floor(eval.value)), eval.valueSource == "vendor" and " to a vendor" or "",
                    eval.listed and string.format(", %d listed", eval.listed) or ""))
            elseif #eval.missing > 0 then
                row.detail:SetText(string.format("No price for %s yet.", ns.Items.GetName(eval.missing[1])))
            else
                row.detail:SetText("No price for what it makes yet.")
            end
            y = y - ROW_STEP
        end
        y = y - 6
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
for _, message in ipairs({ "PRICES_UPDATED", "RECIPES_UPDATED", "ITEMS_LOADED" }) do
    ns.On(message, QueueRefresh)
end
ns.RegisterEvent("BAG_UPDATE_DELAYED", QueueRefresh)
ns.On("SCAN_STATE", function()
    if page.scanStatus and ns.Journal.frame and ns.Journal.frame:IsShown() then page:UpdateScanStatus() end
end)
