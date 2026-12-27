# How to write a models file (src/models/GROUP.json)

Read `../README.md` and `../units.json` first. You define the national, dated equipment ("models") of the countries in
your group for the 29 unit types of `units.json`. The game is a WWII grand strategy map that starts on 1 September 1939
and runs week by week to 1945.

## File

```json
{"models": {
  "deu_pz3": {"type": "tank", "countries": ["DEU"], "name": "Panzer III platoon", "power": 3.0,
    "spec": {"gun": "3.7 cm KwK 36 L/45", "armour_mm": 30, "speed_kmh": 40, "weight_t": 19.5, "crew": 5},
    "note": "Ausf. E/F; with the Panzer IV the medium tank of 1939-41"},
  "deu_pz4_long": {"type": "tank", "countries": ["DEU"], "from": "1942-04", "name": "Panzer IV (long 75) platoon", "power": 3.7,
    "spec": {"gun": "7.5 cm KwK 40 L/43", "armour_mm": 50, "speed_kmh": 40, "weight_t": 23.6, "crew": 5}}
}}
```

- **id**: lower case, digits, `_`. Start with the maker's or user's country code in lower case (`deu_`, `sov_`), or a
  short group tag for kit shared by several small countries (`lat_` Latin America).
- **type**: an id of `units.json`.
- **countries**: the map's ids (`tools/world/countries.txt` of the map mod). Several countries may share one model when
  the name and dates are the same for all of them. If a user got it later, give that user its own model.
- **from**: `YYYY-MM`, the month the equipment was with front-line units of that country in real numbers (not the
  prototype, not the first one off the line). **Leave `from` out** for anything in service on 1 September 1939.
- **to**: leave it out. The next model's `from` ends the one before. Use `to` only where a country stopped fielding the
  type for good with no successor.
- **name**: at most 44 characters. The equipment's usual name plus the unit word of its type
  (company, platoon, battery, section, squadron, troop, team, band). English spelling of foreign names, native
  designations where they are the common name ("Gebirgsjäger company", "25-pounder battery", "T-34 platoon").
  For plain infantry name the men or their rifle: "Rifle company (Lee-Enfield)", "Schützen company (Kar 98k)".
- **power**: see the anchors below. The checker allows 0.35 to 2.1 times the type's power.
- **spec**: real-world data, for a later battle version of the unit.
  - armour (class tank and ifv, and self-propelled guns): `gun` (main gun as usually written), `armour_mm` (thickest
    frontal plate), `speed_kmh` (road), `weight_t`, `crew`.
  - guns, mortars, rockets: `calibre_mm`, and `range_km` if you know it.
  - infantry, cavalry and the like: `weapons`, a short list ("Kar 98k, MG 34, MP 40"). Optional.
- **note**: optional, one short line: variants meant, who made it, anything a player would like to know.

Do not write `cost` or `upkeep`: the build derives them from power.

## What each country needs

1. **Timelines without holes.** For one (country, type) the models are generations: the first one usually has no
   `from`, each later one has the month it took over. Once a country has a model of a type it must have one in service
   in every later month to 1945-12 (the checker tests this).
2. **Great powers** (DEU ITA JPN GBR FRA SOV USA CHI): every type they really fielded, with every generation that
   mattered. Two to five generations for tanks, anti-tank guns, tank hunters, light armour; one to three for the rest.
3. **Other countries with a real army**: a named `rifles` model, their field gun (`artillery`), anti-tank gun (`at`),
   machine gun (`mg`), whatever armour they had (`tankette`, `ifv`, `armoured_car`, `tank`), and their special troops
   where they had them (`mountain`, `cavalry`, `marines`, `paratroops`, `commandos`, `partisans`).
   Later generations where they re-equipped (lend-lease, German deliveries, exile armies with British or US kit).
4. **Small countries**: a named `rifles` model is enough, shared between neighbours with the same kit if you like.
   Countries with no tanks get no armour models: then they cannot build any, which is right.
5. Types with `needs_model` in `units.json` exist for a country only through your models. Give a model only where the
   country really fielded that kind of unit (at least a battalion's worth), from the month it did.
   Types without `needs_model` (rifles, militia, motorised, mountain, marines, engineers, mg, at, tank_hunters, aa_gun,
   mortar, recon, cavalry, partisans, artillery, heavy_gun) fall back to the plain type, so a model there is for the
   name and for a power that differs from the standard.
6. Stay out of politics in names: use the troops' or equipment's ordinary historical name. No party formations.

## Power anchors

Use these so the four groups come out on one scale. Interpolate for anything between.

| Type | Anchors |
|---|---|
| rifles (1.0) | poorly armed or trained conscripts 0.8 to 0.9; ordinary infantry of 1939 1.0; good infantry with a strong squad MG or semi-automatic rifle (German, US from 1942) 1.1; late-war assault rifles or SMG-heavy 1.15 |
| militia (0.6) | 0.5 to 0.7 |
| motorised (1.15) | lorried infantry 1.15; Panzergrenadier or US armored infantry of 1943+ 1.3 |
| mountain (1.1) | 1.0 to 1.2 |
| marines (1.2) | 1.1 to 1.35 (US Marines of 1943+ 1.35) |
| paratroops (1.3) | 1.2 to 1.4 |
| engineers (1.1) | 1.0 to 1.2 |
| mg (0.8) | water-cooled WWI guns 0.75 to 0.8; MG 34 on tripod 0.9; MG 42 1.0 |
| at (0.9) | 25 mm 0.8; 37 to 40 mm 0.9; 45 to 47 mm 1.0; 50 to 57 mm 1.2; 75 to 76 mm 1.5; 17-pounder, Pak 43, 100 mm BS-3 1.7 |
| tank_hunters (0.6) | anti-tank rifles and grenades 0.5 to 0.6; bazooka, PIAT, Panzerschreck, Panzerfaust 0.9 to 1.1 |
| aa_gun (0.7) | 20 to 25 mm 0.7; 37 to 40 mm 0.9; heavy dual-purpose guns (8.8 cm, 85 mm, 3.7 inch, 90 mm) 1.3 |
| mortar (1.1) | 50 to 60 mm grenade dischargers 0.9; 81 to 82 mm 1.1 |
| heavy_mortar (1.4) | 107 to 120 mm 1.4 |
| infantry_gun (1.2) | 37 to 70 mm 1.0 to 1.1; 75 mm 1.2; 150 mm sIG 33 1.5 |
| recon (0.5) | 0.5 to 0.6 |
| cavalry (0.8) | 0.7 to 0.9 |
| partisans (0.5) | 0.4 to 0.6 |
| commandos (1.0) | 0.9 to 1.2 |
| tankette (1.2) | machine-gun tankettes (L3, TKS, Type 94, T-27) 1.0 to 1.1; Panzer I, Vickers Light Mk VI, Bren carrier 1.2 to 1.3; Renault FT 0.9 |
| armoured_car (1.5) | MG-armed 1.2 to 1.3; 20 to 37 mm gun 1.5; 45 mm BA-10, Panhard 178 1.6; Puma, Greyhound, Staghound, Daimler 1.8 to 2.0 |
| halftrack (1.7) | Universal Carrier as infantry carrier 1.4; Sd.Kfz. 251, M3 half-track 1.7 to 1.8 |
| ifv = light tank (2.2) | 20 mm gun (Panzer II, L6/40) 1.8 to 1.9; R35, H35 2.0; T-26, BT-7, 7TP, LT vz.35 2.1 to 2.2; Panzer 38(t), M3 Stuart 2.3 to 2.4; T-70 2.3; M5 Stuart 2.5; M24 Chaffee 2.9 |
| tank = medium (3.0) | M11/39 2.2; Type 97 Chi-Ha 2.3; M13/40 2.6; T-28, A9/A10/A13 cruisers 2.7 to 2.8; Panzer III and IV of 1939 3.0; Crusader 3.0; M3 Lee 3.2; SOMUA S35 3.3; Panzer IV long 75 3.7; M4 Sherman 75 3.7; T-34/76 3.8; Cromwell 3.9; Sherman 76 4.2; T-34-85 4.3; Comet 4.4; Panther 4.8 |
| tank_heavy (4.2) | T-35 2.8; Matilda II 3.6; Char B1 bis 3.8; Churchill 4.2; KV-1 4.4; M26 Pershing 5.2; Tiger I 5.5; IS-2 5.6; Tiger II 6.2 |
| assault_gun (3.0) | StuG III short 75, SU-76 2.8; Semovente 75/18 3.0; Marder, M10, StuG III long 75 3.6 to 3.7; SU-85, Hetzer, Jagdpanzer IV 4.0; M36, SU-100, Jagdpanther, ISU-152 4.6 to 5.0 |
| artillery (1.6) | 75 to 77 mm guns of WWI design 1.4; modern 75 to 88 mm and 105 mm howitzers 1.6 to 1.8 (25-pounder, leFH 18, ZiS-3, M2A1 1.7 to 1.8) |
| heavy_gun (2.3) | WWI 150 to 155 mm 2.1; modern 150 to 155 mm 2.3 to 2.5; 203 mm 2.7 |
| rocket_artillery (2.0) | 1.9 to 2.3 |
| sp_artillery (2.1) | 2.0 to 2.4 |

A country's doctrine, training and luck are not part of power: a 1939 German rifle company is 1.1 because of its
weapons, not because of its victories.

## Accuracy

Dates and designations must be right. Use what you know, and look up anything you are not sure of with web search
(service entry months, gun designations, armour thickness). If two sources disagree, take the one about front-line
service and say so in `note`. Never invent a vehicle or a date: leave a model out rather than guess.

## Check your file

```
python3 tools/check_units.py --map-tools /home/user/ww2-map-ref/defilade-ww2/tools/world --src src/models/GROUP.json
```

It must end with `0 errors`. Warnings about missing `spec` on armour should be fixed too.
