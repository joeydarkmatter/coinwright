--[[
  Coinwright - Route page (Wayfinder)
  The leveling route: whether the quest database is ready, the current
  step and everything after it in this trip, and quests worth dropping.
]]

local _, ns = ...
local T = ns.Theme
local C = T.colors

local page = {
    id = "route",
    module = "wayfinder",
    subtitle = "Route",
    title = "Leveling Route",
    order = 20,
}

local STATUS = {
    missing = "Install Questie from CurseForge (it brings QuestieDB with it), then log in again. Without it Coinwright can't see quests.",
    none = "Waiting for the game to finish loading...",
    reading = "Reading the quest database (a few seconds)...",
    failed = "Reading the quest database failed. Please send a feedback report.",
}

local KIND_LABEL = { pickup = "Pick up", objective = "Do", turnin = "Hand in", prep = "Prepare", group = "Group",
    dungeon = "Dungeon", repair = "Errand", restock = "Errand", hearth = "Errand", flight = "Errand", train = "Train",
    sell = "Sell", mail = "Mail", gather = "Gather", craft = "Craft", learn = "Learn", buy = "Buy", farm = "Farm", read = "Make" }

function page:Build(content, width)
    self.width, self.content = width, content
    self.heading = T.Heading(content, "Your Leveling Route", width)
    self.heading:SetPoint("TOPLEFT", 4, -2)
    self.status = T.Text(content, 12, "body", C.ink)
    self.status:SetPoint("TOPLEFT", 4, -32)
    self.status:SetWidth(width - 8)
    self.start = ns.Widgets.Button(content, "Start the route", 160, function()
        if ns.Guide.IsRunning() then ns.Guide.Stop() else ns.Guide.Start() end
        page:Refresh()
    end)
    self.skip = ns.Widgets.Button(content, "Skip this step", 140, function() ns.Guide.Skip(); page:Refresh() end)
    self.drop = ns.Widgets.Button(content, "Review quests to drop", 190, function() ns.Leveling.AskAbandonNow(); page:Refresh() end)
    self.rows = {}
end

local function Line(self, i)
    local fs = self.rows[i]
    if not fs then
        fs = T.Text(self.content, 12, "body", C.ink)
        fs:SetWidth(self.width - 16)
        self.rows[i] = fs
    end
    return fs
end

function page:Refresh(content)
    local rec = ns.Character.GetCurrent() or {}
    local prof = ns.Profile.Get(rec) or {}
    local state = ns.Leveling.Status()
    local lines = {}
    if state == "ready" then
        lines[#lines + 1] = string.format("Spec %s, %s mode, priorities %d%% speed / %d%% gold / %d%% gear. Change them on the Profile page.",
            prof.spec or "?", prof.mode or "?", math.floor((prof.weights.speed or 0) * 100 + 0.5),
            math.floor((prof.weights.gold or 0) * 100 + 0.5), math.floor((prof.weights.gear or 0) * 100 + 0.5))
        lines[#lines + 1] = string.format("Quest database ready: %d quests your character can do.", ns.Quests.count or 0)
        if (rec.level or 1) >= ns.LevelingData.maxLevel then
            lines[#lines + 1] = "You're level 60: the leveling route is done. Raid prep (War Council) comes later."
        end
        if ns.Leveling.why then lines[#lines + 1] = "Why this trip: " .. ns.Leveling.why end
        if ns.Leveling.goldNudge then lines[#lines + 1] = ns.Leveling.goldNudge end
    else
        lines[#lines + 1] = STATUS[state] or state
    end
    self.status:SetText(table.concat(lines, "\n"))
    local y = -32 - self.status:GetStringHeight() - 10
    self.start:ClearAllPoints(); self.start:SetPoint("TOPLEFT", 4, y)
    self.start.label:SetText(ns.Guide.IsRunning() and "Pause the route" or "Start the route")
    self.skip:ClearAllPoints(); self.skip:SetPoint("LEFT", self.start, "RIGHT", 8, 0)
    self.drop:ClearAllPoints(); self.drop:SetPoint("LEFT", self.skip, "RIGHT", 8, 0)
    y = y - 36

    for _, fs in ipairs(self.rows) do fs:Hide() end
    local plan = state == "ready" and ns.Guide.BuildPlan() or {}
    local n = 0
    for i, step in ipairs(plan) do
        if i > 25 then break end
        n = n + 1
        local fs = Line(self, n)
        local progress = step.progress and step.progress() or ""
        fs:SetText(string.format("%s%d. |cff5a3a14%s:|r %s%s", (ns.Guide.step == step) and "> " or "", i,
            KIND_LABEL[step.kind] or "Step", step.title or "", progress ~= "" and ("  (" .. progress .. ")") or ""))
        fs:SetTextColor(unpack(ns.Guide.step == step and C.green or C.ink))
        fs:ClearAllPoints()
        fs:SetPoint("TOPLEFT", 8, y)
        fs:Show()
        y = y - fs:GetStringHeight() - 4
    end
    if n == 0 and state == "ready" then
        local fs = Line(self, 1)
        fs:SetText("Nothing planned right now. Move a little or open your quest log, and Coinwright will look again.")
        fs:ClearAllPoints(); fs:SetPoint("TOPLEFT", 8, y); fs:Show()
        y = y - 20
    end
    local unknown = 0
    for _ in pairs(ns.Quests.unknownSeen) do unknown = unknown + 1 end
    if unknown > 0 then
        n = n + 1
        local fs = Line(self, math.max(n, 2))
        fs:SetText(string.format("|cff8a6a3a%d quest(s) in your log aren't in Questie's database yet; they're listed in the feedback report.|r", unknown))
        fs:ClearAllPoints(); fs:SetPoint("TOPLEFT", 8, y - 6); fs:Show()
        y = y - 26
    end
    self.content:SetHeight(-y + 20)
end

ns.Journal.RegisterPage(page)
for _, m in ipairs({ "GUIDE_CHANGED", "QUESTS_READY", "PROFILE_CHANGED" }) do
    ns.On(m, function() if ns.Journal.currentPage == "route" then ns.Journal.Refresh() end end)
end
