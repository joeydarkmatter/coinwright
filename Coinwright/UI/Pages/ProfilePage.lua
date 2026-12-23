--[[
  Coinwright - Profile page (Wayfinder)
  This character's leveling profile: spec, route mode, priorities, danger,
  switches and stat weights. Every change re-plans the route at once.
]]

local _, ns = ...
local T = ns.Theme
local C = T.colors
local P = ns.Profile
local S = ns.SpecData

local page = {
    id = "profile",
    module = "wayfinder",
    subtitle = "Profile",
    title = "Your Leveling Profile",
    order = 21,
}

local function Small(parent, text, onClick, width)
    local b = ns.Widgets.Button(parent, text, width or 26, onClick)
    b:SetHeight(22)
    return b
end

local function Cycle(list, current, dir)
    for i, v in ipairs(list) do
        if v == current then return list[(i - 1 + (dir or 1)) % #list + 1] end
    end
    return list[1]
end

local function SpecNames(rec)
    local out = {}
    for _, s in ipairs(S.Specs(rec.classFile)) do out[#out + 1] = s[1] end
    return out
end

local function Pct(v) return string.format("%d%%", math.floor((v or 0) * 100 + 0.5)) end

-- rows: { label, value(), left(), right(), help }
local function Rows(rec)
    local p = P.Get(rec)
    local specs = SpecNames(rec)
    local modes = {}
    for _, m in ipairs(P.modes) do modes[#modes + 1] = m.key end
    local function ModeLabel(key) for _, m in ipairs(P.modes) do if m.key == key then return m.label end end return key end
    local function ModeText(key) for _, m in ipairs(P.modes) do if m.key == key then return m.text end end return "" end
    local function Weight(which)
        return { label = which == "speed" and "Speed (XP per minute)" or which == "gold" and "Gold (coin and loot)" or "Gear (upgrades for your spec)",
            value = function() return Pct(P.Get(rec).weights[which]) end,
            left = function() P.SetWeight(which, (P.Get(rec).weights[which] or 0) - 0.05, rec) end,
            right = function() P.SetWeight(which, (P.Get(rec).weights[which] or 0) + 0.05, rec) end }
    end
    local function Toggle(key, label, help)
        return { label = label, help = help, value = function() return P.Get(rec)[key] and "On" or "Off" end,
            left = function() P.Set(key, not P.Get(rec)[key], rec) end, right = function() P.Set(key, not P.Get(rec)[key], rec) end }
    end
    return {
        { label = "Leveling spec", value = function()
              local from = ({ talents = "read from your talents", guide = "from the leveling guides", you = "your choice" })[P.Get(rec).specFrom or ""] or ""
              return P.Get(rec).spec .. (from ~= "" and ("  (" .. from .. ")") or "")
          end,
          left = function() P.Set("spec", Cycle(specs, P.Get(rec).spec, -1), rec) end,
          right = function() P.Set("spec", Cycle(specs, P.Get(rec).spec, 1), rec) end,
          help = "Decides how gear is scored and which rewards the route takes." },
        { label = "End-game spec", value = function() return P.Get(rec).endSpec .. "  (" .. P.Role(rec, "end") .. ")" end,
          left = function() P.Set("endSpec", Cycle(specs, P.Get(rec).endSpec, -1), rec) end,
          right = function() P.Set("endSpec", Cycle(specs, P.Get(rec).endSpec, 1), rec) end },
        { label = "Route mode", value = function() return ModeLabel(P.Get(rec).mode) end,
          left = function() P.Set("mode", Cycle(modes, P.Get(rec).mode, -1), rec) end,
          right = function() P.Set("mode", Cycle(modes, P.Get(rec).mode, 1), rec) end,
          help = function() return ModeText(P.Get(rec).mode) end },
        Weight("speed"), Weight("gold"), Weight("gear"),
        { label = "Danger", value = function()
              local d = P.Get(rec).danger
              return string.format("%s%s (monsters up to %d levels above you)", d:sub(1, 1):upper(), d:sub(2), P.DangerLevels(rec))
          end,
          left = function() P.Set("danger", Cycle(P.dangerOrder, P.Get(rec).danger, -1), rec) end,
          right = function() P.Set("danger", Cycle(P.dangerOrder, P.Get(rec).danger, 1), rec) end },
        { label = "Rotation numbers role", value = function()
              local r = P.Get(rec).rotationRole or "auto"
              if r == "auto" and ns.Rotation then
                  local role, from = ns.Rotation.Role(rec)
                  return string.format("Automatic (now %s, from %s)", role, ({ spec = "your spec", group = "your group role", alone = "playing alone", you = "you" })[from] or from)
              end
              return r:sub(1, 1):upper() .. r:sub(2)
          end,
          left = function() P.Set("rotationRole", Cycle({ "auto", "damage", "tank", "healer" }, P.Get(rec).rotationRole or "auto", -1), rec) end,
          right = function() P.Set("rotationRole", Cycle({ "auto", "damage", "tank", "healer" }, P.Get(rec).rotationRole or "auto", 1), rec) end,
          help = "Which numbers go on your action buttons. Automatic uses your spec, or your Group Finder role in a group. A healer playing alone gets the damage numbers." },
        Toggle("autoQuest", "Accept and hand in quests for me", "When you talk to a quest giver. Hold Shift to skip it once. Reward choices are only made for you when one is a clear upgrade."),
        Toggle("abandonPopup", "Suggest dropping quests that aren't worth it", "A pop-up asks first; Coinwright never drops a quest by itself."),
        Toggle("gather", "Gathering steps and detours", "Mining, Herbalism and Skinning steps join the route, and the arrow bends through herb and ore spots up to a minute away when they lie towards your goal."),
    }
end

function page:Build(content, width)
    self.width = width
    self.content = content
    self.heading = T.Heading(content, "Your Leveling Profile", width)
    self.heading:SetPoint("TOPLEFT", 4, -2)
    self.intro = T.Text(content, 12, "body", C.inkSoft)
    self.intro:SetPoint("TOPLEFT", 4, -32)
    self.intro:SetWidth(width - 8)
    self.intro:SetText("Everything here is for this character only, and you can change it any time. The route re-plans the moment you do.")
    self.built = nil
end

local function BuildRows(self, rec)
    local content, width = self.content, self.width
    self.rows = {}
    local y = -32 - self.intro:GetStringHeight() - 12
    for _, def in ipairs(Rows(rec)) do
        local r = { def = def }
        r.label = T.Text(content, 12, "title", C.ink)
        r.label:SetPoint("TOPLEFT", 8, y - 4)
        r.label:SetWidth(170)
        r.label:SetText(def.label)
        r.left = Small(content, "<", function() def.left(); page:Refresh() end)
        r.left:SetPoint("TOPLEFT", 186, y)
        r.value = T.Text(content, 12, "body", C.ink)
        r.value:SetPoint("TOPLEFT", 218, y - 4)
        r.value:SetWidth(width - 260)
        r.right = Small(content, ">", function() def.right(); page:Refresh() end)
        r.right:SetPoint("TOPRIGHT", -4, y)
        y = y - 26
        if def.help then
            r.help = T.Text(content, 10, "body", C.inkSoft)
            r.help:SetPoint("TOPLEFT", 218, y + 4)
            r.help:SetWidth(width - 230)
            y = y - 14
        end
        self.rows[#self.rows + 1] = r
    end
    local reset = ns.Widgets.Button(content, "Default priorities", 150, function() P.ResetWeights(rec); page:Refresh() end)
    reset:SetPoint("TOPLEFT", 8, y - 6)
    y = y - 40

    local h = T.Heading(content, "Stat Weights", width)
    h:SetPoint("TOPLEFT", 4, y)
    y = y - 30
    self.weightNote = T.Text(content, 11, "body", C.inkSoft)
    self.weightNote:SetPoint("TOPLEFT", 8, y)
    self.weightNote:SetWidth(width - 16)
    self.weightNote:SetText("How much one point of each stat is worth for your leveling spec (the main stat is 1). Crit and hit count per 1%. These start as Coinwright's own estimates; change them if you know better.")
    y = y - self.weightNote:GetStringHeight() - 8
    self.weightTop = y
    self.weightRows = {}
    self.yEnd = y
end

local STAT_STEP = { CRIT = 1, HIT = 1, HASTE = 1, DODGE = 1, PARRY = 1, BLOCK = 0.5, DPS = 0.5, ARMOR = 0.01, MANA_REGEN = 0.25 }

function page:Refresh(content)
    local rec = ns.Character.GetCurrent()
    if not rec then return end
    if self.built ~= rec.key then BuildRows(self, rec); self.built = rec.key end
    for _, r in ipairs(self.rows) do
        r.value:SetText(r.def.value())
        if r.help then
            local help = r.def.help
            r.help:SetText(type(help) == "function" and help() or help)
        end
    end
    -- stat weights for the current spec
    local weights = P.StatWeights(rec)
    local keys = {}
    for k in pairs(weights) do keys[#keys + 1] = k end
    table.sort(keys, function(a, b) return (weights[a] or 0) * (STAT_STEP[a] and 0.1 or 1) > (weights[b] or 0) * (STAT_STEP[b] and 0.1 or 1) end)
    for _, r in pairs(self.weightRows) do r.label:Hide(); r.value:Hide(); r.minus:Hide(); r.plus:Hide() end
    local y = self.weightTop
    for i, key in ipairs(keys) do
        local r = self.weightRows[i]
        if not r then
            r = {}
            r.label = T.Text(self.content, 12, "body", C.ink)
            r.label:SetWidth(200)
            r.minus = Small(self.content, "-", function() local k = r.key; P.SetStatWeight(k, (P.StatWeights(rec)[k] or 0) - (STAT_STEP[k] or 0.1), rec); page:Refresh() end)
            r.value = T.Text(self.content, 12, "body", C.ink)
            r.plus = Small(self.content, "+", function() local k = r.key; P.SetStatWeight(k, (P.StatWeights(rec)[k] or 0) + (STAT_STEP[k] or 0.1), rec); page:Refresh() end)
            self.weightRows[i] = r
        end
        r.key = key
        r.label:ClearAllPoints(); r.label:SetPoint("TOPLEFT", 8, y - 4)
        r.label:SetText(S.statNames[key] or key)
        r.minus:ClearAllPoints(); r.minus:SetPoint("TOPLEFT", 214, y)
        r.value:ClearAllPoints(); r.value:SetPoint("TOPLEFT", 248, y - 4)
        r.value:SetText(string.format("%.2f", weights[key] or 0))
        r.plus:ClearAllPoints(); r.plus:SetPoint("TOPLEFT", 300, y)
        for _, w in ipairs({ r.label, r.value, r.minus, r.plus }) do w:Show() end
        y = y - 24
    end
    if not self.resetWeights then
        self.resetWeights = ns.Widgets.Button(self.content, "Reset stat weights", 170, function() P.ResetStatWeights(rec); page:Refresh() end)
    end
    self.resetWeights:ClearAllPoints()
    self.resetWeights:SetPoint("TOPLEFT", 8, y - 6)
    self.content:SetHeight(-y + 50)
end

ns.Journal.RegisterPage(page)
ns.On("PROFILE_CHANGED", function() if ns.Journal.currentPage == "profile" then ns.Journal.Refresh() end end)
