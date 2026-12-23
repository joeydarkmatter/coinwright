--[[
  Coinwright - Vendor helper
  When YOU open a vendor window, Coinwright sells your grey (junk) items
  and repairs your gear, then says what it did. Both have a switch in
  Settings, and repairs stop if they'd cost more than your limit.
]]

local _, ns = ...

local Merchant = {}
ns.Merchant = Merchant

local function Safe(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b = pcall(fn, ...)
    if ok then return a, b end
end

-- Junk in your bags: { {bag, slot, count, price} }, total copper.
function Merchant.FindJunk()
    local list, total = {}, 0
    if not C_Container then return list, 0 end
    for bag = 0, 4 do
        for slot = 1, (Safe(C_Container.GetContainerNumSlots, bag) or 0) do
            local info = Safe(C_Container.GetContainerItemInfo, bag, slot)
            if info and info.itemID then
                local quality = info.quality
                if quality == nil and C_Item and C_Item.GetItemQualityByID then
                    quality = Safe(C_Item.GetItemQualityByID, info.itemID)
                end
                if quality == 0 and not info.hasNoValue and not info.isLocked then
                    -- Safe() keeps only two results, so ask for the sell price directly
                    local ok, p = pcall(function() return (select(11, C_Item.GetItemInfo(info.itemID))) end)
                    local price = ok and tonumber(p) or 0
                    local count = info.stackCount or 1
                    list[#list + 1] = { bag = bag, slot = slot, count = count, price = price * count }
                    total = total + price * count
                end
            end
        end
    end
    return list, total
end

function Merchant.SellJunk()
    local list, total = Merchant.FindJunk()
    if #list == 0 then return 0, 0 end
    for _, j in ipairs(list) do
        Safe(C_Container.UseContainerItem, j.bag, j.slot)
    end
    return #list, total
end

function Merchant.Repair()
    if not Safe(CanMerchantRepair) then return 0 end
    local cost, can = Safe(GetRepairAllCost)
    if not cost or cost <= 0 or can == false then return 0 end
    local limit = (ns.db.settings.repairLimit or 0) * 10000
    if limit > 0 and cost > limit then
        ns.Print(string.format("Repairs would cost %s, more than your %dg limit, so I left them to you.", ns.FormatMoney(cost), ns.db.settings.repairLimit))
        return 0
    end
    if cost > GetMoney() then return 0 end
    Safe(RepairAllItems, false) -- your own gold, never the guild's
    return cost
end

ns.RegisterEvent("MERCHANT_SHOW", function()
    local s = ns.db.settings
    local parts = {}
    if s.autoRepair then
        local cost = Merchant.Repair()
        if cost > 0 then parts[#parts + 1] = "repaired your gear for " .. ns.FormatMoney(cost) end
    end
    if s.autoSellJunk then
        local n, total = Merchant.SellJunk()
        if n > 0 then parts[#parts + 1] = string.format("sold %d grey item%s for %s", n, n == 1 and "" or "s", ns.FormatMoney(total)) end
    end
    if #parts > 0 then
        local text = table.concat(parts, " and ")
        ns.Print(text:sub(1, 1):upper() .. text:sub(2) .. ".")
    end
end)
