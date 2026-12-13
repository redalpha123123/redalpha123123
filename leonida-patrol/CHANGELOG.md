# Changelog

All notable changes to Leonida Patrol. Versions follow `MAJOR.MINOR.PATCH`.

Things marked *(experimental)* use game functions that are not fully verified
yet: if something misbehaves, please open an issue with your `vise.log`.

## 1.0.0 – 2026-12-12

The first full release: a new interface from top to bottom, a weapon store, a patrol car
shop, your own face in uniform, a short introduction and many fixes.

### Added
- **Introduction for new players:** five small tasks above the map walk you through
  your first shift and tick off while you play. You can start or stop it in the F4
  menu *(not tested yet)*.
- **Controls overview:** every button on one screen, in the locker room and in the F4
  menu. It shows controller or keyboard, whichever you use *(not tested yet)*.
- **Patrol car shop** *(experimental)*: buy a patrol car and change its light
  bar, livery, push bar, cage and paint. Park your own patrol car near the shop
  to change that one.
- **Your own head in uniform** *(experimental)*: on duty you wear the full police
  uniform and keep your own face, hair and beard. The first time an officer has to
  be nearby; after that the uniform is remembered.
- The installer now also installs the small plugin `leonida_native.asi`, which the
  uniform and the weapon store need. Restart the game after installing.
- **Save my position** (F4, Places): writes down where you stand and which way
  you look.
- **Weapon store** *(experimental)* in the locker room: five duty kits by rank, from the
  sidearm kit ($100) to the full kit with shotgun and SMG ($900). Rows stay grey until
  you have the rank. Your weapons are taken away again when you go off duty. The small
  plugin `leonida_native.asi` hands them out.
- **Teleport to station** (F4): jump to any of your stations from anywhere.
- **New call "Gunman: shots fired":** the driver stops, pulls a pistol and shoots. Shooting
  an armed suspect in that fight is justified and does not get you suspended.
- **Armed drivers fire for real** *(experimental)* when the plugin is installed; without
  it they fight with fists.

### Changed
- **New look:** the duty display, the call and the radar are now one patrol
  computer at the top right. Messages are cards at the bottom, short notices sit
  above the map *(not tested yet)*.
- **Locker room, weapon store and shift report** have their own screens instead of
  a plain list and a line of text *(not tested yet)*.
- Distances are shown in feet and miles.
- **F4 menu tidied up:** four pages (duty, settings, places, XP and money) with
  short names. Test entries are hidden until you turn on **Show test menus** in
  the settings.

### Fixed
- Alt+K switched the siren and also saved your look as the uniform. It only does the
  siren now; saving the look is in the F4 settings.
- The F4 menu showed "On duty: OFF" while you were on duty.
- Cars from the patrol car shop: the engine is started for you, which the light
  bar needs, and the shop no longer leaves out or mixes up the roof bar
  *(not tested yet)*.
- Menu clicks were lost after a cold start ("works on the third try"). The first
  click counts now.
- Teleport and the F4 pages worked only while on duty. They work any time now.
- Your partner could pull you out of your own car and then stood around. He rides along
  as a proper group member now *(not tested yet)*.
- Officers no longer attack you when you get into a patrol car, and the police ignore
  you while you are on duty *(not tested yet)*.
- The dispatch message showed only a cut-off red "DISPATC" chip, and the radar covered
  the top of the document card. Both fixed.
- A crash on the loading screen that could happen after an update is gone.
- Animals are no longer picked as suspects on foot.

### Known limits
- **No taser.** The game refuses to hand the Coil Shocker to the player on every route we
  could find (the same happens in vise-menu), so the kits have a pistol, knife, shotgun and
  SMG only. A script taser is planned for a later version.

## 0.9.1 – 2026-12-11

### Changed
- **Radar redesigned:** metal housing, seven-segment displays with unlit ghost
  segments and a soft glow, a lamp that lights when a target is locked, a red
  lamp that blinks for a fast target, and the tag shown as a small plate.
- Accident scenes: the cars stand further apart so trucks no longer clip into
  the other car.

## 0.9.0 – 2026-12-11

### Added
- **Patrol radar** (top right, on duty in a car): dual radar with your speed, the
  speed of the car right ahead and its tag, in mph. A target over 60 mph shows red
  in the FAST window.
- **Random traffic events:** every minute or two a car near you runs red lights,
  speeds or weaves through traffic. A yellow marker follows it; pull it over for a
  justified stop (+XP, the right offence on the ticket).
- **Personalities:** drivers and people on foot answer differently (polite,
  annoyed, panicked, cocky, tired, chatty, drunk). Honest people repeat their story,
  liars change it.
- **People run:** a shoplifter or other guilty person on foot can bolt. They show
  warning signs first (nervous, looking around) and flee when the stress gets too
  high; catch them within 3 m or lose them.
- **Armed drivers** *(experimental)*: some get out after the stop and fight with
  fists or run. No shots are fired.
- **Gun pointed at someone:** they get scared and may raise their hands. A command
  button (X, Alt+G) shouts "Show me your hands", "Step out of the vehicle" and "Don't move".
- **Every call in the test list:** F4 page "test every call".
- New officer voice clips for the commands and the accident call.

### Changed
- People now leave a car through the door instead of teleporting out.
- Fleeing drivers push harder through traffic.
- Accident scenes: cars stand closer together and drivers walk out.
- The patrol car from the locker room is placed lower (no more floating).
- The stop key works again at buses and trucks.

## 0.8.0 – 2026-12-11

### Added
- **Reputation** (0–100, shown as REP in the HUD): clean arrests, backed
  tickets, polite stops and won pursuits raise it; wrongful arrests, contested
  tickets, letting criminals go, lost court cases and use of force lower it.
  High reputation brings more serious calls. Low reputation keeps you on minor
  calls, Internal Affairs warns you, and below 10 you are suspended.
- **Evidence in court:** when a prisoner is booked, every charge needs its
  proof: breath test for DUI, ID check for a warrant, plate check for a stolen
  car, search or frisk for drugs. Nothing proven means the case is dismissed
  (−40 XP), everything proven earns a bonus.
- **Shift report** when you go off duty: time, arrests, tickets, warnings,
  pursuits, court cases, mistakes, XP, pay and reputation change.
- **GPS route to calls:** a call across the map sets a waypoint, so the
  minimap shows the route line. It is cleared when you arrive or the call ends
  (a waypoint you set yourself in the meantime stays).
- **XP and money page** in the F4 menu ("Leonida Patrol: XP and money"): give
  or take 100 / 1000 XP and $100 / $1000, or reset either to zero.
- **Refuel patrol cars** ($25): the game's pumps do not take police cars, so at
  a gas station your patrol car shows a REFUEL prompt when you stand next to it.
- **Backup** *(experimental)* (Alt+B or F4): a patrol unit drives to you with
  lights on, joins a pursuit, and clears when the call is done.
- **Your partner works with you:** runs the plate at a stop, gets out and
  covers the car, and talks on the radio during a pursuit.
- **Radio traffic:** other units and dispatch talk now and then; F4 page
  "Leonida Patrol: radio" sends 10-4, Code 4, 10-8 or asks for your status
  (Code 4 also sends backup home).
- **Locker room: Repair patrol car** ($100): fixes the patrol car you drove
  last (within 60 m), otherwise the nearest police car.

### Added
- **More kinds of calls:** armed robbery suspect, road rage, street racing, gas station drive-off
  (by car), and a man with a gun, drug activity and trespassing (on foot). Some come with a
  dispatch update that the suspect is armed; a frisk or search can find the weapon.

- **Launcher window:** `LeonidaPatrolInstaller.exe` (from the release page) installs, updates and removes the mod,
  finds your VISE folder by itself and can start the game.
- **Partner combat test** *(experimental)*: F4 entry "Experiment: partner engages the suspect (5 s)" sends your
  partner at the suspect for five seconds. Never automatic; suspects still do not shoot.

### Changed
- **New logo** ("Neon Leonida Patrol Skyline") in the README, the launcher window and the program icon.
- **Ask for ID goes over the radio:** you call the check in (10-29), dispatch answers by voice
  with random wording: clear, active warrant, or invalid license. The warrant no longer
  shows on the license card.
- **Radio chatter is spoken** by other units and dispatch, not only shown as text.
- **Emergency lights in stages:** one button (Alt+K / RB + D-pad Down) steps through
  lights only, lights and siren, and off. L3 keeps the game's behaviour.

### Fixed
- Stops are more reliable: stopped drivers stay put, fleeing drivers keep fleeing, and released cars drive on again.
- During a stop the driver-check message lost letters (too much drawn at once); the text is shorter now.
- Dogs are no longer picked as suspects on foot.
- Map markers from older mod versions stayed in the world after an update;
  they are now removed when the mod loads.
- Animals (birds on roofs and the like) are no longer picked as suspects on foot.
- Suspects on foot are now found at the reported place, not wherever you
  happen to arrive from.

## 0.7.0 – 2026-12-11

### Added
- **Calls on foot:** shoplifting, public intoxication, disturbance and
  suspicious person. The suspect is a pedestrian marked in red; walk up and
  they stop for you. Ask for ID, ask questions, breathalyzer, frisk, then ticket,
  arrest or let them go. Some wave you off the first time.
- **New tickets on foot:** public intoxication, disorderly conduct, petty theft,
  drug paraphernalia, loitering.
- **Calls change on the way:** dispatch passes on new reports while you look
  for the suspect ("the stolen car was used in a robbery", "the driver looked
  drunk"), and the suspect's record or behaviour changes with them.
- **Dispatch follows the suspect car** while you look for it: heading, area and
  speed every 15 s.
- **Time of day matters:** drunk drivers and public intoxication mostly at
  night, shoplifting mostly by day.
- Calls happen at fitting places: shoplifting at shops and gas stations, drunk
  people at bars.
- Test calls for the new calls on foot.
- **Light bar stays on when you get out alone** *(experimental)*: a hidden
  officer keeps the driver seat warm and leaves when you walk back to the car.
- **Locker room:** on duty the station door says LOCKER ROOM and opens a menu:
  body armour, first aid kit, ammo, full restock, a patrol car, or go off duty.
  You pay with **duty pay**, earned with every XP (shown in the HUD; you start
  with $500). Mistakes cost money too. The patrol car is the nearest parked
  police car, marked on the map, or a new one brought around behind you
  *(experimental)*. Weapons can't be handed out by a script: use vise-menu
  loadouts.

### Changed
- The free "Restock at the station" is now the locker room (going on duty
  still gives you a full kit for free).

### Fixed
- The "can't aim" symbol on people on duty: the "everyone ignores you" setting
  from 0.5.0 is off again (officers are kept calm another way).

## 0.6.0 – 2026-12-11

### Added
- **Your work survives mod updates.** A running traffic stop, your prisoners,
  your patrol partner and the call you are driving to are kept when the script
  reloads (a new version is installed while the game runs).
- **Test calls** (F4 → *Leonida Patrol: test calls*): start a call right away
  with a chosen suspect: runs at once, floors it at the stop, ignores you until
  the siren, cooperative, pursuit, wanted fugitive, or a call across the map.
- **Four new calls:** reckless driver, hit and run, suspended license, expired
  registration.
- Calls now come up with different frequency (traffic violations most often,
  pursuits least).

### Changed
- Dispatch calls are now plain data in `scripts/lib/leonida_patrol_calls.luau`:
  new calls can be added there without touching the code.
- Losing a rank now says **Demotion** instead of "Promotion".

### Fixed
- A call without its own radio clip no longer switches the dispatch voice off
  for the rest of the session.

## 0.5.0 – 2026-12-11

### Added
- **Calls across the map:** dispatch sends you to a real place (shop, gas
  station, bar, bank) 300 m – 1.5 km away. A yellow marker shows the way on the
  map and on screen; the suspect is found when you get there.
- **Suspects behave differently:** some run as soon as they see your lights,
  some pull over and then floor it when you walk up, some ignore you until the
  siren is on, most comply.
- **Dispatch updates during a chase:** heading, area and speed every 15 s.
- **Use of force:** shooting a suspect or prisoner without cause brings
  Internal Affairs, −500 XP and a 5-minute suspension from duty. A fleeing
  suspect with a warrant is only reviewed (−100 XP).
- Officers near you no longer react to your drawn gun while you are on duty
  *(experimental)*.

### Fixed
- Suspects can be targeted again (the "can't aim" symbol on suspects).
- Pursuits no longer end after 3 seconds when the fleeing car is slow to start.
- Talking to drivers of tall trucks: the car's distance counts too, and a stuck
  talk menu is reset by the stop key.

## 0.4.0 – 2026-12-11

### Added
- **Patrol partner** *(experimental)*: walk up to an officer, talk (TALK
  prompt or D-pad Left) and ask them to ride with you. They follow you, get in
  your car, wait on command and can be dismissed.
- **New HUD "call first":** the active call as headline, status chips (ON DUTY,
  PURSUIT, CALL WAITING), the next step with controller buttons, messages in the
  lower third that fade in and out.
- **Prisoners** stay in the car and are walked to the station door when you
  arrive *(experimental)*.
- The light bar can stay on while you are out of the car if your partner takes
  the wheel *(experimental)*.

### Changed
- The mod is split into several files under `scripts/lib/`
  (`leonida_patrol_*.luau`); the installer copies them.
- The stop key (D-pad Left / Alt+E) opens the talk menu within 6 m of a stopped
  driver, also for tall trucks.

## 0.3.0 – 2026-12-11

### Added
- **Dispatch voice:** calls are read out over the radio with the area, and
  dispatch asks for a free unit (F4 toggle *Dispatch voice*).
- **Officer radio:** your officer answers with Florida Highway Patrol codes
  (10-8, 10-7, 10-51, 10-50 with area and tag, 10-31, 10-15, 10-98).
- **Traffic stops:** generated plates, license status, priors, warrants,
  registration, insurance and blood alcohol. Run the plate, ask questions,
  breathalyzer, frisk. Ten citation offences with fines; XP rewards checks that
  back the decision.
- **Document cards:** the driver's license (or ID card) and the vehicle
  registration appear top right during a stop.
- **Light bar and siren:** L3 once = lights only, twice = lights and siren, like
  the game's own button.
- **Order out of the vehicle:** the driver stays out and gets back in when
  released.
- **Installer:** `Install.cmd` finds any VISE install, copies the mod and sets
  `vise.ini`.

### Changed
- The uniform survives script reloads and comes off on a new game.

## 0.2.0

- Station icons, map markers named after the nearest impound, callouts,
  pursuits, prisoners and transport, XP and ranks, uniform on duty, duty kit.
