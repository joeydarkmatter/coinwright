"""Records Coinwright's voice lines.

Coinwright's voice is "voice E", picked by Joey on 2026-12-21: the open
Piper "en_US-kristin-medium" model (public domain), a touch quicker
(length_scale 0.88), with a little presence EQ, a compressor and loudness
levelling in ffmpeg, so she sounds like a sharp raid leader on voice chat.
No real person or game voice is cloned. It replaces the old dwarf voice
everywhere, in plain American English.

Needs:  pip install piper-tts   and   ffmpeg (with libvorbis)
Model:  https://huggingface.co/rhasspy/piper-voices/tree/main/en/en_US/kristin/medium
        (the .onnx and .onnx.json files), so that MODEL below points at the .onnx file.

Run:    python3 tools/make_voice.py          (records only new or changed lines)
        python3 tools/make_voice.py --all    (records every line again)
Writes: Coinwright/Sounds/*.ogg and Coinwright/Data/VoiceLines.lua
"""
import io
import os
import re
import subprocess
import sys
import tempfile
import wave

MODEL = os.environ.get("COINWRIGHT_VOICE_MODEL", "/tmp/voices/en_US-kristin-medium.onnx")
LENGTH = 0.88
FILTER = "equalizer=f=3000:t=q:w=1:g=3,acompressor=threshold=0.15:ratio=3:attack=5:release=80,loudnorm=I=-16:TP=-1.5"

ROOT = os.path.join(os.path.dirname(__file__), "..", "Coinwright")
SOUNDS = os.path.join(ROOT, "Sounds")
LUA = os.path.join(ROOT, "Data", "VoiceLines.lua")

# Every line Coinwright can say. key -> list of lines.
LINES = {
    # --- around town and the auction house
    "greeting": [
        "Welcome back. Let's level up and make some gold.",
        "Good to see you. Your plan is ready when you are.",
        "Coinwright here. Let's get to work.",
    ],
    "farewell": [
        "Good session. See you next time.",
        "Logging off? Nice work today.",
        "Take a break. Your plan will be waiting.",
    ],
    "sell": [
        "That one sells well. List it on the Auction House.",
        "Good find. Put it on the Auction House.",
        "That's worth selling. Off to the auctioneer.",
    ],
    "list": [
        "Craft it and list it. There's good gold in this one.",
        "This one's worth making and selling.",
    ],
    "hold": [
        "Hold on to it for now. We'll check the market again later.",
        "Not yet. Keep it and scan again later.",
    ],
    "keep": [
        "Keep that. You need it to level your profession.",
        "Don't sell that one. It's for your training.",
    ],
    "craft": [
        "Don't sell it raw. Craft it into something worth more.",
        "Raw sells cheap. Craft it first and earn twice as much.",
    ],
    "disenchant": [
        "Disenchant it. The dust is worth more.",
        "Send it to your enchanter. It's worth more as materials.",
    ],
    "vendor": [
        "The Auction House won't pay for that. Sell it to a vendor.",
        "Not worth the walk. Sell it to the nearest vendor.",
    ],
    "thin": ["Barely a copper in it. Not worth the time."],
    "skip": ["Skip that one. It won't sell."],
    "unknown": ["I can't price that yet. Scan the Auction House first."],
    "scanStart": ["Scanning the Auction House. Give me a moment."],
    "scanDone": ["Scan done. Every price is up to date."],
    "scanCooldown": ["Hang on. The full scan only works every fifteen minutes."],
    "notWorth": ["The Auction House is paying too little today. Sell it to a vendor."],
    "caution": ["Wait. That's not what I'd do with it. Are you sure?"],
    "priceSet": ["Price set, just under the cheapest. Post it when you're ready."],
    "marketReady": ["You've got items worth listing. Look for the stars."],
    "marketNone": ["Nothing worth listing right now. Keep, craft or vendor as marked."],
    "ahOpen": ["Auction House. Press scan and I'll check every price."],
    "merchant": ["A vendor. I'll note the prices while you shop."],
    "professionOpen": ["Let's see what your profession can make."],
    "recipeLearned": ["New recipe learned. I've added it to the plan."],
    "levelUp": ["Level up. Nice work. Let's check your trainer."],
    "trainReady": ["You're ready for the next rank. Head to your trainer."],
    "auctionSold": ["Something sold. More gold in the bank."],
    "auctionExpired": ["An auction came back unsold. I've made a note."],
    "roster": ["Here are all your characters and their gold."],
    "settings": ["Settings. Change anything you like."],
    "notWritten": ["That part isn't built yet. Coming soon."],
    "goals": [
        "Everyone needs something to save for. What's yours?",
        "Let's see what you have and what you still need.",
    ],
    "goalAdded": ["Goal added. I'll keep track of it."],
    "goalHalf": ["Halfway there. Keep it up."],
    "goalReached": [
        "You did it. The gold is all there. Go spend it.",
        "Goal reached. Treat yourself.",
    ],
    "goalDone": ["Another goal done. Great work."],
    # --- travel and the guide
    "travels": [
        "Where to? I know the way.",
        "Pick a place and I'll point the way.",
    ],
    "travelStart": [
        "Follow the arrow. I'll tell you when we're there.",
        "This way. Follow the arrow.",
    ],
    "travelRoute": ["A tour of your trainers. Nearest one first."],
    "travelArrived": [
        "We're here.",
        "You've arrived. Have a look around.",
    ],
    "travelFar": ["That's across the sea. Take a boat or a zeppelin."],
    "travelStop": ["Okay. Arrow off."],
    "guideStart": [
        "Your plan is ready. Follow the arrow.",
        "Let's go. Follow the arrow.",
    ],
    "guideStepDone": [
        "Done. On to the next one.",
        "Nice. Here's what's next.",
    ],
    "guideNothing": ["Nothing left to do for now. Take a break, you earned it."],
    "guideAsk": ["You're short on materials. Buy them, or farm them yourself?"],
    "guideBuy": ["Buying it is. Quick and easy. To the Auction House."],
    "guideFarm": ["Farming it is. Free materials. Follow me."],
    "craftPoint": [
        "Skill point. Keep going.",
        "Another point. You're getting good at this.",
    ],
    "craftNoPoint": ["No point that time. I'll find a better recipe."],
    "legNext": ["Next leg. Follow the arrow."],
    "legFly": ["To the flight master."],
    "legBoat": ["We're taking the boat."],
    "legHearth": ["Use your hearthstone. It's the quickest way back."],
    "learnProf": ["You need to learn the profession first. It's cheap."],
    "updateRemind": ["The game was patched. Check for a new Coinwright."],
    "scanRemind": [
        "There's an Auction House here. Let's scan before we do anything else.",
        "My prices are getting old. Pop into the Auction House and press scan.",
    ],
    # --- the action bars: procs (spoken again every few seconds until used)
    "procOverpower": ["Overpower is up! Hit it now!", "Overpower! Go, go, go!"],
    "procRevenge": ["Revenge is up! Hit it!"],
    "procRiposte": ["Riposte! Hit it now!"],
    "procMongoose": ["Mongoose Bite! Bite now!"],
    "procCounterattack": ["Counterattack is up! Hit it!"],
    "procShadowTrance": ["Shadow Trance! Instant Shadow Bolt!"],
    "procGeneric": ["It's lit up! Use it now!"],
    "comboFive": ["Five points! Finish him!", "Five points! Use your finisher!"],
    # --- before the pull (spoken when you target an enemy, again each minute until fixed)
    "buffBattleShout": ["Hold up. Battle Shout is down. Shout before you pull!"],
    "buffFortitude": ["Hold up. Fortitude is missing. Buff up before you pull!"],
    "buffInnerFire": ["Hold up. Inner Fire is down. Cast it before you pull!"],
    "buffIntellect": ["Hold up. Arcane Intellect is missing. Buff up first!"],
    "buffArmor": ["Hold up. Your armor spell is down. Cast it before you pull!"],
    "buffDemonSkin": ["Hold up. Demon armor is down. Cast it before you pull!"],
    "buffMark": ["Hold up. Mark of the Wild is missing. Buff up first!"],
    "buffThorns": ["Hold up. Thorns is down. Cast it before you pull!"],
    "buffShield": ["Hold up. Lightning Shield is down. Cast it first!"],
    "buffWeapon": ["Hold up. Your weapon buff is missing. Put it on before you pull!"],
    "buffBlessing": ["Hold up. No blessing. Bless yourself before you pull!"],
    "buffAspect": ["Hold up. No aspect. Turn one on before you pull!"],
    "buffPoison": ["Hold up. Your weapons have no poison. Apply it first!"],
    "buffMissing": ["Hold up. You're missing a buff. Check the ribbon before you pull!"],
    "lowBandages": ["Bandages are running low. Make or buy more soon."],
    "lowWater": ["Water is running low. Restock at the next vendor."],
    "lowAmmo": ["Ammo is running low. Restock before you run dry."],
    "lowShards": ["Soul shards are low. Drain Soul something soon."],
    # --- after the kill (spoken again every ten seconds until you sit down)
    "afterDrink": ["Nice kill! Drink up, we move in twenty.", "Good pull. Drink up, then we go."],
    "afterEat": ["Nice kill! Eat up, then go!", "Good pull. Eat something, then we move."],
    "afterBandage": ["Nice kill! Bandage up, then go!"],
    "afterRest": ["Nice kill! Take a breather, then go."],
    "readyPull": ["You're topped off. Ready to pull."],
    # --- the action bars themselves
    "barsOn": ["New action bars are on. Same keys on every character."],
    # --- the route: each new step, by kind (read aloud when a step starts)
    "stepPickup": ["Next up: grab a new quest.", "New quest to pick up. Let's go."],
    "stepKill": ["Next up: quest objectives. Let's clear them.", "Objectives next. Pull them one at a time."],
    "stepTurnin": ["Next up: hand it in.", "Quest's done. Let's turn it in."],
    "stepTrain": ["Next up: train your new skills.", "Trainer time. Grab your new spells."],
    "stepGather": ["Next up: gathering. Follow the arrow.", "Gathering run next. Grab everything on the loop."],
    "stepCraft": ["Next up: crafting. Let's level that skill.", "Crafting next. Make the skill-ups."],
    "stepBuy": ["Next up: buy what you need.", "Shopping stop next."],
    "stepSell": ["Next up: sell your loot.", "Time to sell. Clear those bags."],
    "stepTravel": ["Next up: travel. Follow the arrow.", "On the move. Follow the arrow."],
    "stepDungeon": ["Next up: the dungeon. Find a group.", "Dungeon time. Let's get a group."],
    "stepRepair": ["Next up: repair your gear."],
    "stepRestock": ["Next up: restock food and water."],
    "stepMail": ["Next up: check your mail."],
    "stepFlight": ["Next up: grab this flight path."],
    "stepHearth": ["Next up: set your hearthstone here."],
    "stepLearn": ["Next up: learn a new profession."],
    "stepGeneric": ["Next step is up. Check the box.", "New step. Take a look."],
    "dungeonAsk": ["A dungeon fits your route. Want to add it?"],
    # --- the supply belt (again once a minute until it's fixed)
    "lowFood": ["Food is running low. Restock at the next vendor."],
    "lowPotions": ["You're low on healing potions. Grab a few."],
    "bagsFull": ["Bags are almost full. Let's sell on the way."],
    "repairNow": ["Gear's breaking. Repair before the next pull."],
    "fixOnWay": ["There's a vendor on the way. I can add the stop."],
    # --- camping
    "campHere": ["Good spot. Camp, eat, and we roll."],
    "campLow": ["Camp buffs are running low. Ten minutes left."],
    "campFireOut": ["The campfire is out. You can build a new one."],
    "sleepingBag": ["Before you log off, lay out your sleeping bag."],
    # --- mail for your other characters
    "mailReady": ["Mail for your alt is ready. Press send."],
    "mailWaiting": ["Your other character sent you mail. Grab it at the mailbox."],
}


def synth(voice, cfg, text, path):
    with wave.open(path, "wb") as w:
        voice.synthesize_wav(text, w, syn_config=cfg)


def main():
    from piper import PiperVoice
    from piper.config import SynthesisConfig

    voice = PiperVoice.load(MODEL)
    cfg = SynthesisConfig(length_scale=LENGTH)
    os.makedirs(SOUNDS, exist_ok=True)
    # Keep recordings whose words haven't changed, so approved clips stay as they are.
    previous = {}
    if os.path.exists(LUA) and "--all" not in sys.argv:
        src = open(LUA).read()
        if "kristin" in src:  # only reuse clips already in voice E
            for text, name in re.findall(r'\{ "((?:[^"\\]|\\.)*)", "([^"]+)" \}', src):
                previous[name] = text.replace('\\"', '"').replace("\\\\", "\\")
    wanted = {"%s_%d.ogg" % (k, i) for k, v in LINES.items() for i in range(1, len(v) + 1)}
    for old in os.listdir(SOUNDS):
        if old.endswith(".ogg") and old not in wanted:
            os.remove(os.path.join(SOUNDS, old))
    recorded = 0

    lua = [
        "--[[ Coinwright - voice lines (generated by tools/make_voice.py; do not edit by hand)",
        "  Each line: { text, sound file }. The sound is Coinwright's own synthetic",
        "  voice E (Piper en_US-kristin-medium model, public domain), levelled with ffmpeg. ]]",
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
                    synth(voice, cfg, text, raw)
                    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", raw, "-af", FILTER,
                                    "-ar", "44100", "-ac", "1", "-c:a", "libvorbis", "-q:a", "4", out], check=True)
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
