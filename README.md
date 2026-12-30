# Sightseer

**Where to next?** A WoW: Forever addon that picks a zone that suits your level, a little at random, so no two characters walk the same road from Durotar through the Barrens. Bored of a zone? Ask again, mid-zone, for something else.

On CurseForge as [Sightseer Forever](https://www.curseforge.com/projects/1918600). Requires [QuestieDB](https://www.curseforge.com/wow/addons/questiedb); Questie itself is optional.

## What it does

- **Picks zones that fit.** Only zones with enough quests for you, no more than half of them grey. Distance only breaks ties.
- **Plans around class quests.** Picks lean toward the zones your class quests are about to send you to, so you're already in the area when they come up.
- **Points the way in.** Each pick names a breadcrumb quest to follow, or the quest giver who hands out most of the zone's quests, with a pin on the zone map.
- **Works in the dungeons you choose.** Flag any dungeon *Once* or *Farm*. Sightseer shows where its quests are given out and at what level, so you pick them up in time.
- **Tells you when to move on.** When you hand in the last quest left for you in a zone, a pop-up names the next pick.
- **Starts you at home.** New characters do their own starting zone first; other races' starting zones are only a last resort.
- **Spreads your alts out.** Each character's picks lean away from the moves your other characters made.

Sightseer never reads your quest log. It uses your level, the quests you've finished and where you stand.

## Using it

**Minimap button:** left-click for a pick, right-click for settings, drag to move it. The addon compartment entry does the same.

The window shows the pick on its zone map, how to get there, what to do along the way (class quests nearby, dungeon quests to pick up, a flagged dungeon at its level), two runners-up, and the quests still left for you where you stand.

```text
/sights                                  show or hide the window
/sights next                             where to next? (again for another pick)
/sights options                          settings
/sights dungeons                         list dungeons and their mob levels
/sights dungeon <name> once|farm|off     flag a dungeon; off when you've got your drops
/sights variety 0-1                      0 sticks to the best zone, 1 wanders more
/sights toast on|off                     the move-on pop-up
/sights minimap on|off                   the minimap button
/sights skyborne on|off                  whether your account owns the Skyborne Heroic Pack
```

## Settings

| Setting | Default | |
|---|---|---|
| Variety | 0.5 | 0 nearly always takes the best zone; 1 spreads picks widely among the zones that fit. |
| Dungeons | none | each dungeon Off, Once (one run at its level) or Farm (keep running it while it's at least green). |
| Move-on pop-up | on | with a Preview button. |
| Minimap button | on | all characters. |
| Skyborne Heroic Pack | off | all characters. Lets other races visit Zephras Isle; the game can't tell addons whether you own the pack. On automatically for Skyborne characters. |

Dungeon flags and variety are per character.

## Known limits

- No waypoint arrow yet; the pick shows coordinates and a pin on the zone map.
- Levels for Forever-only dungeons come from published ranges and may lag patches.
- If the game ever blocks an action in Sightseer's name, details are saved in `SightseerDB.blocked` in `WTF/Account/<account>/SavedVariables/Sightseer.lua`. Please include them in a bug report.

## Contributing

How the picker and planner work, the offline test tools and the data assumptions are in [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md).

## Credits

Icon: [Passport](https://game-icons.net/1x1/delapouite/passport.html) by Delapouite, from [game-icons.net](https://game-icons.net), licensed [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/). Recoloured.

## License

MIT. See [LICENSE](LICENSE).
