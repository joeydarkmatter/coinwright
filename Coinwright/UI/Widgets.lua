--[[
  Coinwright - Shared widgets
  A leather button and a two-line item row, used by the Market page and
  the profession window panel.
]]

local _, ns = ...
local T = ns.Theme
local C = T.colors

local W = {}
ns.Widgets = W

-- The game's own red-and-gold button, with Coinwright's readable label.
-- onClick runs on a real mouse click.
local GOLD, WHITE = { 1, 0.82, 0.1 }, { 1, 1, 1 }
W.buttons = setmetatable({}, { __mode = "v" })

function W.FitButton(b)
    local w = b.label:GetStringWidth() or 0
    b:SetWidth(math.max(b.minWidth, w + 24))
    b.setHeight(b, math.max(b.minHeight, (b.label:GetStringHeight() or 14) + 10))
end

ns.On("TEXT_SCALE_CHANGED", function()
    for _, b in pairs(W.buttons) do W.FitButton(b) end
end)
function W.Button(parent, text, width, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width or 180, 28)
    if b.SetText then b:SetText("") end
    b.label = T.Text(b, 14, "bold", GOLD)
    b.label:SetPoint("CENTER", 0, 0)
    b.label:SetJustifyH("CENTER")
    b.label:SetWordWrap(false)
    -- a bigger text size makes the button wider, never cuts the words off
    b.minWidth, b.minHeight = width or 180, 28
    b.setHeight = b.SetHeight
    b.SetHeight = function(self, h) self.minHeight = h; W.FitButton(self) end
    local setText = b.label.SetText
    b.label.SetText = function(fs, t)
        setText(fs, t)
        W.FitButton(b)
    end
    b.label:SetText(text)
    table.insert(W.buttons, b)
    b:HookScript("OnEnter", function(self) self.label:SetTextColor(unpack(WHITE)) end)
    b:HookScript("OnLeave", function(self) self.label:SetTextColor(unpack(GOLD)) end)
    b:SetScript("OnClick", onClick)
    function b:SetDimmed(dim)
        self:SetAlpha(dim and 0.6 or 1)
    end
    return b
end

-- Row: icon, title (left), value (right), and a second line of detail.
-- Hovering the icon shows the item's tooltip.
function W.ItemRow(parent, width)
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(width, 42)

    -- soft green wash for "LIST IT!" rows
    row.glow = row:CreateTexture(nil, "BACKGROUND")
    row.glow:SetAllPoints()
    row.glow:SetColorTexture(0.25, 0.6, 0.1, 0.16)
    row.glow:Hide()
    function row:SetPerfect(on) self.glow:SetShown(on and true or false) end

    local holder = CreateFrame("Frame", nil, row)
    holder:SetSize(32, 32)
    holder:SetPoint("TOPLEFT", 4, -4)
    local frame = holder:CreateTexture(nil, "ARTWORK", nil, 0)
    frame:SetAllPoints()
    frame:SetColorTexture(C.ink[1], C.ink[2], C.ink[3], 0.85)
    row.icon = holder:CreateTexture(nil, "ARTWORK", nil, 1)
    row.icon:SetPoint("TOPLEFT", 2, -2)
    row.icon:SetPoint("BOTTOMRIGHT", -2, 2)
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    -- Right-click anywhere on the row runs row.onRightClick (if set).
    local function OnMouseUp(_, button)
        if button == "RightButton" and row.onRightClick and row.itemID then
            row.onRightClick(row.itemID)
        end
    end
    row:EnableMouse(true)
    row:SetScript("OnMouseUp", OnMouseUp)
    holder:EnableMouse(true)
    holder:SetScript("OnMouseUp", OnMouseUp)
    holder:SetScript("OnEnter", function(self)
        if row.itemID then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetItemByID(row.itemID)
            if row.onRightClick then
                GameTooltip:AddLine(" ")
                GameTooltip:AddLine(ns.Selling.CanSellHere() and "Right-click: put it in the Auction House sell screen"
                    or "Right-click at the Auction House to put it up for sale", 0.6, 0.8, 1)
            end
            GameTooltip:Show()
        end
    end)
    holder:SetScript("OnLeave", function() GameTooltip:Hide() end)

    row.title = T.Text(row, 13, "body", C.ink)
    row.title:SetPoint("TOPLEFT", holder, "TOPRIGHT", 8, -1)
    row.title:SetWordWrap(false)

    row.value = T.Text(row, 12, "body", C.ink)
    row.value:SetPoint("TOPRIGHT", -4, -5)
    row.value:SetJustifyH("RIGHT")
    row.title:SetPoint("RIGHT", row.value, "LEFT", -8, 0)

    row.detail = T.Text(row, 11, "body", C.inkSoft)
    row.detail:SetPoint("TOPLEFT", row.title, "BOTTOMLEFT", 0, -4)
    row.detail:SetPoint("RIGHT", row, "RIGHT", -4, 0)
    row.detail:SetWordWrap(false)

    function row:SetItem(itemID)
        self.itemID = itemID
        self.icon:SetTexture(ns.Items.GetIcon(itemID))
    end
    return row
end

-- Keeps a growing list of rows and lays them out from a y offset.
function W.RowPool(parent, width, factory)
    local pool = { rows = {}, used = 0 }
    function pool:Reset()
        for _, row in ipairs(self.rows) do row:Hide() end
        self.used = 0
    end
    function pool:Next()
        self.used = self.used + 1
        local row = self.rows[self.used]
        if not row then
            row = (factory or W.ItemRow)(parent, width)
            self.rows[self.used] = row
        end
        row:Show()
        return row
    end
    return pool
end
