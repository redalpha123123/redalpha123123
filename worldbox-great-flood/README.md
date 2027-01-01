# Great Flood, a mod for WorldBox

Drown the world, save it with the Ark, and watch it grow back.

Made for WorldBox 0.51.2 with [NeoModLoader](https://github.com/WorldBoxOpenMods/ModLoader) 1.2.1.

## Install

1. Have NeoModLoader installed (Steam Workshop) and mods switched on in the game.
2. Copy the folder `GreatFlood` into `worldbox/Mods/`.
3. Start the game. There is a new tab called **Great Flood** next to the other power tabs.

To remove the mod, delete the folder. Worlds saved with it still load. A flood that was running in such a
world stays the way it was at the moment of saving, so let the water fall before you remove the mod.

## The Great Flood

1. **The omen.** The sky turns black. The Ark is built on low ground near the biggest city, and pairs of every
   kind walk to it. Your favourites always come along. Whoever is too far away is lifted on board at the end.
2. **The waters rise.** The sea climbs tile by tile, from the beaches over the lowlands to the hills. Creatures run
   for high ground. Towns, forests and roads go under.
3. **The still waters.** The rain stops. The Ark drifts on the open sea.
4. **The waters fall.** The Ark steers for high ground with soil, on the land where it was built if it can, and comes
   to rest there. If you would rather have it somewhere else, move it: it lands where you put it.
5. **The rainbow.** The passengers walk out one after the other. Grass, then trees and minerals grow back.

The land comes back exactly as it was, and so does lava: the sea covers it, and it glows again when the water
leaves. Buildings and roads do not come back, and a dry hole next to the sea fills up once the road over it is gone.

A normal flood takes about five minutes at normal game speed. A running flood is stored in the save file.

## Buttons

| Button | What it does |
| --- | --- |
| The Great Flood | Starts the whole story |
| Let the Water Fall | Ends the flood early, or calls it off before the water rises |
| Move the Ark | Puts the Ark where you click, also during the flood: it drops anchor there and lands there |
| Find the Ark | Moves the view to the Ark and follows it |
| Raise the Sea / Lower the Sea | Moves the sea level by hand, one step at a time |
| Pull the Plug | The flood water runs off in about ten seconds |
| Tsunami | A giant wave runs out from the clicked spot, breaks over the coast and flows back |
| Flood Settings | Height, length, Ark, number of pairs, merciless sea, regrowth |

## For developers

- `GreatFlood/` is the mod. NeoModLoader compiles the source when the game starts.
- `tests/` checks the flood maths without the game: `cd tests && dotnet run -c Release`. With the path of a
  `map.wbox` behind `--` it floods that saved world in memory and compares the land before and after.
- `tools/build.sh <worldbox folder> <NeoModLoader.dll>` compiles the mod against the game's own files.
- `tools/make_art.py` draws all pictures.

No files of the game or of other mods are part of this folder.
