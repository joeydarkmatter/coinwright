--[[
  Coinwright - Talking to quest givers
  Reward advice is always on: when a quest offers a choice of rewards,
  Coinwright says which one to take (an upgrade for your spec first,
  otherwise the one that sells for the most) and marks it.

  Auto accept and turn-in is OFF unless you switch it on (Profile page):
  then talking to a quest giver accepts the quests the route wants and
  hands in finished ones. Hold Shift while you talk to skip it once.
  With several rewards Coinwright only picks for you when one is a clear
  upgrade; otherwise it waits for your click.
]]

local _, ns = ...
local Quests = ns.Quests

local AQ = {}
ns.AutoQuest = AQ

local function On()
    local p = ns.Profile.Get()
    return p and p.autoQuest and not (IsShiftKeyDown and IsShiftKeyDown())
end

-- Does the route want this quest (by id)?
local function Wanted(id)
    local rec = ns.Character.GetCurrent()
    local q = id and Quests.byId[id]
    if not q then return true end -- QuestieDB doesn't know it: you clicked it, so take it
    return (ns.Leveling.Worth(q, rec))
end

---------------------------------------------------------------------------
-- Which reward?
---------------------------------------------------------------------------
-- index of the best choice, the reason, and whether it's a clear upgrade
function AQ.BestReward()
    local n = GetNumQuestChoices and GetNumQuestChoices() or 0
    if n <= 1 then return n == 1 and 1 or nil end
    local rec = ns.Character.GetCurrent()
    local bestUp, bestUpPct, bestSell, bestSellValue = nil, 0, nil, -1
    for i = 1, n do
        local link = GetQuestItemLink and GetQuestItemLink("choice", i)
        if link then
            local pct = ns.Gear.Upgrade(link, rec)
            if pct and pct > bestUpPct then bestUp, bestUpPct = i, pct end
            local ok, _, _, _, _, _, _, _, _, _, _, sell = pcall(C_Item.GetItemInfo, link)
            local value = ok and sell or 0
            local market = ns.Prices.GetAuction(tonumber(link:match("item:(%d+)")))
            if market and market * 0.95 > value then value = market * 0.95 end
            if value > bestSellValue then bestSell, bestSellValue = i, value end
        end
    end
    if bestUp and bestUpPct >= 0.02 then
        local link = GetQuestItemLink("choice", bestUp)
        return bestUp, string.format("take %s: %s for your %s", link or "it", ns.Gear.UpgradeText(bestUpPct), ns.Profile.Get(rec).spec or "spec"), bestUpPct >= 0.05
    end
    if bestSell and bestSellValue <= 0 then
        return nil, "no upgrade here and none of them sells for anything: pick whichever you like", false
    end
    if bestSell then
        local link = GetQuestItemLink("choice", bestSell)
        return bestSell, string.format("no upgrade here, so take %s: it sells for the most (%s)", link or "it", ns.FormatMoney(math.floor(bestSellValue))), false
    end
end

-- A marker on the reward button the game shows.
local function Mark(index)
    local button = _G["QuestInfoRewardsFrameQuestInfoItem" .. index] or (QuestInfoRewardsFrame and QuestInfoRewardsFrame.RewardButtons and QuestInfoRewardsFrame.RewardButtons[index])
    if not button or not button.CreateTexture then return end
    AQ.mark = AQ.mark or button:CreateTexture(nil, "OVERLAY")
    local m = AQ.mark
    m:SetParent(button)
    m:ClearAllPoints()
    m:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
    m:SetSize(22, 22)
    m:SetPoint("TOPLEFT", button, "TOPLEFT", -6, 6)
    m:Show()
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
ns.RegisterEvent("QUEST_DETAIL", function()
    if not On() then return end
    local id = GetQuestID and GetQuestID()
    if Wanted(id) and AcceptQuest then AcceptQuest() end
end)

ns.RegisterEvent("QUEST_PROGRESS", function()
    if not On() then return end
    if IsQuestCompletable and IsQuestCompletable() and CompleteQuest then CompleteQuest() end
end)

ns.RegisterEvent("QUEST_COMPLETE", function()
    local n = GetNumQuestChoices and GetNumQuestChoices() or 0
    local best, why, clear = AQ.BestReward()
    if n > 1 and best then
        Mark(best)
        ns.Print("Reward: " .. why .. ".")
        AQ.lastAdvice = why
    elseif n > 1 and why then
        ns.Print("Reward: " .. why .. ".")
    end
    if not On() then return end
    if n <= 1 then
        if GetQuestReward then GetQuestReward(n == 1 and 1 or nil) end
    elseif best and clear then
        GetQuestReward(best)
    end
end)

ns.RegisterEvent("QUEST_FINISHED", function() if AQ.mark then AQ.mark:Hide() end end)

-- Gossip windows list quests: open the finished ones and the wanted new ones.
ns.RegisterEvent("GOSSIP_SHOW", function()
    if not On() or not C_GossipInfo then return end
    for _, q in ipairs(C_GossipInfo.GetActiveQuests and C_GossipInfo.GetActiveQuests() or {}) do
        if q.isComplete and C_GossipInfo.SelectActiveQuest then C_GossipInfo.SelectActiveQuest(q.questID) return end
    end
    for _, q in ipairs(C_GossipInfo.GetAvailableQuests and C_GossipInfo.GetAvailableQuests() or {}) do
        if Wanted(q.questID) and C_GossipInfo.SelectAvailableQuest then C_GossipInfo.SelectAvailableQuest(q.questID) return end
    end
end)

-- Older-style quest greeting windows.
ns.RegisterEvent("QUEST_GREETING", function()
    if not On() then return end
    for i = 1, (GetNumActiveQuests and GetNumActiveQuests() or 0) do
        local _, complete = GetActiveTitle(i)
        if complete and SelectActiveQuest then SelectActiveQuest(i) return end
    end
    for i = 1, (GetNumAvailableQuests and GetNumAvailableQuests() or 0) do
        if SelectAvailableQuest then SelectAvailableQuest(i) return end
    end
end)
