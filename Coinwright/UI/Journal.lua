--[[
  Coinwright - The Journal
  The main scroll window. Pages ("chapters") register themselves with
  Journal.RegisterPage, so new chapters only need a new file:

    ns.Journal.RegisterPage({
        id = "market", title = "Market", order = 20, module = "ledger",
        Build   = function(page, content, width) ... end, -- once
        Refresh = function(page, content, width) ... end, -- on show / data change
    })
]]

local _, ns = ...
local T = ns.Theme

local Journal = { pages = {} }
ns.Journal = Journal

local WIDTH, HEIGHT = 920, 680  -- the size you dragged it to (saved), see LoadSize
local MIN_W, MIN_H, MAX_W = 780, 600, 1300
local RAIL = 200                -- the leather side rail with the sections
local CONTENT_INSET_X = 24
local TAB_HEIGHT, TAB_GAP = 46, 4
local SUB_WIDTH = 150
local function ContentWidth() return WIDTH - RAIL - CONTENT_INSET_X * 2 - 14 end -- room for the scroll bar
Journal.contentWidth = ContentWidth()

local function LoadSize()
    local size = ns.db and ns.db.settings.journal.size
    if size and size[1] then
        WIDTH = math.max(MIN_W, math.min(MAX_W, size[1]))
        HEIGHT = math.max(MIN_H, size[2] or 680)
    end
    Journal.contentWidth = ContentWidth()
end

-- an icon for each section on the rail (the game's own icons)
local ICONS = {
    hearth = "Interface\\Icons\\INV_Misc_Rune_01", wayfinder = "Interface\\Icons\\INV_Misc_Map_01",
    armory = "Interface\\Icons\\INV_Shield_06", mentor = "Interface\\Icons\\INV_Misc_Book_09",
    workshop = "Interface\\Icons\\Trade_BlackSmithing", ledger = "Interface\\Icons\\INV_Misc_Coin_02",
    roster = "Interface\\Icons\\Achievement_Character_Dwarf_Male", settings = "Interface\\Icons\\INV_Gizmo_02",
}

function Journal.RegisterPage(def)
    table.insert(Journal.pages, def)
    table.sort(Journal.pages, function(a, b) return (a.order or 99) < (b.order or 99) end)
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------
local function SavePosition(frame)
    local point, _, relPoint, x, y = frame:GetPoint(1)
    ns.db.settings.journal.position = { point, relPoint, x, y }
end

local function RestorePosition(frame)
    frame:ClearAllPoints()
    local pos = ns.db and ns.db.settings.journal.position
    if pos and pos[1] then
        frame:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
    else
        frame:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
    end
end

function Journal.ResetPosition()
    if ns.db then ns.db.settings.journal.position = nil end
    if Journal.frame then
        RestorePosition(Journal.frame)
        Journal.SetSize(920, 680)
    end
end

-- Lays every page out at the current width. Pages are built again when
-- the width changes, so their rows fit the new size.
function Journal.BuildPages()
    local f = Journal.frame or Journal.building
    for _, page in ipairs(Journal.pages) do
        if page.holder then page.holder:Hide() end
        local holder = CreateFrame("Frame", nil, f.content)
        holder:SetAllPoints()
        holder:Hide()
        local _, child = T.ScrollArea(holder, Journal.contentWidth + 14)
        page.holder, page.content = holder, child
        if page.Build then page:Build(child, Journal.contentWidth) end
    end
    Journal.builtWidth = WIDTH
end

-- After a drag of the resize grip (or a reset).
function Journal.SetSize(w, h)
    local f = Journal.frame
    if not f then return end
    WIDTH = math.floor(math.max(MIN_W, math.min(MAX_W, w or WIDTH)))
    HEIGHT = math.floor(math.max(MIN_H, h or HEIGHT))
    f:SetSize(WIDTH, HEIGHT)
    ns.db.settings.journal.size = { WIDTH, HEIGHT }
    Journal.contentWidth = ContentWidth()
    if Journal.builtWidth ~= WIDTH then
        Journal.BuildPages()
        Journal.ShowPage(Journal.currentPage or "hearth")
    else
        Journal.Refresh()
    end
    T.FitScale(f, WIDTH + 40, HEIGHT + 40)
end

-- A section button on the leather rail: icon and full name.
local function CreateTab(parent, module)
    local tab = CreateFrame("Button", nil, parent)
    tab:SetSize(RAIL - 20, TAB_HEIGHT)
    tab.bg = tab:CreateTexture(nil, "BACKGROUND")
    tab.bg:SetAllPoints()
    tab.bg:SetColorTexture(1, 0.85, 0.5, 0)
    tab.icon = tab:CreateTexture(nil, "ARTWORK")
    tab.icon:SetSize(26, 26)
    tab.icon:SetPoint("LEFT", 8, 0)
    tab.icon:SetTexture(ICONS[module.id] or "Interface\\Icons\\INV_Misc_QuestionMark")
    tab.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    tab.label = T.Text(tab, 15, "bold", T.colors.tabText)
    tab.label:SetPoint("LEFT", tab.icon, "RIGHT", 10, 0)
    tab.label:SetPoint("RIGHT", -4, 0)
    tab.label:SetWordWrap(false)
    tab.label:SetText(module.title)
    tab:SetScript("OnClick", function() Journal.ShowModule(module.id) end)
    tab:SetScript("OnEnter", function(self)
        if Journal.currentModule ~= module.id then self.bg:SetColorTexture(1, 0.85, 0.5, 0.12) end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(module.title .. "  |cffffffff(" .. (module.plain or "") .. ")|r", 1, 0.82, 0)
        if module.tooltip then GameTooltip:AddLine(module.tooltip, 1, 1, 1, true) end
        GameTooltip:Show()
    end)
    tab:SetScript("OnLeave", function()
        Journal.UpdateTabs()
        GameTooltip:Hide()
    end)
    return tab
end

-- Small button for a page inside a module (e.g. Ledger: Market | Goals).
local function CreateSubTab(parent, page)
    local b = ns.Widgets.Button(parent, page.subtitle or page.title, SUB_WIDTH, function()
        Journal.ShowPage(page.id)
    end)
    b:SetHeight(24)
    T.SetFont(b.label, "title", 12)
    return b
end

local function PagesOf(moduleId)
    local list = {}
    for _, page in ipairs(Journal.pages) do
        if (page.module or "hearth") == moduleId then table.insert(list, page) end
    end
    return list
end
Journal.PagesOf = PagesOf

function Journal.Create()
    if Journal.frame then return Journal.frame end

    LoadSize()
    local f = CreateFrame("Frame", "CoinwrightJournal", UIParent, "BackdropTemplate")
    f:SetSize(WIDTH, HEIGHT)
    Journal.building = f
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        SavePosition(self)
    end)
    f:Hide()
    RestorePosition(f)
    table.insert(UISpecialFrames, "CoinwrightJournal") -- Escape closes it

    -- Soft drop shadow so the window lifts off the game world
    local shade = f:CreateTexture(nil, "BACKGROUND", nil, -8)
    shade:SetTexture(T.media .. "Shadow")
    shade:SetPoint("TOPLEFT", -30, 24)
    shade:SetPoint("BOTTOMRIGHT", 30, -36)

    -- The page: the game's parchment inside a gold-trimmed border
    T.Skin(f, "parchment")

    -- The leather side rail with a section for each module
    local rail = CreateFrame("Frame", nil, f, "BackdropTemplate")
    rail:SetPoint("TOPLEFT", 0, 0)
    rail:SetPoint("BOTTOMLEFT", 0, 0)
    rail:SetWidth(RAIL)
    T.Skin(rail, "leather")
    f.rail = rail
    local brand = T.Text(rail, 20, "title", { 1, 0.82, 0.1 })
    brand:SetPoint("TOP", 0, -22)
    brand:SetJustifyH("CENTER")
    brand:SetText("Coinwright")
    local motto = T.Text(rail, 11, "body", { 0.93, 0.85, 0.68 })
    motto:SetPoint("TOP", brand, "BOTTOM", 0, -2)
    motto:SetJustifyH("CENTER")
    motto:SetText("Your dwarf companion")

    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -6, -6)

    f.tabs = {}
    for _, module in ipairs(ns.Modules.All()) do
        if not module.planned and #PagesOf(module.id) > 0 then
            f.tabs[module.id] = CreateTab(rail, module)
        end
    end

    -- Top of the page: the section's name, its plain meaning, and buttons
    -- for its pages
    -- Coinwright's face, top right; he talks when the journal speaks
    f.portrait = ns.Portrait.Create(f, 46)
    f.portrait:SetPoint("TOPRIGHT", -40, -10)
    f.moduleTitle = T.Text(f, 24, "title", T.colors.gold)
    f.moduleTitle:SetPoint("TOPLEFT", RAIL + CONTENT_INSET_X, -20)
    f.moduleName = T.Text(f, 14, "body", T.colors.inkSoft)
    f.moduleName:SetPoint("LEFT", f.moduleTitle, "RIGHT", 12, -2)
    local tabRow = CreateFrame("Frame", nil, f)
    tabRow:SetHeight(28)
    tabRow:SetPoint("TOPLEFT", RAIL + CONTENT_INSET_X, -64)
    tabRow:SetPoint("RIGHT", f, "RIGHT", -CONTENT_INSET_X, 0)
    f.tabRow = tabRow
    f.subTabs = {}
    for _, page in ipairs(Journal.pages) do
        f.subTabs[page.id] = CreateSubTab(tabRow, page)
        f.subTabs[page.id]:Hide()
    end

    local rule = T.Divider(f, WIDTH - RAIL - 30)
    rule:SetPoint("TOPLEFT", RAIL + 14, -102)
    rule:SetPoint("RIGHT", f, "RIGHT", -16, 0)

    -- Content area
    local content = CreateFrame("Frame", nil, f)
    content:SetPoint("TOPLEFT", RAIL + CONTENT_INSET_X, -120)
    content:SetPoint("BOTTOMRIGHT", -CONTENT_INSET_X + 6, 36)
    f.content = content

    Journal.BuildPages()

    -- Resize grip (bottom right): drag to make the window bigger or smaller.
    if f.SetResizable then f:SetResizable(true) end
    local grip = CreateFrame("Button", nil, f)
    grip:SetSize(18, 18)
    grip:SetPoint("BOTTOMRIGHT", -6, 6)
    grip:SetFrameLevel((f:GetFrameLevel() or 1) + 10)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetScript("OnMouseDown", function()
        local scale = f:GetScale() or 1
        local maxW = math.min(MAX_W, T.ScreenWidth(40) / scale)
        local maxH = T.ScreenHeight(40) / scale
        if f.SetResizeBounds then f:SetResizeBounds(MIN_W, MIN_H, maxW, maxH) end
        f:StartSizing("BOTTOMRIGHT")
    end)
    grip:SetScript("OnMouseUp", function()
        f:StopMovingOrSizing()
        Journal.SetSize(f:GetWidth(), f:GetHeight())
    end)
    grip:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Drag to resize the window", 1, 0.82, 0.1)
        GameTooltip:AddLine("/cw reset puts it back to its first size and place.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    grip:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.grip = grip

    local footer = T.Text(rail, 11, "body", { 0.93, 0.85, 0.68 })
    footer:SetPoint("BOTTOM", 0, 14)
    footer:SetJustifyH("CENTER")
    footer:SetText("v" .. ns.version .. "  ·  /cw help")
    local feedback = ns.Widgets.Button(rail, "Send feedback", RAIL - 28, function() ns.ErrorReport.ShowFeedback() end)
    feedback:SetHeight(26)
    feedback:SetPoint("BOTTOM", 0, 34)

    f:SetScript("OnShow", function()
        PlaySound(SOUNDKIT and SOUNDKIT.IG_SPELLBOOK_OPEN or 829)
        ns.Dwarf.PlayClip("greeting", true)
        Journal.Refresh()
    end)
    f:SetScript("OnHide", function()
        PlaySound(SOUNDKIT and SOUNDKIT.IG_SPELLBOOK_CLOSE or 830)
        ns.Dwarf.PlayClip("farewell", true)
    end)

    Journal.frame = f
    Journal.LayoutTabs()
    Journal.ShowPage(ns.db.settings.journal.page or "hearth")
    return f
end

---------------------------------------------------------------------------
-- Pages
---------------------------------------------------------------------------
local function FindPage(id)
    for _, page in ipairs(Journal.pages) do
        if page.id == id then return page end
    end
end

local function ModuleOf(page) return page and (page.module or "hearth") end

-- Places the tabs of enabled modules, top to bottom.
function Journal.LayoutTabs()
    local f = Journal.frame
    if not f then return end
    local i = 0
    for _, module in ipairs(ns.Modules.All()) do
        local tab = f.tabs[module.id]
        if tab then
            local on = ns.Modules.IsEnabled(module.id)
            tab:SetShown(on)
            if on then
                tab:ClearAllPoints()
                -- Settings sits at the bottom of the rail, the rest from the top
                if module.id == "settings" then
                    tab:SetPoint("BOTTOMLEFT", f.rail, "BOTTOMLEFT", 10, 70)
                else
                    tab:SetPoint("TOPLEFT", f.rail, "TOPLEFT", 10, -86 - i * (TAB_HEIGHT + TAB_GAP))
                end
                i = i + 1
            end
        end
    end
end

function Journal.UpdateTabs()
    if not Journal.frame then return end
    for id, tab in pairs(Journal.frame.tabs) do
        local active = id == Journal.currentModule
        tab.label:SetTextColor(unpack(active and { 0.17, 0.10, 0.04 } or T.colors.tabText))
        tab.bg:SetColorTexture(0.94, 0.88, 0.75, active and 1 or 0)
    end
    -- the row under the title
    local f = Journal.frame
    local pages = PagesOf(Journal.currentModule or "hearth")
    for _, b in pairs(f.subTabs) do b:Hide() end
    local module = ns.Modules.Get(Journal.currentModule or "hearth")
    f.moduleTitle:SetText(module and module.title or "")
    f.moduleName:SetText(module and module.plain or "")
    if #pages > 1 then
        local x = 0
        for _, page in ipairs(pages) do
            local b = f.subTabs[page.id]
            b:ClearAllPoints()
            b:SetPoint("LEFT", f.tabRow, "LEFT", x, 0)
            x = x + (b:GetWidth() or SUB_WIDTH) + 6
            b:Show()
            local active = page.id == Journal.currentPage
            b:SetDimmed(not active)
        end
    end
end

function Journal.ShowPage(id)
    local page = FindPage(id)
    if page and not ns.Modules.IsEnabled(ModuleOf(page)) then page = nil end
    page = page or FindPage("hearth") or Journal.pages[1]
    if not page then return end
    for _, p in ipairs(Journal.pages) do
        if p.holder then p.holder:SetShown(p == page) end
    end
    if Journal.currentPage ~= page.id and Journal.frame and Journal.frame:IsShown() and page.voice then
        ns.Dwarf.PlayClip(page.voice, true)
    end
    Journal.currentPage = page.id
    Journal.currentModule = ModuleOf(page)
    if ns.db then
        ns.db.settings.journal.page = page.id
        ns.db.settings.journal.sub = ns.db.settings.journal.sub or {}
        ns.db.settings.journal.sub[Journal.currentModule] = page.id
    end
    Journal.UpdateTabs()
    if page.Refresh and page.content then page:Refresh(page.content, Journal.contentWidth) end
end

-- Opens a module on the page you last looked at there.
function Journal.ShowModule(moduleId)
    local sub = ns.db and ns.db.settings.journal.sub
    local last = sub and sub[moduleId]
    local page = last and FindPage(last)
    if not page or ModuleOf(page) ~= moduleId then page = PagesOf(moduleId)[1] end
    if page then Journal.ShowPage(page.id) end
end

function Journal.Refresh()
    if not Journal.frame or not Journal.frame:IsShown() then return end
    local page = FindPage(Journal.currentPage)
    if page and page.Refresh then page:Refresh(page.content, Journal.contentWidth) end
end

function Journal.Open(pageId)
    if not ns.db then return end
    local f = Journal.Create()
    T.FitScale(f, WIDTH + 40, HEIGHT + 40) -- never bigger than your screen
    f:Show()
    if pageId then Journal.ShowPage(pageId) end
end

function Journal.Toggle(pageId)
    local f = Journal.frame
    if f and f:IsShown() and (not pageId or pageId == Journal.currentPage) then
        f:Hide()
    else
        Journal.Open(pageId)
    end
end

ns.On("CHARACTER_UPDATED", function() Journal.Refresh() end)
ns.On("MODULES_CHANGED", function()
    Journal.LayoutTabs()
    if Journal.frame and not ns.Modules.IsEnabled(Journal.currentModule or "hearth") then
        Journal.ShowPage("hearth")
    else
        Journal.UpdateTabs()
    end
end)

-- A new text size makes rows taller or shorter: lay the open page out again.
ns.On("TEXT_SCALE_CHANGED", function() Journal.Refresh() end)
