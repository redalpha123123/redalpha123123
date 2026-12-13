<p align="center">
  <img src=".github/banner-skyline.jpg" alt="Leonida Patrol" width="100%">
</p>

**Leonida Patrol** makes you a patrol officer in GTA VI. You pick your own
stations, the radio crackles with calls, your officer answers in real Florida
Highway Patrol 10-codes, and every stop ends with a call you have to get right:
ticket, arrest or let them go. Get it wrong and it costs you.

|  |  |
| :--- | :--- |
| **Game** | GTA VI 1.0.2.1, PC |
| **Needs** | [VISE](https://github.com/letilav0/VISE) 0.4.0 or newer |
| **Version** | 1.0.0, see the [changelog](CHANGELOG.md) |
| **State** | 1.0.0. Some parts are still untested, see [Not played through yet](#not-played-through-yet) |
| **License** | Code GPL-3.0, officer voice CC BY-NC-SA 4.0 ([details](#credits)) |

## Expanded edition

This copy adds a career through the units of the force on top of Leonida Patrol 1.0.0.

**Six levels.** Open **F4 → Leonida Patrol: Career** and transfer once a level is open:

| Level | Unit | Opens at | Its work |
| :--- | :--- | :--- | :--- |
| 1 | Patrol | start | traffic stops, welfare checks, noise complaints, vandalism, car break-ins |
| 2 | Traffic & Highway | 400 XP, rep 45 | speeders, wrong-way drivers, DUI checkpoint runners, plate reader hits, highway crashes, bike races |
| 3 | Air Unit | 1000 XP, rep 50 | pursuits across the map, getaway cars, suspects hiding at night; a pursuit won from a helicopter pays extra |
| 4 | Detective | 2000 XP, rep 55 | warrants, stakeouts, car-theft stings, identity fraud, follow-ups; airtight cases pay extra |
| 5 | SWAT | 3500 XP, rep 60 | bank robberies, hostage takers, drug house raids, armored truck heists, gang hideouts, **sniper overwatch** |
| 6 | National Guard | 6000 XP, rep 65 | looting after a hurricane, riots, escaped prisoners, checkpoint breaches, gang wars |

Each unit gets mostly its own calls, pays more XP the higher it is, and hands out its own duty kit when you go on
duty (needs the plugin). You can transfer back down any time.

**Sniper overwatch (SWAT).** Get 40 to 115 m from the suspect and hold. After 12 seconds in position the team lead
gives the green light. A shot on the green light is a clean shot; a shot before it gets you written up.

**Also new:** a badge number and callsign, a service record, 21 medals and achievements, three goals every shift,
crime levels per neighborhood (arrests in high-crime areas pay extra, news reports when an area is cleaned up) and
fatigue after 90 minutes on duty. The new radio lines are made with `tools/make_voice.py` from
`tools/voice_lines.json`.

**K-9.** From 400 XP, F4 → **Leonida Patrol: K-9** takes your dog along. You name it (20 names to cycle through,
or any name under the `k9_name` key of the save file). At a stop it sniffs the car or the person and alerts on drugs
and guns. For now the dog rides along in the menus only: there is no dog in the world yet.

**Dirty cop.** Off until you turn it on in F4 → **Leonida Patrol: Dirty work**. Take bribes, shake down people on
foot, pocket evidence and sell the stash, plant evidence, take a gang's money. Each act adds IA heat; some drivers are
Internal Affairs stings. At 70 heat IA investigates, at 100 you are fired. Fired, you can appeal with a lawyer
($1,500), start over at a sheriff's office as a Cadet, or (if you took gang money) make an informant deal and survive
the gang's revenge.

**Underworld.** With dirty cop actions on, F4 → **Leonida Patrol: Underworld** opens the criminal side: work for
the Saints or Los Lobos (loyalty raises the pay, the rival gang puts a price on your head), take gang jobs from a secret
radio channel (drug runs, escorts, raid tip-offs, making evidence disappear), buy drugs and hide them in up to five
stash spots on the map (IA raids them when you are hot), hire up to five dealers who sell from your stashes, and keep
dirty money apart from clean pay: spend it (adds heat) or launder it through a car wash, beach bar or nightclub. A
police scanner and a judge on the payroll lower the risk. F4 → **Leonida Patrol: Garage** buys the car, bike, boat or
helicopter you sit in and delivers it wherever you are later.

**Gang ranks.** Jobs earn street rep, separate from police XP: Informant, Lookout, Runner, Enforcer, Lieutenant,
Kingpin. Each rank pays more, opens new jobs and lets you run more dealers (1 to 12). Lookouts watch corners; runners
move bigger packages; enforcers collect debts, silence witnesses, hit rival dealers and take over turf; from Enforcer
on there are heists (store, armored truck, then jewelry store and bank as Lieutenant): be on scene, then drive the crew
to the drop (a patrol car pays extra). On duty, a heist comes in as a dispatch call: let them go, or **arrest your own
crew** for the badge. Drug deal ride-alongs can be setups: side with the gang or with the badge. A Kingpin takes $2,000
every 10 minutes; every rank from Runner up adds IA heat.

**Disguises.** Buy clothes, masks, hats and glasses in the game's stores, then save what you wear in one of three
slots (F4 → **Leonida Patrol: Disguises**) and swap in a second. Off duty in a disguise, gang jobs are half as risky
and bring less heat; a covered face (mask, or hat and glasses) cuts the risk further. After a heist witnesses describe
your clothes: change before IA puts it together, or pay $500 for a quick change into the nearest person's clothes. No houses: a script cannot add buildings to the game.

Not done yet: flying the helicopter yourself with a searchlight, spike strips unit uniforms and
vehicles, station and car upgrades. They need game functions that are not verified for this build.

## A shift in Leonida

1. **Clock in.** Drive to one of your stations and use the **GO ON DUTY** prompt.
   You get the uniform of the nearest officer, full health, armour and a fresh
   magazine. Police cars around you unlock, and the cops leave you alone.
2. **Wait for the radio.** Every 45 to 110 seconds dispatch puts out a call:
   a traffic violation, a stolen car, a drunk driver, a wanted fugitive or a
   pursuit already running. Take it and your officer answers *"10-51, en route"*.
3. **Light them up.** Find the red marker and pull the car over, or stop any car
   in front of you on your own. Your officer reads the tag over the radio in
   NATO phonetics and dispatch comes back with what it found.
4. **Work the stop.** Walk up to the window and talk. Check the papers, ask
   questions, run a breath test, search the car. The license and the
   registration show up as cards on screen.
5. **Decide.** A ticket backed by something you actually checked pays well.
   Ticketing or cuffing someone who did nothing costs XP.
6. **Bring them in.** Some drivers floor it. Ram them or box them in. A cuffed
   suspect climbs into your back seat. At the station they get out and you walk
   them to the door to book them. Or call prisoner transport for less XP.

## Getting started

**Install.** Set up VISE first (`Install-VISE.cmd` from the VISE Runner Bundle).
Then download **`LeonidaPatrolInstaller.exe`** from the
[latest release](https://github.com/Zockernext/leonida-patrol/releases/latest) and run it. It finds your VISE folder (the one holding `vise_core.dll`),
copies the mod into its `scripts` folder and sets two values in `vise.ini`:
`enable_overlay = true` and `max_source_bytes = 262144`. Your old `vise.ini` is
kept as `vise.ini.leonida-backup`, and your saved progress is never touched.

```
LeonidaPatrolInstaller.exe                      find VISE and install
LeonidaPatrolInstaller.exe -Target "D:\Game"    install into that folder
LeonidaPatrolInstaller.exe -Uninstall           remove the mod, keep your saved data
```

<details>
<summary>Installing by hand</summary>

Set the two `vise.ini` values above, then copy this repo's `scripts` folder next
to your runner `.exe`:

```
scripts\
├── leonida_patrol.luau      the script VISE loads
├── lib\
│   └── leonida_patrol_*.luau  parts of the mod (HUD, lights, partner, ...)
└── leonida_patrol\
    ├── police_station.png   station icons
    ├── sheriff_station.png
    └── voice\               radio clips (.opus)
```

Start the game and look for `leonida_patrol: loaded` in `vise.log`.
</details>

**Your first station.** Key Lento Police Department is already built in. For more,
drive to a police station or sheriff's office, open **F4** → **Extensions &
Custom Menus** → **Leonida Patrol: Places** and pick **Add police station here** or
**Add sheriff's department here**. Up to 32 stations are kept.

## First steps

Do this once, in this order:

1. **Go on duty.** Drive to the Key Lento Police Department (or a station you
   added) and use the **GO ON DUTY** prompt. You get the uniform, health, armour
   and ammo, and $500 duty pay to start with.
2. **Open the locker room.** On duty, the same prompt at the station now reads
   **LOCKER ROOM**. It sells armour, a first aid kit and ammo, and holds the
   car options below.
3. **Buy a patrol car.** Police cars stay locked; yours comes from the patrol
   car shop next to the station (locker room → **Patrol car
   shop**). **LB / RB** switch the model, **A** buys it and opens its equipment:
   light bar, livery, push bar, cage and paint. **X** takes the car, **B** leaves.
   The first model costs $300; better models cost more and need a higher rank.
   To change the car you drive, park it near the shop and open the shop again.
4. **Bring the car to you.** Lost it or parked far away? Locker room →
   **Bring my car**. **Repair patrol car** costs $100.
5. **Get in and take a call.** Dispatch offers a call every minute or so:
   **D-pad Right** takes it. No call yet? Pull over any car in front of you
   with **D-pad Left**.
6. **Earn money.** Duty pay grows with your XP (about $1.50 per XP). Good
   stops, backed tickets and arrests pay; wrongful ones cost you. At a gas
   station your patrol car can be refilled for $25.

If the locker room or the shop is empty, make sure you are on duty. The mod
learns police models and their equipment from patrol cars it has seen, so give
it a moment near parked ones.

## Buttons

| Controller | Keyboard | Does |
| :--- | :--- | :--- |
| LB + D-pad Down | Alt+P | Go on or off duty (at a station) |
| D-pad Right | Alt+Y | Take the call dispatch is offering |
| D-pad Left | Alt+E | Pull over the call's car, or the car in front of you |
| – | Alt+B | Request backup |
| LB + D-pad Left | Alt+X | End the current call |
| RB + D-pad Right | Alt+T | Call prisoner transport |
| RB + D-pad Down (press again for each stage) | Alt+K | Emergency stages in a police car: lights and siren, then lights only, then off |
| L3 in a police car (once / twice quickly) | – | The game's light bar button: lights and siren, or off / siren sound off or on |
| RB + D-pad Up | Alt+L | Lights and siren on / off |
| X (while aiming a gun at someone) | Alt+G | Shout a command: hands up, step out, don't move |
| RB + D-pad Left, then F4 menu | Alt+H | Show or hide the HUD |

The HUD always shows the next step and the button for it, so you don't have to
learn this table.

## On the radio

Dispatch and your officer have their own voices, made with
[Piper](https://github.com/rhasspy/piper) and run through a radio filter.

| When | Your officer says | Dispatch says |
| :--- | :--- | :--- |
| You clock in / out | 10-8 / 10-7 | Copy |
| You take a call | 10-51, en route | |
| You light someone up | 10-50, area, tag in NATO phonetics | Result of the tag check |
| They run | 10-31 | All units |
| You make an arrest | 10-15, one in custody | Copy |
| The stop is over | 10-98 | Copy |

Calls use the state's signal codes: signal 1 for a drunk driver, 10 for a stolen
car, 99 for a hit. Turn the voices off in the F4 menu: **Leonida Patrol: Settings** →
**Dispatch voice**.

## At the driver's window

- **License and ID:** the license card: name, address, date of birth, status,
  warrants and priors.
- **Run the plate:** the registration card: owner, registration, insurance,
  reported stolen.
- **Questions:** five of them. Nervous and drunk drivers give themselves away.
- **Breath test:** blood alcohol against the 0.08 % limit.
- **Order out, frisk, search the car:** for what they carry and what's in the car.
- **Citation:** ten offences, from a red light ($150) to DUI ($1,000).
- **Arrest** or **let them go**.

## Your career

You start as a Cadet and work up to Captain. Arrests, citations and won pursuits
count, and so does being right. Stations, XP and stats are saved in
`scripts\.data\leonida_patrol.json`.

Stations show a blue shield (police) or a gold star (sheriff) above the building
from 6 m to 100 m away, and a marker on the map named after the nearest police
impound, for example "Key Lento Police Department".

## Not played through yet

These parts are built but haven't been tested in the game. Expect bugs:

- the driving AI: drivers pulling over to the kerb, or fleeing
- "Order out of the vehicle"
- the light bar staying on after you get out
- the license and registration cards (the HUD itself works)
- prisoners getting out at the station and being walked to the door
- the patrol partner, and officers ignoring your drawn gun
- suspect behaviour (running at the lights, flooring it at the stop, ignoring you
  until the siren) and the use-of-force penalty
- calls across the map, and a running stop surviving a mod update
- calls on foot (shoplifting, drunk person, disturbance, suspicious person)
- the locker room and its patrol car
- the weapon store, the patrol car shop and the uniform with your own face
- the new patrol computer (top right), the message cards and the introduction

## Limits

- Suspects are real drivers from the traffic around you. With no traffic nearby,
  dispatch reports the suspect lost.
- The driving AI uses commands that aren't verified for game build 1.0.2.1.
  Each group switches itself off after its first error (`driving ai '...' off`
  in `vise.log`).
- Weapons come from the weapon store (the small plugin `leonida_native.asi` hands them out). There is no taser: the game refuses the Coil Shocker for the player.
- The game gives no plate text or zone names, so tags are made up per stop and
  areas come from a list of named places.

## The plugin

The small plugin `plugins/leonida_native.asi` gives out weapons and builds the uniform with your own face. Its source is in [`plugin-src`](plugin-src). Build it with CMake against the VISE SDK (`-DCMAKE_PREFIX_PATH=<sdk folder>`). The mod also runs without it, then weapons, armed suspects and the own-head uniform are missing.

## Credits

- Code: [GPL-3.0](LICENSE).
- Dispatch voice (`voice\*.opus` except `j_*`): Piper voice
  [en_US-lessac-high](https://huggingface.co/rhasspy/piper-voices/tree/main/en/en_US/lessac/high),
  trained on the Blizzard 2013 Lessac data
  ([license](https://www.cstr.ed.ac.uk/projects/blizzard/2013/lessac_blizzard2013/license.html)).
- Officer voice (`voice\j_*.opus`): Piper voice
  [en_US-ryan-high](https://huggingface.co/rhasspy/piper-voices/tree/main/en/en_US/ryan/high),
  trained on RyanSpeech, **CC BY-NC-SA 4.0**: no commercial use.
- 10-codes: the Florida Highway Patrol list on RadioReference.
- Built on [VISE](https://github.com/letilav0/VISE) and its UI kit.
- `plugins/leonida_native.asi` (source in [`plugin-src`](plugin-src), built with the VISE C++ SDK): the weapon hand-out and outfit code are ported from vise-menu (MIT) by the VISE authors.
