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
-- The skin (1.10.0): the game's own button art
---------------------------------------------------------------------------
-- The slot, the frame, the hover and the "on" glow are the game's action
-- bar textures (Interface\HUD\UIActionBar2x); the proc glow is the game's
-- gold flipbook (UI/Hud.lua). The four core buttons get their frame in
-- your class colour. States look like the game's: blue-grey with too
-- little rage (the game paints that), a red key and a red wash out of
-- range, dark with a timer while cooling down.
local function Skin(b, size, big)
    local H = ns.Hud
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
        b.icon:SetAllPoints(b)
        b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end
    if type(b.cooldown) == "table" and b.cooldown.SetAllPoints then
        b.cooldown:ClearAllPoints()
        b.cooldown:SetAllPoints(b)
        if b.cooldown.SetHideCountdownNumbers then Safe(b.cooldown.SetHideCountdownNumbers, b.cooldown, false) end
    end
    if type(b.HotKey) == "table" then b.HotKey:SetAlpha(0) end
    if type(b.Name) == "table" then b.Name:SetAlpha(0) end -- macro names: the icon says enough
    local fw = size * 96 / 78 -- the art's hole is 78 of its 96 pixels
    local slot = b:CreateTexture(nil, "BACKGROUND", nil, -7)
    slot:SetSize(fw, fw)
    slot:SetPoint("CENTER")
    H.Art(slot, "slot")
    b.cwBack = slot
    -- a soft shadow under the button
    local shadow = b:CreateTexture(nil, "BACKGROUND", nil, -8)
    shadow:SetPoint("TOPLEFT", -size * 0.12, size * 0.02)
    shadow:SetPoint("BOTTOMRIGHT", size * 0.12, -size * 0.16)
    shadow:SetTexture(MEDIA .. "Shadow")
    shadow:SetVertexColor(0, 0, 0, 0.8)
    -- red wash out of range (under the frame, over the icon)
    local range = b:CreateTexture(nil, "ARTWORK", nil, 7)
    range:SetAllPoints(b)
    range:SetColorTexture(1, 0.22, 0.2, 1)
    range:SetBlendMode("MOD")
    range:Hide()
    b.cwRange = range
    for _, get in ipairs({ { "GetHighlightTexture", "hover" }, { "GetCheckedTexture", "checked" } }) do
        local t = b[get[1]] and b[get[1]](b)
        if t then
            t:ClearAllPoints()
            t:SetSize(fw, fw)
            t:SetPoint("CENTER")
            H.Art(t, get[2])
        end
    end
    -- the frame sits on its own layer above the cooldown sweep
    local art = CreateFrame("Frame", nil, b)
    art:SetAllPoints(b)
    art:SetFrameLevel((b:GetFrameLevel() or 1) + 4)
    local frame = art:CreateTexture(nil, "ARTWORK")
    frame:SetSize(fw, fw)
    frame:SetPoint("CENTER")
    H.Art(frame, "frame")
    b.cwFrame = frame
    b.cwArt = art
    -- the key, white, top-right (red when out of range)
    local key = art:CreateFontString(nil, "OVERLAY")
    ns.Theme.SetFont(key, "bold", size * 0.25, "OUTLINE")
    key:SetPoint("TOPRIGHT", -size * 0.06, -size * 0.05)
    key:SetTextColor(0.94, 0.94, 0.94)
    b.cwKey = key
    if type(b.Count) == "table" and b.Count.SetFont then
        ns.Theme.SetFont(b.Count, "bold", size * 0.27, "OUTLINE")
        b.Count:ClearAllPoints()
        b.Count:SetPoint("BOTTOMRIGHT", -size * 0.05, size * 0.04)
    end
    -- the game's gold proc flipbook (kept under the old name for the cues)
    b.cwRing = H.ProcGlow(b, size)
    b.cwSkin = true
    b.cwBig = big
    b.cwSize = size
    return b
end
AB.Skin = Skin

-- The game would draw its own proc glow on these buttons too: keep only ours.
local function QuietGameAlert(_, btn)
    if type(btn) == "table" and btn.cwSkin and type(btn.SpellActivationAlert) == "table" and btn.SpellActivationAlert.SetAlpha then
        btn.SpellActivationAlert:SetAlpha(0)
    end
end
if hooksecurefunc and type(ActionButtonSpellAlertManager) == "table" and ActionButtonSpellAlertManager.ShowAlert then
    pcall(hooksecurefunc, ActionButtonSpellAlertManager, "ShowAlert", QuietGameAlert)
end
if hooksecurefunc and type(ActionButton_ShowOverlayGlow) == "function" then
    pcall(hooksecurefunc, "ActionButton_ShowOverlayGlow", function(btn) QuietGameAlert(nil, btn) end)
end

function AB.Paint()
    local r, g, b = AB.ClassColor()
    -- the core four: the game's frame in your class colour, lifted a little
    for _, btn in ipairs(AB.buttons) do
        if btn.cwFrame then
            if btn.cwBig then btn.cwFrame:SetVertexColor(math.min(1, r * 1.35 + 0.1), math.min(1, g * 1.35 + 0.1), math.min(1, b * 1.35 + 0.1))
            else btn.cwFrame:SetVertexColor(1, 1, 1) end
        end
    end
    if AB.labels then for _, l in pairs(AB.labels) do l:SetTextColor(0.81, 0.73, 0.59) end end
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

-- Sizes in screen pixels at 1080p (the mockup Joey said "Build" to).
local PX_CORE, PX_JOB, PX_SIDE = 64, 52, 36
local PX_CORE_GAP, PX_JOB_GAP, PX_SPLIT, PX_BOTTOM = 10, 8, 26, 50

function AB.Build()
    if AB.built or not AB.On() then return AB.built end
    if InCombat() then AB.pending = true return false end
    local PX = ns.Hud.PX
    local CORE, JOB, SIDE = PX(PX_CORE), PX(PX_JOB), PX(PX_SIDE)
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

    -- ONE row at the bottom centre: the core four (1-4, bigger, with the
    -- gems), a soft divider, then the eight jobs (5 Q E R F C T G)
    local width = 4 * CORE + 3 * PX(PX_CORE_GAP) + PX(PX_SPLIT) + 8 * JOB + 7 * PX(PX_JOB_GAP)
    local row = CreateFrame("Frame", "CoinwrightBarsRow", header)
    row:SetSize(width, CORE)
    row:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, PX(PX_BOTTOM))
    AB.rowFrame = row
    AB.main = {}
    for i = 1, 12 do
        local big = i <= 4
        local b = PagedButton(big and ("CoinwrightCore" .. i) or ("CoinwrightJob" .. i), header, i, big and CORE or JOB, big)
        b:ClearAllPoints()
        if big then
            b:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", (i - 1) * (CORE + PX(PX_CORE_GAP)), 0)
        else
            b:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 4 * CORE + 3 * PX(PX_CORE_GAP) + PX(PX_SPLIT) + (i - 5) * (JOB + PX(PX_JOB_GAP)), 0)
        end
        AB.main[i] = b
    end
    AB.core, AB.job = AB.main, AB.main -- 1-4 and 5-12 of the same row
    AB.coreFrame, AB.jobFrame = row, row
    local split = row:CreateTexture(nil, "ARTWORK")
    split:SetSize(PX(2), CORE * 0.9)
    split:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 4 * CORE + 3 * PX(PX_CORE_GAP) + PX(PX_SPLIT) / 2 - PX(1), CORE * 0.05)
    split:SetTexture("Interface\\Buttons\\WHITE8X8")
    if split.SetGradient and CreateColor then
        Safe(split.SetGradient, split, "VERTICAL", CreateColor(0.81, 0.73, 0.59, 0), CreateColor(0.81, 0.73, 0.59, 0.45))
    else
        split:SetVertexColor(0.81, 0.73, 0.59, 0.3)
    end
    -- the job names under the eight, small and warm (with the same keys on every character)
    AB.labels = {}
    for i = 5, 12 do
        local l = ns.Hud.Text(row, 11, "bold", { 0.81, 0.73, 0.59 })
        l:SetPoint("TOP", AB.main[i], "BOTTOM", 0, -PX(5))
        AB.labels[i] = l
    end

    -- everything else you keep on bars (buffs 61-72, supplies 49-60, the
    -- right-hand bars 25-48): a slim column at the right edge, only the
    -- buttons that hold something, faded until you mouse over it
    local extra = CreateFrame("Frame", "CoinwrightBarsExtra", root)
    extra:SetPoint("RIGHT", UIParent, "RIGHT", -PX(10), 0)
    extra:SetSize(SIDE, SIDE)
    AB.extraFrame = extra
    AB.left, AB.right, AB.side = {}, {}, {}
    for i = 1, 12 do AB.left[i] = FixedButton("CoinwrightBuff" .. i, extra, 60 + i, SIDE) end
    for i = 1, 12 do AB.right[i] = FixedButton("CoinwrightSupply" .. i, extra, 48 + i, SIDE) end
    for i = 1, 24 do AB.side[i] = FixedButton("CoinwrightSide" .. i, extra, 24 + i, SIDE) end
    AB.leftFrame, AB.rightFrame, AB.sideFrame = extra, extra, extra

    -- your rage, energy or mana: the game's colour for it in the cooldown
    -- manager's silver frame, above the core four
    local coreW = 4 * CORE + 3 * PX(PX_CORE_GAP)
    local power = ns.Hud.Bar(root, coreW, PX(18))
    power:SetPoint("BOTTOMLEFT", row, "TOPLEFT", 0, PX(12))
    power.text = ns.Hud.Text(power, 13, "bold", { 1, 0.47, 0.39 })
    power.text:SetPoint("LEFT", power, "RIGHT", PX(10), 0)
    AB.power = power.bar
    AB.powerFrame = power
    AB.power.text = power.text
    -- combo points (rogues, druids): five small gold gems over the bar
    AB.pips = {}
    for i = 1, 5 do
        local p = CreateFrame("Frame", nil, root)
        p:SetSize(PX(18), PX(18))
        p:SetPoint("BOTTOM", power, "TOP", (i - 3) * PX(22), PX(4))
        p.back = p:CreateTexture(nil, "BACKGROUND")
        p.back:SetAllPoints()
        p.back:SetTexture(ns.Hud.MEDIA .. "Gem1")
        p.back:SetDesaturated(true)
        p.back:SetVertexColor(0.3, 0.3, 0.3, 0.9)
        p.on = p:CreateTexture(nil, "ARTWORK")
        p.on:SetAllPoints()
        p.on:SetTexture(ns.Hud.MEDIA .. "Gem1")
        p:Hide()
        AB.pips[i] = p
    end

    if RegisterStateDriver then RegisterStateDriver(header, "page", PAGE_DRIVER) end
    AB.HideBlizzard()
    AB.built = true
    AB.Paint()
    AB.Keys()
    AB.LayoutExtras()
    AB.Refresh()
    AB.WatchRange()
    ns.Fire("BARS_BUILT")
    return true
end

-- The right-edge column: only buttons that hold something (all of them
-- while you carry a spell or item on the cursor, to drop it in). Secure
-- buttons only move out of combat; a change in a fight waits for the end.
function AB.LayoutExtras()
    if not AB.built then return end
    if InCombat() then AB.extrasPending = true return end
    local PX = ns.Hud.PX
    local SIDE, GAPX = PX(PX_SIDE), PX(6)
    local carrying = GetCursorInfo and GetCursorInfo() ~= nil
    local list = {}
    for _, group in ipairs({ AB.left, AB.right, AB.side }) do
        for _, b in ipairs(group) do
            local has = Safe(HasAction, b.cwSlot)
            if has or carrying then list[#list + 1] = b else b:Hide() end
        end
    end
    local perCol = 12
    local cols = math.max(1, math.ceil(#list / perCol))
    for i, b in ipairs(list) do
        local col = math.floor((i - 1) / perCol)
        local r = (i - 1) % perCol
        b:ClearAllPoints()
        b:SetPoint("TOPRIGHT", AB.extraFrame, "TOPRIGHT", -col * (SIDE + GAPX), -r * (SIDE + GAPX))
        b:Show()
    end
    local rows = math.min(perCol, math.max(1, #list))
    AB.extraFrame:SetSize(cols * SIDE + (cols - 1) * GAPX, rows * SIDE + (rows - 1) * GAPX)
    AB.extraCount = #list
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

-- Asks which keys to use, until you answer (closing the question asks
-- again at the next login). Your bars aren't arranged before that.
function AB.AskKeymap()
    if AB.Keymap() or not AB.built then return end
    if InCombat() then AB.askPending = true return end
    ns.Popup.Show({
        key = "keymap", wait = true, first = true,
        title = "Your keys",
        text = "Coinwright's bars are on: one row at the bottom of your screen. Every character can use the same keys for the same jobs:\n\n"
            .. "1-4 your top four, 5 opener, Q area, E big hit, R interrupt, F escape, C defend, T bandage, G eat or drink.\n\n"
            .. "This takes Q, E, R, F, C, T and G away from what they do now (Q and E strafe, C opens your character). "
            .. "Or keep your own keys on the new bars.",
        accept = "Use the same keys", onAccept = function() AB.SetKeymap("one") end,
        cancel = "Keep my keys", onCancel = function() AB.SetKeymap("own") end,
    })
    AB.asked = true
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
    local one = AB.Keymap() == "one"
    for i = 1, 12 do
        AB.main[i].cwKey:SetText(ShortKey(AB.KeyFor(i)))
        local l = AB.labels[i]
        if l then l:SetText(one and string.upper(ns.JobData.LABELS[ns.JobData.ORDER[i]] or "") or "") end
    end
    for i, b in ipairs(AB.left) do b.cwKey:SetText(ShortKey(Safe(GetBindingKey, "MULTIACTIONBAR1BUTTON" .. i))) end
    for i, b in ipairs(AB.right) do b.cwKey:SetText(ShortKey(Safe(GetBindingKey, "MULTIACTIONBAR2BUTTON" .. i))) end
    for i, b in ipairs(AB.side) do
        local cmd = i <= 12 and ("MULTIACTIONBAR3BUTTON" .. i) or ("MULTIACTIONBAR4BUTTON" .. (i - 12))
        b.cwKey:SetText(ShortKey(Safe(GetBindingKey, cmd)))
    end
    AB.Quiet()
end

-- Quiet mode: the right-edge column fades out of combat and comes back
-- when you mouse over it, carry something, or fight. The main row always
-- stays (Joey's mockup).
function AB.Quiet()
    if not AB.built then return end
    local s = AB.Settings()
    local loud = InCombat() or not s.quiet or AB.hover or (GetCursorInfo and GetCursorInfo() ~= nil)
    AB.extraFrame:SetAlpha(1)
    local a = loud and 1 or 0.35
    for _, list in ipairs({ AB.left, AB.right, AB.side }) do for _, b in ipairs(list) do b:SetAlpha(a) end end
end

-- Hovering the column wakes it.
function AB.WatchHover()
    if not AB.built or AB.hoverWatch then return end
    local w = CreateFrame("Frame", nil, UIParent)
    w.t = 0
    w:SetScript("OnUpdate", function(self, elapsed)
        self.t = self.t + (elapsed or 0.2)
        if self.t < 0.2 then return end
        self.t = 0
        local f = AB.extraFrame
        local over = f and f.IsMouseOver and f:IsMouseOver(12, -12, -12, 12) or false
        if over ~= AB.hover then AB.hover = over; AB.Quiet() end
    end)
    AB.hoverWatch = w
end

-- Out of range: a red key and a red wash, like the game. Read five times
-- a second; if the game hides the answer in a fight, the buttons stay as
-- they are (the game's own blue-grey "no rage" tint still shows).
function AB.InRange(b)
    local action = b.GetAttribute and b:GetAttribute("action")
    if not action then return nil end
    local fn = IsActionInRange or (C_ActionBar and C_ActionBar.IsActionInRange)
    local r = Safe(fn, action)
    if r == nil or Secret(r) then return nil end
    if r == false or r == 0 then return false end
    return true
end

function AB.PaintRange(b)
    local inRange = AB.InRange(b)
    local out = inRange == false and Safe(HasAction, b:GetAttribute("action")) and true or false
    b.cwRange:SetShown(out)
    if out then b.cwKey:SetTextColor(1, 0.47, 0.47) else b.cwKey:SetTextColor(0.94, 0.94, 0.94) end
    b.cwOut = out
end

function AB.WatchRange()
    if AB.rangeWatch then return end
    local w = CreateFrame("Frame", nil, UIParent)
    w.t = 0
    w:SetScript("OnUpdate", function(self, elapsed)
        self.t = self.t + (elapsed or 0.2)
        if self.t < 0.2 then return end
        self.t = 0
        if not (UnitExists and UnitExists("target")) then
            if AB.anyOut then for _, b in ipairs(AB.main) do b.cwRange:Hide(); b.cwKey:SetTextColor(0.94, 0.94, 0.94); b.cwOut = false end end
            AB.anyOut = false
            return
        end
        local any = false
        for _, b in ipairs(AB.main) do AB.PaintRange(b); any = any or b.cwOut end
        AB.anyOut = any
    end)
    AB.rangeWatch = w
end

-- The power bar and pips: values go straight to the widgets (they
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
        local names = { RAGE = "RAGE", ENERGY = "ENERGY", MANA = "MANA", FOCUS = "FOCUS" }
        local c = PowerBarColor and PowerBarColor[token]
        if type(c) == "table" and c.r then
            p:SetStatusBarColor(c.r, c.g, c.b)
            p.text:SetTextColor(math.min(1, c.r + 0.35), math.min(1, c.g + 0.35), math.min(1, c.b + 0.35))
        end
        local label = names[token] or ""
        if cur ~= nil and not Secret(cur) and not InCombat() then label = label .. "  " .. tostring(cur) end
        p.text:SetText(label)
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
        if AB.extrasPending then AB.extrasPending = false; AB.LayoutExtras() end
        if AB.askPending then AB.askPending = false; AB.AskKeymap() end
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
ns.RegisterEvent("CURSOR_CHANGED", function() if AB.built then ns.Try("action bars", function() AB.LayoutExtras(); AB.Quiet() end) end end)
ns.RegisterEvent("ACTIONBAR_SLOT_CHANGED", function() if AB.built then ns.Try("action bars", AB.LayoutExtras) end end)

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
    add("One row at the bottom: 4 at %.0f and 8 at %.0f (UI units; screen %s high); right-edge column: %s buttons",
        AB.main[1].cwSize or 0, AB.main[5].cwSize or 0, tostring(UIParent and UIParent.GetHeight and UIParent:GetHeight()), tostring(AB.extraCount))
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
