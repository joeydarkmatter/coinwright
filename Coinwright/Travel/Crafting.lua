--[[
  Coinwright - The craft button and skill-point check
  On a crafting step the arrow shows one button:
    "Open Alchemy"  - opens your profession window on the right recipe
    "Craft (12 left)" - crafts ONE, each click (Blizzard's rules: one
                        click, one craft; nothing is automated)
  After every craft (from this button or the game's own window) Coinwright
  reads your skill again and tells you plainly whether the point came:
    "+1 Alchemy: 62 / 75"   or   "No point that time (it was yellow)"
  If an orange recipe turns yellow, it switches you to an orange one.
]]

local _, ns = ...

local Crafting = { points = 0, crafts = 0 }
ns.Crafting = Crafting

local TS = C_TradeSkillUI
local READY = "|TInterface\\RaidFrame\\ReadyCheck-Ready:14|t"
local MISS = "|TInterface\\RaidFrame\\ReadyCheck-NotReady:14|t"

-- The live skill of a profession, straight from the game.
local function LiveRank(skillLine)
    local list = ns.Character.ReadProfessions and ns.Character.ReadProfessions() or {}
    for _, prof in ipairs(list) do
        if prof.skillLine == skillLine then return prof.rank, prof.maxRank, prof.name end
    end
    local rec = ns.Character.GetCurrent()
    for _, prof in ipairs(rec and rec.professions or {}) do
        if prof.skillLine == skillLine then return prof.rank, prof.maxRank, prof.name end
    end
end
Crafting.LiveRank = LiveRank

-- Is the profession window open on this profession?
function Crafting.IsOpenFor(skillLine)
    if not TS or not TS.IsTradeSkillReady or not TS.IsTradeSkillReady() then return false end
    local base = TS.GetBaseProfessionInfo and TS.GetBaseProfessionInfo()
    return base ~= nil and base.professionID == skillLine
end

local function HaveMats(needsPerCraft)
    local bags = ns.Items.ReadBags()
    for itemID, per in pairs(needsPerCraft or {}) do
        if (bags[itemID] or 0) < per then return false end
    end
    return true
end

-- What the button should say for a step (label, enabled), or nil for no button.
function Crafting.ButtonFor(step)
    if not step then return nil end
    if step.action and step.onAction then return step.action, true end
    if step.kind == "read" and step.openProf then
        return "Open " .. (step.openProf.name or "profession"), true
    end
    if step.kind ~= "craft" or not step.craft then return nil end
    local c = step.craft
    if not Crafting.IsOpenFor(c.skillLine) then return "Open " .. (step.profName or "profession"), true end
    local rec = ns.Character.GetCurrent()
    local book = rec and rec.recipes and rec.recipes[c.skillLine]
    local recipe = book and book[c.recipeID]
    if recipe and not HaveMats(recipe.r) then return "Need materials", false end
    if UnitCastingInfo and UnitCastingInfo("player") then return "Crafting...", false end
    local rank = LiveRank(c.skillLine) or 0
    local left = step.targetLeft and step.targetLeft() or nil
    return left and string.format("Craft (%d to go)", left) or "Craft one", rank ~= nil
end

local function Open(skillLine, recipeID)
    local ok
    if recipeID and TS and TS.OpenRecipe then ok = pcall(TS.OpenRecipe, recipeID) end
    if not ok and TS and TS.OpenTradeSkill then
        local okCall, result = pcall(TS.OpenTradeSkill, skillLine)
        ok = okCall and result ~= false
    end
    if not ok then
        ns.Print("I couldn't open it for you here. Click the profession in your spellbook (or press K), and I'll take it from there.")
        return
    end
    -- pick the recipe once the window is up
    if recipeID and TS and TS.SetRecipeID then
        C_Timer.After(0.4, function() pcall(TS.SetRecipeID, recipeID) end)
    end
    if recipeID and ProfessionsFrame and ProfessionsFrame.CraftingPage and ProfessionsFrame.CraftingPage.SelectRecipe and TS.GetRecipeInfo then
        C_Timer.After(0.5, function()
            local okInfo, info = pcall(TS.GetRecipeInfo, recipeID)
            if okInfo and info then pcall(ProfessionsFrame.CraftingPage.SelectRecipe, ProfessionsFrame.CraftingPage, info) end
        end)
    end
end

-- The button was clicked (a real click: Blizzard needs one per craft).
function Crafting.Click(step)
    if not step then return end
    if InCombatLockdown and InCombatLockdown() then
        ns.Print("Not in a fight! Finish it first, then craft.")
        return
    end
    if step.onAction then step.onAction() return end
    if step.kind == "read" then Open(step.openProf.skillLine) return end
    local c = step.craft
    if not Crafting.IsOpenFor(c.skillLine) then Open(c.skillLine, c.recipeID) return end
    if not TS or not TS.CraftRecipe then return end
    local ok, err = pcall(TS.CraftRecipe, c.recipeID, 1)
    if not ok then ns.ReportError(err, "craft button") end
end

---------------------------------------------------------------------------
-- Did the point come?
---------------------------------------------------------------------------
local pending

local function Flash(text)
    Crafting.lastResult = { text = text, t = GetTime() }
    ns.Fire("GUIDE_CHANGED")
end

local function Report(final)
    if not pending then return end
    local rank, maxRank, name = LiveRank(pending.skillLine)
    if rank and pending.rank and rank > pending.rank then
        local gained = rank - pending.rank
        Crafting.points = Crafting.points + gained
        local text = string.format("%s +%d %s: %d / %d", READY, gained, name or "skill", rank, maxRank or 0)
        ns.Print(text)
        Flash(text)
        if Crafting.points == 1 or Crafting.points % 5 == 0 then ns.Dwarf.Say("craftPoint") end
        pending = nil
    elseif final then
        local colour = ns.Guide.COLOUR[pending.d] or "unknown"
        local text
        if pending.d == 0 then
            text = string.format("%s No point that time. It was orange, so it has probably just turned yellow: picking a new recipe.", MISS)
        else
            text = string.format("%s No point that time (it was %s, so points are a coin toss).", MISS, colour)
        end
        ns.Print(text)
        Flash(text)
        ns.Dwarf.Say("craftNoPoint")
        pending = nil
    end
    -- the recipe's colour may have changed: let the guide re-think
    if ns.Guide then
        ns.Guide.Invalidate()
        ns.Guide.Check()
    end
end

ns.RegisterEvent("UNIT_SPELLCAST_SUCCEEDED", function(_, unit, _, spellID)
    if unit ~= "player" or not ns.IsReadable(spellID) or not ns.db then return end
    local rec = ns.Character.GetCurrent()
    for skillLine, book in pairs(rec and rec.recipes or {}) do
        local recipe = book[spellID]
        if recipe then
            Crafting.crafts = Crafting.crafts + 1
            -- the colour BEFORE this craft: from the step, or as last read
            local d = recipe.d
            local step = ns.Guide.step
            if step and step.craft and step.craft.recipeID == spellID and step.craft.colourBefore then d = step.craft.colourBefore end
            pending = { id = spellID, skillLine = skillLine, rank = Crafting.beforeRank or (LiveRank(skillLine)), d = d }
            Crafting.beforeRank = nil
            C_Timer.After(0.8, function() ns.Try("skill check", Report, false) end)
            C_Timer.After(2.5, function() ns.Try("skill check", Report, true) end)
            return
        end
    end
end)

-- Note the skill and colour just as a craft starts, so the check is exact.
ns.RegisterEvent("UNIT_SPELLCAST_START", function(_, unit, _, spellID)
    if unit ~= "player" or not ns.IsReadable(spellID) or not ns.db then return end
    local rec = ns.Character.GetCurrent()
    for skillLine, book in pairs(rec and rec.recipes or {}) do
        if book[spellID] then
            Crafting.beforeRank = LiveRank(skillLine)
            local step = ns.Guide.step
            if step and step.craft and step.craft.recipeID == spellID then
                step.craft.colourBefore = ns.Guide.LiveDifficulty(spellID, book[spellID].d)
            end
            return
        end
    end
end)

-- Results stay on the arrow for a few seconds.
function Crafting.RecentResult()
    local r = Crafting.lastResult
    if r and GetTime() - r.t < 8 then return r.text end
end
