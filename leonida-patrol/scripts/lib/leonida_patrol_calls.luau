-- Leonida Patrol: the dispatch calls, as data. Loaded by leonida_patrol.luau
-- with require(); add a call here, no code needed.
--
-- Fields of a call:
--   id            unique word; the radio plays "kind_<id>" if that clip exists
--   title, brief  what dispatch says (brief ending " near you." / " in your area."
--                 is rewritten to name the place when the call is across the map)
--   weight        how often it comes up compared to the others (default 1)
--   flee          chance the driver does not simply comply (see moods)
--   moods         optional exact chances { flee_early, flee_late, stall }; the rest
--                 complies. Without it the moods come from flee.
--   warrant, contraband   chances for the driver's record
--   stolen, dui, violation  flags the record and the citation checks use
--   start_pursuit the chase starts as soon as the suspect is found
--   record        fixed record fields, e.g. { license = "Suspended" }
--   far           false = always near the player (default: a place 300 m - 1.5 km away)
--   places        kinds of place the call happens at: gas, shop, bank, bar, auto, gym
--   day, night    weight factor by the game clock (night = 21:00 - 5:00)
--   twists        { { chance, after, text, record, mood } }: dispatch passes on a new
--                 report while you look for the suspect (one per call)
-- scene        "accident": no suspect; two traffic cars are staged as a crash (lib/leonida_patrol_scene.luau)
-- Calls on foot (lib/leonida_patrol_foot.luau):
--   on_foot       the suspect is a pedestrian; walk up and talk
--   crime         "theft" | "drunk" | "disturbance" | "suspicious"
--   drunk         the person has been drinking (like dui, without the car)
--   carry_item    { text, arrest, theft, chance }: what a frisk finds
--   arrest_chance chance the crime alone justifies an arrest (e.g. threats)
return {
    {
        id = "traffic", title = "Traffic violation", weight = 3,
        brief = "A driver just ran a red light near you.",
        flee = 0.08, warrant = 0.08, contraband = 0.2, violation = true,
        twists = { { chance = 0.2, text = "Caller adds: the driver looked drunk.", record = { bac = 0.11, dui = true } } },
    },
    {
        id = "reckless", title = "Reckless driver", weight = 2,
        brief = "A driver is speeding and weaving through traffic near you.",
        moods = { flee_early = 0.2, flee_late = 0.1, stall = 0.2 },
        warrant = 0.1, contraband = 0.25, violation = true,
    },
    {
        id = "stolen", title = "Stolen vehicle", weight = 2,
        brief = "A car reported stolen was seen in your area.",
        flee = 0.5, warrant = 0.15, contraband = 0.3, stolen = true, night = 1.5,
        twists = { { chance = 0.3, text = "Update: the stolen car was used in a robbery. Expect the suspect to run.",
            mood = "flee_early", record = { warrant = true, warrant_for = "Armed robbery" } } },
    },
    {
        id = "dui", title = "Possible drunk driver", weight = 2,
        brief = "Callers report a car swerving across lanes.",
        moods = { flee_early = 0.1, flee_late = 0.1, stall = 0.25 },
        warrant = 0.05, contraband = 0.15, dui = true, night = 3, day = 0.5,
    },
    {
        id = "hitrun", title = "Hit and run", weight = 1.5,
        brief = "A car drove off after a crash near you.",
        moods = { flee_early = 0.35, flee_late = 0.2, stall = 0.1 },
        warrant = 0.15, contraband = 0.2, violation = true,
        twists = { { chance = 0.3, text = "Witness: the driver smelled of alcohol.", record = { bac = 0.13, dui = true } } },
    },
    {
        id = "suspended", title = "Suspended license", weight = 1.5,
        brief = "A plate reader flagged a driver with a suspended license in your area.",
        moods = { flee_early = 0.1, flee_late = 0.15, stall = 0.15 },
        warrant = 0.1, contraband = 0.15, record = { license = "Suspended" },
    },
    {
        id = "expired", title = "Expired registration", weight = 1.5,
        brief = "A plate reader flagged a car with an expired registration near you.",
        moods = { flee_early = 0.05, flee_late = 0.05, stall = 0.2 },
        warrant = 0.05, contraband = 0.1, record = { registration = "Expired" },
    },
    {
        id = "fugitive", title = "Wanted fugitive", weight = 1.2,
        brief = "A driver with an active warrant was spotted.",
        flee = 0.4, warrant = 1.0, contraband = 0.4,
    },
    {
        id = "pursuit", title = "Pursuit in progress", weight = 1,
        brief = "Units need help: a suspect is fleeing at high speed.",
        flee = 1.0, warrant = 0.5, contraband = 0.5, start_pursuit = true,
    },
    {
        id = "robbery", title = "Armed robbery suspect", weight = 1, night = 1.5,
        brief = "A store was just robbed. The suspect left in a car and may be armed.",
        moods = { flee_early = 0.55, flee_late = 0.25, stall = 0.05 },
        warrant = 0.7, contraband = 0.6, stolen = true,
        record = { warrant = true, warrant_for = "Armed robbery", carry = { text = "a loaded handgun", arrest = true } },
        twists = { { chance = 0.5, text = "Update: the suspect is believed to be armed. Use caution.", mood = "flee_early" } },
    },
    {
        -- Always ends in a shoot-out: the driver pulls over, gets a pistol from the native plugin and shoots at you
        -- (record.shoots, see lib/leonida_patrol_armed.luau). Without the plugin it is a fist fight.
        id = "shooter", title = "Gunman: shots fired", weight = 0.7, night = 1.3,
        brief = "Shots were fired from a car. The driver is armed and dangerous. Approach with caution.",
        flee = 0.0, warrant = 1.0, contraband = 0.0,
        record = { warrant = true, warrant_for = "Assault with a deadly weapon", armed = true, shoots = true,
            carry = { text = "a loaded handgun", arrest = true } },
    },
    {
        id = "roadrage", title = "Road rage", weight = 1.2,
        brief = "Two drivers are fighting on the road near you.",
        moods = { flee_early = 0.1, flee_late = 0.3, stall = 0.3 },
        warrant = 0.05, contraband = 0.2, violation = true,
        twists = { { chance = 0.35, text = "Caller: the driver pulled out something that looked like a gun.",
            record = { contraband = { text = "an unregistered handgun", arrest = true } } } },
    },
    {
        id = "racing", title = "Street racing", weight = 1, night = 3, day = 0.3,
        brief = "Callers report two cars racing on the street near you.",
        moods = { flee_early = 0.55, flee_late = 0.15, stall = 0.1 },
        warrant = 0.1, contraband = 0.2, violation = true,
    },
    {
        id = "driveoff", title = "Gas station drive-off", weight = 1.3, places = { "gas" },
        brief = "A driver filled up and left without paying near you.",
        moods = { flee_early = 0.25, flee_late = 0.2, stall = 0.25 },
        warrant = 0.1, contraband = 0.15, violation = true,
    },
    {
        id = "accident", title = "Traffic accident", weight = 1.6, scene = "accident",
        brief = "A two-car collision was reported near you. Someone may be hurt.",
        warrant = 0.05, contraband = 0.05,
    },

    -- on foot ------------------------------------------------------------------
    {
        id = "shoplift", title = "Shoplifting", weight = 2, on_foot = true, day = 1.5, night = 0.6,
        brief = "A store reports a shoplifter who just walked out near you.",
        places = { "shop", "gas" }, crime = "theft",
        moods = { stall = 0.3 }, warrant = 0.15, contraband = 0.1,
        carry_item = { text = "unpaid goods from the store", arrest = true, theft = true, chance = 0.8 },
    },
    {
        id = "drunk", title = "Public intoxication", weight = 1.5, on_foot = true, night = 2.5, day = 0.4,
        brief = "A drunk person is bothering people near you.",
        places = { "bar" }, crime = "drunk", drunk = true,
        moods = { stall = 0.4 }, warrant = 0.05, contraband = 0.1,
        twists = { { chance = 0.3, text = "Caller: the person just shoved someone.", record = { crime_arrest = true } } },
    },
    {
        id = "disturbance", title = "Disturbance", weight = 1.5, on_foot = true, night = 1.5,
        brief = "Someone is shouting and threatening people near you.",
        places = { "bar", "shop", "gas" }, crime = "disturbance", arrest_chance = 0.4,
        moods = { stall = 0.5 }, warrant = 0.1, contraband = 0.15,
    },
    {
        id = "suspicious", title = "Suspicious person", weight = 1.2, on_foot = true, night = 1.5,
        brief = "Callers report someone looking into parked cars in your area.",
        places = { "bank", "shop", "gas", "auto" }, crime = "suspicious",
        moods = { stall = 0.3 }, warrant = 0.3, contraband = 0.35,
        carry_item = { text = "a slim jim and a screwdriver", arrest = false, chance = 0.4 },
    },
    {
        id = "weapon", title = "Man with a gun", weight = 0.9, on_foot = true, night = 1.5,
        brief = "Callers report a man showing a handgun near you.",
        places = { "bar", "shop", "gas" }, crime = "disturbance", arrest_chance = 0.6,
        moods = { stall = 0.5 }, warrant = 0.2, contraband = 0.2,
        carry_item = { text = "a loaded handgun with no permit", arrest = true, chance = 0.85 },
        twists = { { chance = 0.4, text = "Update: the man is agitated and still armed. Approach with care.", record = { crime_arrest = true } } },
    },
    {
        id = "dealing", title = "Drug activity", weight = 1, on_foot = true, night = 2, day = 0.5,
        brief = "Callers report people exchanging packages near you.",
        places = { "bank", "shop", "gas", "bar" }, crime = "suspicious",
        moods = { stall = 0.4 }, warrant = 0.25, contraband = 0.3,
        carry_item = { text = "a bag of pills with no prescription", arrest = true, chance = 0.6 },
    },
    {
        id = "trespass", title = "Trespassing", weight = 1, on_foot = true,
        brief = "The owner reports a person on private property near you.",
        places = { "auto", "shop", "bank" }, crime = "disturbance", arrest_chance = 0.25,
        moods = { stall = 0.4 }, warrant = 0.1, contraband = 0.1,
    },
}
