--[[
  Coinwright - Item helpers
  Names, icons and vendor values for item ids, plus a bag reader.
  Item names load from the server lazily; when they arrive we fire
  "ITEMS_LOADED" (throttled) so pages can redraw.
]]

local _, ns = ...

local Items = {}
ns.Items = Items

local GetItemInfo = (C_Item and C_Item.GetItemInfo) or _G.GetItemInfo
local GetItemInfoInstant = (C_Item and C_Item.GetItemInfoInstant) or _G.GetItemInfoInstant

local pending = false
local function RequestLoad(itemID)
    if C_Item and C_Item.RequestLoadItemDataByID then
        pcall(C_Item.RequestLoadItemDataByID, itemID)
    end
end

function Items.GetName(itemID)
    if not itemID then return "?" end
    local name = (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(itemID))
    if not name and GetItemInfo then name = GetItemInfo(itemID) end
    if name then return name end
    RequestLoad(itemID)
    local known = ns.MaterialData and ns.MaterialData.ids[itemID]
    return known or ("Item " .. itemID)
end

function Items.GetIcon(itemID)
    if not itemID then return "Interface\\Icons\\INV_Misc_QuestionMark" end
    local icon = C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(itemID)
    if not icon and GetItemInfoInstant then
        icon = select(5, GetItemInfoInstant(itemID))
    end
    return icon or "Interface\\Icons\\INV_Misc_QuestionMark"
end

function Items.GetQualityColor(itemID)
    local quality = C_Item and C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(itemID)
    if quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality] then
        return ITEM_QUALITY_COLORS[quality]
    end
end

-- What a vendor pays you for one of this item (copper), if known.
function Items.GetVendorSellPrice(itemID)
    if not GetItemInfo then return nil end
    local sellPrice = select(11, GetItemInfo(itemID))
    if sellPrice and sellPrice > 0 then return sellPrice end
end

-- Trade goods = the game's "materials" category.
function Items.IsTradeGood(itemID)
    if not GetItemInfoInstant then return false end
    local classID = select(6, GetItemInfoInstant(itemID))
    local tradegoods = (Enum and Enum.ItemClass and Enum.ItemClass.Tradegoods) or 7
    return classID == tradegoods
end

-- Unbound items in your bags: { [itemID] = count }
function Items.ReadBags()
    local counts = {}
    if not C_Container or not C_Container.GetContainerNumSlots then return counts end
    for bag = 0, 5 do
        local ok, slots = pcall(C_Container.GetContainerNumSlots, bag)
        if ok and slots then
            for slot = 1, slots do
                local info = C_Container.GetContainerItemInfo(bag, slot)
                if info and info.itemID and not info.isBound then
                    counts[info.itemID] = (counts[info.itemID] or 0) + (info.stackCount or 1)
                end
            end
        end
    end
    return counts
end

---------------------------------------------------------------------------
-- The bank: read whenever it's open, remembered for later
---------------------------------------------------------------------------
local function BankContainers()
    local ids, seen = {}, {}
    local function Add(id) if id and not seen[id] and (id < 0 or id > 5) then seen[id] = true; ids[#ids + 1] = id end end
    Add(-1) -- the bank's main slots
    Add(-3) -- reagent bank, where there is one
    if Enum and Enum.BagIndex then
        for name, id in pairs(Enum.BagIndex) do
            if type(id) == "number" and name:find("Bank") and not name:find("Account") then Add(id) end
        end
    end
    for id = 6, 17 do Add(id) end
    return ids
end

function Items.ReadBank()
    local counts = {}
    if not C_Container or not C_Container.GetContainerNumSlots then return counts end
    for _, bag in ipairs(BankContainers()) do
        local ok, slots = pcall(C_Container.GetContainerNumSlots, bag)
        if ok and slots and slots > 0 then
            for slot = 1, slots do
                local okInfo, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
                if okInfo and info and info.itemID then
                    counts[info.itemID] = (counts[info.itemID] or 0) + (info.stackCount or 1)
                end
            end
        end
    end
    return counts
end

-- What this character keeps in the bank (as of the last visit).
function Items.GetBank()
    local rec = ns.Character.GetCurrent()
    return rec and rec.bank or {}
end

local bankOpen = false
local function SaveBank()
    local rec = ns.Character.GetCurrent()
    if not rec or not bankOpen then return end
    rec.bank = Items.ReadBank()
    rec.bankSeen = time()
    ns.Fire("BANK_UPDATED")
end
ns.RegisterEvent("BANKFRAME_OPENED", function()
    bankOpen = true
    C_Timer.After(0.3, SaveBank)
    if ns.Places then ns.Places.Learn("bank", UnitName("npc") or "Banker", "Banker") end
end)
ns.RegisterEvent("BANKFRAME_CLOSED", function() SaveBank(); bankOpen = false end)
ns.RegisterEvent("PLAYERBANKSLOTS_CHANGED", function() C_Timer.After(0.2, SaveBank) end)
ns.RegisterEvent("BAG_UPDATE_DELAYED", function() if bankOpen then SaveBank() end end)

ns.RegisterEvent("GET_ITEM_INFO_RECEIVED", function()
    if pending then return end
    pending = true
    C_Timer.After(0.5, function()
        pending = false
        ns.Fire("ITEMS_LOADED")
    end)
end)
