"""Records Coinwright's dwarf voice lines.

Coinwright's voice is an original synthetic voice: the open Piper
"northern_english_male" model (CC BY-SA 4.0, trained on the openly
licensed OpenSLR 83 recordings), spoken with Scottish pronunciation and
Scots wording, then aged and roughened with SoX so he sounds like an old
dwarf. No real actor or game voice is cloned. (Joey picked this as "G".)

Needs:  pip install piper-tts   and   sox (with Ogg Vorbis support)
Model:  https://huggingface.co/rhasspy/piper-voices/tree/main/en/en_GB/northern_english_male/medium
        (the .onnx and .onnx.json files), so that MODEL below points at the .onnx file.

Run:    python3 tools/make_voice.py          (records only new or changed lines)
        python3 tools/make_voice.py --all    (records every line again)
Writes: Coinwright/Sounds/*.ogg and Coinwright/Data/VoiceLines.lua
"""
import io
import os
import sys
import re
import subprocess
import tempfile
import wave

MODEL = os.environ.get("COINWRIGHT_VOICE_MODEL", "/tmp/voices/en_GB-northern_english_male-medium.onnx")
SPEAKER = None         # single-speaker model
ACCENT = "en-gb-scotland"
LENGTH = 1.15          # a touch slower, like an old dwarf

ROOT = os.path.join(os.path.dirname(__file__), "..", "Coinwright")
SOUNDS = os.path.join(ROOT, "Sounds")
LUA = os.path.join(ROOT, "Data", "VoiceLines.lua")

# Older and gruffer: a little deeper (-2 semitones), chesty, gravelly,
# a slight old-man waver, and a small stone hall.
SOX_EFFECTS = [
    "gain", "-6",
    "pitch", "-200",
    "bass", "+4", "150",
    "treble", "-3",
    "overdrive", "5", "12",
    "tremolo", "5.5", "5",
    "reverb", "8", "50", "20",
    "norm", "-1",
]

# Spoken-only Scots: the on-screen text stays easy to read, but he says
# these words the Scottish way.
SCOTS = {
    "well": "weel", "friend": "freend", "gold": "gowd", "and": "an'",
    "out": "oot", "about": "aboot", "down": "doon", "do": "dae",
    "know": "ken", "now": "noo", "house": "hoose", "yours": "yers", "no": "nae", "not": "no'",
}
OCH = "[[ ˈɔx ]]"


def spoken(text):
    def swap(m):
        word = m.group(0)
        new = SCOTS.get(word.lower())
        if not new:
            return word
        return new[0].upper() + new[1:] if word[0].isupper() else new
    text = re.sub(r"\b[A-Za-z]+\b(?!')", swap, text)
    return re.sub(r"\bOch\b", OCH, text)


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
        "Och, aye, that's the stuff! List it, lad, and watch the gold roll in!",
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
    "goals": [
        "Every dwarf needs somethin' tae save for. What's yours, lad?",
        "Right, let's count what ye've got and what ye still need.",
    ],
    "goalAdded": ["A fine goal! I'll write it in the ledger and keep ye honest."],
    "goalHalf": ["Halfway there, lad! Keep that purse fillin'!"],
    "goalReached": [
        "Ye've done it! Ye've got the gold! Off tae spend it, ye've earned it!",
        "Ha ha! The coin's all there! Go on, treat yerself!",
    ],
    "goalDone": ["Another goal in the bag! Och, I'm proud of ye, lad."],
    "travels": [
        "Where are we off tae, then? I know every road in Azeroth.",
        "Pick a place, lad, and I'll point the way.",
    ],
    "travelStart": [
        "Follow the arrow, lad! I'll tell ye when we're there.",
        "Right, this way! Mind yer feet.",
    ],
    "travelRoute": ["A wee tour of yer trainers! I'll take ye tae the nearest first."],
    "travelArrived": [
        "Here we are! That wasnae so hard, was it?",
        "We've arrived! Have a look around, lad.",
    ],
    "travelFar": ["That's across the sea, lad. Find yerself a boat or a zeppelin."],
    "travelStop": ["Fair enough. I'll put the map away."],
    "guideStart": [
        "Right, I've a plan for ye! Just follow the arrow and do as I say.",
        "Leave the thinkin' tae me, lad. Off we go!",
    ],
    "guideStepDone": [
        "That's that done! On tae the next.",
        "Well done, lad! Here's what's next.",
    ],
    "guideNothing": ["Nothin' left tae do for now. Go and have an ale, ye've earned it!"],
    "guideAsk": ["Ye're short a few materials, lad. Shall we buy them, or go and fetch them ourselves?"],
    "guideBuy": ["Buyin' it is! Quick and easy. Tae the auction house!"],
    "guideFarm": ["Farmin' it is! Free materials and a bit o' fresh air. Follow me!"],
    "craftPoint": [
        "There's a point! Keep hammerin', lad.",
        "Another point in the bag! Ye're gettin' good at this.",
    ],
    "craftNoPoint": ["Nae point that time. Don't fret, I'll sort out a better recipe."],
    "legNext": ["Right, next bit o' the road. Follow the arrow."],
    "legFly": ["Tae the flight master! Me old legs thank ye."],
    "legBoat": ["We're takin' the boat. Hold on tae yer beard!"],
    "legHearth": ["Use yer hearthstone, lad. Quickest way home."],
    "learnProf": ["Ye'll need tae learn the trade first. It's cheap, I promise."],
    "updateRemind": ["The game's been patched, lad! Best check for a new Coinwright before somethin' creaks."],
    "scanRemind": [
        "There's an auction house here, lad! Let's count the board before we do anythin' daft.",
        "Me prices are gettin' stale. Pop intae the auction house and press scan, would ye?",
    ],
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
    # Keep recordings whose words haven't changed, so approved clips stay as they are.
    previous = {}
    if os.path.exists(LUA) and "--all" not in sys.argv:
        for text, name in re.findall(r'\{ "((?:[^"\\]|\\.)*)", "([^"]+)" \}', open(LUA).read()):
            previous[name] = text.replace('\\"', '"').replace("\\\\", "\\")
    wanted = {"%s_%d.ogg" % (k, i) for k, v in LINES.items() for i in range(1, len(v) + 1)}
    for old in os.listdir(SOUNDS):
        if old.endswith(".ogg") and old not in wanted:
            os.remove(os.path.join(SOUNDS, old))
    recorded = 0

    lua = [
        "--[[ Coinwright - voice lines (generated by tools/make_voice.py; do not edit by hand)",
        "  Each line: { text, sound file }. The sound is Coinwright's own synthetic",
        "  dwarf voice (Piper northern_english_male model, CC BY-SA 4.0), aged with SoX. ]]",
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
                out = os.path.join(SOUNDS, name + ".ogg")
                if previous.get(name) != text or not os.path.exists(out):
                    synth(voice, cfg, spoken(text), raw)
                    subprocess.run(["sox", raw, "-r", "22050", "-c", "1", "-C", "5", out] + SOX_EFFECTS, check=True)
                    recorded += 1
                escaped = text.replace("\\", "\\\\").replace('"', '\\"')
                lua.append('        { "%s", "%s" },' % (escaped, name))
            lua.append("    },")
    lua.append("}")
    with open(LUA, "w") as f:
        f.write("\n".join(lua) + "\n")
    print("recorded", recorded, "of", sum(len(v) for v in LINES.values()), "lines in", os.path.abspath(SOUNDS))


if __name__ == "__main__":
    main()
