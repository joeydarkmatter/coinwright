--[[
  Coinwright - Error report
  /coinwright errors opens a box with every problem Coinwright has hit,
  already selected, so you can press Ctrl+C and paste it to whoever is
  helping you. /coinwright errors clear empties the list.

  The feedback report (Send Feedback button, or /coinwright report) puts
  everything a helper needs in one box: your note, versions, character,
  what Coinwright suggests, what it said lately, errors and the guide plan.
]]

local _, ns = ...
local T = ns.Theme

local Report = {}
ns.ErrorReport = Report

local function ErrorsText()
    local list = (ns.db and ns.db.errors) or ns.errors
    if #list == 0 then return "No problems recorded. Lovely!" end
    local lines = { "Coinwright " .. tostring(ns.version) .. " error report", "" }
    -- problems from older versions were fixed since: only count them
    local old = 0
    for _, e in ipairs(list) do if e.version ~= ns.version then old = old + 1 end end
    if old > 0 then lines[#lines + 1] = string.format("(%d older problem%s from earlier versions hidden.)", old, old == 1 and "" or "s"); lines[#lines + 1] = "" end
    if old == #list then lines[#lines + 1] = "No problems in this version. Lovely!" end
    for i, e in ipairs(list) do if e.version == ns.version then
        lines[#lines + 1] = string.format("#%d  %s  (version %s, seen %d time%s, %s)", i, e.where, tostring(e.version),
            e.count or 1, (e.count or 1) == 1 and "" or "s", date and date("%Y-%m-%d %H:%M", e.t or 0) or "")
        lines[#lines + 1] = e.text
        lines[#lines + 1] = ""
    end end
    return table.concat(lines, "\n")
end

local function Create()
    local f = CreateFrame("Frame", "CoinwrightErrors", UIParent, "BackdropTemplate")
    f:SetSize(580, math.min(440, T.ScreenHeight(60)))
    f:SetPoint("CENTER")
    f:SetClampedToScreen(true)
    f:SetFrameStrata("DIALOG")
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    table.insert(UISpecialFrames, "CoinwrightErrors")
    T.Skin(f, "leather")
    local title = T.Text(f, 16, "title", { 1, 0.82, 0.3 })
    title:SetPoint("TOPLEFT", 14, -12)
    f.title = title
    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 0, 0)
    local hint = T.Text(f, 11, "body", { 0.85, 0.78, 0.62 })
    hint:SetPoint("TOPLEFT", 14, -32)
    hint:SetWidth(530)
    f.hint = hint
    local selectAll = ns.Widgets.Button(f, "Select all", 120, function()
        f.box:SetFocus()
        f.box:HighlightText()
    end)
    selectAll:SetHeight(22)
    selectAll:SetPoint("BOTTOMRIGHT", -14, 10)
    local scroll = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 14, -52)
    scroll:SetPoint("BOTTOMRIGHT", -32, 40)
    local box = CreateFrame("EditBox", nil, scroll)
    box:SetMultiLine(true)
    box:SetAutoFocus(true)
    box:SetFontObject("ChatFontNormal")
    box:SetWidth(500)
    box:SetScript("OnEscapePressed", function() f:Hide() end)
    scroll:SetScrollChild(box)
    f.box = box
    return f
end

-- Any text in the copy box (also used by /coinwright plan).
function Report.ShowText(heading, text, hint, cursor)
    Report.frame = Report.frame or Create()
    local f = Report.frame
    f.title:SetText(heading)
    f.hint:SetText(hint or "Press Ctrl+C to copy (Cmd+C on a Mac), then paste it in your chat with Claude.")
    f.box:SetText(text)
    f:Show()
    f.box:SetFocus()
    if cursor then
        f.box:HighlightText(0, 0)
        f.box:SetCursorPosition(cursor)
    else
        f.box:HighlightText()
    end
end

local NOTE = "My note: "

-- Gold icons don't survive copy and paste: write 12g 34s 56c instead.
local function PlainMoney(text)
    return (text:gsub("|T[^|]*GoldIcon[^|]*|t", "g"):gsub("|T[^|]*SilverIcon[^|]*|t", "s")
        :gsub("|T[^|]*CopperIcon[^|]*|t", "c"):gsub("|T.-|t", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end
Report.PlainMoney = PlainMoney

-- What the game offers for talents (so we can learn Forever's talent API).
local function TalentProbe()
    local names = { "GetUnspentTalentPoints", "UnitCharacterPoints", "GetNumTalentTabs", "GetTalentTabInfo",
        "GetTalentInfo", "GetNumTalents", "C_ClassTalents", "C_Traits", "C_SpecializationInfo", "C_Talent", "GetActiveTalentGroup" }
    local have = {}
    for _, n in ipairs(names) do if _G[n] ~= nil then have[#have + 1] = n end end
    local extra = ""
    if GetTalentTabInfo then
        local parts = {}
        for tab = 1, 3 do
            local r = { pcall(GetTalentTabInfo, tab) }
            if r[1] then
                local vals = {}
                for i = 2, math.min(#r, 9) do vals[#vals + 1] = tostring(r[i]) end
                parts[#parts + 1] = table.concat(vals, "/")
            end
        end
        extra = "; tabs: " .. table.concat(parts, " | ")
    end
    if UnitCharacterPoints then extra = extra .. "; UnitCharacterPoints=" .. tostring((select(2, pcall(UnitCharacterPoints, "player")))) end
    return (#have > 0 and table.concat(have, ", ") or "none of the usual") .. extra
end

function Report.FeedbackText()
    local out = { "Coinwright feedback report", NOTE, "" }
    local function Add(...) out[#out + 1] = string.format(...) end
    local function Section(name) out[#out + 1] = ""; out[#out + 1] = "== " .. name .. " ==" end
    local function Try(name, fn)
        local ok, err = pcall(fn)
        if not ok then Add("(%s could not be read: %s)", name, tostring(err)) end
    end

    Section("Versions")
    Try("versions", function() Add("%s", ns.UpdateReminder.Describe()) end)
    Add("Time: %s", date and date("%Y-%m-%d %H:%M") or "?")

    Section("Character")
    Try("character", function()
        local rec = ns.Character.GetCurrent() or {}
        Add("Level %s %s %s (%s), %s", tostring(rec.level), tostring(rec.race), tostring(rec.className), tostring(rec.classFile), tostring(rec.faction))
        Add("Gold: %s, zone: %s", ns.FormatMoney(rec.money), tostring(rec.zone))
        local map, x, y = ns.Places.PlayerPos()
        Add("Map position: %s", map and string.format("map %d at %.1f, %.1f", map, x * 100, y * 100) or "unknown")
        local profs = {}
        for _, p in ipairs(rec.professions or {}) do profs[#profs + 1] = string.format("%s %d/%d", p.name, p.rank or 0, p.maxRank or 0) end
        Add("Professions: %s", #profs > 0 and table.concat(profs, ", ") or "none")
        local p = ns.Hearth.Progress(rec)
        Add("XP %d / %d, rested %d, XP per hour %s", p.xp, p.max, p.rested, p.perHour and tostring(math.floor(p.perHour)) or "not yet")
        Add("Talent points unspent: %s", tostring((ns.Mentor.UnspentTalents())))
        Add("Talent API: %s", TalentProbe())
        Add("Free bag slots: %s, lowest durability: %s", tostring((ns.Hearth.FreeBagSlots())),
            ns.Hearth.LowestDurability() and (math.floor(ns.Hearth.LowestDurability() * 100) .. "%") or "?")
    end)

    Section("Modules")
    Try("modules", function()
        local list = {}
        for _, m in ipairs(ns.Modules.All()) do
            list[#list + 1] = m.title .. (m.planned and " (planned)" or (ns.Modules.IsEnabled(m.id) and " on" or " OFF"))
        end
        Add("%s", table.concat(list, ", "))
        Add("Journal page: %s", tostring(ns.Journal.currentPage))
    end)

    Section("Leveling route")
    Try("route", function()
        local rec = ns.Character.GetCurrent() or {}
        local p = ns.Profile.Get(rec) or {}
        local w = p.weights or {}
        Add("Status: %s, %d quests indexed, rewards read: %s", tostring(ns.Leveling.Status()), ns.Quests.count or 0, tostring(ns.Leveling.RewardsState()))
        Add("Questie: %s", ns.Places.QuestieDiagnosis())
        Add("Profile: spec %s (%s), end-game %s, mode %s, speed/gold/gear %d/%d/%d%%, danger %s, auto quests %s",
            tostring(p.spec), tostring(p.specFrom), tostring(p.endSpec), tostring(p.mode), math.floor((w.speed or 0) * 100 + 0.5),
            math.floor((w.gold or 0) * 100 + 0.5), math.floor((w.gear or 0) * 100 + 0.5), tostring(p.danger), p.autoQuest and "on" or "off")
        Add("Talents read as: %s", tostring((ns.Profile.ReadSpec(rec.classFile))))
        local count, max = ns.Quests.LogSize()
        Add("Quest log: %d of %d", count, max)
        if ns.Leveling.why then Add("Why: %s", ns.Leveling.why) end
        for i, h in ipairs(ns.Leveling.lastHubs or {}) do
            if i > 5 then break end
            local first = h.quests[1] and h.quests[1].q
            Add("  hub %d: %s, %d quests, %d XP, %.0f min, fit %.1f, score %.2f (first: %s, level %s)", i, tostring(h.zone), #h.quests,
                math.floor(h.xp), h.minutes or 0, h.fit or 0, h.score or 0, first and first.name or "?", first and tostring(first.level) or "?")
        end
        local unknown = {}
        for id, name in pairs(ns.Quests.unknownSeen) do unknown[#unknown + 1] = string.format("%s (%d)", name, id) end
        if #unknown > 0 then Add("Quests Questie doesn't know: %s", table.concat(unknown, ", ")) end
        local drop = ns.Leveling.AbandonCandidates(rec)
        for _, c in ipairs(drop) do Add("  could drop: %s (%s)", tostring(c.name), c.reason) end
        local wanted = ns.Gear.Wanted(rec)
        for i = 1, math.min(#wanted, 5) do Add("  wanted: %s %s %s", tostring(wanted[i].name), ns.Gear.UpgradeText(wanted[i].pct), wanted[i].price and ns.FormatMoney(wanted[i].price) or "?") end
    end)

    Section("Class trainer")
    Try("trainer", function()
        local rec = ns.Character.GetCurrent() or {}
        local t = rec.training
        if not t then Add("Not visited yet.") return end
        Add("Read from %s, %d skills known to the list", tostring(t.trainer), #t.services)
        for _, s in ipairs(ns.Mentor.Available(rec)) do Add("  can learn: %s (level %d, %s) - %s", ns.Mentor.Describe(s), s.lvl, ns.FormatMoney(s.cost), (ns.Mentor.AdviceLine(s.n, rec))) end
        for _, s in ipairs(ns.Mentor.Upcoming(rec, 4)) do Add("  coming: %s (level %d)", ns.Mentor.Describe(s), s.lvl) end
    end)

    Section("Rotation numbers")
    Try("rotation", function() ns.Rotation.Report(Add) end)
    Section("Action bars")
    Try("action bars", function() ns.ActionBars.Report(Add) end)
    Try("cues", function() ns.Cues.Report(Add) end)

    Section("Your play (learned)")
    Try("stats", function() ns.Stats.Report(Add) end)
    Section("Supply belt")
    Try("supplies", function() ns.Supplies.Report(Add) end)
    Section("Camp")
    Try("camp", function() ns.Camp.Report(Add) end)
    Section("Mail for alts")
    Try("mail", function() ns.Mail.Report(Add) end)

    Section("Live positions (from the game)")
    Try("live", function() ns.Live.FullReport(Add) end)

    Section("Nodes you've gathered")
    Try("nodes", function() ns.Learn.Report(Add); ns.GatherMate.Report(Add) end)

    Section("Getting gear")
    Try("acquire", function() ns.Acquire.Report(Add) end)

    Section("Gear")
    Try("gear", function()
        local rec = ns.Character.GetCurrent() or {}
        local B = ns.BiS
        Add("Engine: %s, %s candidates", tostring(B.state), tostring(B.count or "?"))
        if not rec.bis then Add("Not checked yet.") return end
        local good, total = B.Count(rec)
        Add("Checked at level %d for %s: %d of %d best, %d items not sent by the game yet", rec.bis.level or 0, tostring(rec.bis.spec), good, total, rec.bis.unloaded or 0)
        for _, g in ipairs(B.GROUPS) do
            for _, slot in ipairs(g.slots) do
                local e, best = B.ForSlot(slot, rec)
                local worn
                for _, w in ipairs(e and e.worn or {}) do if w.slot == slot then worn = w end end
                Add("  %s: %s | wear %s (%.1f) | best %s (%.1f, %s)", g.key, B.SlotStatus(slot, rec), tostring(worn and worn.name),
                    worn and worn.score or 0, tostring(best and best.name), best and best.score or 0, tostring(best and best.kind))
                local text = B.Describe(slot, rec)
                if text then Add("     %s", text) end
            end
        end
    end)

    Section("Action bars")
    Try("bars", function()
        local main, offset = ns.Bars.MainSlots()
        Add("Main bar you see: slots %d-%d (stance/form offset %d, page %s)", main[1], main[12], offset, tostring(GetActionBarPage and GetActionBarPage() or "?"))
        local layout = ns.Bars.Layout(rec)
        local wrong = 0
        for _, slot in ipairs(main) do
            local want = layout[slot]
            local kind, id = GetActionInfo and GetActionInfo(slot)
            local have = kind and (kind .. " " .. tostring(id)) or "empty"
            local icon = GetActionTexture and GetActionTexture(slot)
            have = have .. " icon " .. tostring(icon)
            if want then
                local ok = ns.Bars.Same(slot, want)
                if not ok then wrong = wrong + 1 end
                Add("  slot %d: wants %s (%s %s), has %s%s", slot, tostring(want.name), want.kind, tostring(want.id), have, ok and "" or "  <- different")
            elseif kind then
                Add("  slot %d: has %s", slot, have)
            end
        end
        Add("Spells known: %d, auto arrange %s, undo %s, wrong slots %d", #ns.Bars.KnownSpells(), ns.db.settings.autoBars ~= false and "on" or "off", ns.Bars.CanUndo() and "available" or "none", wrong)
        if ns.Bars.trace and #ns.Bars.trace > 0 then
            Add("Last arrange (what happened, slot by slot):")
            for i = 1, math.min(#ns.Bars.trace, 20) do Add("  %s", ns.Bars.trace[i]) end
        else
            Add("No arrange since login: press Set up my bars, then send this report.")
        end
    end)

    Section("Hearth suggestions")
    Try("suggestions", function()
        local steps = ns.Hearth.Steps()
        if #steps == 0 then Add("None.") end
        for i = 1, math.min(#steps, 8) do Add("%d. [%s %d] %s", i, steps[i].module, steps[i].score or 0, steps[i].text) end
    end)

    Section("What Coinwright said lately")
    if #ns.log == 0 then Add("Nothing yet.") end
    for _, line in ipairs(ns.log) do out[#out + 1] = line end

    Section("Errors")
    out[#out + 1] = ErrorsText()

    Section("Guide plan")
    Try("plan", function() out[#out + 1] = ns.Guide.Dump() end)
    return PlainMoney(table.concat(out, "\n"))
end

-- Everything is selected the moment the box opens: just press Ctrl+C.
-- (Addons aren't allowed to put text on your clipboard themselves; the
-- game keeps that for its own windows.)
function Report.ShowFeedback()
    Report.ShowText("Send feedback to Claude", Report.FeedbackText(),
        "It's all selected: press Ctrl+C now (Cmd+C on a Mac), then paste it in your chat with Claude. Add a line about what happened if you like.")
    Report.lastShown = GetTime()
end

---------------------------------------------------------------------------
-- The feedback reminder: every N minutes (30 by default, 0 = off), never
-- in combat, a pop-up with a one-click "Copy report" button.
---------------------------------------------------------------------------
function Report.Remind()
    if ns.Popup.frame and ns.Popup.frame:IsShown() then return false end
    ns.Popup.Show({
        title = "How's Coinwright Doing?",
        text = "Anything odd, missing or great? One click opens your report, already selected: press Ctrl+C and paste it in your chat with Claude.",
        accept = "Copy report", onAccept = Report.ShowFeedback,
        cancel = "Not now",
    })
    return true
end

local sinceLast = 0
function Report.Tick(seconds)
    local minutes = ns.db and ns.db.settings.feedbackMinutes or 0
    if minutes <= 0 then sinceLast = 0 return end
    sinceLast = sinceLast + (seconds or 60)
    if sinceLast < minutes * 60 then return end
    if InCombatLockdown and InCombatLockdown() then return end
    if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return end
    if Report.frame and Report.frame:IsShown() then sinceLast = 0 return end
    if Report.Remind() then sinceLast = 0 end
end

ns.On("PLAYER_READY", function()
    if C_Timer.NewTicker then C_Timer.NewTicker(60, function() ns.Try("feedback reminder", Report.Tick, 60) end) end
end)

function Report.Show()
    Report.ShowText("Coinwright problems: press Ctrl+C to copy, then paste them to your helper", ErrorsText())
end

function Report.Clear()
    wipe(ns.errors)
    if ns.db then ns.db.errors = {} end
    ns.Print("Error list cleared.")
end
