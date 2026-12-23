--[[
  Coinwright - The speaking badge
  A small round badge in your class colour beside what Coinwright says.
  When Coinwright speaks (a voice line, a chat line or a pop-up), every
  badge on screen pulses for about as long as the line takes to say.
  (It replaced the 3D dwarf when voice E replaced the dwarf voice.)
]]

local _, ns = ...
local Portrait = { all = {} }
ns.Portrait = Portrait

local MEDIA = "Interface\\AddOns\\Coinwright\\Media\\"
local SPEAKER = "Interface\\Common\\VoiceChat-Speaker"
local SPEAKING = "Interface\\Common\\VoiceChat-On"

local function On() return not ns.db or ns.db.settings.dwarf.portrait ~= false end

function Portrait.ClassColor()
    local _, class = UnitClass and UnitClass("player")
    local c = (C_ClassColor and C_ClassColor.GetClassColor and class and C_ClassColor.GetClassColor(class))
        or (RAID_CLASS_COLORS and class and RAID_CLASS_COLORS[class])
    if c and c.r then return c.r, c.g, c.b end
    return 0.78, 0.61, 0.43
end

-- size: width and height in pixels. Returns the frame (hide/show it freely).
function Portrait.Create(parent, size)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(size, size)
    local back = f:CreateTexture(nil, "BACKGROUND")
    back:SetPoint("TOPLEFT", 2, -2); back:SetPoint("BOTTOMRIGHT", -2, 2)
    back:SetTexture(MEDIA .. "Dot")
    back:SetVertexColor(0.05, 0.07, 0.09, 0.95)
    local ring = f:CreateTexture(nil, "BORDER")
    ring:SetAllPoints()
    ring:SetTexture(MEDIA .. "Ring")
    local icon = f:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("CENTER")
    icon:SetSize(size * 0.5, size * 0.5)
    icon:SetTexture(SPEAKER)
    f.ring, f.icon, f.talkUntil = ring, icon, false
    f.Paint = function(self)
        local r, g, b = Portrait.ClassColor()
        self.ring:SetVertexColor(r, g, b)
        self.icon:SetVertexColor(1, 1, 1)
    end
    f:SetScript("OnShow", function(self)
        if not On() then self:Hide() return end
        self:Paint()
    end)
    f:SetScript("OnUpdate", function(self)
        local untilTime = self.talkUntil
        if not untilTime then return end
        local now = GetTime()
        if now > untilTime then
            self.talkUntil = false
            self.icon:SetTexture(SPEAKER)
            self.ring:SetAlpha(1)
        else
            self.ring:SetAlpha(0.55 + 0.45 * math.abs(math.sin(now * 5)))
        end
    end)
    f:Paint()
    table.insert(Portrait.all, f)
    return f
end

-- About how long a line takes to say.
function Portrait.Duration(text)
    local n = text and #text or 40
    return math.max(1.5, math.min(9, n * 0.065))
end

-- Every badge on screen pulses for `seconds`.
function Portrait.Talk(seconds)
    if not On() then return end
    local untilTime = GetTime() + (seconds or 2)
    for _, f in ipairs(Portrait.all) do
        if f:IsShown() and f:IsVisible() then
            f.talkUntil = untilTime
            f.icon:SetTexture(SPEAKING)
        end
    end
end

-- Pop-ups and the step box show a badge just as it speaks, so give
-- them a moment to appear first.
ns.On("DWARF_TALK", function(text)
    local seconds = Portrait.Duration(text)
    if C_Timer then C_Timer.After(0.05, function() Portrait.Talk(seconds) end) else Portrait.Talk(seconds) end
end)

function Portrait.UpdateAll()
    for _, f in ipairs(Portrait.all) do
        if not On() then f:Hide() elseif f.wanted ~= false then f:Show() end
    end
end
