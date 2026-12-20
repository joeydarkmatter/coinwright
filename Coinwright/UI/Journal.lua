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

local WIDTH, HEIGHT = 560, 600
local CONTENT_INSET_X = 40
local TAB_WIDTH, TAB_HEIGHT, TAB_GAP = 112, 28, 4
local SUB_WIDTH = 120
Journal.contentWidth = WIDTH - CONTENT_INSET_X * 2 - 14 -- room for the scroll bar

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
    if Journal.frame then RestorePosition(Journal.frame) end
end

-- Bookmark tab for one module, tucked into the right edge of the scroll.
local function CreateTab(parent, module)
    local tab = CreateFrame("Button", nil, parent)
    tab:SetSize(TAB_WIDTH, TAB_HEIGHT)
    tab.bg = tab:CreateTexture(nil, "BACKGROUND")
    tab.bg:SetAllPoints()
    tab.bg:SetTexture(T.media .. "Tab")
    tab.label = T.Text(tab, 13, "title", T.colors.tabText)
    tab.label:SetPoint("CENTER", 4, 1)
    tab.label:SetJustifyH("CENTER")
    tab.label:SetText(module.title)
    tab:SetScript("OnClick", function() Journal.ShowModule(module.id) end)
    tab:SetScript("OnEnter", function(self)
        if Journal.currentModule ~= module.id then self.label:SetTextColor(unpack(T.colors.tabHover)) end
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
    b.label:SetFont(T.fonts.title, 12, "")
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

    local f = CreateFrame("Frame", "CoinwrightJournal", UIParent)
    f:SetSize(WIDTH, HEIGHT)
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

    -- Soft drop shadow so the scroll lifts off the game world
    local shade = f:CreateTexture(nil, "BACKGROUND", nil, -8)
    shade:SetTexture(T.media .. "Shadow")
    shade:SetPoint("TOPLEFT", -44, 36)
    shade:SetPoint("BOTTOMRIGHT", 44, -52)

    -- Paper: a plain colour (inset behind the torn edges) in case the
    -- texture ever fails to load, then the aged parchment on top.
    local base = f:CreateTexture(nil, "BACKGROUND", nil, -7)
    base:SetPoint("TOPLEFT", 20, -4)
    base:SetPoint("BOTTOMRIGHT", -20, 4)
    base:SetColorTexture(unpack(T.colors.parchment))
    local paper = f:CreateTexture(nil, "BACKGROUND", nil, -6)
    paper:SetAllPoints()
    paper:SetTexture(T.media .. "Parchment")

    -- Ink flourishes in the lower corners
    for _, corner in ipairs({ { "BOTTOMLEFT", 0, 1, 1, 0, 22 }, { "BOTTOMRIGHT", 1, 0, 1, 0, -22 } }) do
        local tex = f:CreateTexture(nil, "BORDER")
        tex:SetTexture(T.media .. "Corner")
        tex:SetSize(60, 60)
        tex:SetPoint(corner[1], corner[6], 34)
        tex:SetTexCoord(corner[2], corner[3], corner[4], corner[5]) -- mirror into place
    end

    -- Turned-wood rollers with brass finials, top and bottom
    local top = f:CreateTexture(nil, "ARTWORK", nil, 2)
    top:SetTexture(T.media .. "Roller")
    top:SetSize(WIDTH + 80, 80)
    top:SetPoint("CENTER", f, "TOP", 0, 2)
    local bottom = f:CreateTexture(nil, "ARTWORK", nil, 2)
    bottom:SetTexture(T.media .. "Roller")
    bottom:SetSize(WIDTH + 80, 80)
    bottom:SetPoint("CENTER", f, "BOTTOM", 0, -2)

    -- Wax seal on the lower right
    local seal = f:CreateTexture(nil, "ARTWORK", nil, 3)
    seal:SetTexture(T.media .. "WaxSeal")
    seal:SetSize(68, 68)
    seal:SetPoint("CENTER", f, "BOTTOMRIGHT", -62, 52)

    -- Title
    local title = T.Text(f, 30, "title", T.colors.gold)
    title:SetPoint("TOP", 0, -28)
    title:SetJustifyH("CENTER")
    title:SetText("Coinwright")
    local subtitle = T.Text(f, 12, "body", T.colors.inkSoft)
    subtitle:SetPoint("TOP", title, "BOTTOM", 0, -2)
    subtitle:SetJustifyH("CENTER")
    subtitle:SetText("A Ledger of Coin & Craft")

    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -8, -20)

    -- Bookmark tabs down the right edge, one per module
    f:SetClampRectInsets(0, -(TAB_WIDTH - 14), 0, 0)
    f.tabs = {}
    for _, module in ipairs(ns.Modules.All()) do
        if not module.planned and #PagesOf(module.id) > 0 then
            f.tabs[module.id] = CreateTab(f, module)
        end
    end

    -- Under the title: the module's plain name, or buttons for its pages
    local tabRow = CreateFrame("Frame", nil, f)
    tabRow:SetSize(WIDTH - 80, 26)
    tabRow:SetPoint("TOP", 0, -88)
    f.tabRow = tabRow
    f.moduleName = T.Text(tabRow, 15, "title", T.colors.inkSoft)
    f.moduleName:SetPoint("CENTER", 0, 0)
    f.moduleName:SetJustifyH("CENTER")
    f.subTabs = {}
    for _, page in ipairs(Journal.pages) do
        f.subTabs[page.id] = CreateSubTab(tabRow, page)
        f.subTabs[page.id]:Hide()
    end

    local rule = T.Divider(f, WIDTH - 60)
    rule:SetPoint("TOP", tabRow, "BOTTOM", 0, -2)

    -- Content area
    local content = CreateFrame("Frame", nil, f)
    content:SetPoint("TOPLEFT", CONTENT_INSET_X, -130)
    content:SetPoint("BOTTOMRIGHT", -CONTENT_INSET_X, 44)
    f.content = content

    for _, page in ipairs(Journal.pages) do
        local holder = CreateFrame("Frame", nil, content)
        holder:SetAllPoints()
        holder:Hide()
        local _, child = T.ScrollArea(holder, Journal.contentWidth + 14)
        page.holder, page.content = holder, child
        if page.Build then page:Build(child, Journal.contentWidth) end
    end

    local footer = T.Text(f, 10, "body", T.colors.inkSoft)
    footer:SetPoint("BOTTOM", 0, 26)
    footer:SetJustifyH("CENTER")
    footer:SetText("Coinwright v" .. ns.version .. "  ·  type /coinwright help")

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
                tab:SetPoint("TOPLEFT", f, "TOPRIGHT", -18, -96 - i * (TAB_HEIGHT + TAB_GAP))
                i = i + 1
            end
        end
    end
end

function Journal.UpdateTabs()
    if not Journal.frame then return end
    for id, tab in pairs(Journal.frame.tabs) do
        local active = id == Journal.currentModule
        tab.label:SetTextColor(unpack(active and T.colors.tabActive or T.colors.tabText))
        local v = active and 1 or 0.72
        tab.bg:SetVertexColor(v, v, v)
    end
    -- the row under the title
    local f = Journal.frame
    local pages = PagesOf(Journal.currentModule or "hearth")
    for _, b in pairs(f.subTabs) do b:Hide() end
    if #pages > 1 then
        f.moduleName:Hide()
        local total = #pages * SUB_WIDTH + (#pages - 1) * 6
        for i, page in ipairs(pages) do
            local b = f.subTabs[page.id]
            b:ClearAllPoints()
            b:SetPoint("LEFT", f.tabRow, "CENTER", -total / 2 + (i - 1) * (SUB_WIDTH + 6), 0)
            b:Show()
            local active = page.id == Journal.currentPage
            b.label:SetTextColor(unpack(active and T.colors.tabActive or T.colors.tabText))
            b:SetDimmed(not active)
        end
    else
        local module = ns.Modules.Get(Journal.currentModule or "hearth")
        f.moduleName:SetText(module and module.plain or "")
        f.moduleName:Show()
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
    T.FitScale(f, WIDTH + 80, HEIGHT + 80) -- never taller than your screen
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
