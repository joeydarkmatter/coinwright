--[[
  Coinwright - The voice
  Coinwright speaks with "voice E" (Joey's pick, 2026-12-21): its own
  synthetic American voice, a sharp raid-leader style, in plain English.
  It replaced the old dwarf voice everywhere. Lines live in
  Data/VoiceLines.lua, each with a recording in Sounds/.
  (The module keeps its old name, ns.Dwarf, so the rest of the code didn't change.)

  Voice modes (Settings):
    "coinwright" - Coinwright's own recorded voice
    "tts"        - the game's text-to-speech with your computer's voices
    "off"        - silent
]]

local _, ns = ...

local Dwarf = {}
ns.Dwarf = Dwarf

local SOUND_PATH = "Interface\\AddOns\\Coinwright\\Sounds\\"

local function Settings()
    return ns.db and ns.db.settings.dwarf
end

function Dwarf.Enabled()
    local s = Settings()
    return s and s.text
end

function Dwarf.VoiceMode()
    local s = Settings()
    local mode = s and s.voiceMode or "coinwright"
    if mode == "dwarf" or mode == "game" then mode = "coinwright" end -- older settings: the dwarf voice is gone
    return mode
end

-- Picks a random line for a key. Returns text, sound file name.
local function Pick(key)
    local list = ns.VoiceLines and ns.VoiceLines[key]
    if not list or #list == 0 then return nil end
    local entry = list[math.random(#list)]
    Dwarf.lastPick = { key = key, text = entry[1] }
    return entry[1], entry[2]
end

-- A line of text for a key (nil when spoken lines are switched off).
function Dwarf.Line(key)
    if not Dwarf.Enabled() then return nil end
    return (Pick(key))
end

---------------------------------------------------------------------------
-- Playing sound
---------------------------------------------------------------------------
local lastSpoken, currentHandle = -999, nil

local function Ready(force)
    if not force and GetTime() - lastSpoken < 2.5 then return false end
    lastSpoken = GetTime()
    if currentHandle and StopSound then pcall(StopSound, currentHandle, 200) end
    currentHandle = nil
    return true
end

local function PlayFile(file)
    local ok, willPlay, handle = pcall(PlaySoundFile, file, "Dialog")
    if ok and willPlay then currentHandle = handle end
    return ok and willPlay and true or false
end

-- Text-to-speech
local VC = C_VoiceChat

function Dwarf.GetVoices()
    if not VC or not VC.GetTtsVoices then return {} end
    local ok, voices = pcall(VC.GetTtsVoices)
    return ok and voices or {}
end

function Dwarf.GetVoice()
    local voices = Dwarf.GetVoices()
    local s = Settings()
    for _, v in ipairs(voices) do
        if s and v.voiceID == s.voice then return v end
    end
    return voices[1]
end

local function SpeakTTS(text)
    local voice = Dwarf.GetVoice()
    if not voice or not VC or not VC.SpeakText then return false end
    text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "")
    if VC.StopSpeakingText then pcall(VC.StopSpeakingText) end
    local s = Settings()
    local rate, volume = s.rate or -2, s.volume or 100
    local ok = pcall(VC.SpeakText, voice.voiceID, text, rate, volume, false)
    if not ok then
        local dest = Enum and Enum.VoiceTtsDestination and Enum.VoiceTtsDestination.LocalPlayback or 1
        ok = pcall(VC.SpeakText, voice.voiceID, text, dest, rate, volume)
    end
    return ok
end

-- The game's own text-to-speech, for words voice E has no recording of.
function Dwarf.SpeakText(text)
    if Dwarf.VoiceMode() == "off" or not text then return false end
    return SpeakTTS(text)
end

-- Voices one line. Returns true if something played.
local function Voice(key, text, file, force)
    local mode = Dwarf.VoiceMode()
    if mode == "off" or not Ready(force) then return false end
    if mode == "coinwright" and file then
        return PlayFile(SOUND_PATH .. file .. ".ogg")
    elseif mode == "tts" and text then
        return SpeakTTS(text)
    end
    return false
end

-- Says a line for a key: voices it and returns the text to show
-- (text is nil when spoken lines are switched off; the voice can still be heard).
-- force: play even if he spoke a moment ago (for things you clicked).
function Dwarf.Say(key, force)
    local text, file = Pick(key)
    if not text then return nil end
    local played = Voice(key, text, file, force)
    if played or Dwarf.Enabled() then ns.Fire("DWARF_TALK", text) end
    return Dwarf.Enabled() and text or nil
end

-- Says a line and also writes it in chat.
function Dwarf.Print(key, force)
    local line = Dwarf.Say(key, force)
    if line then ns.Print("|cffe0c080\"" .. line .. "\"|r") end
    return line
end

-- Just the voice, no text.
function Dwarf.PlayClip(key, force)
    local text, file = Pick(key)
    local played = Voice(key, text, file, force)
    if played then ns.Fire("DWARF_TALK", text) end
    return played
end

---------------------------------------------------------------------------
-- The assistant reacting to what you do
---------------------------------------------------------------------------
ns.On("PLAYER_READY", function()
    C_Timer.After(8, function() Dwarf.Print("greeting") end)
end)

ns.RegisterEvent("PLAYER_LEVEL_UP", function()
    C_Timer.After(2, function() Dwarf.Print("levelUp") end)
end)

ns.RegisterEvent("MERCHANT_SHOW", function() Dwarf.Say("merchant") end)

ns.RegisterEvent("NEW_RECIPE_LEARNED", function()
    C_Timer.After(1, function() Dwarf.Print("recipeLearned") end)
end)

ns.On("AH_OPENED", function()
    C_Timer.After(0.5, function() Dwarf.Say("ahOpen") end)
end)

ns.RegisterEvent("TRADE_SKILL_SHOW", function()
    C_Timer.After(0.5, function() Dwarf.Say("professionOpen") end)
end)

ns.On("AUCTION_RESULT", function(kind)
    Dwarf.Print(kind == "sold" and "auctionSold" or "auctionExpired")
end)

-- A profession becomes ready to train its next rank
local readyBefore = {}
ns.On("CHARACTER_UPDATED", function(key, rec)
    if not rec or key ~= ns.currentKey then return end
    for _, prof in ipairs(rec.professions or {}) do
        local _, state = ns.ProfessionData.GetTrainingHint(prof.rank, prof.maxRank, rec.level)
        local id = prof.skillLine or prof.name
        if state == "ready" and readyBefore[id] == false then
            Dwarf.Print("trainReady")
            ns.Print("Open the Travels page (/coinwright travel) and I'll guide you to your trainer.")
        end
        readyBefore[id] = state == "ready"
    end
end)
