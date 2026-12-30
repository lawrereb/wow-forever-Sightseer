# Sightseer

A WoW: Forever addon that answers "where to next?". Click it and it picks a zone that suits your level right now, partly at random, so no two characters walk the same road from Durotar through the Barrens. Bored of a zone? Click again, mid-zone, for something else. Picks lean towards where your class quests are about to send you, so you're already in the area, and dungeons you flag are worked in.

Status: planner works offline against real QuestieDB Forever data; the in-game layer loads and runs against stubbed WoW functions but has **not been run in the game yet**.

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

## Settings

| Setting | Default | Meaning |
|---|---|---|
| variety | 0.5 | 0 nearly always takes the best-scoring zone; 1 spreads picks widely among fitting zones. |
| dungeons | none | per dungeon: `once` or `farm`. |
| move-on pop-up | on | when the zone you're in has nothing left for you, it picks the next zone and pops up. |
| minimap button | on | account-wide. |
| Skyborne Heroic Pack | off | account-wide; lets other races visit Zephras Isle. |

## In game

```text
/sights                                  show or hide the Sightseer window
/sights next                             where to next? (again for another pick)
/sights variety 0-1
/sights dungeons                         list dungeons and their mob levels
/sights dungeon <name> once|farm|off     off when you've got your drops
/sights options                          open the settings window
/sights skyborne on|off                  whether the account owns the Skyborne Heroic Pack
/sights toast on|off                     pop-up when the zone you're in is done
/sights minimap on|off                   show or hide the minimap button
```

**Minimap button:** left-click asks where to next and shows the pick; right-click opens the settings; drag to move it round the minimap. The addon compartment entry does the same.

## New characters

Up to level 5, the pick is always the character's own starting zone: no trekking to another race's start. Other races' starting zones (Zephras Isle included) are picked only as a last resort, when no other zone fits your level.

## The window

One window that opens above the rest of the UI. Settings swap in place of the journey, so nothing opens on top of it. Drag it by its header; it remembers where you left it. Alliance characters get night blue and brass, Horde maroon and copper-gold.

- **Next stop:** the pick on its own zone map, with a pin on the quest giver to head for, and roughly the levels it would take you through.
- **Getting there:** a breadcrumb quest given where you are or one border away, or the quest giver who hands out most of that zone's quests, with coordinates.
- **Along the way:** class quests nearby, dungeon quests to pick up there, and any flagged dungeon that comes to its level during the visit. Two runners-up follow.
- **Here:** the quests left for you where you stand, with class quests and ones in your log marked.
- **Move-on pop-up:** when you turn in the last quest that's left for you in a zone, it picks the next one and pops up with the pick and how to get there. Click it to open the window.

## Grey quests

Grey quests still pay half XP in Forever, so the planner won't make a stop where more than half the quests would be grey. That keeps it from sweeping dense low-level zones late. Only the fallback, used when nothing else qualifies, may still pick one.

## Settings

Right-click the minimap button, the Settings button on the window, or `/sights options`.

- **Picking a zone:** the variety slider and the pop-up tick box (with a Preview button).
- **All characters:** the minimap button and the Skyborne Heroic Pack (always on for Skyborne).
- **Dungeons:** every dungeon with its level range, each set to Off, Once or Farm. Changing a flag makes a new pick around it. Click a dungeon's name for the quests you can still get for it: giver, zone, coordinates and the level each opens at.

## Blocked actions

In gamepad mode, Blizzard's close button, dropdown menus and settings panel run its controller focus code. Started from an addon, that code goes on to make protected calls the game then blocks in the addon's name, and Blizzard's close button also refuses addon windows in combat. So Sightseer uses none of them: its controls are its own (`Style.lua`), and it registers nothing with Options > AddOns.

If the game still blocks something in Sightseer's name, the action, time and calling code are kept in `SightseerDB.blocked` (the last 20), written to `WTF/Account/<account>/SavedVariables/Sightseer.lua` on `/reload` or logout.

Picks never read what's in your quest log; they use your level, finished quests and where you stand.

Requires the QuestieDB addon (Questie itself is optional).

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

## Known gaps and assumptions

- **The December 27 window redesign is untested in game.** Its layout was only checked with the offline preview.
- **Zephras Isle** is open to every race (the Warcraft Wiki says all players can fly there from Dalaran or Mulgore), but finishing its campaign needs the Skyborne Heroic Pack, and the game's API can't tell an addon whether you own it. So it's an account-wide setting: the checkbox on the settings page or `/sights skyborne on|off`. It turns on by itself when a Skyborne character logs in. Without it, other races leave Zephras out.
- **Published dungeon ranges** may lag Forever patches; Shaper's Terrace's wiki page gives both 55–60 and 58–60 (55–60 used).
- **Forever-only zones:** Riverglades and Shen'dralas take their neighbours from their Warcraft Wiki pages (cited in `Planner/Geography.lua`). Shen'dralas lists only Desolace, though the wiki also places it between Feralas and Mulgore. Darkspear Islands is a battleground in Forever and is excluded.
- **Level curve** is the original 1–60 curve. It totals 4,084,700 XP, matching Wowhead's Forever calculator, and Blizzard's lead designer said Forever did not change the curve.
- **Within a zone** quests are ordered nearest-first from the quest giver, one quest at a time; batching accepts and turn-ins is not done yet.
- No map pins or waypoints yet.

## Credits

Avatar (`docs/avatar.png`, source `docs/avatar.svg`): [Passport](https://game-icons.net/1x1/delapouite/passport.html) icon by Delapouite, from [game-icons.net](https://game-icons.net), licensed [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/). Recoloured and set on a gradient.
