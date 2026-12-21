--[[
  Coinwright - The action bars (Joey, 2026-12-21: full takeover)
  Clean and modern, every frame in your class colour. Replaces the game's
  bars (they come back with /cw bars takeover off and a /reload).

    core cluster   four big buttons under your character: keys 1-4, with
                   the priority gems (gold, purple, blue, green)
    resource bar   rage, energy or mana above them, painted by the game;
                   combo point pips for rogues and druids
    job bar        twelve buttons at the bottom, one job per key (Data/Jobs.lua)
    side bars      buffs (bottom-left row), consumables (bottom-right row)
                   and the two right-hand bars, only where they hold something
    proc ring      a pulsing class-colour ring when the game lights a spell up
    quiet mode     out of combat the bars fade; mouse over them or fight
                   and they come back

  "Paint, don't read": the buttons are the game's own action button
  template, so the game draws icons, cooldowns, range and charges itself,
  also with Forever's hidden combat numbers. Coinwright never presses a
  button for you, and the bars never change in a fight.
]]

local _, ns = ...

local AB = { buttons = {}, bySlot = {} }
ns.ActionBars = AB

local MEDIA = "Interface\\AddOns\\Coinwright\\Media\\"
local CORE_SIZE, JOB_SIZE, SIDE_SIZE, GAP = 58, 44, 34, 5

local function Safe(fn, ...)
    if type(fn) ~= "function" then return nil end
    local r = { pcall(fn, ...) }
    if not r[1] then return nil end
    return unpack(r, 2, table.maxn(r))
end
local function InCombat() return InCombatLockdown and InCombatLockdown() end
local function Secret(v) return issecretvalue and issecretvalue(v) end

function AB.Settings()
    local s = ns.db and ns.db.settings
    if not s then return {} end
    s.bars = s.bars or {}
    local b = s.bars
    if b.takeover == nil then b.takeover = true end
    if b.quiet == nil then b.quiet = true end
    return b
end

function AB.On() return AB.Settings().takeover ~= false end

-- One keymap ("one"), the keys you had ("own"), or not asked yet (nil).
function AB.Keymap() return AB.Settings().keymap end

function AB.ClassColor() return ns.Portrait.ClassColor() end

---------------------------------------------------------------------------
-- Which button shows a slot (for the gems, the glow and the proc ring)
---------------------------------------------------------------------------
-- index 1-12 of the paged main bar for a slot you see now, or nil
local function MainIndex(slot)
    for i, s in ipairs(ns.Bars.MainSlots()) do if s == slot then return i end end
end

function AB.ButtonFor(slot)
    if not AB.built then return nil end
    local i = MainIndex(slot)
    if i then
        if i <= 4 then return AB.core[i], "core", i end
        return AB.job[i], "job bar", i
    end
    if slot >= 61 and slot <= 72 then return AB.left[slot - 60], "buff bar", slot - 60 end
    if slot >= 49 and slot <= 60 then return AB.right[slot - 48], "supply bar", slot - 48 end
    if slot >= 25 and slot <= 48 then return AB.side[slot - 24], "side bar", slot - 24 end
end

-- The key a main-bar index is on.
function AB.KeyFor(i)
    if AB.Keymap() == "one" then return ns.JobData.KEYS[i] end
    local key = GetBindingKey and Safe(GetBindingKey, "ACTIONBUTTON" .. i)
    return key or tostring(i)
end

local function ShortKey(key)
    if not key then return "" end
    key = key:gsub("SHIFT%-", "s"):gsub("CTRL%-", "c"):gsub("ALT%-", "a"):gsub("NUMPAD", "n")
    key = key:gsub("BUTTON", "M"):gsub("MOUSEWHEELUP", "wU"):gsub("MOUSEWHEELDOWN", "wD")
    return key
end
AB.ShortKey = ShortKey

---------------------------------------------------------------------------
-- The skin
---------------------------------------------------------------------------
local function Edge(b, size)
    local edges = {}
    for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
        local t = b:CreateTexture(nil, "OVERLAY", nil, 6)
        t:SetColorTexture(1, 1, 1, 1)
        if side == "TOP" or side == "BOTTOM" then
            t:SetPoint(side .. "LEFT", b, side .. "LEFT", 0, 0)
            t:SetPoint(side .. "RIGHT", b, side .. "RIGHT", 0, 0)
            t:SetHeight(size)
        else
            t:SetPoint("TOP" .. side, b, "TOP" .. side, 0, 0)
            t:SetPoint("BOTTOM" .. side, b, "BOTTOM" .. side, 0, 0)
            t:SetWidth(size)
        end
        edges[#edges + 1] = t
    end
    return edges
end

local function PaintEdges(edges, r, g, b, a)
    for _, t in ipairs(edges) do t:SetVertexColor(r, g, b, a or 1) end
end

local function Skin(b, size, big)
    b:SetSize(size, size)
    local normal = b.GetNormalTexture and b:GetNormalTexture()
    if normal then normal:SetAlpha(0) end
    for _, k in ipairs({ "NormalTexture", "Border", "SlotArt", "SlotBackground", "IconMask", "FloatingBG" }) do
        local t = b[k]
        if type(t) == "table" and t.SetAlpha then t:SetAlpha(0) end
        if k == "IconMask" and type(t) == "table" and type(b.icon) == "table" and b.icon and b.icon.RemoveMaskTexture then Safe(b.icon.RemoveMaskTexture, b.icon, t) end
    end
    if type(b.icon) == "table" then
        b.icon:ClearAllPoints()
        b.icon:SetPoint("TOPLEFT", 2, -2)
        b.icon:SetPoint("BOTTOMRIGHT", -2, 2)
        b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end
    if type(b.HotKey) == "table" then b.HotKey:SetAlpha(0) end
    if type(b.Name) == "table" then b.Name:SetAlpha(0) end -- macro names: the icon says enough
    local back = b:CreateTexture(nil, "BACKGROUND", nil, -7)
    back:SetAllPoints()
    back:SetColorTexture(0.05, 0.07, 0.09, 0.92)
    b.cwBack = back
    b.cwEdges = Edge(b, big and 3 or 2)
    -- the key, big and white, bottom-left
    local key = b:CreateFontString(nil, "OVERLAY")
    ns.Theme.SetFont(key, "bold", big and 18 or 14, "OUTLINE")
    key:SetPoint("BOTTOMLEFT", 3, 2)
    key:SetTextColor(1, 1, 1)
    b.cwKey = key
    -- the proc ring
    local ring = CreateFrame("Frame", nil, b)
    ring:SetPoint("TOPLEFT", -5, 5)
    ring:SetPoint("BOTTOMRIGHT", 5, -5)
    ring:SetFrameLevel((b:GetFrameLevel() or 1) + 6)
    ring.edges = Edge(ring, 3)
    ring.glow = ring:CreateTexture(nil, "BACKGROUND")
    ring.glow:SetPoint("TOPLEFT", -6, 6)
    ring.glow:SetPoint("BOTTOMRIGHT", 6, -6)
    ring.glow:SetTexture(MEDIA .. "Glow")
    ring.glow:SetBlendMode("ADD")
    ring:Hide()
    ring:SetScript("OnUpdate", function(self)
        local a = 0.55 + 0.45 * math.abs(math.sin(GetTime() * 4))
        if self.still then a = 1 end
        PaintEdges(self.edges, self.r or 1, self.g or 1, self.b or 1, a)
        self.glow:SetVertexColor(self.r or 1, self.g or 1, self.b or 1, a * 0.8)
    end)
    b.cwRing = ring
    b.cwSkin = true
    b.cwBig = big
    return b
end
AB.Skin = Skin

function AB.Paint()
    local r, g, b = AB.ClassColor()
    for _, btn in ipairs(AB.buttons) do PaintEdges(btn.cwEdges, r, g, b, 1) end
    if AB.power then AB.power:SetStatusBarColor(r, g, b) end
    if AB.pips then for _, p in ipairs(AB.pips) do p.on:SetVertexColor(r, g, b) end end
    if AB.labels then for _, l in ipairs(AB.labels) do l:SetTextColor(r, g, b) end end
end

---------------------------------------------------------------------------
-- Building
---------------------------------------------------------------------------
local PAGE_DRIVER = "[overridebar] 14; [possessbar] 12; [bonusbar:5] 11; [bonusbar:1] 7; [bonusbar:2] 8; [bonusbar:3] 9; [bonusbar:4] 10; [bar:2] 2; [bar:3] 3; [bar:4] 4; [bar:5] 5; [bar:6] 6; 1"
AB.PAGE_DRIVER = PAGE_DRIVER

local function NewButton(name, parent)
    local ok, b = pcall(CreateFrame, "CheckButton", name, parent, "ActionBarButtonTemplate")
    if not ok or not b then
        b = CreateFrame("CheckButton", name, parent, "ActionButtonTemplate, SecureActionButtonTemplate")
        if b.RegisterForClicks then b:RegisterForClicks("AnyUp") end
    end
    b:SetAttribute("type", "action")
    b:SetAttribute("checkselfcast", true)
    b:SetAttribute("checkfocuscast", true)
    if b.SetID then b:SetID(0) end -- the action comes from the "action" attribute
    return b
end

-- A button that always shows one slot.
local function FixedButton(name, parent, slot, size)
    local b = NewButton(name, parent)
    b:SetAttribute("action", slot)
    b.cwSlot = slot
    Skin(b, size, false)
    AB.buttons[#AB.buttons + 1] = b
    return b
end

-- A main-bar button: follows the page (stance, form, stealth, bar paging).
local function PagedButton(name, parent, index, size, big)
    local b = NewButton(name, parent)
    b:SetAttribute("index", index)
    b:SetAttribute("action", index)
    b:SetAttribute("_childupdate-page", [[
        local page = tonumber(message) or 1
        self:SetAttribute("action", (page - 1) * 12 + self:GetAttribute("index"))
    ]])
    b.cwIndex = index
    Skin(b, size, big)
    AB.buttons[#AB.buttons + 1] = b
    return b
end

local function Row(list, parent, size, perRow, anchor)
    for i, b in ipairs(list) do
        b:ClearAllPoints()
        local col = (i - 1) % perRow
        local row = math.floor((i - 1) / perRow)
        b:SetPoint("TOPLEFT", parent, "TOPLEFT", col * (size + GAP), -row * (size + GAP))
    end
    local rows = math.ceil(#list / perRow)
    parent:SetSize(perRow * size + (perRow - 1) * GAP, rows * size + (rows - 1) * GAP)
end

-- The game's bars go into a hidden frame (out of combat only).
local BLIZZARD = { "MainActionBar", "MainMenuBar", "MultiBarBottomLeft", "MultiBarBottomRight", "MultiBarRight", "MultiBarLeft",
    "MultiBar5", "MultiBar6", "MultiBar7" }
function AB.HideBlizzard()
    if InCombat() then return false end
    AB.attic = AB.attic or CreateFrame("Frame", "CoinwrightBarsAttic", UIParent)
    AB.attic:Hide()
    AB.hidden = {}
    for _, name in ipairs(BLIZZARD) do
        local f = _G[name]
        if f and f.SetParent and not AB.hidden[name] then
            if Safe(f.SetParent, f, AB.attic) ~= false then AB.hidden[#AB.hidden + 1] = name end
        end
    end
    return true
end

function AB.Build()
    if AB.built or not AB.On() then return AB.built end
    if InCombat() then AB.pending = true return false end
    local root = CreateFrame("Frame", "CoinwrightBars", UIParent, "SecureHandlerStateTemplate")
    root:SetAllPoints(UIParent)
    root:SetFrameStrata("MEDIUM")
    AB.root = root
    if RegisterStateDriver then
        RegisterStateDriver(root, "visibility", "[petbattle][vehicleui][overridebar][possessbar] hide; show")
    end
    -- the paged main bar: a header passes the page to its buttons
    local header = CreateFrame("Frame", "CoinwrightBarsMain", root, "SecureHandlerStateTemplate")
    header:SetAllPoints(root)
    header:SetAttribute("_onstate-page", [[
        self:SetAttribute("page", newstate)
        control:ChildUpdate("page", newstate)
    ]])
    AB.header = header

    -- core cluster: keys 1-4, big, under your character
    local core = CreateFrame("Frame", "CoinwrightBarsCore", header)
    AB.coreFrame, AB.core = core, {}
    for i = 1, 4 do AB.core[i] = PagedButton("CoinwrightCore" .. i, header, i, CORE_SIZE, true) end
    for i, b in ipairs(AB.core) do b:ClearAllPoints(); b:SetPoint("TOPLEFT", core, "TOPLEFT", (i - 1) * (CORE_SIZE + 10), 0) end
    core:SetSize(4 * CORE_SIZE + 3 * 10, CORE_SIZE)
    core:SetPoint("CENTER", UIParent, "CENTER", 0, -190)

    -- the job bar: all twelve, at the bottom
    local jobs = CreateFrame("Frame", "CoinwrightBarsJobs", header)
    AB.jobFrame, AB.job = jobs, {}
    for i = 1, 12 do AB.job[i] = PagedButton("CoinwrightJob" .. i, header, i, JOB_SIZE, false) end
    Row(AB.job, jobs, JOB_SIZE, 12)
    jobs:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 22)
    -- job names above the job bar, out of combat only
    AB.labels = {}
    for i, b in ipairs(AB.job) do
        local l = jobs:CreateFontString(nil, "OVERLAY")
        ns.Theme.SetFont(l, "bold", 12, "OUTLINE")
        l:SetPoint("BOTTOM", b, "TOP", 0, 3)
        AB.labels[i] = l
    end

    -- buffs (61-72) left of the job bar, supplies (49-60) right of it, two rows of six
    local left = CreateFrame("Frame", "CoinwrightBarsBuffs", root)
    AB.leftFrame, AB.left = left, {}
    for i = 1, 12 do AB.left[i] = FixedButton("CoinwrightBuff" .. i, left, 60 + i, SIDE_SIZE) end
    Row(AB.left, left, SIDE_SIZE, 6)
    left:SetPoint("BOTTOMRIGHT", jobs, "BOTTOMLEFT", -18, 0)
    local right = CreateFrame("Frame", "CoinwrightBarsSupplies", root)
    AB.rightFrame, AB.right = right, {}
    for i = 1, 12 do AB.right[i] = FixedButton("CoinwrightSupply" .. i, right, 48 + i, SIDE_SIZE) end
    Row(AB.right, right, SIDE_SIZE, 6)
    right:SetPoint("BOTTOMLEFT", jobs, "BOTTOMRIGHT", 18, 0)
    -- the two right-hand bars (25-48), two columns at the right edge
    local side = CreateFrame("Frame", "CoinwrightBarsSide", root)
    AB.sideFrame, AB.side = side, {}
    for i = 1, 24 do AB.side[i] = FixedButton("CoinwrightSide" .. i, side, 24 + i, SIDE_SIZE) end
    for i, b in ipairs(AB.side) do
        b:ClearAllPoints()
        local col = i <= 12 and 1 or 0
        b:SetPoint("TOPLEFT", side, "TOPLEFT", col * (SIDE_SIZE + GAP), -((i - 1) % 12) * (SIDE_SIZE + GAP))
    end
    side:SetSize(2 * SIDE_SIZE + GAP, 12 * SIDE_SIZE + 11 * GAP)
    side:SetPoint("RIGHT", UIParent, "RIGHT", -8, 0)

    -- the resource bar and combo pips, above the core cluster
    local power = CreateFrame("StatusBar", "CoinwrightBarsPower", root)
    power:SetSize(core:GetWidth(), 12)
    power:SetPoint("BOTTOM", core, "TOP", 0, 14)
    power:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    local pback = power:CreateTexture(nil, "BACKGROUND")
    pback:SetAllPoints()
    pback:SetColorTexture(0.07, 0.09, 0.12, 0.9)
    power.text = power:CreateFontString(nil, "OVERLAY")
    ns.Theme.SetFont(power.text, "bold", 12, "OUTLINE")
    power.text:SetPoint("BOTTOMLEFT", power, "TOPLEFT", 0, 2)
    AB.power = power
    AB.pips = {}
    for i = 1, 5 do
        local p = CreateFrame("Frame", nil, root)
        p:SetSize(16, 16)
        p:SetPoint("BOTTOM", power, "TOP", (i - 3) * 22, 4)
        p.back = p:CreateTexture(nil, "BACKGROUND")
        p.back:SetAllPoints()
        p.back:SetColorTexture(0.1, 0.12, 0.16, 0.95)
        p.on = p:CreateTexture(nil, "ARTWORK")
        p.on:SetPoint("TOPLEFT", 2, -2)
        p.on:SetPoint("BOTTOMRIGHT", -2, 2)
        p.on:SetTexture("Interface\\Buttons\\WHITE8X8")
        p:Hide()
        AB.pips[i] = p
    end

    if RegisterStateDriver then RegisterStateDriver(header, "page", PAGE_DRIVER) end
    AB.HideBlizzard()
    AB.built = true
    AB.Paint()
    AB.Keys()
    AB.Refresh()
    ns.Fire("BARS_BUILT")
    return true
end

---------------------------------------------------------------------------
-- Keys: your bindings point at Coinwright's buttons (out of combat only)
---------------------------------------------------------------------------
local OWN = { { "ACTIONBUTTON", "main" }, { "MULTIACTIONBAR1BUTTON", "left" }, { "MULTIACTIONBAR2BUTTON", "right" },
    { "MULTIACTIONBAR3BUTTON", "side", 0 }, { "MULTIACTIONBAR4BUTTON", "side", 12 } }

local function MainButton(i) return i <= 4 and AB.core[i] or AB.job[i] end

function AB.Keys()
    if not AB.built then return false end
    if InCombat() then AB.keysPending = true return false end
    if ClearOverrideBindings then ClearOverrideBindings(AB.root) end
    if not SetOverrideBindingClick then return false end
    local one = AB.Keymap() == "one"
    for _, def in ipairs(OWN) do
        for i = 1, 12 do
            local b
            if def[2] == "main" then b = MainButton(i)
            elseif def[2] == "left" then b = AB.left[i]
            elseif def[2] == "right" then b = AB.right[i]
            else b = AB.side[(def[3] or 0) + i] end
            if b and not (one and def[2] == "main") then
                for _, key in ipairs({ Safe(GetBindingKey, def[1] .. i) }) do
                    if key then SetOverrideBindingClick(AB.root, false, key, b:GetName(), "LeftButton") end
                end
            end
        end
    end
    if one then
        for i, key in ipairs(ns.JobData.KEYS) do
            SetOverrideBindingClick(AB.root, true, key, MainButton(i):GetName(), "LeftButton")
        end
    end
    AB.Refresh()
    return true
end

-- Asks once which keys to use.
function AB.AskKeymap()
    if AB.Keymap() or AB.asked or not AB.built then return end
    AB.asked = true
    ns.Popup.Show({
        title = "New action bars",
        text = "Coinwright's bars are on. Every character can use the same keys for the same jobs:\n\n"
            .. "1-4 your top four, 5 opener, Q area, E big hit, R interrupt, F escape, C defend, T bandage, G eat or drink.\n\n"
            .. "This takes Q, E, R, F, C, T and G away from what they do now (Q and E strafe, C opens your character). "
            .. "Or keep your own keys on the new bars.",
        accept = "Use the same keys", onAccept = function() AB.SetKeymap("one") end,
        cancel = "Keep my keys", onCancel = function() AB.SetKeymap("own") end,
    })
end

function AB.SetKeymap(mode)
    AB.Settings().keymap = mode
    AB.Keys()
    if ns.Bars and ns.Bars.Setup then ns.Bars.Setup(true) end
    if mode == "one" then ns.Dwarf.Print("barsOn", true) else ns.Print("Your own keys work on Coinwright's bars. /cw bars keys one switches to the same keys on every character.") end
end

---------------------------------------------------------------------------
-- Keeping it fresh (out of combat for anything secure)
---------------------------------------------------------------------------
function AB.Refresh()
    if not AB.built then return end
    local combat = InCombat()
    local one = AB.Keymap() == "one"
    for i = 1, 12 do
        local key = ShortKey(AB.KeyFor(i))
        AB.job[i].cwKey:SetText(key)
        if i <= 4 then AB.core[i].cwKey:SetText(key) end
        local label = one and ns.JobData.LABELS[ns.JobData.ORDER[i]] or ""
        AB.labels[i]:SetText(label)
        AB.labels[i]:SetShown(not combat and label ~= "")
    end
    for i, b in ipairs(AB.left) do b.cwKey:SetText(ShortKey(Safe(GetBindingKey, "MULTIACTIONBAR1BUTTON" .. i))) end
    for i, b in ipairs(AB.right) do b.cwKey:SetText(ShortKey(Safe(GetBindingKey, "MULTIACTIONBAR2BUTTON" .. i))) end
    for i, b in ipairs(AB.side) do
        local cmd = i <= 12 and ("MULTIACTIONBAR3BUTTON" .. i) or ("MULTIACTIONBAR4BUTTON" .. (i - 12))
        b.cwKey:SetText(ShortKey(Safe(GetBindingKey, cmd)))
    end
    AB.Quiet()
end

-- Quiet mode: faded out of combat, back on mouse-over or in a fight.
function AB.Quiet()
    if not AB.built then return end
    local s = AB.Settings()
    local loud = InCombat() or not s.quiet or AB.hover or (GetCursorInfo and GetCursorInfo() ~= nil)
    local a = loud and 1 or 0.4
    for _, f in ipairs({ AB.jobFrame, AB.leftFrame, AB.rightFrame, AB.sideFrame }) do f:SetAlpha(a) end
    for _, list in ipairs({ AB.job, AB.left, AB.right, AB.side }) do for _, b in ipairs(list) do b:SetAlpha(a) end end
    for _, l in ipairs(AB.labels) do l:SetShown(not InCombat() and (l:GetText() or "") ~= "") end
end

-- Hovering any bar wakes them all.
function AB.WatchHover()
    if not AB.built or AB.hoverWatch then return end
    local w = CreateFrame("Frame", nil, UIParent)
    w.t = 0
    w:SetScript("OnUpdate", function(self, elapsed)
        self.t = self.t + (elapsed or 0.2)
        if self.t < 0.2 then return end
        self.t = 0
        local over = false
        for _, f in ipairs({ AB.jobFrame, AB.leftFrame, AB.rightFrame, AB.sideFrame }) do
            if f.IsMouseOver and f:IsMouseOver(8, -8, -8, 8) then over = true break end
        end
        if over ~= AB.hover then AB.hover = over; AB.Quiet() end
    end)
    AB.hoverWatch = w
end

-- The resource bar and pips: values go straight to the widgets (they
-- accept Forever's hidden combat numbers), never read by Coinwright.
function AB.UpdatePower()
    if not AB.built then return end
    local p = AB.power
    local max = Safe(UnitPowerMax, "player")
    local cur = Safe(UnitPower, "player")
    if max ~= nil then Safe(p.SetMinMaxValues, p, 0, max) end
    if cur ~= nil then Safe(p.SetValue, p, cur) end
    local _, token = Safe(UnitPowerType, "player")
    if token and not Secret(token) then
        local names = { RAGE = "Rage", ENERGY = "Energy", MANA = "Mana", FOCUS = "Focus" }
        p.text:SetText(names[token] or "")
    end
    -- combo points can be read
    local _, class = UnitClass("player")
    local combo = ns.JobData.combo[class or ""]
    local cp = combo and Safe(UnitPower, "player", (Enum and Enum.PowerType and Enum.PowerType.ComboPoints) or 4)
    local show = combo and cp ~= nil and not Secret(cp)
    for i, pip in ipairs(AB.pips) do
        pip:SetShown(show and true or false)
        if show then pip.on:SetAlpha(cp >= i and 1 or 0) end
    end
    AB.combo = show and cp or nil
end

---------------------------------------------------------------------------
-- The proc ring: the game lights a spell, Coinwright rings its buttons
---------------------------------------------------------------------------
local lit = {}
function AB.RingSpell(spellID, on)
    if not AB.built or spellID == nil or Secret(spellID) then return {} end
    local slots = Safe(C_ActionBar and C_ActionBar.FindSpellActionButtons, spellID)
    local r, g, b = AB.ClassColor()
    local rung = {}
    for _, slot in ipairs(type(slots) == "table" and slots or {}) do
        local btn = AB.ButtonFor(slot)
        if btn and btn.cwRing then
            btn.cwRing.r, btn.cwRing.g, btn.cwRing.b = r, g, b
            btn.cwRing.still = ns.db and ns.db.settings.reduceMotion or false
            btn.cwRing:SetShown(on)
            rung[#rung + 1] = btn
        end
    end
    -- the same spell on the job bar and in the core cluster: ring both
    if on then lit[spellID] = rung else lit[spellID] = nil end
    return rung
end

function AB.Lit() return lit end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local function After(d, fn) if C_Timer and C_Timer.After then C_Timer.After(d, fn) else fn() end end

ns.On("PLAYER_READY", function()
    After(1, function()
        ns.Try("action bars", function()
            if AB.Build() then AB.WatchHover(); AB.UpdatePower(); After(3, AB.AskKeymap) end
        end)
    end)
end)
ns.RegisterEvent("PLAYER_REGEN_DISABLED", function() ns.Try("action bars", AB.Quiet) end)
ns.RegisterEvent("PLAYER_REGEN_ENABLED", function()
    ns.Try("action bars", function()
        if AB.pending then AB.pending = false; AB.Build(); AB.WatchHover() end
        if AB.keysPending then AB.keysPending = false; AB.Keys() end
        AB.Refresh()
    end)
end)
ns.RegisterEvent("UPDATE_BINDINGS", function() if AB.built and not InCombat() then ns.Try("action bars", AB.Keys) end end)
for _, e in ipairs({ "UNIT_POWER_FREQUENT", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER", "UPDATE_SHAPESHIFT_FORM" }) do
    ns.RegisterEvent(e, function(_, unit) if unit == nil or unit == "player" then ns.Try("power bar", AB.UpdatePower) end end)
end
ns.RegisterEvent("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", function(_, spellID)
    ns.Try("proc ring", function() AB.RingSpell(spellID, true); ns.Fire("PROC_LIT", spellID) end)
end)
ns.RegisterEvent("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE", function(_, spellID)
    ns.Try("proc ring", function() AB.RingSpell(spellID, false); ns.Fire("PROC_OUT", spellID) end)
end)
ns.RegisterEvent("CURSOR_CHANGED", function() if AB.built then AB.Quiet() end end)

---------------------------------------------------------------------------
-- Report
---------------------------------------------------------------------------
-- Your 12 main keys in words: key, job and what's on it (the Bars tab).
function AB.KeyList()
    local J, out = ns.JobData, {}
    local slots = ns.Bars.MainSlots()
    for i = 1, 12 do
        local name
        local slot = slots[i]
        local ok, kind, id = pcall(GetActionInfo or function() end, slot)
        if ok and kind == "spell" and id then
            name = (C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)) or (GetSpellInfo and GetSpellInfo(id))
        elseif ok and kind == "item" and id then
            name = (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)) or ("item " .. id)
        elseif ok and kind == "macro" then
            name = "a macro"
        end
        out[i] = { key = AB.KeyFor(i) or tostring(i), job = J.LABELS[J.ORDER[i]] or "", name = type(name) == "string" and name or nil }
    end
    return out
end

function AB.Report(add)
    local s = AB.Settings()
    add("Takeover %s, built %s, keys %s, quiet %s", s.takeover == false and "off" or "on", tostring(AB.built or false),
        tostring(s.keymap or "not asked"), s.quiet == false and "off" or "on")
    if not AB.built then return end
    add("Game bars moved out of sight: %s", table.concat(AB.hidden or {}, ", "))
    local page = AB.header and AB.header.GetAttribute and AB.header:GetAttribute("page")
    add("Main bar page from the driver: %s (the game says slots %d-%d)", tostring(page), ns.Bars.MainSlots()[1], ns.Bars.MainSlots()[12])
    local parts = {}
    for i = 1, 12 do
        local b = MainButton(i)
        local action = b.GetAttribute and b:GetAttribute("action")
        parts[#parts + 1] = string.format("%s=%s", AB.KeyFor(i) or "?", tostring(action))
    end
    add("Keys to slots: %s", table.concat(parts, " "))
    local n = 0
    for _ in pairs(lit) do n = n + 1 end
    add("Procs lit now: %d; combo points read: %s", n, tostring(AB.combo))
end
