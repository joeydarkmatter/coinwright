--[[
  Coinwright - Auction House scanner
  One full scan reads every auction at once, using the game's own
  "replicate" request. Blizzard allows that once every 15 minutes, and
  it only starts when you click the Scan button (never automatically).
  The results are processed a slice at a time so the game does not freeze.
]]

local _, ns = ...

local Scanner = {}
ns.Scanner = Scanner

local AH = C_AuctionHouse
local COOLDOWN = 15 * 60
local PER_FRAME = 1500

Scanner.state = "idle" -- idle, waiting, processing
Scanner.ahOpen = false

function Scanner.IsSupported()
    return AH and AH.ReplicateItems and AH.GetNumReplicateItems and AH.GetReplicateItemInfo and true or false
end

-- Seconds until a full scan is allowed again (0 = now).
function Scanner.GetCooldown()
    local last = ns.db and ns.db.settings.lastFullScan or 0
    return math.max(0, COOLDOWN - (time() - last))
end

-- Returns ok, reason
function Scanner.CanStart()
    if not Scanner.IsSupported() then return false, "This game version has no full-scan support." end
    if not Scanner.ahOpen then return false, "Open the Auction House first." end
    if Scanner.state ~= "idle" then return false, "A scan is already running." end
    local wait = Scanner.GetCooldown()
    if wait > 0 then
        return false, string.format("Blizzard allows one full scan every 15 minutes. Ready in %d:%02d.", math.floor(wait / 60), wait % 60)
    end
    return true
end

local processor = CreateFrame("Frame")
processor:Hide()

local buckets, total, index, auctions

local function Finish()
    processor:Hide()
    local entries = {}
    for itemID, listings in pairs(buckets) do
        entries[itemID] = ns.Prices.Summarize(listings)
    end
    buckets = nil
    Scanner.state = "idle"
    ns.Prices.StoreScan(entries, auctions, Scanner.scope)
    local info = ns.db.scans[Scanner.scope]
    ns.Print(string.format("Scan complete: %d auctions, %d different items priced.", auctions, info and info.items or 0))
    ns.Dwarf.Print("scanDone")
    ns.Fire("SCAN_STATE")
end

ns.SafeScript(processor, "OnUpdate", "auction scan", function()
    local last = math.min(index + PER_FRAME, total) - 1
    for i = index, last do
        local ok, _, _, count, _, _, _, _, _, _, buyout, _, _, _, _, _, _, itemID =
            pcall(AH.GetReplicateItemInfo, i)
        if ok and itemID and buyout and buyout > 0 and count and count > 0 then
            local list = buckets[itemID]
            if not list then
                list = {}
                buckets[itemID] = list
            end
            list[#list + 1] = { buyout / count, count }
            auctions = auctions + 1
        end
    end
    index = last + 1
    Scanner.progress = total > 0 and index / total or 1
    ns.Fire("SCAN_STATE")
    if index >= total then Finish() end
end)

local lastCount -- the last result count seen while waiting for a scan

function Scanner.Start()
    local ok, reason = Scanner.CanStart()
    if not ok then
        ns.Print(reason)
        if Scanner.ahOpen and Scanner.GetCooldown() > 0 then ns.Dwarf.Say("scanCooldown", true) end
        return false
    end
    Scanner.state = "waiting"
    Scanner.progress = 0
    Scanner.scope = ns.Prices.GetScope(ns.Prices.IsAtNeutralAuctionHouse())
    ns.db.settings.lastFullScan = time()
    ns.Print("Scanning the Auction House... this can take up to a minute.")
    ns.Dwarf.Print("scanStart")
    AH.ReplicateItems()
    lastCount = nil
    C_Timer.After(3, Scanner.Poll)
    ns.Fire("SCAN_STATE")
    -- If the server never answers, give up after two minutes.
    C_Timer.After(120, function()
        if Scanner.state == "waiting" then
            Scanner.state = "idle"
            ns.Print("The Auction House did not answer. Keep its window open for the whole scan, and try again when the 15 minutes are up.")
            ns.Fire("SCAN_STATE")
        end
    end)
    return true
end

local function BeginProcessing()
    if Scanner.state ~= "waiting" then return end
    Scanner.state = "processing"
    total = AH.GetNumReplicateItems() or 0
    index, auctions, buckets = 0, 0, {}
    processor:Show()
end
ns.RegisterEvent("REPLICATE_ITEM_LIST_UPDATE", BeginProcessing)

-- Some game versions don't send the "list ready" event reliably: look for
-- the results ourselves every few seconds, and start once the count stops growing.
function Scanner.Poll()
    if Scanner.state ~= "waiting" then return end
    local ok, n = pcall(AH.GetNumReplicateItems)
    n = ok and n or 0
    if n > 0 and n == lastCount then
        BeginProcessing()
        return
    end
    lastCount = n
    C_Timer.After(3, Scanner.Poll)
end

ns.RegisterEvent("AUCTION_HOUSE_SHOW", function()
    Scanner.ahOpen = true
    ns.Fire("AH_OPENED")
    ns.Fire("SCAN_STATE")
end)

ns.RegisterEvent("AUCTION_HOUSE_CLOSED", function()
    Scanner.ahOpen = false
    if Scanner.state == "waiting" then
        Scanner.state = "idle"
        ns.Print("The scan stopped because the Auction House window closed. Keep it open until the scan says it's complete.")
    end
    ns.Fire("SCAN_STATE")
end)
