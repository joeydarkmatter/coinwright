--[[
  Coinwright - Slash commands
  /coinwright (or /cw) and its options.
]]

local _, ns = ...

local HELP = {
    "/coinwright  -  open or close the journal",
    "/coinwright roster  -  show all your characters",
    "/coinwright refresh  -  re-read your character and professions now",
    "/coinwright market  -  prices and craft-or-sell advice",
    "/coinwright goals  -  your gold goals",
    "/coinwright goal 120 Name  -  add your own gold goal",
    "/coinwright travel  -  trainers, supplies and farming spots",
    "/coinwright report  -  one box with everything to paste to Claude (feedback)",
    "/coinwright route  -  your leveling route (profile: /coinwright profile)",
    "/coinwright gear  -  the Armory: upgrades for your spec",
    "/coinwright new  -  what's in this version",
    "/coinwright errors  -  copy the details of any problem Coinwright hit",
    "/coinwright guide  -  start (or stop) Coinwright's step-by-step guide",
    "/coinwright skip  -  skip the guide's current step",
    "/coinwright version  -  show Coinwright's and the game's version",
    "/coinwright plan  -  copy everything the guide is thinking (for your helper)",
    "/coinwright gold  -  your gold target for this level, and what it's for",
    "/coinwright professions  -  which professions I suggest, and why",
    "/coinwright gear  -  your gear and the best for your level (gear check: check every slot now)",
    "/coinwright wish  -  your wish lists: every item you chose to get, and how far along it is",
    "/coinwright rotation  -  rotation numbers on your buttons (rotation on, off, default, auto)",
    "/coinwright bars  -  arrange your bars in the recommended layout (bars undo, bars reset)",
    "/coinwright bars keys one|own  -  one keymap for every character, or keep your own keys",
    "/coinwright bars quiet on|off  -  fade the bars out of combat",
    "/coinwright bars cues on|off  -  spoken and on-screen cues (procs, buffs, after the kill)",
    "/coinwright bars takeover on|off  -  Coinwright's bars or the game's (needs /reload)",
    "/coinwright bars belt on|off  -  the supply belt above your bars",
    "/coinwright meter  -  show or hide the XP and gold meter",
    "/coinwright camp  -  camp timers: fire, camp buffs and cooldowns",
    "/coinwright mail  -  (at a mailbox) what to mail your alts",
    "/coinwright replan  -  forget your buy/farm answers and plan afresh",
    "/coinwright stop  -  stop the travel arrow",
    "/coinwright scan  -  (at the Auction House) scan all prices",
    "/coinwright tooltip  -  turn the tooltip prices on or off",
    "/coinwright minimap  -  hide or show the minimap button",
    "/coinwright reset  -  move the journal back to the middle of the screen",
    "/coinwright forget Name  -  remove a character from the Roster",
    "/coinwright price [item]  -  show the numbers behind an item's advice",
}

local function FindCharacterKey(name)
    if not name or name == "" or not ns.db then return nil end
    name = name:lower()
    for key, rec in pairs(ns.db.characters) do
        if key:lower() == name or (rec.name and rec.name:lower() == name) then
            return key
        end
    end
end

local function Handle(input)
    local command, rest = (input or ""):match("^%s*(%S*)%s*(.-)%s*$")
    command = (command or ""):lower()

    if command == "" or command == "show" or command == "open" then
        ns.Journal.Toggle()
    elseif command == "roster" or command == "alts" then
        ns.Journal.Open("roster")
    elseif command == "market" or command == "prices" then
        ns.Journal.Open("market")
    elseif command == "travel" or command == "travels" or command == "gps" then
        ns.Journal.Open("travels")
    elseif command == "report" or command == "feedback" then
        ns.ErrorReport.ShowFeedback()
    elseif command == "route" or command == "level" or command == "leveling" then
        ns.Journal.Open("route")
    elseif command == "profile" then
        ns.Journal.Open("profile")
    elseif command == "gold" then
        local st = ns.GoldPlan.Status(nil, true)
        ns.Print("Gold target: " .. ns.GoldPlan.Line(st) .. (st and st.farming and " (farming until 100%)" or ""))
        for _, l in ipairs(ns.GoldPlan.Breakdown(st)) do ns.Print("  " .. l) end
    elseif command == "professions" or command == "profs" then
        ns.GoldPlan.ShowPick(nil, true)
    elseif command == "rotation" or command == "numbers" then
        if rest == "off" then ns.db.settings.rotationNumbers = false; ns.Rotation.Clear(); ns.Print("Rotation numbers off. /cw rotation on brings them back.")
        elseif rest == "on" then ns.db.settings.rotationNumbers = true; ns.Rotation.Update(); ns.Rotation.ShowToggle(); ns.Print("Rotation numbers on.")
        elseif rest == "default" then ns.Rotation.SetMode("default")
        elseif rest == "auto" then ns.Rotation.SetMode("auto")
        else
            local lines = {}
            ns.Rotation.Report(function(fmt, ...) lines[#lines + 1] = string.format(fmt, ...) end)
            for _, l in ipairs(lines) do ns.Print(l) end
        end
    elseif command == "bars" then
        local sub, arg = (rest or ""):match("^(%S*)%s*(%S*)")
        local s = ns.ActionBars.Settings()
        if sub == "undo" then ns.Bars.Undo()
        elseif sub == "reset" then ns.Bars.Reset()
        elseif sub == "keys" and (arg == "one" or arg == "own") then ns.ActionBars.SetKeymap(arg)
        elseif sub == "quiet" and (arg == "on" or arg == "off") then
            s.quiet = arg == "on"; ns.ActionBars.Quiet()
            ns.Print("Quiet bars " .. arg .. ".")
        elseif sub == "cues" and (arg == "on" or arg == "off") then
            s.cues = arg == "on"
            if ns.Cues.ribbon and arg == "off" then ns.Cues.ribbon:Hide() end
            ns.Print("Cues " .. arg .. ".")
        elseif sub == "belt" and (arg == "on" or arg == "off") then
            s.belt = arg == "on"; ns.Supplies.Update()
            ns.Print("Supply belt " .. arg .. ".")
        elseif sub == "takeover" and (arg == "on" or arg == "off") then
            s.takeover = arg == "on"
            ns.Print("Coinwright's bars " .. arg .. ". Type /reload to switch.")
        elseif sub == "" then ns.Bars.Setup()
        else ns.Print("Try: /cw bars, bars undo, bars keys one|own, bars quiet on|off, bars cues on|off, bars belt on|off, bars takeover on|off") end
    elseif command == "meter" then
        ns.Meter.Toggle()
    elseif command == "camp" then
        local lines = ns.Camp.Lines()
        if #lines == 0 then ns.Print("No camp running. Camp timers show here once you build one.") end
        for _, l in ipairs(lines) do ns.Print(l) end
    elseif command == "mail" then
        if MailFrame and MailFrame:IsShown() then ns.Mail.Show() else ns.Print("Open a mailbox first. Coinwright then shows what to send your alts.") end
    elseif command == "gear" then
        if rest == "check" then ns.BiS.Check() else ns.Journal.Open("gear") end
    elseif command == "wish" or command == "wishes" or command == "wishlist" then
        ns.Print("The wish lists are gone (1.10.0): your route is quests and leveling only.")
    elseif command == "armory" then
        ns.Journal.Open("armory")
    elseif command == "new" or command == "whatsnew" then
        ns.WhatsNew.Show()
    elseif command == "errors" or command == "error" or command == "bugs" then
        if rest == "clear" then ns.ErrorReport.Clear() else ns.ErrorReport.Show() end
    elseif command == "version" then
        ns.Print(ns.UpdateReminder.Describe())
    elseif command == "plan" then
        ns.ErrorReport.ShowText("Coinwright's plan: press Ctrl+C to copy, then paste it to your helper", ns.Guide.Dump())
    elseif command == "guide" then
        ns.Guide.Toggle()
    elseif command == "replan" then
        ns.Guide.Reset()
    elseif command == "skip" then
        ns.Guide.Skip()
    elseif command == "stop" then
        if ns.Guide.IsRunning() then ns.Guide.Stop(true) end
        ns.Navigator.Stop(true)
    elseif command == "goals" then
        ns.Journal.Open("goals")
    elseif command == "goal" then
        local gold, name = rest:match("^(%d+)%s*[gG]?%s+(.+)$")
        if not gold then name, gold = rest:match("^(.-)%s+(%d+)%s*[gG]?$") end
        local goal = gold and ns.Goals.Add(name, gold)
        if goal then
            ns.Print(string.format("New goal: %s for %s.", goal.name, ns.FormatMoney(goal.cost)))
        else
            ns.Print("Usage: /coinwright goal 120 Robes of Arcana")
        end
    elseif command == "scan" and ns.Scanner.ahOpen then
        ns.Scanner.Start()
    elseif command == "scan" or command == "refresh" then
        local rec = ns.Character.Scan()
        if rec then
            ns.Print(string.format("Read %s: level %d %s, %d profession(s).",
                rec.name or "?", rec.level or 0, rec.faction or "", #(rec.professions or {})))
        end
    elseif command == "tooltip" or command == "tooltips" then
        ns.db.settings.tooltip = not ns.db.settings.tooltip
        ns.Print(ns.db.settings.tooltip and "Tooltip prices on." or "Tooltip prices off.")
    elseif command == "minimap" then
        local shown = ns.MinimapButton.Toggle()
        ns.Print(shown and "Minimap button shown." or "Minimap button hidden. Type /coinwright minimap to bring it back.")
    elseif command == "reset" then
        ns.Journal.ResetPosition()
        ns.Print("Journal moved back to the centre.")
    elseif command == "price" then
        local itemID = tonumber(rest:match("item:(%d+)") or rest)
        if not itemID and rest ~= "" then
            local GetInstant = (C_Item and C_Item.GetItemInfoInstant) or _G.GetItemInfoInstant
            itemID = GetInstant and GetInstant(rest)
        end
        if not itemID then
            ns.Print("Usage: /coinwright price [shift-click an item]")
            return
        end
        local market, lowest, qty, stamp = ns.Prices.GetAuction(itemID)
        local sold, expired = ns.Prices.GetSales(itemID)
        local price, floor, cost = ns.Selling.SuggestedPrice(itemID)
        local a = ns.Advisor.ClassifyItem(itemID)
        local M = function(v) return v and ns.FormatMoney(math.floor(v)) or "none" end
        ns.Print(ns.Items.GetName(itemID) .. " (" .. itemID .. ")")
        print(string.format("   market %s, lowest %s, %s listed, seen %d times, %s",
            M(market), M(lowest), tostring(qty or 0), ns.Prices.TimesSeen(itemID), ns.Advisor.Age(stamp)))
        print(string.format("   vendor pays %s, vendor sells %s, craft cost %s",
            M(ns.Items.GetVendorSellPrice(itemID)), M(ns.Prices.GetVendorBuy(itemID)), M(cost)))
        print(string.format("   you keep %s, floor %s, suggested %s, your sales %d sold / %d expired",
            M(a.raw), M(floor), M(price), sold, expired))
        print("   advice: " .. ns.Rules.Badge(a.label) .. "  " .. (a.reason or ""))
    elseif command == "forget" then
        local key = FindCharacterKey(rest)
        if not key then
            ns.Print("No character called '" .. (rest or "") .. "' in the Roster.")
        elseif key == ns.currentKey then
            ns.Print("You cannot forget the character you are playing.")
        else
            ns.Character.Forget(key)
            ns.Print("Forgot " .. key .. ".")
        end
    else
        ns.Print("Commands:")
        for _, line in ipairs(HELP) do print("   " .. line) end
    end
end

SLASH_COINWRIGHT1 = "/coinwright"
SLASH_COINWRIGHT2 = "/cw"
SlashCmdList.COINWRIGHT = Handle
