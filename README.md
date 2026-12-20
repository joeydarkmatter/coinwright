# Coinwright

*A Ledger of Coin & Craft* — a World of Warcraft: Forever addon that helps you
make gold with your professions, shown as an old parchment scroll.

## The leveling route (1.0.0)

Pick your spec once and Coinwright leads you from level 1 to 60, blending
quests, dungeons, gear, errands and gold. **Needs the free Questie addon from
CurseForge** (it installs QuestieDB, the quest database Coinwright reads while
you play; Coinwright never ships that data).

- **Wayfinder > Route**: the current trip step by step, Start/Pause, Skip, and
  "Review quests to drop".
- **Wayfinder > Profile** (per character): leveling spec (read from your
  talents), end-game spec, mode (Blended, Dungeons only, Solo questing),
  Speed / Gold / Gear sliders (equal by default), danger, auto accept and
  hand-in (off by default; hold Shift to skip once), drop-quest pop-ups,
  gathering steps, and stat weights.
- **Armory**: what you wear scored for your spec, and the wanted list:
  upgrades any Auction House scan saw (world drops too), with price and who can
  craft them. Item tooltips show "+12% for Shadow".
- The route: hand in and pick up everything here, objectives nearest first
  (with a loop of spots on the arrow), hand-ins, then the best next hub, scored
  by XP, gold and gear per minute and nudged towards the zones your faction's
  guides use at your level (Data/Zones.lua). Dungeons that beat questing get a
  trip of their own: collect the quests, get ready, an LFG line to copy, go in,
  clear it. Errands fit around it: repair, food and water, hearth, flight
  paths, class training, selling, mail.
- Reward advice on every quest with a choice of rewards.
- Not built yet: talent picks per level, boss/loot notes, gathering detours,
  quest log and map marks; "craftable" only knows professions your characters
  have opened. `/coinwright new` lists this in game.

## The hub (0.9.0)

Coinwright is now a hub of modules. Each module is a bookmark tab down the
right edge of the scroll, and each one (except Hearth and Settings) can be
switched off in Settings.

| Tab | What it does |
| --- | --- |
| Hearth | Home page: your road to 60, XP pace, and the dwarf's one best next step with a short list of others |
| Wayfinder | The GPS guide and travel arrow, plus Dungeons: every dungeon by level and your 5-per-hour entries |
| Mentor | Your class trainer's list (read when you talk to them), what's new each level and its cost, talent builds per class |
| Workshop | Your professions and when to train next |
| Ledger | Market (Auction House advice) and Goals (gold goals, now including dual spec) |
| Roster | All your characters |
| Settings | Module switches, selling rules and options |

Also new: a **level-up card** with what's new at your trainer, talent
points and dungeons that just opened up; a **Train all** button on the
class trainer (one click by you); and **selling grey junk and repairing**
when you open a vendor (each with an on/off switch, plus a repair limit).

**Send feedback to Claude** (0.9.1): a button on the Hearth and in Settings,
or `/coinwright report`, opens one box with everything a helper needs:
your note, versions, character, trainer list, suggestions, what Coinwright
said lately, errors and the guide plan. Type a note, press Select all,
Ctrl+C, and paste it in the chat. From 0.9.2 a pop-up offers the report every 30 minutes (Settings: 15, 30, 60, 120 or off; never in combat). The report opens already selected, so it is one click plus Ctrl+C: addons are not allowed to write to the clipboard themselves.

Armory (gear), War Council (raid prep), Battlefield (PvP) and Standing
(reputation and Legacy) are planned and listed in Settings as coming soon.

## What it does today (Chapters I to IV)

- **Knows your character by itself.** Name, level, race, class, faction, gold
  and the zone you're in. Nothing to set up.
- **Knows your professions.** Main professions and secondary skills
  (Cooking, Fishing, First Aid), your skill points, your rank
  (Apprentice, Journeyman, Expert, Artisan) and when you can train the next rank.
- **Remembers every character.** Log in on an alt and Coinwright switches to that
  character's professions. The **Roster** page lists all of them with their gold.
- **Gives simple advice.** For example, which gathering profession pairs well with
  your crafting one.
- **Scans the Auction House.** Press **Coinwright Scan** on the Auction House
  window and it reads every auction at once. Blizzard allows that once every
  15 minutes. Anything you search for at the Auction House also updates its price.
- **Learns vendor prices** whenever you open a merchant (thread, vials, flux...).
- **Copies your recipes** when you open a profession window, so it knows what
  you can make and what each recipe needs. This works for every alt.
- **Craft or sell raw?** The **Market** tab lists the materials in your bags,
  what they're worth raw, and whether crafting them (on this character or an alt)
  earns more. It also lists your most profitable crafts.
- **Selling labels.** Every craft and every item in your bags gets one plain label:

  | Label | Means |
  | --- | --- |
  | **★ LIST IT! ★** | Passes every rule: at least 20% profit (and 50s per item for crafts), keeps 1.5x the vendor price, and seen selling in 2+ scans. Rows glow green and sort to the top |
  | **Keep for now** | Almost there: seen in only one scan, or today's price is under what it cost to make plus your margin |
  | **Thin** | Profitable, but by too little: one undercut would wipe it out |
  | **Not worth it** | Under 5% profit or a loss (hidden unless you press *Show all*) |
  | **Use for crafting** | This material earns more crafted (on you or an alt) than sold as is |
  | **Keep (skill-up)** | Needed for one of your cheapest skill-up recipes |
  | **Disenchant** | Its enchanting materials are worth 10%+ more than selling it (says which alt to send it to) |
  | **Vendor it** | The Auction House pays less than 1.5x the vendor, or it has expired 3 times for you |

  Profit counts the 5% cut (15% at the goblin auction houses), the listing deposit
  you lose when an auction expires, and a 1 copper undercut. Crafts earning under
  5g per batch of 5 are hidden. Every number can be changed on the **Settings** tab.
- **Right-click to sell.** With the Auction House open, right-click an item in
  Coinwright's Market list or profession panel. It's placed in the Auction House
  sell screen, and for materials Coinwright waits for the live listings and fills
  in 1 copper under the cheapest real listing (tiny bait listings are ignored). If
  that price would leave you with less than 1.5x what a vendor pays, it fills in
  nothing and suggests vendoring instead. If the
  item's advice is Vendor, Keep, Disenchant or Craft, a parchment pop-up asks
  before it goes in. Another pop-up tells you when Coinwright refused to undercut. You still pick the quantity and press **Post**
  yourself. Blizzard's rules require one click per post.
- **Your own dwarf assistant.** Coinwright is a gruff, gold-loving dwarf with his
  own recorded voice. He greets you when you open the journal and says farewell
  when you close it. He also speaks up at the Auction House, at merchants and in
  your profession window, and when he gives a verdict ("Aye, that's the stuff!
  List it, lad!"). He reacts to scans, pop-ups, sold or expired auctions, level-ups,
  new recipes and training ranks. On the Settings tab, pick *His own* voice
  (default), *Game clips* (the game's built-in dwarf shouts), *Read aloud*
  (text-to-speech) or *Silent*. You can also turn his dwarf talk off.
- **Mastercraft friendly.** If you use the Mastercraft addon, Coinwright leaves
  levelling advice to it and sticks to gold (you can switch this off in Settings).
- **Tooltips** show the Auction House price, what you'd keep after fees, and the label.
- **Profession window panel**: a **Coinwright** bookmark on your profession window
  opens a list of that profession's recipes, ranked by profit.
- **Gold goals.** The **Goals** tab tracks what each character is saving for:
  a talent respec, riding at 40 (100g), fast riding at 60 (1,000g) and an epic
  mount (200g), with 10% off when you're Honored with your home city. Add your
  own goals too. Each goal has a progress bar from your gold, and Coinwright adds
  up what your other characters of the same faction could mail you.
- **The fastest road.** For the goal you're working on, Coinwright lists the
  quickest gold: the LIST IT! items already in your bags, your best crafts (and
  about how many to make), vendor junk, and which alt could chip in. He cheers
  when you're halfway and pops up when you can afford it.
- **Scroll-style journal**, a **minimap button**, and the **/coinwright** command.

- **Travel arrow.** The **Travels** tab lists your class trainer, each profession
  trainer, the riding trainer (from level 38), a trade supplies vendor, and the
  best farming zone for each gathering skill (Mining, Herbalism, Skinning,
  Fishing). Press **Guide me** and a gilded arrow points the way, with yards
  and a rough travel time. It also pins the spot on your world map. **Visit
  all ready** walks you round every trainer that has something new for you,
  nearest first. Drag the arrow wherever you like; the X stops it.
- **Step-by-step guide.** At the top of the Travels tab, Coinwright writes a plan
  for the character you're on: train what's ready, sell what's worth selling,
  farm the best zone for your gathering skill (on your side, and safe for your
  level), and craft the cheapest skill-up recipe. Every step says what to do,
  why, and how. Press **Start the guide** (or type `/coinwright guide`) and just
  follow the arrow. On farming steps it walks you round the best patches, and
  it moves on by itself when a step is done. **Skip** skips a step for an hour.
- **Buy or farm?** When a crafting step needs materials you don't have,
  Coinwright checks your bags, your bank (he remembers it from your last visit),
  your gold and the Auction House scan, then asks: **Buy them** (with the cost
  and whether you can afford it) or **Farm them**. Buying gives you a shopping
  trip: bank, vendor, Auction House, then craft. Farming gives you a
  materials quest out in the world: fetch what's in the bank, then go to the
  best zone for each material (on your side, safe for your level) and follow
  the arrow from spot to spot gathering it, or killing the monsters that drop
  it. Smelt bars at a forge, then craft. Only things that can't be farmed at
  all (like vials and thread) send you to a vendor, and the step says why.
  Each stop says exactly what to look for. If a material needs Herbalism,
  Mining or Skinning and you don't have it, he takes you to learn it first
  (when you have a free profession slot). The buy-or-farm question lists,
  material by material, where each one would come from before you choose.
- **Craft button and skill check.** Crafting steps put a button on the arrow:
  **Open Alchemy**, then **Craft** (one click, one craft). Coinwright always
  picks an orange recipe, the colour that gives a point every time. After
  every craft he tells you plainly: "+1 Alchemy: 62 / 75" or "No point that
  time". If a recipe turns yellow he switches you to an orange one; if none is
  left he sends you to the trainer for new recipes.
- **Every leg of the trip.** The arrow splits a journey into legs and shows
  "Leg 2 of 4" with what to do and what to look for: walk to the flight
  master (by name, when known) and fly, take the boat or zeppelin across,
  use your Hearthstone when that's quicker, pick up a new flight path near
  where you're farming, check your mail when gold is waiting. Flight points
  come from the game's own flight map data, checked against the ones this
  character has really learned.
- **Learns the roads you walk.** An addon can't see walls, cliffs or rivers.
  So Coinwright remembers where you walk and ride, and once he knows a road he
  guides you along it, round the hill and through the gate, instead of in a
  straight line. The minimap trail shows the road in gold. Where you've never
  been, he points straight, and learns the way as you go.
- **Minimap guidance.** While guiding, the minimap shows a dotted trail to the
  end of the current leg (gold along known roads), a marker for where you're
  heading, a dotted path round the farming loop, and a golden glow over each
  farming patch.
- **Update reminders.** Addons can't go online, so Coinwright can't see a new
  version of itself. But he notices when the game has been patched since your
  last login (patches are what break addons), and then reminds you to get the
  newest Coinwright zip. After you update, he confirms it in chat. Turn it off
  in Settings. `/coinwright version` shows both versions.
- **Scan reminders.** Walk into a town with an Auction House when your prices
  are over 15 minutes old and Coinwright reminds you to scan. While you stay
  there, he reminds you every 15 minutes. Out in the wild he stays quiet. You
  can turn this off in Settings.
- **Learns from you, no setup.** Every herb, vein or beast you gather is saved
  as a patch, so your farming loops get better each trip. He times how many
  nodes an hour you get in each zone and sends you to the zone that works best
  for you. He also counts how many skill points each craft really gives.
- **Gets better as you play.** Every trainer and trade supplies vendor you talk
  to is remembered for all your characters. If you have the free **QuestieDB**
  addon installed, Coinwright reads exact NPC and herb or ore spots from it.
  Otherwise he takes you to the right town or zone and you ask a guard.

Coming in the last chapter (V): help posting auctions.

## Installing it (no GitHub knowledge needed)

1. Download the addon as a zip file. Either use the `Coinwright.zip` file you were
   given, or on this GitHub page click the green **Code** button, then
   **Download ZIP**.
2. Open the zip. Inside you'll find a folder called **`Coinwright`** (in the
   GitHub download it's inside `coinwright-main`). That `Coinwright` folder is the addon.
3. Copy the `Coinwright` folder into your WoW: Forever addons folder:

   ```
   World of Warcraft\_forever_\Interface\AddOns\
   ```

   On most Windows PCs the full path is
   `C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns\`.
   If the `AddOns` folder doesn't exist yet, create it.

   When you're done, this file should exist:
   `...\Interface\AddOns\Coinwright\Coinwright_Forever.toc`
   (If you see `AddOns\Coinwright\Coinwright\...`, you went one folder too deep.
   Move the inner folder up.)
4. Start the game (or type `/reload` if it's already running). On the character
   screen, click **AddOns** in the bottom-left corner and make sure **Coinwright**
   is ticked.

> **CurseForge users:** the CurseForge app manages its own downloads. Coinwright
> isn't published there yet, so install it by hand as above. It will sit
> happily alongside your CurseForge addons.

## Using it

- Click the **gold coin** on the edge of your minimap, or type `/coinwright`
  (short version: `/cw`).
- Right-click the coin to jump to the Roster. Drag the coin to move it.
- Drag the scroll by its parchment to move it. Press **Escape** to close it.

| Command | What it does |
| --- | --- |
| `/coinwright` | Open or close the journal |
| `/coinwright roster` | Show all your characters |
| `/coinwright market` | Open the Market page |
| `/coinwright goals` | Open the Goals page |
| `/coinwright goal 120 Name` | Add your own gold goal (for example `/coinwright goal 120 Robes of Arcana`) |
| `/coinwright travel` | Open the Travels page |
| `/coinwright errors` | Show any problems Coinwright hit, ready to copy (Ctrl+C) |
| `/coinwright guide` | Start or stop the step-by-step guide |
| `/coinwright skip` | Skip the guide's current step |
| `/coinwright version` | Show Coinwright's version and the game's |
| `/coinwright plan` | Show everything the guide is thinking, ready to copy (Ctrl+C) |
| `/coinwright replan` | Forget your buy-or-farm answers and plan afresh |
| `/coinwright stop` | Stop the travel arrow |
| `/coinwright scan` | At the Auction House: scan all prices |
| `/coinwright tooltip` | Turn tooltip prices on or off |
| `/coinwright refresh` | Re-read your character and professions right now |
| `/coinwright minimap` | Hide or show the minimap button |
| `/coinwright reset` | Move the journal back to the middle of the screen |
| `/coinwright forget Name` | Remove a character from the Roster |
| `/coinwright price [item]` | Show the numbers behind an item's advice (shift-click the item) |
| `/coinwright help` | List these commands in chat |

## Testing checklist

Leveling route (1.0.0), best on a fresh level 1 character with Questie installed:

1. Log in. A pop-up lists what's in 1.0, then "Your Leveling Route Is Ready": press Lead the way.
2. The arrow points at the first quest giver, with what to do and what to look for.
   Accept the quest: the step ticks off and the next one appears.
3. Kill or collect: the arrow walks a loop around the spots and the counter goes up.
4. Hand in a quest with a choice of rewards: chat says which to take, and a green tick marks it.
5. Wayfinder > Profile: switch to Solo questing, and the route drops elite and dungeon quests.
6. At an Auction House, scan once: upgrades for your spec pop up, and show in the Armory.
7. Send feedback (`/coinwright report`): the "Leveling route" section shows the profile and plan.

Hub (0.9.0), best tried on a fresh level 1 character:

1. Open the scroll. It opens on the **Hearth**. Tabs run down the right edge.
2. Talk to your class trainer once. A **Train all** button appears under the
   trainer window. The **Mentor** tab now lists what you can learn and what's coming.
3. Level up. A **Level N!** card says what's new. "Guide me to my trainer" starts the arrow.
4. Open a vendor with grey items in your bags. They sell and chat says so.
5. In Settings, switch Ledger off: its tab disappears. Switch it back on.

Chapter I (now the Workshop tab):

1. Log in. Click the minimap coin, then the **Workshop** tab.
2. Check your name, level, faction and gold are right.
3. Check each profession shows the right skill (for example `120 / 150`).
   Compare with your profession window.
4. Gain a skill point or a level. The journal updates on its own.
5. Log in on an alt, then open the **Roster**. Both characters should be listed.

Chapter II:

6. Open each of your profession windows once. A **Coinwright** bookmark appears
   above it. Click it to see the recipe ledger.
7. Visit an auctioneer. Click **Coinwright Scan** at the top of the Auction House.
   Wait for "Scan complete" in chat (up to a minute).
8. Open the journal's **Market** tab. Check your bag materials and best crafts.
9. Hover over a material in your bags. The tooltip shows its price and best use.
10. Visit a trade-supplies vendor, then check that vendor-bought materials
    (like Empty Vial) show a price.

Selling rules:

11. Scan the Auction House twice, at least 15 minutes apart. Items need to be seen
    in two scans before they can earn **List it**.
12. Check the Market tab: crafts show a label and a reason, and *Show all* reveals
    the hidden ones. Bag items show Craft it, Keep, Disenchant, List it or Vendor it.
13. Change a number on the **Settings** tab and watch the labels change.

14. At the Auction House, right-click a "List it" row on the Market tab. The item
    should appear in the sell screen with a price filled in.

15. Open the **Goals** tab. Check your gold, your alts' gold and the riding goals.
    Click **Main** on a goal: it moves to the top with a "fastest road" list.

16. Type a name and a gold amount under *Add Your Own Goal* and press **Add goal**.
    Try **Done**, **Hide** and **Remove**. Earn or mail gold past half of a goal and
    Coinwright should cheer in chat; past the full amount a pop-up appears.

17. Open the **Travels** tab and press **Guide me** on a trainer. Check that the
    arrow turns as you turn and the yards go down as you walk. It stops when
    you arrive. Tell me if it points the wrong way, or if it shows a letter N
    (that means the game hid which way you're facing, so it acts as a compass).

18. Talk to a trainer, then reopen the Travels tab. That row should now say
    "you've been here".

19. Press **Start the guide** on the Travels tab. Follow the arrow through a
    step or two. A farming step should move the arrow from patch to patch, and
    the plan should move on by itself once you train or skill up.

20. Open your bank once so Coinwright knows what's in it. When the guide asks
    "Buy or farm?", try each option and check the steps make sense.

21. Walk into a capital whose last scan was over 15 minutes ago. A "Time for a
    Scan" pop-up should appear.

22. Pick **Farm them**. Every material should go to a place out in the world
    (or a "Learn Herbalism" step first); only vials, thread and the like go to
    a vendor. Type `/coinwright plan` and check each "farm" line.

23. On a crafting step press **Open**, then **Craft** once. Chat should say
    "+1 ..." with your new skill, or "No point that time".

24. Start a trip to another zone. The arrow should show "Leg 1 of 3" and
    send you to the flight master if flying is quicker. Walk the same road
    twice, then guide along it: the minimap trail should follow it in gold.

If something looks wrong, type `/coinwright refresh` and see what it prints in chat.
If Coinwright hits a problem, it switches off just that part and says so in
chat. Type `/coinwright errors`, press Ctrl+C, and paste the text to whoever is
helping you.

## Where your data lives

Coinwright stores what it learns in
`World of Warcraft\_forever_\WTF\Account\<your account>\SavedVariables\Coinwright.lua`.
It's saved when you log out or `/reload`. Delete that file to start fresh.

## Credits

Coinwright's voice is an original synthetic voice, not a recording of any actor
and not taken from the game. It was made with [Piper](https://github.com/rhasspy/piper)
(MIT licence) using its `northern_english_male` voice model, which was trained on the
[OpenSLR 83](https://www.openslr.org/83/) British Isles English recordings
(CC BY-SA 4.0). Scottish pronunciation came from eSpeak NG, and SoX aged and
roughened it into an old dwarf. To be safe, the sound files in `Coinwright/Sounds/`
are shared under the same CC BY-SA 4.0 licence. `tools/make_voice.py` rebuilds every line.

Coinwright doesn't include any QuestieDB data. When the QuestieDB addon is
installed, Coinwright asks it for NPC and gathering spots while you play,
through its public API.

## Rules we follow

Coinwright follows Blizzard's UI Add-On Policy. It's free, its code is readable
(not obfuscated), it has no ads, and it never plays the game for you.
Anything that touches the Auction House will always need your own click.

## For developers

```
Coinwright/                The addon folder (this goes into AddOns)
  Coinwright_Forever.toc   Load list for WoW: Forever (Interface 16001)
  Coinwright.toc           Same, as a fallback
  Core.lua                 Namespace, saved data, events, internal messages
  Data/Professions.lua     Profession ids, ranks, pairings
  Character.lua            Character and profession scan, saved per character
  Market/Items.lua         Item names, icons, bag reader
  Market/Prices.lua        Price book: AH scans, AH searches, vendor prices
  Market/Scanner.lua       Full Auction House scan (replicate, 15 min limit)
  Market/Recipes.lua       Copies known recipes from the profession window
  Market/Rules.lua         Selling rules, fees, deposit, settings defaults
  Market/Advisor.lua       Labels: list / thin / vendor / disenchant / keep / craft
  Data/Disenchant.lua      Classic disenchanting odds by item level
  Data/Goals.lua           Built-in gold goals and their prices (edit after a patch)
  Goals/Goals.lua          Goal list, alts' gold, the fastest road, cheers and pop-ups
  Data/Places.lua          Cities, riding trainers, farming zones by skill (hand-written)
  Travel/Places.lua        Finds spots: places you've been, QuestieDB, or Data/Places.lua
  Travel/Navigator.lua     The travel arrow, legs, roads, farming loops, the map pin
  Travel/Route.lua         Plans the legs: walk, fly, boat or zeppelin, hearthstone
  Travel/Roads.lua         Remembers roads you walk, finds a way along them (A*)
  Travel/Crafting.lua      Craft button, skill-point check after every craft
  Data/Travel.lua          Boats, zeppelins and travel speeds
  Travel/Guide.lua         The step-by-step plan: what, why, how, and when it's done
  Travel/Learn.lua         Learns gathering patches, nodes per hour, points per craft
  Travel/MinimapPath.lua   Minimap marker, dotted path and farming-area glow
  Data/Materials.lua       Where each material comes from and what it looks like
  Market/ScanReminder.lua  Scan reminders in Auction House towns
  Travel/Sources.lua       Where to farm any material (our list, or QuestieDB drops and nodes)
  UI/ErrorReport.lua       /coinwright errors: copyable problem report
  UI/UpdateReminder.lua    Reminds you to update after a game patch
  UI/Theme.lua             Colours, fonts, scroll widgets
  UI/Widgets.lua           Leather button, item rows
  UI/Tooltip.lua           Item tooltip lines
  UI/ProfessionPanel.lua   Ledger panel beside the profession window
  UI/AuctionButton.lua     Scan button on the Auction House
  UI/Journal.lua           The scroll window and its page system
  UI/Pages/*.lua           One file per journal page
  UI/MinimapButton.lua     Minimap coin and Addon Compartment entry
  Commands.lua             Slash commands
  Media/*.tga              Art, generated by tools/make_textures.py
  Sounds/*.ogg             Coinwright's voice lines, generated by tools/make_voice.py
  Data/VoiceLines.lua      The text of every voice line (generated)
  UI/Dwarf.lua             The dwarf assistant: what he says and when
tools/
  make_textures.py         Rebuilds the art (needs Python + Pillow)
  make_voice.py            Rebuilds the voice lines (needs piper-tts + SoX)
  smoke_test.lua           Offline test with fake WoW APIs: lua5.1 tools/smoke_test.lua
```

A new chapter is a new file that calls `ns.Journal.RegisterPage{...}` and
listens with `ns.On("CHARACTER_UPDATED", ...)`. Add it to both `.toc` files.
