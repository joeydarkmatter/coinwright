--[[
  Coinwright - Recipe book
  When you open a profession window, Coinwright copies the recipes you
  know (what they make and what they need) into your character's record,
  so advice works even when the window is closed, and across alts.

  rec.recipes[skillLine][recipeID] = {
      n = name, o = output itemID, q = average items made,
      r = { [reagent itemID] = count }, d = difficulty (0 orange .. 3 grey)
  }
]]

local _, ns = ...

local Recipes = {}
ns.Recipes = Recipes

local TS = C_TradeSkillUI

local function BasicReagentType()
    return Enum and Enum.CraftingReagentType and Enum.CraftingReagentType.Basic
end

local function ReadSchematic(recipeID)
    local ok, s = pcall(TS.GetRecipeSchematic, recipeID, false)
    if not ok or not s or not s.outputItemID then return nil end
    local reagents, any = {}, false
    local basic = BasicReagentType()
    for _, slot in ipairs(s.reagentSlotSchematics or {}) do
        local required = slot.required ~= false and (not basic or slot.reagentType == nil or slot.reagentType == basic)
        local first = slot.reagents and slot.reagents[1]
        if required and first and first.itemID and (slot.quantityRequired or 0) > 0 then
            reagents[first.itemID] = (reagents[first.itemID] or 0) + slot.quantityRequired
            any = true
        end
    end
    if not any then return nil end
    local qmin, qmax = s.quantityMin or 1, s.quantityMax or s.quantityMin or 1
    return s.outputItemID, (qmin + qmax) / 2, reagents
end

function Recipes.Scan()
    if not TS or not TS.GetAllRecipeIDs or not ns.db then return end
    if TS.IsTradeSkillReady and not TS.IsTradeSkillReady() then return end
    -- skip someone else's linked profession or a guild view
    if (TS.IsTradeSkillLinked and TS.IsTradeSkillLinked()) or (TS.IsTradeSkillGuild and TS.IsTradeSkillGuild()) then return end
    if TS.IsNPCCrafting and TS.IsNPCCrafting() then return end

    local base = TS.GetBaseProfessionInfo and TS.GetBaseProfessionInfo()
    local skillLine = base and base.professionID
    if not skillLine then return end

    local rec = ns.Character.GetCurrent()
    if not rec then return end
    rec.recipes = rec.recipes or {}
    local book = {}
    local count = 0
    for _, recipeID in ipairs(TS.GetAllRecipeIDs() or {}) do
        local info = TS.GetRecipeInfo(recipeID)
        if info and info.learned then
            local output, qty, reagents = ReadSchematic(recipeID)
            if output then
                book[recipeID] = { n = info.name, o = output, q = qty, r = reagents, d = info.relativeDifficulty }
                count = count + 1
            end
        end
    end
    if count > 0 then
        rec.recipes[skillLine] = book
        rec.recipeProfessions = rec.recipeProfessions or {}
        rec.recipeProfessions[skillLine] = base.professionName
        ns.Fire("RECIPES_UPDATED", skillLine)
    end
end

local queued = false
local function QueueScan()
    if queued then return end
    queued = true
    C_Timer.After(1, function()
        queued = false
        Recipes.Scan()
    end)
end

for _, event in ipairs({ "TRADE_SKILL_SHOW", "TRADE_SKILL_LIST_UPDATE", "TRADE_SKILL_DATA_SOURCE_CHANGED", "NEW_RECIPE_LEARNED" }) do
    ns.RegisterEvent(event, QueueScan)
end

-- Every known recipe, across all characters:
-- list of { recipeID, recipe, skillLine, character record }
function Recipes.All(onlyKey)
    local list = {}
    if not ns.db then return list end
    for key, rec in pairs(ns.db.characters) do
        if not onlyKey or key == onlyKey then
            for skillLine, book in pairs(rec.recipes or {}) do
                for recipeID, recipe in pairs(book) do
                    table.insert(list, { id = recipeID, recipe = recipe, skillLine = skillLine, char = rec, key = key })
                end
            end
        end
    end
    return list
end

function Recipes.HasAny()
    local rec = ns.Character.GetCurrent()
    return rec and rec.recipes and next(rec.recipes) ~= nil
end
