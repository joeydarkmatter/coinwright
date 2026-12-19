"""Records Coinwright's dwarf voice lines.

Coinwright's voice is an original synthetic voice: one speaker of the
open LibriTTS Piper model (CC BY 4.0, trained on public-domain LibriVox
readings), spoken with Scottish pronunciation and then deepened and
roughened with SoX so he sounds like a dwarf. No real actor or game
voice is cloned.

Needs:  pip install piper-tts   and   sox (with Ogg Vorbis support)
Model:  https://github.com/rhasspy/piper/releases/download/v0.0.2/voice-en-us-libritts-high.tar.gz
        unpacked so that MODEL below points at the .onnx file.

Run:    python3 tools/make_voice.py
Writes: Coinwright/Sounds/*.ogg and Coinwright/Data/VoiceLines.lua
"""
import io
import os
import subprocess
import tempfile
import wave

MODEL = os.environ.get("COINWRIGHT_VOICE_MODEL", "/tmp/voices/en-us-libritts-high.onnx")
SPEAKER = 687          # a low male voice from the model
ACCENT = "en-gb-scotland"
LENGTH = 1.12          # a touch slower than normal speech

ROOT = os.path.join(os.path.dirname(__file__), "..", "Coinwright")
SOUNDS = os.path.join(ROOT, "Sounds")
LUA = os.path.join(ROOT, "Data", "VoiceLines.lua")

# Deeper (-3.5 semitones), chestier, a little gravel, a small stone hall.
SOX_EFFECTS = [
    "gain", "-8",
    "pitch", "-350",
    "bass", "+5", "180",
    "treble", "-3",
    "overdrive", "4", "12",
    "compand", "0.02,0.2", "-60,-60,-30,-15,0,-6", "-3",
    "reverb", "18", "50", "40",
    "norm", "-2",
]

# Every line Coinwright can say. key -> list of lines.
LINES = {
    "greeting": [
        "Welcome back! Let's see how much gold we can squeeze outta this lot.",
        "Ah, there ye are! Me ledger's been waitin'.",
        "Well met, friend! Coinwright, at yer service.",
    ],
    "farewell": [
        "Off ye go then. Mind yer purse!",
        "Farewell, lad. I'll keep the ledger warm.",
        "Back tae work wi' ye. There's gold out there!",
    ],
    "sell": [
        "Aye, that's the stuff! List it, lad, and watch the gold roll in!",
        "By my beard, a fine one! Straight tae the auction house wi' it!",
        "Now that's worth sellin'! Off tae the auctioneer wi' ye!",
    ],
    "list": [
        "Fire up the forge! Craft it and list it, there's good gold in it!",
        "Hammer and anvil, lad! This one's worth makin' and sellin'!",
    ],
    "hold": [
        "Hold yer horses. Keep it a wee while and we'll see what the market says.",
        "Not yet, lad. Tuck it in yer pack and scan again later.",
    ],
    "keep": [
        "Keep that! Ye'll be needin' it tae sharpen yer skills.",
        "Don't ye dare sell that. It's for yer trainin'!",
    ],
    "craft": [
        "Don't sell it raw, ye daft beggar! Make somethin' worth more wi' it.",
        "Raw? Bah! Put it tae the forge and earn twice the coin.",
    ],
    "disenchant": [
        "Smash it doon tae dust! It's worth more in pieces.",
        "Give it tae yer enchanter, lad. The dust fetches more than the thing itself.",
    ],
    "vendor": [
        "Bah! The auction house won't pay for that. Sell it tae the merchant and be done.",
        "Not worth the walk, lad. Flog it tae the nearest vendor.",
    ],
    "thin": ["Barely a copper in it. Not worth the bother, if ye ask me."],
    "skip": ["That one's a loser, lad. Leave it be."],
    "unknown": ["I cannae price that yet. Go scan the auction house!"],
    "scanStart": ["Right, let me count every auction on the board. Gimme a moment."],
    "scanDone": ["Done countin'! Every coin on that board is in me ledger now."],
    "scanCooldown": ["Patience, lad! They only let us count the whole board every fifteen minutes."],
    "notWorth": ["Bah, the auction house is payin' peanuts today. Sell it tae a vendor."],
    "caution": ["Hold on there! That's no' what I'd do wi' it. Are ye sure?"],
    "priceSet": ["There. I've set a fair price, just under the cheapest. Press post when ye're ready."],
    "marketReady": ["Ye've got goods fit tae list, lad! Look for the stars."],
    "marketNone": ["Nothin' worth listin' right now. Keep, craft or vendor as I've marked."],
    "ahOpen": ["Ah, the auction house! Press the scan button and I'll count the board for ye."],
    "merchant": ["A merchant, eh? I'll jot doon his prices while ye browse."],
    "professionOpen": ["Let's see what this trade of yours is worth."],
    "recipeLearned": ["A new recipe! I'll write it in the ledger."],
    "levelUp": ["Ye've grown stronger, lad! Let's see if there's new trainin' for ye."],
    "trainReady": ["Ye're ready for a new rank! Off tae yer trainer wi' ye."],
    "auctionSold": ["Ha! Somethin' sold! More gold for the coffers!"],
    "auctionExpired": ["Bah, an auction came back unsold. I've made a note of it."],
    "roster": ["Here's all yer kin, and every coin they carry."],
    "settings": ["Fiddlin' wi' the rules, eh? Mind ye don't get greedy."],
    "notWritten": ["That chapter's no' written yet. Soon, lad, soon."],
}


def synth(voice, cfg, text, path):
    buf = io.BytesIO()
    with wave.open(buf, "wb") as w:
        voice.synthesize_wav(text, w, syn_config=cfg)
    with open(path, "wb") as f:
        f.write(buf.getvalue())


def main():
    from piper import PiperVoice
    from piper.config import SynthesisConfig

    voice = PiperVoice.load(MODEL)
    voice.config.espeak_voice = ACCENT
    cfg = SynthesisConfig(speaker_id=SPEAKER, length_scale=LENGTH)
    os.makedirs(SOUNDS, exist_ok=True)
    for old in os.listdir(SOUNDS):
        if old.endswith(".ogg"):
            os.remove(os.path.join(SOUNDS, old))

    lua = [
        "--[[ Coinwright - voice lines (generated by tools/make_voice.py; do not edit by hand)",
        "  Each line: { text, sound file }. The sound is Coinwright's own synthetic",
        "  dwarf voice (Piper LibriTTS model, CC BY 4.0), deepened with SoX. ]]",
        "",
        "local _, ns = ...",
        "",
        "ns.VoiceLines = {",
    ]
    with tempfile.TemporaryDirectory() as tmp:
        for key, texts in LINES.items():
            lua.append("    %s = {" % key)
            for i, text in enumerate(texts, 1):
                name = "%s_%d" % (key, i)
                raw = os.path.join(tmp, name + ".wav")
                synth(voice, cfg, text, raw)
                out = os.path.join(SOUNDS, name + ".ogg")
                subprocess.run(["sox", raw, "-r", "22050", "-c", "1", "-C", "4", out] + SOX_EFFECTS, check=True)
                escaped = text.replace("\\", "\\\\").replace('"', '\\"')
                lua.append('        { "%s", "%s" },' % (escaped, name))
            lua.append("    },")
    lua.append("}")
    with open(LUA, "w") as f:
        f.write("\n".join(lua) + "\n")
    print("wrote", sum(len(v) for v in LINES.values()), "lines to", os.path.abspath(SOUNDS))


if __name__ == "__main__":
    main()
