# Sightseer: how it works

Notes for anyone reading or changing the code. The player-facing guide is the [README](../README.md).

## How it picks

**Where to next?** (`Planner/Next.lua`) judges every zone by simulating one visit there with the planner below (so levels, XP, class errands and dungeon pickups come out the same way), and keeps zones with at least 6 quests for you of which no more than half would be grey. Each is scored on quests, how little is grey, class quests open now or within 3 levels in or next to it, flagged-dungeon pickups, and nearness to a farmed dungeon. Travel only breaks ties, and moves your other characters made recently count slightly against. The pick is a softmax draw, wider with the variety setting. Clicking again passes over the last pick; once every fitting zone has been passed over, the round starts again. Up to level 5, the pick is always your own starting zone.

## The planner underneath

1. **Catalog** (`Planner/Catalog.lua`): reads every quest from QuestieDB and keeps the ones this character can do (race and class masks, quest giver faction). It leaves out repeatables, breadcrumbs, profession, reputation and spell-gated quests, holiday and other sorted quests, raids and battlegrounds, reward claims (level-60 quests open at level 1), and **bonus quests**: the Stormwind library book hand-ins from Garion Wendell and Jennea Cannon. Those are credited if you do them, never planned. Each quest gets a zone:
   - ordinary quests: the zone QuestieDB files them under (sub-zones folded into their parent);
   - city quests: done from the zone outside the gates, unless the work is elsewhere, in which case they belong to that zone or dungeon; if the work can't be located they're dropped;
   - class quests: the zone the objectives are in;
   - dungeon quests: kept per dungeon, picked up from the quest giver's zone.
2. **Tour** (`Planner/Tour.lua`): simulates levelling. "Where to next?" uses it one zone at a time; the full 1–60 tour below is what the offline tools print. At each step it scores every zone and picks the next one, then does every quest there until nothing is left that the character can take. Scores weigh:
   - how much of the zone a visit could finish now (a quick look-ahead that levels you up as it goes) against how much would be grey;
   - zones about to go grey get pushed up, so big zones like The Barrens aren't skipped for good;
   - travel (zone borders, boats);
   - class quests waiting in or next to the zone, more the longer they've waited, and flagged-dungeon pickups in the zone;
   - a penalty for repeating a zone-to-zone step your other characters' tours took. Funnels stay; only the real choices vary.

   The pick is a seeded softmax over zones close to the best score, seeded by character name and realm. Same character, same tour; different character, different tour.
3. **Class quests in the area**: class quests in the zone are done during the stop, and ones in a neighbouring zone are done as errands before moving on (the window lists them as "class quest nearby"). Only a class quest about to go grey that the tour hasn't reached becomes a separate detour of at most two zones within two borders.
4. **Dungeons**: any dungeon can be flagged, whether or not it has quests for you.
   - `once`: one run, at the level that suits its quests best (or its mobs, if it has none for you), with whatever quests are open by then.
   - `farm`: for drops you're after. A run after every zone stop, from just below the dungeon's entry level until its typical mobs go grey for you, or until you turn it off. Zones near a farmed dungeon score higher while you're farming it.

   Quests open at run time are done in the run. Pickups are collected during zone visits; ones missed show as detours. Dungeon levels come from the levels of NPCs spawned inside (median for its colour, 10th–90th percentile for its range). Forever-only instances have spawn entries but almost no levels in QuestieDB (its player-collected traces record creature levels outdoors but not inside instances, where Forever restricts what addons can read), so they use published ranges from the Warcraft Wiki, cited in `Planner/Levels.lua`; their typical level is the middle of the range. Instances with neither use their quest levels. Forever's raids (Hyjal Summit, The Barrow Deeps) aren't dungeons here. Dire Maul's wings are one entry. Scarlet Monastery is four: Graveyard, Library, Armory, Cathedral, defined in `Planner/Wings.lua` by members placed from QuestieDB's Cata Classic data plus a few well-known bosses and books; quests go to the wing they need (kill targets: the last wing; item drops: the wing nearest the quest's level).

XP uses QuestieDB's quest XP with Forever's grey-quest rule (grey quests still pay half), plus kill XP at 50% of quest XP. A dungeon run is worth 40% of a level while the dungeon is yellow or harder, half that once it's green, nothing when grey (Classic colour rules).

## Grey quests

Grey quests still pay half XP in Forever, so the planner won't make a stop where more than half the quests would be grey. That keeps it from sweeping dense low-level zones late. Only the fallback, used when nothing else qualifies, may still pick one.

## Blocked actions

In gamepad mode, Blizzard's close button, dropdown menus and settings panel run its controller focus code. Started from an addon, that code goes on to make protected calls the game then blocks in the addon's name, and Blizzard's close button also refuses addon windows in combat. So Sightseer uses none of them: its controls are its own (`Style.lua`), and it registers nothing with Options > AddOns.

If the game still blocks something in Sightseer's name, the action, time and calling code are kept in `SightseerDB.blocked` (the last 20), written to `WTF/Account/<account>/SavedVariables/Sightseer.lua` on `/reload` or logout.

## Offline tools

Need a QuestieDB checkout in `.sources/QuestieDB` (`git clone https://github.com/Questie/QuestieDB.git .sources/QuestieDB`) and Lua 5.1.

```text
tools/plan.sh --race=6 --class=WARRIOR --name=Shaamon --visits=1 --variety=0.5 --dungeon=796:farm [--verbose=1]
TOOL=test tools/plan.sh      planner checks (every race start, visit limits, determinism, dungeons, where-to-next picks)
TOOL=smoke tools/plan.sh     loads the addon against strict fake frames and drives the window, settings, pop-up and minimap button
PREVIEW=out.html TOOL=smoke tools/plan.sh    also draws the window's layout as a web page, with stand-in art
TOOL=classq tools/plan.sh    lists a character's class quests and where they send you
NAME=Elsa RACE=1 CLASS=MAGE FACTION=Alliance WATCH=40 TOOL=debug tools/plan.sh   zone scores at each choice
```

The smoke test's fake frames (`tools/fakeui.lua`) have only the methods each widget type and template has in Forever, each checked against the Forever UI source. Calling anything else fails the test with the method's name, as the game would. When the addon needs a new method or template, check it in the Forever source, then add it there. The test reaches controls through `ns.Panel.controls` and `ns.Options.controls`, never by searching text.

## Data assumptions

- **Zephras Isle** is open to every race (the Warcraft Wiki says all players can fly there from Dalaran or Mulgore), but finishing its campaign needs the Skyborne Heroic Pack, and the game's API can't tell an addon whether you own it. So it's an account-wide setting: the checkbox on the settings page or `/sights skyborne on|off`. It turns on by itself when a Skyborne character logs in. Without it, other races leave Zephras out.
- **Published dungeon ranges** may lag Forever patches; Shaper's Terrace's wiki page gives both 55–60 and 58–60 (55–60 used).
- **Forever-only zones:** Riverglades and Shen'dralas take their neighbours from their Warcraft Wiki pages (cited in `Planner/Geography.lua`). Shen'dralas lists only Desolace, though the wiki also places it between Feralas and Mulgore. Darkspear Islands is a battleground in Forever and is excluded.
- **Level curve** is the original 1–60 curve. It totals 4,084,700 XP, matching Wowhead's Forever calculator, and Blizzard's lead designer said Forever did not change the curve.
- **Within a zone** quests are ordered nearest-first from the quest giver, one quest at a time; batching accepts and turn-ins is not done yet.
- No map pins or waypoints yet.
