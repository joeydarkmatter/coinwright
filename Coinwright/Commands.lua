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
    "/coinwright scan  -  (at the Auction House) scan all prices",
    "/coinwright tooltip  -  turn the tooltip prices on or off",
    "/coinwright minimap  -  hide or show the minimap button",
    "/coinwright reset  -  move the journal back to the middle of the screen",
    "/coinwright forget Name  -  remove a character from the Roster",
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
