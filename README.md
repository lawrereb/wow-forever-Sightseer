# Sightseer

A WoW: Forever addon that plans each character's 1–60 levelling as a tour of whole zones. Two characters of the same race and class take different routes, the tour is routed past the zones your class quests send you to, and dungeons you flag are planned around.

Status: planner works offline against real QuestieDB Forever data; the in-game layer loads and runs against stubbed WoW functions but has **not been run in the game yet**.

## How it plans

1. **Catalog** (`Planner/Catalog.lua`): reads every quest from QuestieDB and keeps the ones this character can do (race and class masks, quest giver faction). It leaves out repeatables, breadcrumbs, profession, reputation and spell-gated quests, holiday and other sorted quests, raids and battlegrounds, reward claims (level-60 quests open at level 1), and **bonus quests**: the Stormwind library book hand-ins from Garion Wendell and Jennea Cannon. Those are credited if you do them, never planned. Each quest gets a zone:
   - ordinary quests: the zone QuestieDB files them under (sub-zones folded into their parent);
   - city quests: done from the zone outside the gates, unless the work is elsewhere, in which case they belong to that zone or dungeon; if the work can't be located they're dropped;
   - class quests: the zone the objectives are in;
   - dungeon quests: kept per dungeon, picked up from the quest giver's zone.
2. **Tour** (`Planner/Tour.lua`): simulates levelling. At each step it scores every zone and picks the next one, then does every quest there until nothing is left that the character can take. Scores weigh:
   - how much of the zone a visit could finish now (a quick look-ahead that levels you up as it goes) against how much would be grey;
   - zones about to go grey get pushed up, so big zones like The Barrens aren't skipped for good;
   - travel (zone borders, boats);
   - class quests waiting in or next to the zone, more the longer they've waited, and flagged-dungeon pickups in the zone;
   - a penalty for repeating a zone-to-zone step your other characters' tours took. Funnels stay; only the real choices vary.

   The pick is a seeded softmax over zones close to the best score, seeded by character name and realm. Same character, same tour; different character, different tour.
3. **Class quests in the area**: class quests in the zone are done during the stop, and ones in a neighbouring zone are done as errands before moving on (the tour window marks them "class quest, <zone>"). Only a class quest about to go grey that the tour hasn't reached becomes a separate detour of at most two zones within two borders.
4. **Dungeons**: any dungeon can be flagged, whether or not it has quests for you.
   - `once`: one run, at the level that suits its quests best (or its mobs, if it has none for you), with whatever quests are open by then.
   - `farm`: for drops you're after. A run after every zone stop, from just below the dungeon's entry level until its typical mobs go grey for you, or until you turn it off. Zones near a farmed dungeon score higher while you're farming it.

   Quests open at run time are done in the run. Pickups are collected during zone visits; ones missed show as detours. Dungeon levels come from the levels of NPCs spawned inside (median for its colour, 10th–90th percentile for its range). Forever-only instances have spawn entries but almost no levels in QuestieDB (its player-collected traces record creature levels outdoors but not inside instances, where Forever restricts what addons can read), so they use published ranges from the Warcraft Wiki, cited in `Planner/Levels.lua`; their typical level is the middle of the range. Instances with neither use their quest levels. Forever's raids (Hyjal Summit, The Barrow Deeps) aren't dungeons here. Dire Maul's wings are one entry. Scarlet Monastery is four: Graveyard, Library, Armory, Cathedral, defined in `Planner/Wings.lua` by members placed from QuestieDB's Cata Classic data plus a few well-known bosses and books; quests go to the wing they need (kill targets: the last wing; item drops: the wing nearest the quest's level).

XP uses QuestieDB's quest XP with Forever's grey-quest rule (grey quests still pay half), plus kill XP at 50% of quest XP. A dungeon run is worth 40% of a level while the dungeon is yellow or harder, half that once it's green, nothing when grey (Classic colour rules).

## Settings

| Setting | Default | Meaning |
|---|---|---|
| visits per zone | 1 | 1–3. With 1, a zone is done in one go and anything still too high when you leave is skipped. |
| variety | 0.5 | 0 always takes the best-scoring zone; 1 wanders more among good options. At 0.5, zones within 4 points of the best are in the running. |
| dungeons | none | per dungeon: `once` or `farm`. |

## In game

```text
/sights                                  show or hide the tour
/sights visits 1-3
/sights variety 0-1
/sights dungeons                         list dungeons and their mob levels
/sights dungeon <name> once|farm|off     off when you've got your drops
/sights options                          open the settings window (also the minimap button or the addon compartment)
/sights skyborne on|off                  whether the account owns the Skyborne Heroic Pack
/sights skip                             move on from the current zone
/sights new                              a new route from your level and finished quests, setting out from your capital
/sights toast on|off                     pop-up when it's time to move to the next zone
/sights minimap on|off                   show or hide the minimap button
```

## New characters

Up to level 5, the tour always starts with the character's own starting zone, whatever the plan mode or where they stand: no trekking to another race's start. The tour picks up from whatever level that zone leaves them at, which varies with the zone's size (about 12 to 13.5).

Other races' starting zones can come up afterwards as ordinary stops, usually right after the home zone at about level 12, while most of their quests are still worth doing.

## Getting around

- **Zone changes:** the tour window's "Next:" line, the route review and the move-on pop-up say how to get into the next zone, like a call-to-arms board. In order of preference: a breadcrumb quest picked up where you are or one border away; a quest you're doing whose turn-in is in the next zone; or the quest giver who hands out most of that zone's quests, with coordinates.
- **Flagged dungeons:** the route review lists each of the dungeon's quests with its giver, place, coordinates and level, and whether the route passes there or you should fetch it before the run. Givers in cities count as on the way when the tour visits the zone next to the city. A "once" dungeon whose level arrives in the middle of a long zone interrupts it, and the zone carries on afterwards.
- **Flag changes** redraw the whole route around the dungeon, from where you stand.
- **Move-on pop-up** (on by default; settings window or `/sights toast on|off`): when the zone you're in is done, it names the next stop and how to get there. Click it to open the tour window.
- **Minimap button:** left-click for settings, right-click for the tour window, drag to move. The addon compartment entry does the same.

## Grey quests

Grey quests still pay half XP in Forever, so the planner won't make a stop where more than half the quests would be grey. That keeps it from sweeping dense low-level zones late. Only the fallback, used when nothing else qualifies, may still pick one.

## Settings page

Sightseer's own window: the Settings button on the tour window, or `/sights options`. Options > AddOns > Sightseer only points there. The controls stay out of Blizzard's settings panel because that panel is protected: addon code running inside it can leave it unable to save key bindings when it closes. Everything in the window is per character, except the Skyborne Heroic Pack checkbox, which covers the whole account:

- **Route:** sliders for visits per zone and variety. The plan redraws when you let go. The Skyborne Heroic Pack checkbox applies to every character on the account (always on for Skyborne).
- **Route draw:** the character's current draw and one **New plan** button (same as `/sights new`): the next draw, planned fresh from your capital. Also the move-on pop-up (with a Preview button) and minimap button checkboxes.
- **Dungeons:** every dungeon with its level range, each set to Off, Once or Farm.
- **Route for this draw:** the whole tour, stop by stop with levels, so you can step through draws and keep one you like.

Plans never read what's in your quest log; they use your level, finished quests and the character's seed. A normal replan also uses where you're standing and the zone it locked in last time. A new plan drops both, changes the draw, and assumes you set out from Orgrimmar or Stormwind, so alts with near-identical progress in the same spot still spread out.

The panel shows the current zone's quests (done, in log, to do), dungeon pickups and detours, then the stops after it. The first zone stays the current stop until it has nothing left, so the tour doesn't flip while you're in it.

Requires the QuestieDB addon (Questie itself is optional).

## Offline tools

Need a QuestieDB checkout in `.sources/QuestieDB` (`git clone https://github.com/Questie/QuestieDB.git .sources/QuestieDB`) and Lua 5.1.

```text
tools/plan.sh --race=6 --class=WARRIOR --name=Shaamon --visits=1 --variety=0.5 --dungeon=796:farm [--verbose=1]
TOOL=test tools/plan.sh      planner checks (every race start, visit limits, determinism, dungeons)
TOOL=smoke tools/plan.sh     loads the addon against strict fake frames and drives the window and settings page
TOOL=classq tools/plan.sh    lists a character's class quests and where they send you
NAME=Elsa RACE=1 CLASS=MAGE FACTION=Alliance WATCH=40 TOOL=debug tools/plan.sh   zone scores at each choice
```

The smoke test's fake frames (`tools/fakeui.lua`) have only the methods each widget type and template has in Forever, each checked against the Forever UI source. Calling anything else fails the test with the method's name, as the game would. When the addon needs a new method or template, check it in the Forever source, then add it there. The test reaches controls through `ns.Panel.controls` and `ns.Options.controls`, never by searching text.

## Known gaps and assumptions

- **Untested in game.** Panel layout and the event-driven refresh are unverified.
- **Zephras Isle** is open to every race (the Warcraft Wiki says all players can fly there from Dalaran or Mulgore), but finishing its campaign needs the Skyborne Heroic Pack, and the game's API can't tell an addon whether you own it. So it's an account-wide setting: the checkbox on the settings page or `/sights skyborne on|off`. It turns on by itself when a Skyborne character logs in. Without it, other races leave Zephras out.
- **Published dungeon ranges** may lag Forever patches; Shaper's Terrace's wiki page gives both 55–60 and 58–60 (55–60 used).
- **Forever-only zones:** Riverglades and Shen'dralas take their neighbours from their Warcraft Wiki pages (cited in `Planner/Geography.lua`). Shen'dralas lists only Desolace, though the wiki also places it between Feralas and Mulgore. Darkspear Islands is a battleground in Forever and is excluded.
- **Level curve** is the original 1–60 curve. It totals 4,084,700 XP, matching Wowhead's Forever calculator, and Blizzard's lead designer said Forever did not change the curve.
- **Within a zone** quests are ordered nearest-first from the quest giver, one quest at a time; batching accepts and turn-ins is not done yet.
- No map pins or waypoints yet.

## Credits

Avatar (`docs/avatar.png`, source `docs/avatar.svg`): [Passport](https://game-icons.net/1x1/delapouite/passport.html) icon by Delapouite, from [game-icons.net](https://game-icons.net), licensed [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/). Recoloured and set on a gradient.
