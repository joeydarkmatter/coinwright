--[[
  Coinwright - Auction House button
  Puts a "Coinwright Scan" button on the Auction House window. A scan
  only ever starts from your click.
]]

local _, ns = ...

local button

local function UpdateButton()
    if not button then return end
    local Scanner = ns.Scanner
    if Scanner.state == "processing" then
        button.label:SetText(string.format("Reading %d%%", math.floor((Scanner.progress or 0) * 100)))
    elseif Scanner.state == "waiting" then
        button.label:SetText("Scanning...")
    else
        button.label:SetText("Coinwright Scan")
    end
    button:SetDimmed(not Scanner.CanStart())
end

local function Create()
    if button or not AuctionHouseFrame then return end
    button = ns.Widgets.Button(AuctionHouseFrame, "Coinwright Scan", 150, function()
        ns.Scanner.Start()
    end)
    button:SetPoint("BOTTOMRIGHT", AuctionHouseFrame, "TOPRIGHT", -40, -2)
    button:SetScript("OnEnter", function(self)
        self.label:SetTextColor(unpack(ns.Theme.colors.tabHover))
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Coinwright Scan", 0.83, 0.63, 0.09)
        local ok, reason = ns.Scanner.CanStart()
        GameTooltip:AddLine(ok and "Read every auction to update prices. Allowed once every 15 minutes." or reason, 1, 1, 1, true)
        local info = ns.Prices.GetScanInfo()
        if info then GameTooltip:AddLine("Last scan: " .. ns.Advisor.Age(info.t), 0.7, 0.7, 0.7) end
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function(self)
        self.label:SetTextColor(unpack(ns.Theme.colors.tabText))
        GameTooltip:Hide()
    end)
end

ns.On("AH_OPENED", function()
    Create()
    UpdateButton()
end)
ns.On("SCAN_STATE", UpdateButton)
