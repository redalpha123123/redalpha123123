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

## Building the data

```
cd tools
python3 build_map.py NATURAL_EARTH_DIR ../mod/ww2_world/data/world1939   # regions, seas, geometry
python3 build_world.py ../mod/ww2_world/data/world1939                   # countries, armies, commanders
```

## Trying it without the game

```
godot --path mod/ww2_world --script res://ui/gc_standalone.gd -- --seed 1 --player DEU
```
