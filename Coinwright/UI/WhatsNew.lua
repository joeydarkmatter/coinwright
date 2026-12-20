--[[
  Coinwright - What's in this version
  Shown once after each update: what's built, and what isn't yet.
  /coinwright new shows it again.
]]

local _, ns = ...

local WhatsNew = {}
ns.WhatsNew = WhatsNew

WhatsNew.version = "1.5.1"
WhatsNew.text = table.concat({
    "|cff2a6b1aFixed in 1.5.1 (from your report)|r",
    "- Gear no longer comes from other races' starting zones (no Northshire or Zephras Isle gear for a dwarf), from Forever's library book quests, or from holiday vendors. Other races' capitals count from level 12, and a zone counts from about its own level.",
    "- Items the Auction House has never shown you are no longer called \"best\": they count once a scan sees them.",
    "- Slots with nothing at your level say when the first item comes (\"The first comes at level 13: ...\").",
    "- Off hand: when your best main hand is a two-hander, it names it and says to put the shield away when you switch.",
    "- Gold target: Auction House gear counts only up to what's normal for your level. In the starting zones (below level 10) the target shows, but the arrow doesn't switch to farming: quests pay better there.",
    "- The profession trainer trip joins the route when the trainer is close by, and from level 10 even when it's further.",
    "- The feedback report hides old problems from earlier versions.",
    "",
    "|cff2a6b1aNew in 1.5.0: the Gear page (part 1 of the gear module)|r",
    "- Armory > Gear: your character in 3D (drag to turn it) with your slots around it, like the game's character window. Green tick: the best Coinwright can find for your level. Gold arrow: something better is out there (hover it to see what and where). Red: an empty slot.",
    "- Your stats, with the ones your spec wants most starred.",
    "- Slot by slot in plain words: the best item for your level, where it comes from (quest, dungeon boss, named monster, vendor, craft or Auction House), how many levels it stays the best, and what replaces it.",
    "- \"Check my gear\" (Gear page, Settings, the Character window, or /cw gear check) checks every slot now. A reminder pops up by itself when you level up or change spec and something better is out there. The Gear page keeps the history of every suggestion.",
    "- The game's own Character window (C) gets the same marks, and its slot tooltips say what's better. The Roster shows how many slots each character has at best.",
    "- \"Best\" is Coinwright's own list, not a website's: every quest, dungeon, vendor and Auction House item it can find, scored with your spec's stat weights. World drops in zones off your path point you to the Auction House.",
    "",
    "|cffa02020Not built yet (part 2, next):|r acting on a missing item: the arrow to the quest or dungeon (with prerequisite checks), the craft-or-farm prompt, wish lists for your alts with one-click mailing, the Auction House button that searches your gear and offers the buyout, and farming for the gold when you're short. Most world drops only count once an Auction House scan shows them.",
    "",
    "|cff2a6b1aNew in 1.4.0: professions, gold and gathering in the main arrow|r",
    "- From level 5, a pop-up suggests the best two professions for your class and race and says why. Accept and the arrow takes you to the nearest trainer first. Decline and you choose yourself. See it again any time: /cw professions, or Settings.",
    "- A gold target for your level: the spells marked Train (now and at your next visit), Auction House gear upgrades for your level, 20 food, 20 drink and 5 potions, the next profession rank, and savings for riding at 40. Your gold plus junk counts. See it with /cw gold.",
    "- Below 90% of the target, the arrow switches on the spot to the best gathering zone for your profession, and returns to the route at 100%. Without a gathering profession, the route favours quests that pay well instead.",
    "- On the way to a step, the arrow bends through herb and ore spots up to about a minute away, only when they lie towards where you're going. A spot is where a node CAN grow (addons can't see nodes): if it's empty, walk on and it clears itself.",
    "- The Speed / Gold / Gear sliders now start at 20% / 40% / 40%. Sliders you never moved change to the new default.",
    "",
    "|cffa02020Not built yet:|r crafted gear and dungeon boss gear as route steps (only quest rewards and Auction House finds count so far); the epic mount at 60 is in the Goals page, not the gold target; prices Coinwright has never seen are typical guesses until you scan; skinning has no detours (beasts move).",
    "",
    "|cff2a6b1aNew in 1.3.3:|r the trainer list marks spells you already have as \"stronger rank; you have it\" (the game's trainer doesn't name ranks).",
    "",
    "|cff2a6b1aNew in 1.3.2:|r",
    "- Bars: the game answers \"which spell is in this slot?\" without the spell, so Coinwright couldn't tell what was there. It now asks the game to search for the spell and compares icons too. Tracking spells (Find Treasure) stay off your bars.",
    "- The report's Action bars section now shows, slot by slot, what happened the last time Coinwright arranged them.",
    "- Quests where you gather items among monsters now count those monsters' level (The Perfect Stout waits until you're ready).",
    "- Quest rewards that all sell for nothing no longer say \"sells for the most (0)\".",
    "",
    "|cff2a6b1aFixed in 1.3.1: \"Set up my bars\" really works now|r",
    "- In a stance or form (a warrior's Battle Stance, a druid's forms, stealth), the game shows a different main bar. Coinwright filled the hidden one, so nothing seemed to happen. It now fills the bar you see, and arranges the new bar when you change stance.",
    "- After every change it says in chat exactly where each spell went (\"Rend: main bar, key 3\"), and those buttons glow gold for a few seconds.",
    "- Quest steps: \"Talk to\" no longer appears for monsters you have to kill, and each step shows its own progress.",
    "",
    "|cff2a6b1aNew in 1.3.0: your bars|r",
    "- \"Set up my bars\" now arranges them in the recommended layout: core spells from key 1, then cooldowns and utility; buffs on the bottom-left bar; food, drink, potions and bandages on the bottom-right bar. Your hearthstone stays in your bags.",
    "- Your own buttons that are in the way move to the side bars. Undo puts everything back; Reset to defaults builds the layout from scratch (Mentor page).",
    "- It runs by itself whenever you learn a spell (after the fight), and the consumables bar follows your bags. Key bindings are never changed.",
    "",
    "|cff2a6b1aNew in 1.3.0: your bags|r (the game's own bags, with Coinwright marks)",
    "- A coin on junk: a vendor pays more than the Auction House, nobody buys it there, it's grey, or it's soulbound gear worse than yours. At any vendor, one click on \"Sell junk\" sells it all.",
    "- A green arrow and the percent on upgrades for your spec. The tooltip says why (which stats) and how close it is to the best item Coinwright knows for that slot at your level.",
    "- Upgrades are put on by themselves (out of combat). Bind on Equip items ask first and give advice: wear it, or keep it to sell.",
    "",
    "|cff8a2a1aGood to know:|r \"Best known\" means the best Coinwright has seen for you: Auction House scans, rewards of quests near your level, your bags and what you wear. It isn't a full list of every item in the game. Switch any of this off under Settings > Bags & gear.",
    "",
    "|cff2a6b1aNew in 1.2.3 (from your report):|r",
    "- Ctrl+G is now saved properly (1.2.0 set it but the game refused to save it).",
    "- Gear advice no longer says \"fills an empty slot\" when you wear something there that has no stats for you. It says \"a big upgrade\" instead.",
    "- Selling grey junk now says how much it earned (it always said 0).",
    "",
    "|cff2a6b1aNew in 1.2.2:|r the dark shadow over the journal and pop-ups is gone: the page is plain and even. Small grey text is now dark, nothing is smaller than 12 points, and the Roster's help line no longer runs into the first character.",
    "",
    "|cff2a6b1aNew in 1.2.1: easy-to-read text|r",
    "- New lettering made for easy reading, also with dyslexia: Lexend everywhere (no fancy title letters). Prefer another? Settings > Looks & text > Font has Atkinson.",
    "- Bigger text: 130% to start, and the slider goes from 100% to 180%.",
    "- Near-black words on a plain light page, dark brown headings, and more space between lines.",
    "- The journal is bigger too, and buttons grow to fit their words.",
    "",
    "|cff2a6b1aNew in 1.2.0: a new look|r",
    "- A text size slider (Settings > Looks & text).",
    "- The game's own parchment and gold-trimmed frames on the journal, pop-ups and panels.",
    "- The journal's sections are now a side rail on the left, each with an icon. Drag the bottom-right corner to resize the window (/cw reset puts it back).",
    "- Coinwright's dwarf now talks: a small 3D dwarf from the game's own models moves as he speaks, on pop-ups, beside the guide's step and at the top of the journal. Switch it off under Settings > Looks & text.",
    "- Settings has six sections, a search box, a one-line explanation for every option and a Reset for each section.",
    "",
    "|cff2a6b1aClosed the guide by accident? Four ways back:|r",
    "- The green \"Resume guide\" tab on the left edge of your screen.",
    "- Left-click the coin by the minimap (Shift-click opens the journal).",
    "- Press Ctrl+G (if nothing else uses it; change it under Keybindings > AddOns).",
    "- Type /cw guide. The Hearth also has a big Resume card.",
    "",
    "|cff8a2a1aNot checked in the game yet:|r the dwarf model and its talking gestures, the resize grip, and Ctrl+G. If something looks wrong, a feedback report tells me what.",
    "",
    "|cff2a6b1aNew in 1.1.1:|r every Coinwright window fits on your screen. Long text scrolls (mouse wheel or the bar on the right), and every window has a close button (X, or Escape).",
    "",
    "|cff2a6b1aNew in 1.1.0: trainer advice and your bars|r",
    "- Beside the class trainer: every skill marked Train, Later or Skip for your spec, with a one-line reason. Skip and Later are greyed, never hidden.",
    "- The trainer button now buys only the skills marked Train. Level-up cards and the Hearth count only those too.",
    "- \"Set up my bars\" (Mentor page, trainer panel, /coinwright bars). Out of combat only, it puts core spells on keys 1-4, cooldowns on 5-8, utility on 9 and up, and buffs on the bottom-left bar. It only fills empty slots and never moves a button you placed.",
    "- No advice on what to press in combat. That stays your call.",
    "- Advice is written for Classic-style class kits and checked against Forever leveling guides. A spell it doesn't know is marked Train with \"no advice yet\", so new Forever spells are never hidden.",
    "",
    "|cff2a6b1aNew in 1.0.3 (tested on Questie's real Forever quests, levels 1-11, every race):|r",
    "- Your first quests count again (they were wrongly treated as grey below level 6).",
    "- No more trips to another race's start zone or another continent this early.",
    "- \"Talk to\" objectives (Camping 101, village elders) and items sold by merchants are now steps.",
    "- Elite quests like Hogger wait until you can solo them or have a group.",
    "- City hand-ins are saved up for one trip, and far hand-ins wait until they're on your way.",
    "",
    "|cff2a6b1aBuilt in 1.0:|r",
    "- Leveling route from level 1 to 60: pick-ups, objectives nearest first, hand-ins, then the best next quest hub, using every quest Questie knows.",
    "- Three modes (Blended, Dungeons only, Solo questing) and your Speed / Gold / Gear sliders, equal by default.",
    "- Dungeons inside the route: collect the quests, get ready, a ready-made LFG line, go in, clear it.",
    "- Errands on the way: repair, food and water, set your hearth, learn flight paths, class training, selling, mail.",
    "- Profile page per character: spec (read from your talents), end-game spec, danger, stat weights.",
    "- Armory: upgrade % for your spec on every tooltip, Auction House upgrade pop-ups after each scan, who can craft it.",
    "- Reward advice on every quest with a choice; auto accept and hand-in (off until you switch it on).",
    "- A pop-up suggests dropping quests that aren't worth it any more. It always asks first.",
    "",
    "|cff8a2a1aNot built yet (tell me which matters most):|r",
    "- Talent picks level by level (Mentor shows the build, you pick).",
    "- Boss order and loot notes inside dungeons.",
    "- Gathering detours along the path (gathering steps come after the current trip).",
    "- Marks in the quest log and on the world map.",
    "- \"Craftable\" only knows professions your characters have opened.",
    "",
    "|cff8a6a3aGood to know:|r Install Questie from CurseForge for the route. Time estimates start rough and learn from how long your quests really take.",
}, "\n")

function WhatsNew.Show()
    ns.Popup.Show({
        title = "What's in Coinwright " .. WhatsNew.version,
        text = WhatsNew.text,
        accept = "Open my route", onAccept = function() ns.Journal.Open("route") end,
        cancel = "Close",
    })
end

ns.On("PLAYER_READY", function()
    if not ns.db then return end
    if ns.db.settings.seenWhatsNew ~= WhatsNew.version then
        ns.db.settings.seenWhatsNew = WhatsNew.version
        C_Timer.After(8, function()
            if InCombatLockdown() then return end
            WhatsNew.Show()
        end)
    end
end)
