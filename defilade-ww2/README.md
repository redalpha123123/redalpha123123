# World War II: Global Campaign (for Defilade)

An unofficial World War II version of [Global Campaign - Europe](https://www.nexusmods.com/defilade/mods/315) by Chensimeh
([source](https://github.com/Chensicorp/defilade-global-campaign-europe)). The whole world on 1 September 1939 in 1,155 regions.

It is a separate mod with its own folder (`ww2_world`) and its own saves, so the original can stay installed next to it.
It needs Defilade and [DefiladeSE](https://www.nexusmods.com/defilade/mods/3).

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

## Building the data

```
cd tools
python3 build_map.py NATURAL_EARTH_DIR ../mod/ww2_world/data/world1939   # regions, seas, geometry
python3 build_world.py ../mod/ww2_world/data/world1939                   # countries, armies, commanders
python3 build_airfields.py ../mod/ww2_world/data/world1939               # airfields, from world/airfields.txt
```

## Trying it without the game

```
godot --path mod/ww2_world --script res://ui/gc_standalone.gd -- --seed 1 --player DEU
```

Tests (Godot 4.7, no Defilade needed):

```
godot --headless --path mod/ww2_world --script res://tests/run_tests.gd        # rules of targets and raids
godot --headless --path mod/ww2_world --script res://tests/play_battles.gd     # whole battles through main.gd, with a stand-in for the game (tests/fake)
```
