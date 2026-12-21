--[[
  Coinwright - Update reminders
  Addons can't go online, so Coinwright can't see a new version for
  itself. What it CAN see is the game changing under it, which is what
  breaks addons. So at login it checks:
    1. The game was patched since your last login (e.g. 1.60.1 -> 1.60.2):
       Coinwright reminds you to check for a new Coinwright zip.
    2. The game says Coinwright was made for an older game version.
    3. This copy of Coinwright is over a month old: a gentle monthly nudge.
    4. Coinwright itself was updated: he says so, so you know it worked.
  Turn it off in Settings.
]]

local _, ns = ...

local Update = {}
ns.UpdateReminder = Update

local MONTH = 30 * 24 * 3600

local function Meta(field)
    local get = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    return get and get(ns.ADDON_NAME or "Coinwright", field)
end

-- "2026-12-20" -> a time() number
local function ParseDate(text)
    local y, m, d = tostring(text or ""):match("^(%d+)-(%d+)-(%d+)$")
    if not y then return nil end
    return time({ year = tonumber(y), month = tonumber(m), day = tonumber(d), hour = 12 })
end

function Update.GameInfo()
    if not GetBuildInfo then return nil end
    local version, build, _, toc = GetBuildInfo()
    return version, build, tonumber(toc)
end

-- What should be said at login (a list of reasons), and remembers what it saw.
function Update.Check()
    local db = ns.db
    if not db then return {} end
    db.update = db.update or {}
    local u = db.update
    local reasons = {}
    local version, build, toc = Update.GameInfo()
    local gameID = version and (version .. " (" .. tostring(build) .. ")")
    if gameID and u.game and u.game ~= gameID then
        reasons[#reasons + 1] = string.format("The game has been patched since you last played (%s, now %s).", u.game, gameID)
    end
    local mine = tonumber((Meta("Interface") or Meta("X-Interface")))
    if toc and mine and toc > mine and u.warnedToc ~= toc then
        reasons[#reasons + 1] = string.format("The game now expects addons for version %d, and this Coinwright was made for %d.", toc, mine)
        u.warnedToc = toc
    end
    local made = ParseDate(Meta("X-Date"))
    local now = time()
    if #reasons == 0 and made and now - made > MONTH and now - (u.lastNudge or 0) > MONTH then
        reasons[#reasons + 1] = string.format("This copy of Coinwright is %d days old.", math.floor((now - made) / 86400))
    end
    if #reasons > 0 then u.lastNudge = now end
    if u.addon and u.addon ~= ns.version then
        Update.updatedFrom = u.addon
    end
    u.game, u.addon = gameID or u.game, ns.version
    return reasons
end

function Update.Show(reasons)
    ns.Popup.Show({
        title = "Time to Check for an Update",
        text = table.concat(reasons, " ") .. "\n\nPatches can break addons. Ask for the newest Coinwright zip"
            .. " and swap it into your AddOns folder. You're on version " .. tostring(ns.version) .. ".",
        dwarf = "updateRemind",
        accept = "Will do", cancel = "Not now",
    })
end

ns.On("PLAYER_READY", function()
    if Update.done then return end
    Update.done = true
    local reasons = Update.Check()
    if Update.updatedFrom then
        ns.Print(string.format("Updated from %s to %s. Everything you had is still here.", Update.updatedFrom, tostring(ns.version)))
    end
    if #reasons > 0 and ns.db.settings.updateReminders ~= false then
        C_Timer.After(8, function() ns.Try("update reminder", Update.Show, reasons) end)
    end
end)

function Update.Describe()
    local version, build, toc = Update.GameInfo()
    return string.format("Coinwright %s (made %s, for game interface %s). Game %s, build %s, interface %s.",
        tostring(ns.version), tostring(Meta("X-Date") or "?"), tostring((Meta("Interface") or Meta("X-Interface")) or "?"),
        tostring(version), tostring(build), tostring(toc))
end
