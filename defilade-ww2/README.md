# World War II: Global Campaign (for Defilade)

An unofficial World War II version of [Global Campaign - Europe](https://www.nexusmods.com/defilade/mods/315) by Chensimeh
([source](https://github.com/Chensicorp/defilade-global-campaign-europe)). The whole world on 1 September 1939 in 1,155 regions.

It is a separate mod with its own folder (`ww2_world`) and its own saves, so the original can stay installed next to it.
It needs Defilade and [DefiladeSE](https://www.nexusmods.com/defilade/mods/3).

## Install

1. Install [DefiladeSE](https://www.nexusmods.com/defilade/mods/3) and check that F9 opens its menu in the game.
2. Put the folder `ww2_world` into `Defilade\mods\`, so that you get `Defilade\mods\ww2_world\main.gd`.
3. Start the game and press **WORLD WAR II** at the top left of the main menu.

The campaign saves itself in `%APPDATA%\Godot\app_userdata\Defilade\ww2_world\`. To remove the mod, delete the folder in `Defilade\mods\`.

## The first week

- Choose a country, how hard the enemy is, and whether the war stays close to history or goes free. Every country that is on the map that day can be led ("Lead another country").
- A turn is a week. Click an army, right-click the district it should go to, and press END TURN. Orders across the sea work the same way.
- OPERATIONS prepares an attack; when it starts, you can fight the battle yourself in Defilade or leave it to the commander.
- The panel on the right names the aim of your country and what is waiting on your desk. ADVISOR gives the orders of the week the way the computer would,
  which helps when there is too much to do.

## Licence and credits

- Code and text: Mozilla Public License 2.0 (see `LICENSE`), like the mod it is built on. The files under `mod/ww2_world/core`,
  `mod/ww2_world/ui` and `main.gd` are changed versions of the original's files.
- Map data and terrain picture: made with [Natural Earth](https://www.naturalearthdata.com/) (public domain). The borders of 1939 were drawn for this mod.
- This mod is not made or endorsed by the author of Global Campaign - Europe, by the author of DefiladeSE or by the developers of Defilade.

## Targets in a battle

Besides its main task a battle has other targets: an outpost, a machine-gun nest, an anti-tank position, a dug-in tank, a command post, a supply
dump, an airfield or a battery when we attack; their battery, their tanks and our own forward post when we defend. They are drawn from the troops
the enemy really has there, so nobody is added but a truck at a dump or an airfield.

- The list under the buttons of the battle sends a team at a target, puts the guns on it or shows it. It works while the officers are in command too.
- Mortars nobody has scouted are not on the card or the list; they turn up when they fire on the position we have taken.
- What falls changes the war on the map: weeks of digging are lost, armies go short, orders break down, an airfield brings fewer air strikes for weeks.
- TARGETS on the map lists what a raiding party can go for this week: an outpost, a battery, parked tanks or an airfield.
- 330 real airfields are on the map, each from the month it was built.

`core/gc_targets.gd` puts the targets into a mission, `core/gc_target_watch.gd` says what has fallen, `core/gc_target_effects.gd` books it on the map,
`core/gc_raids.gd` makes the raids, `ui/gc_aims.gd` and `ui/gc_props.gd` show them on the field, `ui/gc_targets_desk.gd` on the map.

## Leaving a battle and coming back to it

Defilade can save in the middle of a battle: Esc, SAVE GAME, and later SINGLE PLAYER, SAVED GAMES. That save keeps the field. What the war on the
map needs (who came to the field, who surrendered, the purse, the targets, the officers' plan) the mod notes in `user://ww2_world/held/`, every ten
seconds of the battle and whenever something happens that counts on the map.

- A battle that is left is not decided. It waits on the map until its save is loaded, it is fought again from the start, or the commander gets it.
- When a save is loaded, the mod finds the moment it was made and goes on from there. The result counts on the map.
- Older saves of the same battle work too. If the same minutes were fought twice, the units in the save tell which of the two it belongs to.
- A save of a battle that has been decided already opens, but changes nothing any more, and the game says so.

`core/gc_hold.gd` keeps the notes, `main.gd` (battles that wait) uses them. Not yet seen in the real game: whether SAVE GAME is offered in one of our
missions, and whether a loaded battle runs in the game's own window process (with DefiladeSE, turn its single-process mode on).

## Building the data

```
cd tools
python3 build_map.py NATURAL_EARTH_DIR ../mod/ww2_world/data/world1939   # regions, seas, geometry
python3 build_world.py ../mod/ww2_world/data/world1939                   # countries, armies, commanders
python3 build_events.py ../mod/ww2_world/data/world1939                  # events, from events/*.py
python3 build_airfields.py ../mod/ww2_world/data/world1939               # airfields, from world/airfields.txt
python3 package.py ww2_world.zip                                         # the folder a player installs
```

## Trying it without the game

```
godot --path mod/ww2_world --script res://ui/gc_standalone.gd -- --seed 1 --player DEU
```

Tests (Godot 4.7, no Defilade needed):

```
godot --headless --path mod/ww2_world --script res://tests/run_tests.gd        # rules of targets and raids
godot --headless --path mod/ww2_world --script res://tests/test_world_war.gd  # sea, blocs, exile, aims, saves
godot --headless --path mod/ww2_world --script res://tests/play_world.gd -- --players DEU,GBR --weeks 60     # plays like a player, checks every week
godot --headless --path mod/ww2_world --script res://tests/war_report.gd -- --turns 290 --seed 1 --every 6   # the whole war without a player
godot --headless --path mod/ww2_world --script res://tests/play_battles.gd     # whole battles through main.gd, with a stand-in for the game (tests/fake)
godot --headless --path mod/ww2_world --script res://tests/play_saves.gd       # battles left in the middle and taken up again
godot --headless --path mod/ww2_world --script res://tests/play_odd_turns.gd   # older saves, a save in the wrong second, another match in between
```

The tests write into the same user folder: run them one after the other.
