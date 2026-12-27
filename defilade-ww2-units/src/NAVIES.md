# How to write the navies file (src/navies/navies.json)

Read `../README.md` and `../ships.json` first. You list every navy of the map as it stood on 1 September 1939, in the
14 ship types of `ships.json`. The map mod gives each navy one number of fleet points (100 = the Royal Navy of
September 1939) in `tools/world/navies.txt`: GBR 100, USA 88, JPN 80, FRA 44, ITA 40, DEU 28, SOV 20, NLD 9 and so on,
31 navies in all. Every navy in that file needs an entry here, VIC (Vichy France, dormant until 1940) too.

## File

```json
{
  "DEU": {
    "ships": {"battlecruiser": 2, "pocket_battleship": 3, "old_battleship": 2, "heavy_cruiser": 1, "light_cruiser": 6,
              "destroyers": 4, "escorts": 3, "submarines": 10, "torpedo_boats": 2},
    "named": {"battlecruiser": ["Scharnhorst", "Gneisenau"],
              "pocket_battleship": ["Deutschland", "Admiral Scheer", "Admiral Graf Spee"],
              "old_battleship": ["Schlesien", "Schleswig-Holstein"],
              "heavy_cruiser": ["Admiral Hipper"],
              "light_cruiser": ["Emden", "Königsberg", "Karlsruhe", "Köln", "Leipzig", "Nürnberg"]},
    "building": [{"type": "heavy_cruiser", "name": "Blücher", "due": "1939-09"},
                 {"type": "battleship", "name": "Bismarck", "due": "1940-08"}],
    "note": "22 destroyers and 11 fleet torpedo boats as 4 flotillas; 57 U-boats, of which many small Type II"
  }
}
```

(The example shows the shape. Check its content like everything else.)

## Rules

- **ships**: whole numbers above 0. Single ships (battleship, battlecruiser, pocket_battleship, old_battleship,
  fleet_carrier, light_carrier, escort_carrier, heavy_cruiser, light_cruiser) are counted one by one: ships in
  commission on 1 September 1939, including those in refit that returned to service; not hulks, training ships that
  never fought, or ships still building.
- **Flotillas** are effective groups, not a head count:
  - `destroyers`: fleet destroyers and large modern torpedo boats, 8 to a flotilla. Old or small ones count half.
  - `escorts`: sloops, avisos, gunboats, small old torpedo boats, minesweepers used as escorts, 8 to a group.
  - `submarines`: 6 boats to a flotilla. Small coastal or obsolete boats count half.
  - `torpedo_boats`: motor torpedo boats, 12 to a flotilla.
  - `landing_ships`: purpose-built landing ships and craft, 12 to a flotilla (in 1939 only Japan has any).
  Round to the nearest whole flotilla; a navy with a few such ships has 1.
- **Classification**
  - `battleship`: dreadnoughts with 13 inch guns or more, and modernised older ones that stood in the battle line.
  - `battlecruiser`: Hood, Renown, Repulse, the Kongo class, Dunkerque and Strasbourg, Scharnhorst and Gneisenau, Yavuz.
  - `old_battleship`: pre-dreadnoughts, coast-defence ships (Sverige, Väinämöinen, Eidsvold, Niels Juel, Thonburi and
    the like), and 12 inch dreadnoughts that were never fully rebuilt (Gangut class, Courbet class, Minas Geraes,
    Rivadavia, España type, Kilkis). Armoured cruisers still in service (Georgios Averof) count here too.
  - `pocket_battleship`: the three German Panzerschiffe only.
  - `fleet_carrier`: carriers of roughly 18,000 tons or more with 50+ aircraft. `light_carrier`: smaller or slow old
    carriers (Hermes, Argus, Eagle, Hosho, Ryujo, Béarn, Ranger at your judgement, say which way you went in `note`).
  - `heavy_cruiser`: 8 inch guns (and the Soviet 180 mm Kirov class). `light_cruiser`: 6 inch or lighter, including
    old cruisers still in commission and anti-aircraft cruisers.
- **named**: for every single-ship type the navy has, the ships by name, exactly as many names as ships. Capital ships
  and carriers must be named (the checker requires it); cruisers too wherever you can name them all, which you can for
  every navy if you take care. No names for flotillas.
- **building**: capital ships, carriers and cruisers that were building, fitting out or ordered on 1 September 1939 or
  laid down later, and that came into service between 1939-09 and 1945-12, with `due` = the month of commissioning.
  For the United States, Britain and Japan this is a long list: all of it for battleships, battlecruisers, fleet and
  light carriers; for cruisers too; leave out escort carriers and all flotilla craft (the yards' weekly points cover
  those). Ships that were never finished (Graf Zeppelin, Jean Bart as a fighting ship before 1945, Sovetsky Soyuz,
  Impero) are left out.
- **Totals**: the checker prints each navy's points next to the map's number. `quality` = map / yours is written into
  the built file. Aim for the historical fleet first. If your count is within 20% of the map's number, fine. If it is
  further off, look again at the flotilla counts (they are where judgement lies), and if history still says
  otherwise keep history and explain in `note` in one line. Tiny navies of 1 to 2 points cannot be matched closely:
  give them their real ships.
- **note**: one or two lines per navy: what the flotilla numbers stand for (real hulls), and any call you made.

## Accuracy

Ship names, classes and commissioning months must be right. Use what you know and look up whatever you are not sure
of with web search, above all the `building` dates and the ships of the smaller navies. Never invent a ship.

## Check your file

```
python3 tools/check_units.py --map-tools /home/user/ww2-map-ref/defilade-ww2/tools/world --src src/navies/navies.json
```

It must end with `0 errors`, and no navy should be outside quality 0.8 to 1.25 without a reason in its `note`.
