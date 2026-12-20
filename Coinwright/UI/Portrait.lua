--[[
  Coinwright - The talking dwarf
  A small live 3D dwarf from the game's own models, in a gold ring. When
  Coinwright speaks (a voice line, a chat line or a pop-up), every
  portrait on screen plays the game's talk gestures for about as long as
  the line takes to say, then goes back to standing.

  The dwarf is an old Kharanos greybeard by default; if the game can't
  show him, the next dwarf on the list is tried.
]]

local _, ns = ...
local Portrait = { all = {} }
ns.Portrait = Portrait

-- Dwarf NPCs (creature ids from the quest database), best first.
Portrait.CREATURES = { 1252, 1356, 1572, 2784, 727 } -- Senir Whitebeard, Prospector Stormpike, Thorgrum Borrelson, King Magni, a Mountaineer
local TALK = { 60, 60, 64, 65 } -- talk, talk, talk (exclaim), talk (question)
local IDLE = 0

local function On() return not ns.db or ns.db.settings.dwarf.portrait ~= false end

local function LoadDwarf(model, index)
    index = index or 1
    local id = Portrait.CREATURES[index]
    if not id then model.failed = true; model:GetParent():Hide(); return end
    model.index = index
    model:ClearModel()
    model:SetCreature(id)
    if model.SetPortraitZoom then model:SetPortraitZoom(0.85) end
    if model.SetCamDistanceScale then model:SetCamDistanceScale(1.1) end
end

local function PlayTalk(model)
    if (model.talkUntil or 0) > GetTime() then
        model:SetAnimation(TALK[math.random(#TALK)])
    else
        model.talkUntil = nil
        model:SetAnimation(IDLE)
    end
end

-- size: width and height in pixels. Returns the frame (hide/show it freely).
function Portrait.Create(parent, size)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(size, size)
    local back = f:CreateTexture(nil, "BACKGROUND")
    back:SetPoint("TOPLEFT", 3, -3); back:SetPoint("BOTTOMRIGHT", -3, 3)
    back:SetColorTexture(0.12, 0.08, 0.05, 1)
    local model = CreateFrame("PlayerModel", nil, f)
    model:SetPoint("TOPLEFT", 4, -4)
    model:SetPoint("BOTTOMRIGHT", -4, 4)
    local ring = f:CreateTexture(nil, "OVERLAY")
    ring:SetPoint("TOPLEFT", -size * 0.1, size * 0.1)
    ring:SetPoint("BOTTOMRIGHT", size * 0.1, -size * 0.1)
    ring:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    ring:SetTexCoord(0, 0.6, 0, 0.6)
    f.model = model
    model:SetScript("OnModelLoaded", function(self)
        if self.SetPortraitZoom then self:SetPortraitZoom(0.85) end
        self:SetAnimation(self.talkUntil and TALK[1] or IDLE)
    end)
    model:SetScript("OnAnimFinished", PlayTalk)
    f:SetScript("OnShow", function()
        if not On() then f:Hide() return end
        if not model.index then LoadDwarf(model, 1) end
        -- the game can't draw this dwarf: try the next one
        if model.GetModelFileID and C_Timer then
            C_Timer.After(1, function()
                if model.index and not model.failed and not model:GetModelFileID() then LoadDwarf(model, model.index + 1) end
            end)
        end
    end)
    table.insert(Portrait.all, f)
    return f
end

-- About how long a line takes to say.
function Portrait.Duration(text)
    local n = text and #text or 40
    return math.max(1.5, math.min(9, n * 0.065))
end

-- Every portrait on screen talks for `seconds`.
function Portrait.Talk(seconds)
    if not On() then return end
    local untilTime = GetTime() + (seconds or 2)
    for _, f in ipairs(Portrait.all) do
        if f:IsShown() and f:IsVisible() and not f.model.failed then
            local m = f.model
            local wasTalking = m.talkUntil
            m.talkUntil = untilTime
            if not wasTalking then m:SetAnimation(TALK[math.random(#TALK)]) end
        end
    end
end

-- Pop-ups and the step box show a portrait just as he speaks, so give
-- them a moment to appear first.
ns.On("DWARF_TALK", function(text)
    local seconds = Portrait.Duration(text)
    if C_Timer then C_Timer.After(0.05, function() Portrait.Talk(seconds) end) else Portrait.Talk(seconds) end
end)

function Portrait.UpdateAll()
    for _, f in ipairs(Portrait.all) do
        if not On() then f:Hide() elseif f.wanted ~= false and not f.model.failed then f:Show() end
    end
end
