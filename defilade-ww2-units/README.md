# WWII units for the Defilade world map

Unit and ship definitions for the mod "World War II: Global Campaign" (`defilade-ww2/`, branch
`claude/project-thread-0lc57j`). This folder holds data only. The map mod wires it into its engine.

| File | What it defines |
|---|---|
| `units.json` | 29 land unit types. Armies, templates and recruits hold these ids |
| `models.json` | National, dated equipment for those types: name, power, cost, real-world specs |
| `templates.json` | What an army of each kind (`inf`, `pz` ...) is made of, by country, and what the computer recruits |
| `machines.json` | Each country's tank, light armour and gun production, depots and old stores |
| `ships.json` | 14 ship types |
| `navies.json` | Each navy on 1 September 1939: ships by type, names, ships on the slips |
| `air.json` | WWII names and numbers for the four strike weapons of `gc_strikes.gd` |
| `ROSTER.md` | The same content as a readable list (generated) |
| `tools/build.py` | Builds `models.json`, `navies.json` and `ROSTER.md` from `src/` |
| `tools/check_units.py` | Checks every file against the rules below and against the map mod's country and army lists |

Months are written `YYYY-MM` and compare as text. The game starts in `1939-09`.

## units.json: unit types

```json
"mountain": {"name": "Mountain infantry company", "class": "rifles", "group": "Infantry", "power": 1.1, "men": 50,
  "cost": {"supply": 55, "manpower": 50}, "upkeep": 2, "mission": "rifles", "traits": {"terrain": {"mountains": 1.35}}, "desc": "..."}
```

- `class`: one of the engine's 8 arms. The 8 old ids (`rifles mg at mortar recon ifv tank artillery`) are kept as the
  base type of their own class with the numbers they had, so existing armies stay valid. `ifv` is now the light tank
  and `tank` the medium tank.
- `men`: always the class's own (rifles 50, mg 30, at 30, mortar 40, recon 40, ifv 30, tank 30, artillery 40), so the
  engine's count of men does not change. Machines per unit also go by class (ifv 30, tank 30, artillery 18).
- `power`, `cost`, `upkeep`: as before, for one unit.
- `mission`: the Defilade squad used in a played battle. Only ids the Europe mod already sends
  (`rifles mg at mortar recon ifv tanks artillery`). `mission_alt` is a closer squad (`sf`, `engineers`, `apc`,
  `manpads`, `grad`) to switch to once it has been checked in the game.
- `needs_model: true`: a country can raise the type only while `models.json` has a model of it in service for that
  country. All armour is like this: a country without tanks cannot recruit tanks.
- `fallback`: the type an army gets instead when a template or an event asks for a type the country does not have
  at that date. Follow the chain (`tank` -> `ifv` -> `tankette` -> `armoured_car` -> `cavalry`); it always ends in a
  type every country has.
- `group`, `desc`: for the recruiting screen.
- `traits` (all optional, the engine may ignore any of them):

| Trait | Meaning |
|---|---|
| `attack`, `defence` | Multiplies the unit's power when its army attacks or defends |
| `terrain` | `{terrain id: multiplier}` of the region fought in: `plains hills mountains jungle desert forest urban marsh` |
| `winter` | Multiplier in the winter season |
| `siege` | Multiplier when attacking a region with `fort` > 0 or a dug-in defender |
| `anti_tank` | Multiplier while the enemy has units of class `tank` or `ifv` in the battle |
| `anti_air` | Each unit lowers the losses of its army to air strikes (suggested: 4% each, at most 30%) |
| `landing` | Multiplier in a landing from the sea |
| `airborne` | `true`: may be dropped on a region within reach of a friendly airfield |
| `raid` | Multiplier in raids and ambushes (`gc_sortie.gd`) |
| `fast` | `true`: motorised or mounted, for pursuit and breakthrough rules |
| `scout` | `true`: counts as a recon unit for intelligence (`gc_offensive.gd`) |
| `riders` | `true`: in a played battle the vehicle brings a rifle squad with it. Other `ifv`-class types do not |

## models.json: national equipment

```json
"deu_panther": {"type": "tank", "countries": ["DEU"], "from": "1943-07", "name": "Panther platoon", "power": 4.8,
  "cost": {"supply": 430, "manpower": 30}, "upkeep": 13,
  "spec": {"gun": "7.5 cm KwK 42 L/70", "armour_mm": 80, "speed_kmh": 46, "weight_t": 44.8, "crew": 5}, "note": "..."}
```

Rule for (country, type, month): of the models of that type whose `countries` hold the country, with
`from` <= month and no `to` or month <= `to`, the one with the latest `from` is in service (ties: higher power).
It replaces the type's `name`, `power`, `cost` and `upkeep`. If there is none, the plain type applies, or the type is
not available when it has `needs_model`. A model without `from` is in service from the start.

`cost` and `upkeep` of a model are derived by `tools/build.py` from its power:
cost.supply = type cost x (power / type power)^1.25, rounded to 5; upkeep = type upkeep x power / type power, at least 1.
`spec` holds real-world data of the machine or weapon for a later battle version of the unit. The engine does not need it.

## templates.json

```json
{"default": {"inf": {"rifles": 5, "mg": 1, "at": 1, "mortar": 1, "artillery": 1}, ...},
 "DEU": {"pz": {...}},
 "recruit": {"default": {...}, "DEU": {...}}}
```

The ten kinds of `tools/world/armies.txt` (`inf big gar min mot pz arm cav mil mtn`) are all in `default`, with six
more for events: `mar` (marines), `para` (airborne), `part` (partisans), `mech` (armoured corps of 1942 and later),
`brk` (breakthrough force with heavy tanks and siege guns), `fort` (fortress troops). A country's own entry wins.
`recruit` replaces `DOCTRINE` and `DEFAULT` of `gc_ai.gd`. A type the country does not have is replaced by its
`fallback`. Every type in a country's own template is available to it in 1939-09 (checked), and the power of each
country's starting armies stays within about a tenth of what the old 8 types gave it (checked, see the table the
checker prints).

## machines.json

The shape `gc_machines.gd` reads: `mix`, `allies_mix`, and per country `mix`, `depot`, `reserve`, `per_week`, all by
class (`tank`, `ifv`, `artillery`). Added: `split`, how a class's machines divide over its types
(`{"tank": {"tank": 0.7, "assault_gun": 0.3}}`), to be renormalised over the types the country has at that date.

## ships.json and navies.json

```json
"submarines": {"name": "Submarine flotilla", "class": "submarine", "ships": 6, "points": 0.6, "cost_supply": 80,
  "weeks": 40, "clash": 0.4, "raid": 3.0, "escort": 0.0, "landing": 0.0, "desc": "..."}
```

- `points`: what one ship or flotilla adds to the navy's `fleet`. fleet = sum of points x the navy's `quality`.
- `clash`: weight of its points in a battle between fleets.
- `raid`: weight of its points in the danger it makes for enemy convoys.
- `escort`: weight of its points in lowering the danger for its own convoys.
- `landing`: weight of its points in support of a landing.
- `coastal: true`: counts only in sea zones that touch a coast of its own side.
- `from`, `from_by_country`: first month it can be ordered. `weeks`: shortest building time. `buildable: false`: never.
- `countries`: only these navies have the type.

```json
"JPN": {"fleet": 80, "quality": 1.16, "ships": {"battleship": 6, ...},
  "named": {"battleship": ["Nagato", "Mutsu", ...]},
  "building": [{"type": "battleship", "name": "Yamato", "due": "1941-12"}]}
```

`fleet` repeats the number of `tools/world/navies.txt`. `quality` is that number divided by the points of the ships
listed, so the map's balance is kept exactly while the ships are the historical ones. It stands for training, doctrine
and the state of the ships. `building` lists ships that were on the slips or ordered and came into service by 1945,
with the month they did.

## air.json

The four weapon ids of `gc_strikes.gd` (`rockets bomb missile shahed`) with WWII names and numbers, and national, dated
names in the same way as `models.json`.

## Sources and licence

Dates, names and specifications follow standard reference works and were cross-checked against public sources. Game
numbers (power, cost, points) are this mod's own. The files in this folder are original work, offered under the
Mozilla Public License 2.0 like the mod they are for.
