--[[
  Coinwright - Modules
  Coinwright is a hub. Each module is one bookmark tab in the journal,
  owns one or more pages, and can hand the Hearth "next step" ideas.
  Modules you switch off in Settings lose their tab and their ideas.

    ns.Modules.Register({
        id = "mentor", title = "Mentor", plain = "Talents and training", order = 30,
        tooltip = "What to train, and which talents to pick.",
        NextSteps = function(rec) return { { score = 80, text = "...", why = "...", place = {...} } } end,
    })

  Pages join a module with `module = "<id>"` in their RegisterPage table.
  1.9.0 (Joey, 2026-12-21): six tabs: Today, Route, Bars, Professions,
  Alts, Settings. The Ledger's pages (Market, Goals) sit under
  Professions and the Armory's (Gear) under Today; those modules keep
  their switches and ideas.
]]

local _, ns = ...

local Modules = { list = {}, byId = {} }
ns.Modules = Modules

function Modules.Register(def)
    if Modules.byId[def.id] then return Modules.byId[def.id] end
    def.order = def.order or 99
    Modules.byId[def.id] = def
    table.insert(Modules.list, def)
    table.sort(Modules.list, function(a, b) return a.order < b.order end)
    return def
end

function Modules.Get(id) return Modules.byId[id] end

local function Saved()
    return ns.db and ns.db.settings.modules
end

-- Core modules (Hearth, Settings) can't be switched off; planned ones are
-- listed in Settings but have nothing to show yet.
function Modules.IsEnabled(id)
    local def = Modules.byId[id]
    if not def or def.planned then return false end
    if def.core then return true end
    local saved = Saved()
    if saved and saved[id] ~= nil then return saved[id] and true or false end
    return def.default ~= false
end

function Modules.SetEnabled(id, on)
    local def = Modules.byId[id]
    if not def or def.core or def.planned then return end
    local saved = Saved()
    if saved then saved[id] = on and true or false end
    ns.Fire("MODULES_CHANGED", id, on)
end

-- Every registered module (enabled or not), in tab order.
function Modules.All() return Modules.list end

---------------------------------------------------------------------------
-- The hub's modules. Their pages and next-step ideas live in their own
-- files; this is the one list that says what the hub is made of.
---------------------------------------------------------------------------
Modules.Register({ id = "hearth", title = "Today", plain = "Your session, next step and gear", order = 10, core = true,
    tooltip = "Your one next step, a short list for today and your road to level 60." })
Modules.Register({ id = "wayfinder", title = "Route", plain = "Leveling and travel", order = 20,
    tooltip = "Your leveling route (quests, dungeons, errands), your profile, the travel arrow and dungeons." })
Modules.Register({ id = "mentor", title = "Bars", plain = "Action bars and training", order = 30,
    tooltip = "What your class trainer has for you, what it costs, and which talents to pick." })
Modules.Register({ id = "workshop", title = "Professions", plain = "Skills, crafts and gold", order = 40,
    tooltip = "Your professions, skill and when to train next." })
Modules.Register({ id = "ledger", title = "Ledger", plain = "Gold and goals", order = 50, hidden = true, -- its pages now live under Professions
    tooltip = "Auction House advice, craft or sell, and your gold goals." })
Modules.Register({ id = "roster", title = "Alts", plain = "Your characters", order = 60,
    tooltip = "Every character you've logged in with." })
Modules.Register({ id = "armory", title = "Armory", plain = "Gear for your spec", order = 25, hidden = true, -- its pages now live under Today
    tooltip = "Upgrade scores for your spec, wanted items the Auction House has, and who can craft them." })
Modules.Register({ id = "warcouncil", title = "War Council", plain = "Dungeons and raids", order = 71, planned = true, hidden = true })
Modules.Register({ id = "battlefield", title = "Battlefield", plain = "PvP", order = 72, planned = true, hidden = true })
Modules.Register({ id = "standing", title = "Standing", plain = "Reputation and Legacy", order = 73, planned = true, hidden = true })
Modules.Register({ id = "settings", title = "Settings", plain = "Options and modules", order = 90, core = true,
    tooltip = "Switch modules on or off, and adjust every rule." })
