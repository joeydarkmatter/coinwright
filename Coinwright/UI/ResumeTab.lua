--[[
  Coinwright - Ways back to the guide
  When the guide is paused (closed by accident or on purpose), a green
  "Resume guide" tab waits on the left edge of the screen. Drag it up or
  down; right-click hides it until the next pause. Ctrl+G (a key binding,
  see Bindings.xml) and /cw guide do the same as clicking it.
]]

local _, ns = ...
local T = ns.Theme
local Resume = {}
ns.ResumeTab = Resume

BINDING_HEADER_COINWRIGHT = "Coinwright"
BINDING_NAME_COINWRIGHT_RESUME = "Resume (or pause) the guide"
BINDING_NAME_COINWRIGHT_JOURNAL = "Open or close the journal"

function Coinwright_BindingResume() ns.Guide.Toggle() end
function Coinwright_BindingJournal() ns.Journal.Toggle() end

local function Settings()
    ns.db.settings.resumeTab = ns.db.settings.resumeTab or { y = 0 }
    return ns.db.settings.resumeTab
end

function Resume.Create()
    if Resume.frame then return end
    local f = CreateFrame("Button", "CoinwrightResumeTab", UIParent, "BackdropTemplate")
    f:SetSize(34, 150)
    f:SetFrameStrata("MEDIUM")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    T.Skin(f, "leather")
    local glow = f:CreateTexture(nil, "ARTWORK")
    glow:SetPoint("TOPLEFT", 3, -3)
    glow:SetPoint("BOTTOMRIGHT", -3, 3)
    glow:SetColorTexture(0.16, 0.45, 0.16, 0.9)
    f.icon = f:CreateTexture(nil, "OVERLAY")
    f.icon:SetSize(24, 24)
    f.icon:SetPoint("TOP", 0, -6)
    f.icon:SetTexture("Interface\\Icons\\INV_Misc_Map_01")
    f.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    f.label = T.Text(f, 13, "bold", { 1, 0.9, 0.5 }, "OVERLAY")
    f.label:SetPoint("CENTER", 0, -10)
    f.label:SetText("Resume guide")
    if f.label.SetRotation then f.label:SetRotation(math.rad(90)) end
    f:SetScript("OnClick", function(_, mouse)
        if mouse == "RightButton" then
            Settings().hidden = true
            Resume.Update()
        else
            ns.Guide.Resume()
        end
    end)
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local _, cy = self:GetCenter()
        local _, py = UIParent:GetCenter()
        Settings().y = math.floor((cy or 0) - (py or 0))
        Resume.Place()
    end)
    f:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Resume Coinwright's guide", 1, 0.82, 0.1)
        local p = ns.Guide.Paused()
        if p and p.title then GameTooltip:AddLine("You paused at: " .. p.title, 1, 1, 1, true) end
        GameTooltip:AddLine("Click: carry on from where you were", 0.6, 0.8, 1)
        GameTooltip:AddLine("Drag: move this tab up or down", 0.6, 0.8, 1)
        GameTooltip:AddLine("Right-click: hide it (Ctrl+G or /cw guide still work)", 0.6, 0.8, 1)
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)
    Resume.frame = f
    Resume.Place()
    Resume.Update()
end

function Resume.Place()
    local f = Resume.frame
    f:ClearAllPoints()
    f:SetPoint("LEFT", UIParent, "LEFT", 0, Settings().y or 0)
end

function Resume.Update()
    local f = Resume.frame
    if not f then return end
    local paused = ns.Guide.Paused()
    if not paused then Settings().hidden = nil end
    f:SetShown(paused ~= nil and not Settings().hidden and ns.db.settings.resumeTabOn ~= false)
end

-- Ctrl+G: set once, only if nothing else uses it, out of combat.
local function BindCtrlG()
    local s = ns.db.settings
    -- 1.2.3: 1.2.0 set the key but couldn't save it, so try once more
    if s.ctrlGDone == 2 or not SetBinding or not GetBindingAction then return end
    if InCombatLockdown and InCombatLockdown() then return end
    s.ctrlGDone = 2
    local current = GetBindingAction("CTRL-G")
    if current == nil or current == "" or current == "COINWRIGHT_RESUME" then
        SetBinding("CTRL-G", "COINWRIGHT_RESUME")
        -- Save to the set the game uses (1 = account, 2 = this character).
        -- Forever's GetCurrentBindingSet can return something SaveBindings
        -- refuses, so fall back to the account set.
        local set = GetCurrentBindingSet and GetCurrentBindingSet()
        if set ~= 1 and set ~= 2 then set = 1 end
        if SaveBindings then pcall(SaveBindings, set) end
        s.ctrlGBound = true
    else
        s.ctrlGBound = false
        s.ctrlGTakenBy = current
    end
end

-- What the Settings page says about the key.
function Resume.KeyText()
    local key = GetBindingKey and GetBindingKey("COINWRIGHT_RESUME")
    if key then return key end
    local s = ns.db.settings
    if s.ctrlGBound == false then
        return "none (Ctrl+G was already used by " .. tostring(s.ctrlGTakenBy) .. "; pick a key under Esc > Options > Keybindings > AddOns > Coinwright)"
    end
    return "none (set one under Esc > Options > Keybindings > AddOns > Coinwright)"
end

ns.On("PLAYER_READY", function()
    Resume.Create()
    BindCtrlG()
end)
ns.On("GUIDE_CHANGED", Resume.Update)
