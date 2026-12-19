--[[
  Coinwright - The Dwarf
  Coinwright is a gruff, gold-loving dwarf. This file holds his sayings
  and his voice. Voice modes (Settings tab):
    "dwarf" - real dwarf voice clips that ship with the game
              (cheers, "Well met!", "No!", "Wait here"...), matched to his mood
    "tts"   - reads his words aloud with the game's text-to-speech, using
              the voices installed on your computer (no dwarf accent)
    "off"   - silent
]]

local _, ns = ...

local Dwarf = {}
ns.Dwarf = Dwarf

Dwarf.LINES = {
    sell = {
        "Aye, that's the stuff! List it, lad, and watch the gold roll in!",
        "By my beard, a fine one! Straight to the auction house wi' it!",
        "Now THAT'S worth sellin'! Off tae the auctioneer wi' ye!",
    },
    list = {
        "Fire up the forge! Craft it and list it, there's good gold in it!",
        "Hammer and anvil, lad! This one's worth makin' and sellin'!",
    },
    hold = {
        "Hold yer horses. Keep it a wee while and we'll see what the market says.",
        "Not yet, lad. Tuck it in yer pack and scan again later.",
    },
    keep = {
        "Keep that! Ye'll be needin' it tae sharpen yer skills.",
        "Don't ye dare sell that, it's for yer trainin'!",
    },
    craft = {
        "Don't sell it raw, ye daft beggar! Make somethin' worth more wi' it.",
        "Raw? Bah! Put it tae the forge and earn twice the coin.",
    },
    disenchant = {
        "Smash it doon tae dust! It's worth more in pieces.",
        "Give it tae yer enchanter, lad. The dust fetches more than the thing itself.",
    },
    vendor = {
        "Bah! The auction house won't pay for that. Sell it tae the merchant and be done.",
        "Not worth the walk, lad. Flog it tae the nearest vendor.",
    },
    thin = {
        "Barely a copper in it. Not worth the bother, if ye ask me.",
    },
    skip = {
        "That one's a loser, lad. Leave it be.",
    },
    unknown = {
        "I cannae price that yet. Go scan the auction house!",
    },
    scanDone = {
        "Done countin'! Every coin on that board is in me ledger now.",
    },
    scanStart = {
        "Right, let me count every auction on the board. Gimme a moment.",
    },
    floor = {
        "Hold the line, lad! Some fool is sellin' too cheap. We'll not stoop tae that.",
    },
    notWorth = {
        "Bah, the auction house is payin' peanuts today. Sell it tae a vendor.",
    },
    greeting = {
        "Welcome back! Let's see how much gold we can squeeze outta this lot.",
        "Ah, there ye are! Me ledger's been waitin'.",
    },
}

-- Dwarf voice clips already inside the game (FileDataIDs of the male dwarf
-- emote and NPC lines), so nothing is downloaded or bundled.
local CHEER    = { 540024, 540070, 540076 }
local CONGRATS = { 540065, 540058, 540039, 540042, 540063 }
local YES      = { 540047, 540062, 540022, 540044 }
local NO       = { 540054, 540056, 540040, 540074, 540083 }
local WAIT     = { 540023, 540031, 540060 }
local CHARGE   = { 540085, 540088 }
local GREET    = { 547893, 547899, 547905, 547907, 547901, 547895 }
local FAREWELL = { 547896, 547898, 547897, 547903 }
local VENDOR   = { 547902, 547900 }

Dwarf.CLIPS = {
    sell = CHEER, list = CONGRATS, scanDone = CONGRATS, scanStart = YES,
    craft = YES, hold = WAIT, keep = WAIT, disenchant = CHARGE,
    vendor = VENDOR, thin = NO, skip = NO, unknown = NO, notWorth = NO, floor = NO,
    greeting = GREET, farewell = FAREWELL,
}

local function Settings()
    return ns.db and ns.db.settings.dwarf
end

function Dwarf.Enabled()
    local s = Settings()
    return s and s.text
end

-- A random saying for a key, or nil when the dwarf is switched off.
function Dwarf.Line(key)
    if not Dwarf.Enabled() then return nil end
    local list = Dwarf.LINES[key]
    if not list then return nil end
    return list[math.random(#list)]
end

---------------------------------------------------------------------------
-- Text-to-speech
---------------------------------------------------------------------------
local VC = C_VoiceChat

function Dwarf.GetVoices()
    if not VC or not VC.GetTtsVoices then return {} end
    local ok, voices = pcall(VC.GetTtsVoices)
    return ok and voices or {}
end

function Dwarf.CanSpeak()
    return VC and VC.SpeakText and #Dwarf.GetVoices() > 0
end

-- The chosen voice, or the first one installed.
function Dwarf.GetVoice()
    local voices = Dwarf.GetVoices()
    local s = Settings()
    for _, v in ipairs(voices) do
        if s and v.voiceID == s.voice then return v end
    end
    return voices[1]
end

function Dwarf.VoiceMode()
    local s = Settings()
    return s and s.voiceMode or "dwarf"
end

local lastSpoken = 0
local function TooSoon(force)
    if not force and GetTime() - lastSpoken < 4 then return true end
    lastSpoken = GetTime()
    return false
end

-- Plays one of the game's own dwarf voice clips for a mood key.
function Dwarf.PlayClip(key, force)
    local clips = Dwarf.CLIPS[key]
    if not clips or Dwarf.VoiceMode() ~= "dwarf" or TooSoon(force) then return false end
    local ok, willPlay = pcall(PlaySoundFile, clips[math.random(#clips)], "Dialog")
    return ok and willPlay ~= false
end

-- Reads text aloud with text-to-speech. force skips the "not too often" limit.
function Dwarf.Speak(text, force)
    local s = Settings()
    if not text or not s or Dwarf.VoiceMode() ~= "tts" or not Dwarf.CanSpeak() then return false end
    if TooSoon(force) then return false end
    local voice = Dwarf.GetVoice()
    if not voice then return false end
    -- strip colour codes and icons
    text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "")
    if VC.StopSpeakingText then pcall(VC.StopSpeakingText) end
    local rate, volume = s.rate or -2, s.volume or 100
    -- Newer clients: (voiceID, text, rate, volume, overlap)
    local ok = pcall(VC.SpeakText, voice.voiceID, text, rate, volume, false)
    if not ok then
        -- Older clients: (voiceID, text, destination, rate, volume)
        local dest = Enum and Enum.VoiceTtsDestination and Enum.VoiceTtsDestination.LocalPlayback or 1
        ok = pcall(VC.SpeakText, voice.voiceID, text, dest, rate, volume)
    end
    return ok
end

-- Say a line for a key: returns the text (for showing) and voices it
-- (a dwarf clip or text-to-speech, depending on the setting).
function Dwarf.Say(key, force)
    local line = Dwarf.Line(key)
    if Dwarf.VoiceMode() == "dwarf" then
        if line or not Dwarf.Enabled() then Dwarf.PlayClip(key, force) end
    elseif line then
        Dwarf.Speak(line, force)
    end
    return line
end

-- Chat message in the dwarf's voice.
function Dwarf.Print(key)
    local line = Dwarf.Say(key)
    if line then ns.Print("|cffe0c080\"" .. line .. "\"|r") end
end

ns.On("PLAYER_READY", function()
    C_Timer.After(8, function()
        if Dwarf.Enabled() then
            local line = Dwarf.Line("greeting")
            ns.Print("|cffe0c080\"" .. line .. "\"|r")
        end
    end)
end)
