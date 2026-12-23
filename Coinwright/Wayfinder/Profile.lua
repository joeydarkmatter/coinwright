--[[
  Coinwright - Character profile for the leveling route
  One per character, changeable any time:
    spec      leveling spec (decides gear scores and talent advice)
    endSpec   end-game spec, and its role
    mode      "blended", "dungeons" or "solo"
    weights   speed / gold / gear, always adding up to 1 (default 20% / 40% / 40%:
              this is not a speedrun guide, it puts you in the best spot at each level)
    gather    detour for nearby nodes when you have a gathering profession
    danger    "careful" (+2), "normal" (+3) or "bold" (+4): the highest
              monster level above yours the route sends you to
    autoQuest accept and turn in quests for you when you talk to the NPC
    statWeights your own changes to the spec's stat weights

  The route re-plans the moment anything here changes.
]]

local _, ns = ...
local S = ns.SpecData

local Profile = {}
ns.Profile = Profile

Profile.modes = {
    { key = "blended", label = "Blended", text = "Questing, dungeons, gear, professions and gold mixed for the fastest, richest road." },
    { key = "dungeons", label = "Dungeons only", text = "Dungeon after dungeon, with only the quests that lead into them." },
    { key = "solo", label = "Solo questing", text = "Open-world quests only. No elites, no group quests, no dungeons." },
}
Profile.dangers = { careful = 2, normal = 3, bold = 4 }
Profile.dangerOrder = { "careful", "normal", "bold" }

local DEFAULTS = {
    mode = "blended", gather = true, danger = "normal", autoQuest = false, abandonPopup = true,
}

local function Default() return { speed = 0.2, gold = 0.4, gear = 0.4 } end
Profile.DefaultWeights = Default

-- Sliders nobody moved (still the old equal thirds) take the new default.
local function Untouched(w)
    return w and math.abs((w.speed or 0) - 1 / 3) < 0.001 and math.abs((w.gold or 0) - 1 / 3) < 0.001
end

---------------------------------------------------------------------------
-- Reading your talents
---------------------------------------------------------------------------
-- The tree with the most points spent, or the game's chosen spec. Returns
-- spec name and index, or nil when the game won't tell us (no points yet).
function Profile.ReadSpec(classFile)
    local specs = S.Specs(classFile)
    -- modern clients: one chosen specialization
    if type(GetSpecialization) == "function" then
        local ok, index = pcall(GetSpecialization)
        if ok and type(index) == "number" and index > 0 and specs[index] then return specs[index][1], index, "chosen" end
    end
    -- talent trees with points spent in each
    if type(GetNumTalentTabs) == "function" and type(GetTalentTabInfo) == "function" then
        local okN, tabs = pcall(GetNumTalentTabs)
        local best, bestPoints = nil, 0
        for i = 1, (okN and tonumber(tabs)) or 0 do
            local results = { pcall(GetTalentTabInfo, i) }
            if results[1] then
                -- the points are the first number after the tree's name
                local seenName, points = false, nil
                for n = 2, #results do
                    local v = results[n]
                    if type(v) == "string" and not seenName then seenName = true
                    elseif seenName and type(v) == "number" and v >= 0 and v <= 61 and not points then points = v end
                end
                if points and points > bestPoints then best, bestPoints = i, points end
            end
        end
        if best and specs[best] then return specs[best][1], best, "points" end
    end
    return nil
end

---------------------------------------------------------------------------
-- The profile itself
---------------------------------------------------------------------------
function Profile.Get(rec)
    rec = rec or ns.Character.GetCurrent()
    if not rec then return nil end
    local p = rec.profile
    if not p then
        p = {}
        rec.profile = p
    end
    for k, v in pairs(DEFAULTS) do if p[k] == nil then p[k] = v end end
    if not p.weights or (Untouched(p.weights) and not p.weightsV2) then p.weights = Default() end
    p.weightsV2 = true
    p.statWeights = p.statWeights or {}
    if not p.spec then
        local read = Profile.ReadSpec(rec.classFile)
        local build = ns.LevelingData.builds[rec.classFile or ""]
        p.spec = read or (build and build.leveling and build.leveling[1]) or (S.Specs(rec.classFile)[1] or {})[1]
        p.specFrom = read and "talents" or "guide"
    end
    if not p.endSpec then p.endSpec = p.spec end
    return p
end

function Profile.Set(key, value, rec)
    local p = Profile.Get(rec)
    if not p then return end
    p[key] = value
    if key == "spec" then p.specFrom = "you" end
    ns.Fire("PROFILE_CHANGED", key)
end

-- Moves one priority and shares the rest between the other two in their
-- current proportion, so the three always add up to 100%.
function Profile.SetWeight(which, value, rec)
    local p = Profile.Get(rec)
    if not p then return end
    value = math.max(0, math.min(1, value))
    local w = p.weights
    local others = {}
    for _, k in ipairs({ "speed", "gold", "gear" }) do if k ~= which then others[#others + 1] = k end end
    local rest = (w[others[1]] or 0) + (w[others[2]] or 0)
    local left = 1 - value
    if rest <= 0 then
        w[others[1]], w[others[2]] = left / 2, left / 2
    else
        w[others[1]] = left * (w[others[1]] or 0) / rest
        w[others[2]] = left * (w[others[2]] or 0) / rest
    end
    w[which] = value
    ns.Fire("PROFILE_CHANGED", "weights")
end

function Profile.ResetWeights(rec)
    local p = Profile.Get(rec)
    if p then p.weights = Default(); ns.Fire("PROFILE_CHANGED", "weights") end
end

function Profile.Role(rec, which)
    local p = Profile.Get(rec)
    local spec = p and S.Find((rec or ns.Character.GetCurrent() or {}).classFile, which == "end" and p.endSpec or p.spec)
    return spec and spec[2] or "damage"
end

-- The stat weights in use: the spec's, with your own changes on top.
function Profile.StatWeights(rec, specName)
    rec = rec or ns.Character.GetCurrent()
    local p = Profile.Get(rec)
    local spec = S.Find(rec and rec.classFile, specName or (p and p.spec))
    local out = {}
    for k, v in pairs(spec and spec[3] or {}) do out[k] = v end
    local mine = p and p.statWeights and p.statWeights[specName or p.spec]
    for k, v in pairs(mine or {}) do out[k] = v end
    return out
end

function Profile.SetStatWeight(stat, value, rec)
    local p = Profile.Get(rec)
    if not p then return end
    p.statWeights[p.spec] = p.statWeights[p.spec] or {}
    p.statWeights[p.spec][stat] = math.max(0, value)
    ns.Fire("PROFILE_CHANGED", "statWeights")
end

function Profile.ResetStatWeights(rec)
    local p = Profile.Get(rec)
    if p then p.statWeights[p.spec] = nil; ns.Fire("PROFILE_CHANGED", "statWeights") end
end

function Profile.DangerLevels(rec)
    local p = Profile.Get(rec)
    return Profile.dangers[p and p.danger or "normal"] or 3
end

---------------------------------------------------------------------------
-- When your talents change, ask before switching the profile's spec
---------------------------------------------------------------------------
local asked
local function TalentsChanged()
    local rec = ns.Character.GetCurrent()
    local p = Profile.Get(rec)
    if not p or InCombatLockdown() then return end
    local read = Profile.ReadSpec(rec.classFile)
    if not read or read == p.spec or asked == read then return end
    if p.specFrom ~= "you" then
        p.spec, p.specFrom = read, "talents"
        if p.endSpec == nil then p.endSpec = read end
        ns.Fire("PROFILE_CHANGED", "spec")
        return
    end
    asked = read
    ns.Popup.Show({
        title = "New Talents, New Spec?",
        text = string.format("Your talents now lean to %s, but your profile says %s.\n\nShall I plan gear and talents for %s from now on?", read, p.spec, read),
        dwarf = "guideAsk",
        accept = "Switch to " .. read, onAccept = function() Profile.Set("spec", read, rec) end,
        cancel = "Keep " .. p.spec,
    })
end
for _, e in ipairs({ "CHARACTER_POINTS_CHANGED", "PLAYER_TALENT_UPDATE", "TRAIT_CONFIG_UPDATED", "ACTIVE_TALENT_GROUP_CHANGED" }) do
    ns.RegisterEvent(e, function() C_Timer.After(1, function() ns.Try("talent check", TalentsChanged) end) end)
end
