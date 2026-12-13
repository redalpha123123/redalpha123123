-- Leonida Patrol: play as a police officer in GTA VI (VISE Luau mod)
--
-- Go on duty at your police station, take dispatch callouts, pull drivers over,
-- check licenses, search cars, write citations, chase suspects who run, arrest
-- them and drive them back to the station for booking. You earn XP and ranks.
--
-- Built for VISE 0.3.2 on game build 1.0.2.1. VISE 0.3.2 cannot spawn new peds
-- or vehicles from Luau, so every suspect is a real driver from the traffic
-- around you. Only natives with verified 1.0.2.1 signatures are called.
--
-- Keyboard (hold Alt)          Controller (hold LB)
--   Alt+P  go on / off duty      LB + D-pad Down
--   Alt+Y  accept a callout      LB + D-pad Right
--   Alt+E  pull over / stop      LB + D-pad Up
--   Alt+X  end current callout   LB + D-pad Left
--   Alt+T  call prisoner transport   RB + D-pad Right
--   Alt+L  lights + siren on / off   L3 once in a car (or RB + D-pad Up)
--   Alt+K  siren, then quiet, then off   L3 twice in a car: siren sound off / on (or RB + D-pad Down)
--   Alt+H  show / hide the HUD       (F4 menu; RB + D-pad Left opens it)
-- At a stopped car or a suspect, walk up and use the game's interact button on
-- the "TALK" prompt. Everything is also in F4 -> Extensions & Custom Menus.

-- constants live in one table: Luau allows only 200 locals per function
local C: any = {}
-- mutable state of the newer features, for the same reason
local V: any = {}
-- The profile name VEHICLE::IS_VEHICLE_SEAT_FREE points at a different native (docs/natives-verified: "mislabeled",
-- the real one is 0x355B131B1FAD3E4E, h,i32->b). Called by hash, because by name it gave nonsense and the partner
-- took the player's seat (2026-12-12).
C.SEAT_FREE_NATIVE = "0x355B131B1FAD3E4E"

local GameUI = require("game_ui")
-- Every map blip of this mod is kept in storage "our_blips" when it is made or
-- removed. Blips left over from an older version (a reload that did not remove
-- them, e.g. the locker's car mark) are removed on the first tick of the same
-- game session (V.sweep_blips); after a new game start the ids mean nothing.
do
    local make, drop = GameUI.blip, GameUI.remove_blip
    V.blip_ids = {} :: { [number]: boolean }
    local function save_ids()
        local t = {}
        for id in V.blip_ids do
            table.insert(t, id)
        end
        vise.storage.set("our_blips", t)
    end
    GameUI.blip = function(opts: any): (number?, string?)
        local id, err = make(opts)
        if type(id) == "number" then
            V.blip_ids[id] = true
            save_ids()
        end
        return id, err
    end
    GameUI.remove_blip = function(id: number): boolean
        if V.blip_ids[id] then
            V.blip_ids[id] = nil
            save_ids()
        end
        return drop(id)
    end
    function V.sweep_blips(same_session: boolean)
        local old = vise.storage.get("our_blips")
        local n = 0
        if same_session and type(old) == "table" then
            for _, id in old do
                if type(id) == "number" and not V.blip_ids[id] then
                    pcall(drop, id)
                    n += 1
                end
            end
        end
        save_ids()
        if n > 0 then
            vise.log("leonida_patrol: removed " .. n .. " map marker(s) left by an older version")
        end
    end
end
local MenuBridge = require("menu_bridge")
-- VISE 0.4.0 UI kit: the traffic stop page in the game's pause-menu look.
-- Without it (older VISE) the stop falls back to the plain list menu.
do
    local ok, kit = pcall(require, "ui_kit")
    V.UI = if ok then kit else nil
    if not ok then
        vise.log("leonida_patrol: ui_kit not available, plain stop menu: " .. tostring(kit))
    end
end

-- ---------------------------------------------------------------------------
-- Tuning
-- ---------------------------------------------------------------------------

C.CALLOUT_MIN_S = 45 -- seconds between dispatch calls, minimum
C.CALLOUT_MAX_S = 110
C.CALLOUT_ACCEPT_S = 20 -- how long a dispatch call waits for you
C.PULLOVER_RANGE_M = 40 -- how close you must be to pull a callout car over
C.STATION_RADIUS_M = 30 -- duty toggle and booking radius around the station
C.PURSUIT_SPEED = 27.0 -- metres per second a fleeing car tries to hold
C.FLEE_SPEED = 45.0 -- top speed handed to the flee driving task
C.STYLE_NORMAL = 786603 -- driving style: obey traffic
C.STYLE_RUSHED = 1074528293 -- the old flee style (kept for a rollback): rushed, but it stops for the car ahead (flag 1)
-- Flee style, more aggressive (user wish 2026-12-11, untested): no stop for vehicles, swerves around cars,
-- empty cars and objects, may take the opposite lane (512), shortest path (2048), shortcuts (262144), changes lanes
-- around blockers (524288). Flag meanings are from community lists, not verified in this build.
C.STYLE_FLEE = 1074530860
C.PULL_ASIDE_RIGHT_M = 4.0 -- how far right of its lane a stopped car parks
C.PURSUIT_LOST_M = 450 -- the suspect is lost beyond this distance...
C.PURSUIT_LOST_S = 12 -- ...for this many seconds
C.LOAD_IN_CAR_M = 12 -- a cuffed suspect gets in your car within this range
C.TRANSPORT_WAIT_S = 8

C.COLOR_RED = 0x333FC632
C.COLOR_YELLOW = 0x96085F9C
C.COLOR_WHITE = 0x41DD2EAF
-- VISE 0.3.2's game_ui defaults to BLIP_STYLE_DEBUG_PINK, which makes a blip but
-- draws nothing. The player waypoint style is the one the game draws.
C.BLIP_STYLE_WAYPOINT = 0x85C4987B

C.RANKS = {
    { xp = 0, name = "Cadet" },
    { xp = 250, name = "Officer" },
    { xp = 750, name = "Senior Officer" },
    { xp = 1500, name = "Sergeant" },
    { xp = 3000, name = "Lieutenant" },
    { xp = 6000, name = "Captain" },
}

-- the dispatch calls are data: lib/leonida_patrol_calls.luau (fields explained there)
C.CALLOUTS = require("leonida_patrol_calls")

C.FIRST_NAMES = {
    "Marco", "Denise", "Tyrell", "Ashley", "Ramon", "Kayla", "Dwayne", "Brianna",
    "Hector", "Crystal", "Luis", "Tammy", "Andre", "Jolene", "Rico", "Shannon",
}
C.LAST_NAMES = {
    "Alvarez", "Boone", "Castillo", "Dupree", "Ellison", "Fuentes", "Garrity",
    "Holloway", "Ibarra", "Jessup", "Kowalski", "LaRue", "Mendez", "Nolan",
    "Ortega", "Pruitt", "Quintero", "Rourke", "Sandoval", "Tillman",
}
-- contraband found in a search, and whether it alone justifies an arrest
C.CONTRABAND = {
    { text = "an open bottle of rum", arrest = false },
    { text = "a bag of pills with no prescription", arrest = true },
    { text = "an unregistered handgun", arrest = true },
    { text = "a box of stolen electronics", arrest = true },
    { text = "a stack of fake IDs", arrest = true },
}

-- ---------------------------------------------------------------------------
-- Small helpers
-- ---------------------------------------------------------------------------

-- Park-Miller generator: every product stays below 2^53, so it is exact in a double
local rng_state = 20240611
local function rand(): number -- 0 <= r < 1
    rng_state = (rng_state * 16807) % 2147483647
    return (rng_state - 1) / 2147483646
end
local function rand_int(lo: number, hi: number): number
    return lo + math.floor(rand() * (hi - lo + 1))
end
local function pick(list: { any }): any
    return list[rand_int(1, #list)]
end

local function log(msg: string)
    vise.log("leonida_patrol: " .. msg)
end

local function call(name: string, sig: string, ...: any): (boolean, any, any, any)
    local ok, a, b, c = pcall(vise.native.call, name, sig, ...)
    if not ok then
        return false, nil, nil, nil
    end
    return true, a, b, c
end

local function valid(h: any): boolean
    if type(h) ~= "string" or not vise.native.handle_valid(h) then
        return false
    end
    local ok, exists = call("ENTITY::DOES_ENTITY_EXIST", "h->b", h)
    return ok and exists == true
end

local function handle_buf(h: string): buffer
    local b = buffer.create(16)
    buffer.writestring(b, 0, h)
    return b
end

-- Deletes a ped or car of ours, the way vise-menu does: DELETE_VEHICLE / DELETE_PED, then DELETE_ENTITY, then
-- _DELETE_ENTITY_DEFERRED (skips the owner check, the entity may go a moment later). None of them reports a failure:
-- DELETE_ENTITY alone and the deferred one alone both left our shop cars standing (2026-12-12).
function V.delete_entity(h: string): (boolean, any)
    call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", h, true, true)
    local ok_t, kind = call("ENTITY::GET_ENTITY_TYPE", "h->i32", h)
    local way = "type " .. tostring(kind)
    if ok_t and kind == 2 then
        pcall(vise.native.call, "VEHICLE::DELETE_VEHICLE", "buf->", handle_buf(h))
        way = "DELETE_VEHICLE"
    elseif ok_t and kind == 1 then
        pcall(vise.native.call, "PED::DELETE_PED", "buf->", handle_buf(h))
        way = "DELETE_PED"
    end
    if valid(h) then
        pcall(vise.native.call, "ENTITY::DELETE_ENTITY", "buf->", handle_buf(h))
        way = "DELETE_ENTITY"
    end
    local ok, err = true, nil :: any
    if valid(h) then
        ok, err = pcall(vise.native.call, "ENTITY::_DELETE_ENTITY_DEFERRED", "h->", h)
        way = "deferred"
    end
    log("delete: " .. way .. (if valid(h) then ", still there" else ", gone"))
    return ok, err
end

local function player_ped(): string?
    local ok, ped = call("PLAYER::PLAYER_PED_ID", "->h")
    if ok and vise.native.handle_valid(ped) then
        return ped
    end
    return nil
end

local function pos(h: string): (number?, number?, number?)
    local ok, x, y, z = call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", h, true)
    if ok and type(x) == "number" then
        return x, y, z
    end
    return nil, nil, nil
end

local function dist(ax: number, ay: number, az: number, bx: number, by: number, bz: number): number
    local dx, dy, dz = ax - bx, ay - by, az - bz
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end

local function dist_between(a: string, b: string): number
    local ax, ay, az = pos(a)
    local bx, by, bz = pos(b)
    if ax == nil or bx == nil then
        return math.huge
    end
    return dist(ax :: number, ay :: number, az :: number, bx :: number, by :: number, bz :: number)
end

local function vehicle_of(ped: string): string?
    local ok, veh = call("PED::GET_VEHICLE_PED_IS_USING", "h,b->h", ped, false)
    if ok and valid(veh) then
        return veh
    end
    return nil
end

local function is_dead(ped: string): boolean
    local ok, dead = call("PED::IS_PED_DEAD_OR_DYING", "h,b->b", ped, true)
    return ok and dead == true
end

local function speed(h: string): number
    local ok, s = call("ENTITY::GET_ENTITY_SPEED", "h->f32", h)
    if ok and type(s) == "number" then
        return s
    end
    return 0
end

local function driver_of(veh: string): string?
    local ok, d = call("VEHICLE::GET_DRIVER_OF_VEHICLE", "h->h", veh)
    if ok and valid(d) then
        return d
    end
    return nil
end

-- is this ped police? (no logging; C.COP_GROUP is set further down at load)
local function is_cop_quiet(ped: string): boolean
    local ok_c, cop = pcall(vise.native.call, "PED::_IS_PED_A_COP", "h->b", ped)
    local ok_g, group = pcall(vise.native.call, "PED::GET_PED_RELATIONSHIP_GROUP_HASH", "h->i32", ped)
    local g = if ok_g and type(group) == "number" then group % 0x100000000 else -1
    return (ok_c and cop == true) or g == C.COP_GROUP % 0x100000000
end

-- Messages: small notices drawn by our own HUD (the game's hint box covers half
-- the screen). Newest on top, at most 3, each for `seconds`.
-- born: when it appeared (fade in); prompt: { key = C.CONTROLS name, label = "..." } shown under it
type Toast = { title: string, lines: { string }, expires: number, born: number?, prompt: any? }
local toasts: { Toast } = {}
local clock_s = 0.0 -- seconds since the script started, advanced on the tick
C.TOAST_WRAP = 58 -- characters per line

local function wrap(text: string, width: number): { string }
    local lines: { string } = {}
    local line = ""
    for word in string.gmatch(text, "%S+") do
        if line == "" then
            line = word
        elseif #line + 1 + #word <= width then
            line ..= " " .. word
        else
            table.insert(lines, line)
            line = word
        end
    end
    if line ~= "" then
        table.insert(lines, line)
    end
    return lines
end

-- Controls as text: the controller chord while a pad is connected, else the key.
C.CONTROLS = {
    shop_change = { "Enter", "A" },
    shop_pay = { "Space", "X" },
    shop_back = { "Backspace", "B" },
    ui_ok = { "Enter", "A" },
    ui_back = { "Backspace", "B" },
    duty = { "Alt+P", "LB + D-pad Down" },
    accept = { "Alt+Y", "D-pad Right" },
    stop = { "Alt+E", "D-pad Left" },
    finish = { "Alt+X", "LB + D-pad Left" },
    transport = { "Alt+T", "RB + D-pad Right" },
    lights = { "Alt+L", "L3" },
    siren = { "Alt+K", "L3 twice" },
    command = { "Alt+G", "X" },
    backup = { "Alt+B", "F4 menu" },
    hud = { "Alt+H", "F4 menu" },
}

local function pad_in_use(): boolean
    local ok, on = pcall(vise.input.pad_connected)
    return ok and on == true
end

local function ctl(name: string): string
    local c = C.CONTROLS[name]
    return if pad_in_use() then c[2] else c[1]
end

-- the game's own big hint box, kept for going on / off duty
local function banner(title: string, body: string, seconds: number)
    local _, err = GameUI.hint(title, body, seconds)
    if err then
        log(title .. ": " .. body .. " (hint box: " .. tostring(err) .. ")")
    end
end

-- A message for the HUD. Without `seconds` it stays as long as it takes to read
-- (4-9 s by its length); `prompt` shows the button that answers it.
local function hint(title: string, body: string, seconds: number?, prompt: any?): Toast
    local _, words = string.gsub(title .. " " .. body, "%S+", "")
    local t: Toast = { title = title, lines = wrap(body, C.TOAST_WRAP), born = clock_s, prompt = prompt,
        expires = clock_s + (seconds or math.clamp(2.5 + words / 3.5, 4, 9)) }
    table.insert(toasts, 1, t)
    while #toasts > 3 do
        table.remove(toasts)
    end
    log(title .. ": " .. body)
    return t
end

-- ---------------------------------------------------------------------------
-- Saved state
-- ---------------------------------------------------------------------------

-- kind is "police" (city police station, blue shield) or "sheriff" (county
-- sheriff's department, gold star badge)
-- builtin is the id of a station that ships with the mod (nil for your own)
type Station = { x: number, y: number, z: number, kind: string, builtin: string? }

C.MAX_STATIONS = 32
C.SAME_SPOT_M = 40 -- two stations closer than this are the same station

-- Stations that come with the mod, so every player has them from the start.
-- Coordinates were taken in game (build 1.0.2.1) with "Add ... station here".
C.BUILTIN_STATIONS = {
    -- Key Lento Police Dept., at the entrance arcade
    { builtin = "key_lento_pd", kind = "police", x = -2770.49, y = -6238.07, z = 3.83 },
}

local function as_station(v: any, kind: string?): Station?
    if type(v) == "table" and type(v.x) == "number" and type(v.y) == "number" and type(v.z) == "number" then
        local k = kind or v.kind
        return { x = v.x, y = v.y, z = v.z, kind = if k == "sheriff" then "sheriff" else "police" }
    end
    return nil
end

local function planar_dist(a: Station, b: Station): number
    local dx, dy = a.x - b.x, a.y - b.y
    return math.sqrt(dx * dx + dy * dy)
end

-- built-in stations you removed in the menu stay removed
local function load_hidden_builtins(): { [string]: boolean }
    local hidden: { [string]: boolean } = {}
    local saved = vise.storage.get("hidden_builtin_stations")
    if type(saved) == "table" then
        for _, id in saved do
            if type(id) == "string" then
                hidden[id] = true
            end
        end
    end
    return hidden
end

local hidden_builtins = load_hidden_builtins()

local function load_stations(): { Station }
    local list: { Station } = {}
    for _, b in C.BUILTIN_STATIONS do
        if not hidden_builtins[b.builtin :: string] then
            table.insert(list, { x = b.x, y = b.y, z = b.z, kind = b.kind, builtin = b.builtin })
        end
    end
    local own: { Station } = {}
    local saved = vise.storage.get("stations")
    if type(saved) == "table" then
        for _, v in saved do
            local s = as_station(v, nil)
            if s ~= nil then
                table.insert(own, s)
            end
        end
    end
    -- version 0.1.0 saved one station under "station": keep it as a police station
    local old = as_station(vise.storage.get("station"), "police")
    if old ~= nil and #own == 0 then
        table.insert(own, old)
    end
    -- your own stations, minus any that sit on a built-in one
    for _, s in own do
        local dup = false
        for _, b in C.BUILTIN_STATIONS do
            if planar_dist(s, b) < C.SAME_SPOT_M then
                dup = true
            end
        end
        if not dup and #list < C.MAX_STATIONS then
            table.insert(list, s)
        end
    end
    return list
end

local function load_num(key: string): number
    local v = vise.storage.get(key)
    return if type(v) == "number" then v else 0
end


-- one-time fix (2026-12-11): a stray menu press saved a station at
-- (-2350.5, -5535.4); drop saved stations within 40 m of it once
local function remove_stray_station_once()
    if vise.storage.get("fix_stray_station_1") == true then
        return
    end
    vise.storage.set("fix_stray_station_1", true)
    local saved = vise.storage.get("stations")
    if type(saved) ~= "table" then
        return
    end
    local kept = {}
    local dropped = 0
    for _, st in saved do
        if type(st) == "table" and type(st.x) == "number" and type(st.y) == "number"
            and math.abs(st.x - (-2350.45)) < 40 and math.abs(st.y - (-5535.43)) < 40 then
            dropped += 1
        else
            table.insert(kept, st)
        end
    end
    if dropped > 0 then
        vise.storage.set("stations", kept)
        log(string.format("removed %d stray station(s) near (-2350, -5535)", dropped))
    end
end
remove_stray_station_once()

local stations: { Station } = load_stations()
local xp = load_num("xp")
local arrests = load_num("arrests")
local citations = load_num("citations")
local pursuits_won = load_num("pursuits_won")
local show_hud = vise.storage.get("show_hud") ~= false
local callouts_enabled = vise.storage.get("callouts_enabled") ~= false

local function rank_of(points: number): (string, number?)
    local name, next_xp = C.RANKS[1].name, nil
    for i, r in C.RANKS do
        if points >= r.xp then
            name = r.name
            next_xp = if C.RANKS[i + 1] then C.RANKS[i + 1].xp else nil
        end
    end
    return name, next_xp
end

local function add_xp(amount: number, why: string)
    if V.unit_xp_scale ~= nil then -- Expanded: unit bonus and fatigue
        amount = V.unit_xp_scale(amount)
    end
    local before = rank_of(xp)
    xp = math.max(0, xp + amount)
    vise.storage.set("xp", xp)
    local after = rank_of(xp)
    local sign = if amount >= 0 then "+" else ""
    -- duty pay goes with the XP (lib/leonida_patrol_locker.luau)
    local cash = if V.earn ~= nil then V.earn(amount) else 0
    local money = if cash > 0 then string.format("  ·  +$%d", cash)
        elseif cash < 0 then string.format("  ·  -$%d", -cash) else ""
    hint("PATROL", string.format("%s%d XP%s: %s", sign, amount, money, why), 6)
    if V.note ~= nil then
        V.note("xp", amount, cash)
    end
    if after ~= before then
        if amount >= 0 then
            hint("PROMOTION", "You have been promoted to " .. after .. "!", 8)
        else
            hint("DEMOTION", "You have been demoted to " .. after .. ".", 8)
        end
    end
end

-- ---------------------------------------------------------------------------
-- Live state
-- ---------------------------------------------------------------------------

type Item = { text: string, arrest: boolean, theft: boolean? }
type Record = {
    name: string,
    plate: string, -- shown "ABC D12"; spelled on the radio
    event_kind: string?, -- random traffic event the car was stopped for (redlight, speed, reckless)
    age: number,
    address: string,
    license: string, -- "Valid" | "Suspended" | "Expired" | "None"
    priors: { string },
    warrant: boolean,
    warrant_for: string?,
    stolen: boolean,
    owner: string, -- registered owner of the car
    registration: string, -- "Valid" | "Expired"
    insurance: string, -- "Valid" | "None"
    bac: number, -- blood alcohol, per cent
    dui: boolean, -- bac at or over the limit
    contraband: Item?, -- in the car
    carry: Item?, -- on the driver
    honest: boolean, -- answers questions truthfully
    nervous: boolean,
    evaded: boolean,
    checked: boolean, -- ID / license seen
    searched: boolean, -- car searched
    plate_run: boolean,
    breath_tested: boolean,
    frisked: boolean,
    crime: string?, -- calls on foot: "theft" | "drunk" | "disturbance" | "suspicious"
    crime_arrest: boolean?, -- the crime on foot alone justifies an arrest
}

type Stop = {
    kind: any, -- one of C.CALLOUTS, or the self-initiated stop
    stage: string, -- "locate" | "pursuit" | "halting" | "stopped"
    vehicle: string,
    driver: string,
    record: Record,
    blip: number?,
    prompt: any?,
    timer: number,
    lost_timer: number,
    boxed_timer: number,
    driver_out: boolean,
    ai_ok: boolean, -- a driving task (pull aside / flee) was handed to the driver
    ai_timer: number, -- seconds since that task was (re)issued
    held: boolean, -- BRING_VEHICLE_TO_HALT already applied
    mood: string, -- "comply" | "flee_early" | "flee_late" | "stall"
    mood_done: boolean, -- the mood's surprise already happened
    stall_tries: number, -- pull-over attempts a "stall" driver ignored
    max_v: number, -- fastest the suspect car went in this pursuit
    news_timer: number, -- seconds to the next dispatch update in a pursuit
    news_x: number?, -- where the last update saw the car
    news_y: number?,
    foot: boolean?, -- a call on foot: vehicle = driver = the person (lib/leonida_patrol_foot.luau)
    twist_done: boolean?, -- the call's twist (kind.twists) was told
    twist_timer: number?,
}

type Prisoner = {
    ped: string,
    stage: string, -- "cuffed" | "boarding" | "loading" | "in_car" | "escort" | "transport"
    task_timer: number?,
    blip: number?,
    timer: number,
    seat_try: number,
    name: string,
    case: any?, -- charges for court (lib/leonida_patrol_career.luau)
}

local on_duty = false
-- A hot reload (new script version) must keep duty and the uniform state; a
-- game start must not. VISE 0.4.0 drops storage writes made in on_unload, so
-- the tick stamps the game timer (MISC::GET_GAME_TIMER, verified "->i32", ms
-- since the game started) every few seconds. On the first tick: the timer a
-- little above the stamp = same game (script reload); anything else = new game.
V.resume_duty = false -- decided on the first tick
V.saved_on_duty = vise.storage.get("on_duty_saved") == true
V.session_stamp = vise.storage.get("session_ms")
V.stamp_timer = 0.0
C.SESSION_GAP_MS = 60000
C.STAMP_EVERY_S = 5
for _, old in { "resume_duty", "hot_reload", "uniform_head_kept" } do
    vise.storage.remove(old)
end

V.last_stamp = nil -- the last game timer this run saw
V.save_loaded = false -- set when the timer went back (save loaded while running)

function V.stamp_session()
    local ok, now_ms = call("MISC::GET_GAME_TIMER", "->i32")
    if ok and type(now_ms) == "number" then
        -- the timer counts from the save load: going back means a save was
        -- loaded while the script ran, which put the own clothes back on
        local last = V.last_stamp
        if type(last) == "number" and now_ms + 1000 < last and V.forget_uniform ~= nil then
            log("session: game timer went back, a save was loaded")
            V.save_loaded = true
        end
        V.last_stamp = now_ms
        vise.storage.set("session_ms", now_ms)
    end
end

-- first tick: same game as the last stamp?
function V.same_session(): boolean
    local ok, now_ms = call("MISC::GET_GAME_TIMER", "->i32")
    local saved = V.session_stamp
    local same = ok and type(now_ms) == "number" and type(saved) == "number"
        and now_ms >= saved and now_ms - saved < C.SESSION_GAP_MS
    log(string.format("session: game timer %s, last stamp %s -> %s", tostring(now_ms), tostring(saved),
        if same then "script reload" else "new game"))
    return same
end
V.resuming = false -- set while going back on duty after a reload
local saved_max_wanted = 5 -- the game's own cap, read again when the shift starts
local stop: Stop? = nil
local prisoners: { Prisoner } = {}

-- Blips fixed to an entity (BLIP_ADD_FOR_ENTITY) draw nothing in 1.0.2.1, while
-- coordinate blips do. So a moving target gets a coordinate blip that
-- update_follow_blips moves with MAP::SET_BLIP_COORDS (verified "i32,v3->b").
local function follow_blip(h: string, color: number): number?
    local x, y, z = pos(h)
    if x == nil then
        return nil
    end
    local id, err = GameUI.blip({ coords = { x = x, y = y, z = z }, style = C.BLIP_STYLE_WAYPOINT, color = color })
    log("target marker: " .. (if id ~= nil then "blip " .. tostring(id) else "failed: " .. tostring(err)))
    return id
end

local function move_blip(id: number?, h: string)
    if id == nil or not valid(h) then
        return
    end
    local x, y, z = pos(h)
    if x ~= nil then
        call("MAP::SET_BLIP_COORDS", "i32,v3->b", id, x, y, z)
    end
end

local offer: any = nil -- a dispatch call waiting to be accepted
local offer_timer = 0
local next_callout = 30
local station_blips: { [number]: number } = {} -- station index -> map blip id
local station_prompts: { [number]: any } = {} -- station index -> duty prompt
V.talk_open = false
local show_icons = vise.storage.get("show_station_icons") ~= false

-- HUD text and station icons, written on the tick and read by the render thread
local hud_lines: { string } = {}
-- fx, fy: the same point as screen fractions (the UI kit draws in its own units); klabel: its label in the kit
type IconDraw = { x: number, y: number, size: number, image: string, label: string, fx: number?, fy: number?, klabel: string? }
local icon_draws: { IconDraw } = {}
-- the red on-screen marker over the suspect car (nil when none)
V.suspect_draw = nil
V.follow_accum = 0.0
local screen_w, screen_h = 1920, 1080
-- The overlay draws in output pixels, but on LarpCity the game reports its own
-- 3840x2160 render target, so icons landed 1.5x too far right and down. The
-- player picks their resolution in the menu; 1 = trust the game.
C.SCREEN_PRESETS = { { w = 0, h = 0 }, { w = 1920, h = 1080 }, { w = 2560, h = 1440 }, { w = 3840, h = 2160 } }
V.saved_preset = vise.storage.get("icon_screen_preset")
V.screen_preset = if type(V.saved_preset) == "number" and C.SCREEN_PRESETS[V.saved_preset] ~= nil then V.saved_preset else 1
V.want_screen_read = false

local function screen_preset_name(): string
    local p = C.SCREEN_PRESETS[V.screen_preset]
    return if p.w == 0 then "Auto" else string.format("%dx%d", p.w, p.h)
end

-- queued from the menu / keys, run on the tick
local want_duty = false
local want_accept = false
local want_stop = false
local want_end = false
local want_transport = false
V.want_lights = false
V.want_siren = false
local want_add_station: string? = nil -- "police" | "sheriff"
local want_remove_station = false
V.want_restock = false
V.pending_confirm = nil
V.pending_confirm_until = 0.0

-- true on the second request for the same action within 5 s
local function confirm(action: string): boolean
    if V.pending_confirm == action and clock_s <= V.pending_confirm_until then
        V.pending_confirm = nil
        return true
    end
    V.pending_confirm = action
    V.pending_confirm_until = clock_s + 5
    return false
end
local want_callout_now = false

-- ---------------------------------------------------------------------------
-- Blips and prompts
-- ---------------------------------------------------------------------------

local function remove_blip(id: number?)
    if id ~= nil then
        GameUI.remove_blip(id)
    end
end

local function remove_prompt(p: any)
    if type(p) == "table" then
        pcall(function()
            p:remove()
        end)
    end
end

-- The map can only show the game's own blip icons, and no police icon is known
-- for 1.0.2.1, so stations get a coloured marker on the map (white = police,
-- yellow = sheriff) and our own shield / star badge on screen (see on_hud).
C.STATION_BLIP_SCALE = 1.6 -- bigger than the game's own markers, so ours stand out

-- A blip's name must be one of the game's text labels. Each station borrows the
-- label of the police impound lot nearest to it (impounds sit next to their
-- stations) and VISE::_SET_TEXT_LABEL gives that label the station's name, such
-- as "Key Lento Police Department". Places, label hashes and coordinates come
-- from VISE's world POI catalog (plugins/vise-menu/src/world_poi_catalog.hpp).
-- `full` replaces "<place> Police/Sheriff's Department" where that reads wrong.
C.IMPOUNDS = {
    { place = "Ambrosia", label = 0x6D169DCE, x = -2888.3, y = 4299.7 },
    { place = "Capri", label = 0x293960CF, x = -7095.4, y = 248.7 },
    { place = "Hamlet", label = 0x1A2BB80F, x = -2678.0, y = -3583.6 },
    { place = "Key Lento", label = 0x89928CB0, x = -2779.9, y = -6201.7 },
    { place = "Leonard County", label = 0x49D69AD9, x = 146.1, y = 4096.9 },
    { place = "Leonida", label = 0xD3BDF462, x = -2546.4, y = 7919.4, full = "Leonida Highway Patrol" },
    { place = "Port Gellhorn", label = 0xBBCE07EB, x = -6246.4, y = 3168.4 },
    { place = "Vice Beach", label = 0x0BFA5526, x = 1344.9, y = 2573.6 },
    { place = "Vice Beach", label = 0x1765E4E1, x = 1464.0, y = 381.6 },
    { place = "Vice City", label = 0x6F84BD46, x = -1253.7, y = -1382.9 },
    { place = "Vice-Dale", label = 0x1AFC6C9A, x = -743.0, y = 719.2 },
}
C.IMPOUND_MATCH_M = 600 -- a station takes the name of an impound this close

local function department(kind: string): string
    return if kind == "sheriff" then "Sheriff's Department" else "Police Department"
end

-- the impound that names a station, or nil when none is close enough
local function station_impound(s: Station): any
    local best, best_d = nil, C.IMPOUND_MATCH_M
    for _, imp in C.IMPOUNDS do
        local dx, dy = s.x - imp.x, s.y - imp.y
        local d = math.sqrt(dx * dx + dy * dy)
        if d < best_d then
            best, best_d = imp, d
        end
    end
    return best
end

local function station_name(s: Station): string
    local imp = station_impound(s)
    if imp == nil then
        return department(s.kind)
    end
    return imp.full or (imp.place .. " " .. department(s.kind))
end

local set_labels: { number } = {} -- label hashes this script gave words

local function text_buffer(words: string): buffer
    local b = buffer.create(#words + 1) -- zero-filled, so the last byte is the NUL
    buffer.writestring(b, 0, words)
    return b
end

local function clear_station_labels()
    for _, hash in set_labels do
        pcall(vise.native.call, "VISE::_CLEAR_TEXT_LABEL", "u32->b", hash)
    end
    set_labels = {}
end

-- give every station's borrowed label the station's name (first station wins
-- when two share an impound)
local function set_station_labels()
    clear_station_labels()
    local used: { [number]: boolean } = {}
    for _, s in stations do
        local imp = station_impound(s)
        if imp ~= nil and not used[imp.label] then
            used[imp.label] = true
            local words = station_name(s)
            local ok, shown = pcall(vise.native.call, "VISE::_SET_TEXT_LABEL", "u32,buf->b", imp.label, text_buffer(words))
            if ok then
                table.insert(set_labels, imp.label)
            end
            log(string.format("map name %q: %s", words, if ok then tostring(shown) else "error " .. tostring(shown)))
        end
    end
end

local function clear_station_markers()
    for _, id in station_blips do
        remove_blip(id)
    end
    station_blips = {}
    for _, p in station_prompts do
        remove_prompt(p)
    end
    station_prompts = {}
end

local function refresh_station_blips()
    clear_station_markers()
    for i, s in stations do
        local id, err = GameUI.blip({
            coords = { x = s.x, y = s.y, z = s.z },
            style = C.BLIP_STYLE_WAYPOINT,
            color = if s.kind == "sheriff" then C.COLOR_YELLOW else C.COLOR_WHITE,
            scale = C.STATION_BLIP_SCALE,
        })
        if id ~= nil then
            station_blips[i] = id
            local imp = station_impound(s)
            if imp ~= nil then
                call("MAP::_BLIP_SET_TEXT_BY_HASH", "i32,u32->", id, imp.label)
            end
        end
        log(string.format("map marker %s at (%.1f, %.1f): %s", s.kind, s.x, s.y,
            if id ~= nil then "blip " .. tostring(id) else "failed: " .. tostring(err)))
    end
end

-- a save load can wipe script blips: put them back when one has gone
local function check_station_blips()
    for i, s in stations do
        local id = station_blips[i]
        local ok, bx, by = false, nil, nil
        if id ~= nil then
            ok, bx, by = call("MAP::GET_BLIP_COORDS", "i32->v3", id)
        end
        if not ok or type(bx) ~= "number" or math.abs(bx - s.x) > 5 or math.abs((by :: number) - s.y) > 5 then
            refresh_station_blips()
            return
        end
    end
end


local function save_stations()
    local list = {}
    for _, s in stations do
        if s.builtin == nil then -- built-in stations come from the mod, not the save
            table.insert(list, { x = s.x, y = s.y, z = s.z, kind = s.kind })
        end
    end
    vise.storage.set("stations", list)
    vise.storage.remove("station")
    local hidden = {}
    for id in hidden_builtins do
        table.insert(hidden, id)
    end
    table.sort(hidden)
    vise.storage.set("hidden_builtin_stations", hidden)
end

-- ---------------------------------------------------------------------------
-- Finding a suspect in traffic
-- ---------------------------------------------------------------------------

-- VEHICLE::GET_CLOSEST_VEHICLE crashes the game in 1.0.2.1: model 0 always,
-- and real model hashes too when that model is not loaded (null CModelInfo
-- read at +0x4AAD563, seen twice). So we never call it. Instead we ask for the
-- closest ped at points around the search area (PED::GET_CLOSEST_PED, confirmed
-- in game) and take the car that ped is driving.
C.POINTS_PER_TICK = 6
C.PED_ANY = -1
V.traffic_search_broken = false -- set if the search native ever errors
V.traffic_buf = buffer.create(16)

-- GET_CLOSEST_PED's five bool flags decide who it returns; one set may skip
-- people in cars. If a search finds no driver, the mod tries the other 31 sets
-- (one per pass) and keeps the first that finds one (storage "traffic_ped_flags").
V.saved_tflags = vise.storage.get("traffic_ped_flags")
V.traffic_flags = { true, false, false, false, true }
V.traffic_flags_known = false
if type(V.saved_tflags) == "table" and #V.saved_tflags == 5 then
    V.traffic_flags = V.saved_tflags :: any
    V.traffic_flags_known = true
end

local function mask_flags(mask: number): { boolean }
    local f = {}
    for bit = 0, 4 do
        table.insert(f, (mask // (2 ^ bit)) % 2 == 1)
    end
    return f
end

local function tflags_text(f: { boolean }): string
    local t = {}
    for _, v in f do
        table.insert(t, if v then "1" else "0")
    end
    return table.concat(t)
end

local function traffic_ped_at(x: number, y: number, z: number, radius: number, f: { boolean }): string?
    buffer.fill(V.traffic_buf, 0, 0)
    local ok, found = pcall(vise.native.call, "PED::GET_CLOSEST_PED", "v3,f32,b,b,buf,b,b,b,i32->b",
        x, y, z, radius, f[1], f[2], V.traffic_buf, f[3], f[4], f[5], C.PED_ANY)
    if not ok then
        V.traffic_search_broken = true
        log("traffic search stopped for this session: " .. tostring(found))
        return nil
    end
    if found ~= true then
        return nil
    end
    local h = buffer.readstring(V.traffic_buf, 0, 16)
    return if valid(h) then h else nil
end

type Search = {
    mode: string, -- "callout" | "ahead"
    kind: any,
    x: number, y: number, z: number, radius: number,
    fx: number, fy: number, -- player facing (for "ahead")
    px: number, py: number,
    my_car: string?,
    index: number,
    points: { { number } },
    best_veh: string?, best_drv: string?, best_score: number,
    flags: { boolean },
    probe: number, -- -1 = normal pass, 0..31 = trying flag set `probe`
    hits: number, people: number, in_cars: number, drivers: number,
    seen: { [string]: boolean },
}
local search: Search? = nil

-- PED::GET_PED_NEARBY_VEHICLES ("h,u64->", research note) writes a pointer to
-- a game-managed array of vehicle handles into the u64 we pass. The array's
-- layout is not documented, so we read it with vise.memory.read (checked, it
-- cannot crash) and keep every 16-byte slot that is a live vehicle
-- (ENTITY::GET_ENTITY_TYPE == 2). GET_CLOSEST_PED never returns people in cars.
V.nearby_out = buffer.create(8)
V.nearby_broken = false
V.nearby_dumped = false -- the "none found" dump is logged once

local function nearby_vehicles(me: string): { string }
    local list: { string } = {}
    if V.nearby_broken then
        return list
    end
    buffer.fill(V.nearby_out, 0, 0)
    local ok, err = pcall(vise.native.call, "PED::GET_PED_NEARBY_VEHICLES", "h,buf->", me, V.nearby_out)
    if not ok then
        V.nearby_broken = true
        log("nearby vehicles stopped for this session: " .. tostring(err))
        return list
    end
    local lo, hi = buffer.readu32(V.nearby_out, 0), buffer.readu32(V.nearby_out, 4)
    local addr = hi * 4294967296 + lo
    if addr < 65536 then
        log("nearby vehicles: no array (" .. string.format("0x%08X%08X", hi, lo) .. ")")
        return list
    end
    local mem = vise.memory.read(addr, 1024) or vise.memory.read(addr, 256)
    if mem == nil then
        log(string.format("nearby vehicles: array at 0x%X not readable", addr))
        return list
    end
    local seen: { [string]: boolean } = {}
    local size = buffer.len(mem)
    local off = 0
    while off + 16 <= size do
        local h = buffer.readstring(mem, off, 16)
        if not seen[h] and vise.native.handle_valid(h) then
            seen[h] = true
            local ok_e, exists = pcall(vise.native.call, "ENTITY::DOES_ENTITY_EXIST", "h->b", h)
            if ok_e and exists == true then
                local ok_t, kind = pcall(vise.native.call, "ENTITY::GET_ENTITY_TYPE", "h->u32", h)
                if ok_t and kind == 2 and not (V.shop_is_stashed ~= nil and V.shop_is_stashed(h)) then -- hidden shop cars
                    table.insert(list, h)
                end
            end
        end
        off += 8
    end
    if #list == 0 and not V.nearby_dumped then
        V.nearby_dumped = true
        local hex = {}
        for i = 0, math.min(63, size - 1) do
            table.insert(hex, string.format("%02X", buffer.readu8(mem, i)))
        end
        log("nearby vehicles: none found; array starts " .. table.concat(hex))
    end
    return list
end

-- The same for people: PED::GET_PED_NEARBY_PEDS ("h,buf,i32->", research sig
-- "h,u64,i32->" corroborated: ped, out array pointer, ped type to ignore) fills
-- a game array like the vehicle list above. Slots with GET_ENTITY_TYPE == 1.
V.nearby_peds_broken = false

function V.nearby_peds(me: string): { string }
    local list: { string } = {}
    if V.nearby_peds_broken then
        return list
    end
    buffer.fill(V.nearby_out, 0, 0)
    local ok, err = pcall(vise.native.call, "PED::GET_PED_NEARBY_PEDS", "h,buf,i32->", me, V.nearby_out, -1)
    if not ok then
        V.nearby_peds_broken = true
        log("nearby peds stopped for this session: " .. tostring(err))
        return list
    end
    local lo, hi = buffer.readu32(V.nearby_out, 0), buffer.readu32(V.nearby_out, 4)
    local addr = hi * 4294967296 + lo
    if addr < 65536 then
        log("nearby peds: no array")
        return list
    end
    local mem = vise.memory.read(addr, 1024) or vise.memory.read(addr, 256)
    if mem == nil then
        return list
    end
    local seen: { [string]: boolean } = {}
    local off = 0
    while off + 16 <= buffer.len(mem) do
        local h = buffer.readstring(mem, off, 16)
        if h ~= me and not seen[h] and vise.native.handle_valid(h) then
            seen[h] = true
            local ok_e, exists = pcall(vise.native.call, "ENTITY::DOES_ENTITY_EXIST", "h->b", h)
            if ok_e and exists == true then
                local ok_t, kind = pcall(vise.native.call, "ENTITY::GET_ENTITY_TYPE", "h->u32", h)
                if ok_t and kind == 1 then
                    table.insert(list, h)
                end
            end
        end
        off += 8
    end
    return list
end

-- where to look: a grid of small circles over the area
local function search_points(mode: string, cx: number, cy: number, fx: number, fy: number): { { number } }
    local pts: { { number } } = {}
    if mode == "ahead" then
        for _, d in { -14, -7, 0, 7, 14 } do -- along the player's facing
            table.insert(pts, { cx + fx * d, cy + fy * d, 8 })
        end
        return pts
    end
    for ring = 1, 4 do
        local r = ring * 50
        local n = ring * 6
        for i = 0, n - 1 do
            local a = (i + rand()) / n * math.pi * 2
            table.insert(pts, { cx + math.cos(a) * r, cy + math.sin(a) * r, 30 })
        end
    end
    return pts
end

-- how good a candidate is (lower is better), or nil when it does not qualify
local function score_candidate(s: Search, veh: string): number?
    local vx, vy = pos(veh)
    if vx == nil then
        return nil
    end
    local dx, dy = (vx :: number) - s.px, (vy :: number) - s.py
    local d = math.sqrt(dx * dx + dy * dy)
    if s.mode == "ahead" then
        if d < 3 or d > 45 then
            return nil
        end
        local along = (dx * s.fx + dy * s.fy) / d
        if along < 0.8 then
            return nil -- not in front of the player
        end
        return d
    end
    -- the game's nearby-vehicle list only reaches a few dozen metres, so a
    -- callout takes any driven car from 12 m out, preferring moving ones ~60 m away
    if d < 12 or d > 250 then
        return nil
    end
    local moving = speed(veh) > 2
    return math.abs(d - 60) + rand() * 30 + (if moving then 0 else 80)
end

local function start_search(me: string, mode: string, kind: any): boolean
    if V.traffic_search_broken then
        return false
    end
    local px, py, pz = pos(me)
    if px == nil then
        return false
    end
    local my_car = vehicle_of(me)
    local ok, fx, fy = call("ENTITY::GET_ENTITY_FORWARD_VECTOR", "h->v3", my_car or me)
    if not ok or type(fx) ~= "number" then
        fx, fy = 0, 1
    end
    local cx, cy, radius = px :: number, py :: number, 220
    if mode == "ahead" then
        cx, cy, radius = (px :: number) + fx * 22, (py :: number) + fy * 22, 26
    end
    search = {
        mode = mode, kind = kind,
        x = cx, y = cy, z = pz :: number, radius = radius,
        fx = fx, fy = fy :: number, px = px :: number, py = py :: number,
        my_car = my_car, index = 1, points = search_points(mode, cx, cy, fx, fy :: number),
        best_veh = nil, best_drv = nil, best_score = math.huge,
        flags = V.traffic_flags, probe = 31, -- no flag set returns people in cars (all 32 tried in game)
        hits = 0, people = 0, in_cars = 0, drivers = 0, seen = {},
    }
    -- first choice: the game's own list of vehicles near the player
    local s = search :: Search
    local cars = nearby_vehicles(me)
    for _, veh in cars do
        if veh ~= my_car then
            s.in_cars += 1
            local drv = driver_of(veh)
            if drv ~= nil and drv ~= me and not is_dead(drv) and not is_cop_quiet(drv) then
                s.drivers += 1
                -- the list's slots may be short-lived handles; ask the game for
                -- the car again through its driver to get a lasting one
                local car = vehicle_of(drv) or veh
                local sc = score_candidate(s, car)
                if sc ~= nil and sc < s.best_score then
                    s.best_veh, s.best_drv, s.best_score = car, drv, sc
                end
            end
        end
    end
    log(string.format("nearby vehicles: %d cars, %d with a driver, suspect %s", s.in_cars, s.drivers,
        if s.best_veh ~= nil then "yes" else "no"))
    if s.best_veh ~= nil then
        s.points = {} -- done: no ped probing needed
        s.probe = 31
    end
    return true
end


-- runs part of the search; returns true when it has finished
-- runs part of the search; returns true when it has finished
local function step_search(me: string): boolean
    local s = search
    if s == nil then
        return true
    end
    local done = 0
    while done < C.POINTS_PER_TICK and s.index <= #s.points do
        local pt = s.points[s.index]
        s.index += 1
        done += 1
        local ped = traffic_ped_at(pt[1], pt[2], s.z, pt[3], s.flags)
        if V.traffic_search_broken then
            return true
        end
        if ped ~= nil then
            s.hits += 1
        end
        if ped ~= nil and ped ~= me and not s.seen[ped] and not is_dead(ped) then
            s.seen[ped] = true
            s.people += 1
            local veh = vehicle_of(ped)
            if veh ~= nil then
                s.in_cars += 1
            end
            if veh ~= nil and veh ~= s.my_car and driver_of(veh) == ped and not is_cop_quiet(ped) then
                s.drivers += 1
                local sc = score_candidate(s, veh)
                if sc ~= nil and sc < s.best_score then
                    s.best_veh, s.best_drv, s.best_score = veh, ped, sc
                end
            end
        end
    end
    return s.index > #s.points
end

C.STREETS = {
    "Palm Avenue", "Bayview Road", "Coral Way", "Mangrove Lane", "Pelican Drive",
    "Harbor Street", "Sawgrass Court", "Cypress Boulevard", "Sunset Terrace", "Marlin Road",
    "Orange Grove Drive", "Seagrape Lane", "Heron Way", "Key Street", "Lighthouse Road",
}
C.PRIORS = {
    "Petty theft", "Driving under the influence", "Possession of a controlled substance",
    "Disorderly conduct", "Reckless driving", "Driving with a suspended license",
    "Simple battery", "Trespassing", "Vandalism", "Resisting an officer",
}
C.WARRANTS = {
    "Failure to appear in court", "Probation violation", "Aggravated assault",
    "Grand theft auto", "Unpaid child support", "Burglary",
}
-- found on the driver in a frisk
C.CARRY = {
    { text = "a folding knife", arrest = false },
    { text = "a bag of cocaine", arrest = true },
    { text = "a roll of cash and a scale", arrest = true },
    { text = "a loaded handgun with no permit", arrest = true },
    { text = "a few loose pills", arrest = true },
}
C.LEGAL_BAC = 0.08

-- a Florida-style tag "ABC D12" (no I, O, Q: easy to read out)
C.PLATE_LETTERS = "ABCDEFGHJKLMNPRSTUVWXYZ"
function V.make_plate(): string
    local function letter(): string
        local k = rand_int(1, #C.PLATE_LETTERS)
        return string.sub(C.PLATE_LETTERS, k, k)
    end
    return letter() .. letter() .. letter() .. " " .. letter() .. tostring(rand_int(0, 9)) .. tostring(rand_int(0, 9))
end

local function make_record(kind: any): Record
    local license = "Valid"
    local roll = rand()
    if roll < 0.10 then
        license = "Suspended"
    elseif roll < 0.18 then
        license = "Expired"
    elseif roll < 0.22 then
        license = "None"
    end
    local contraband = nil
    if rand() < (kind.contraband or 0) then
        contraband = pick(C.CONTRABAND)
    end
    local carry = nil
    if rand() < (kind.contraband or 0) * 0.6 then
        carry = pick(C.CARRY)
    end
    local priors = {}
    for _ = 1, (if rand() < 0.35 then rand_int(1, 3) else 0) do
        table.insert(priors, string.format("%s (%d)", pick(C.PRIORS), rand_int(2012, 2025)))
    end
    local bac = 0.0
    if (kind.dui == true or kind.drunk == true) and rand() < 0.85 then
        bac = 0.08 + rand() * 0.12
    elseif rand() < 0.08 then
        bac = 0.02 + rand() * 0.09
    end
    bac = math.floor(bac * 100 + 0.5) / 100
    local name = pick(C.FIRST_NAMES) .. " " .. pick(C.LAST_NAMES)
    local stolen = kind.stolen == true
    local warrant = rand() < (kind.warrant or 0)
    local guilty = warrant or stolen or bac >= C.LEGAL_BAC or contraband ~= nil or carry ~= nil
    local rec: any = {
        name = name,
        plate = V.make_plate(),
        age = rand_int(18, 74),
        address = string.format("%d %s", rand_int(100, 9899), pick(C.STREETS)),
        license = license,
        priors = priors,
        warrant = warrant,
        warrant_for = if warrant then pick(C.WARRANTS) else nil,
        stolen = stolen,
        owner = if stolen then pick(C.FIRST_NAMES) .. " " .. pick(C.LAST_NAMES) else name,
        registration = if rand() < 0.12 then "Expired" else "Valid",
        insurance = if rand() < 0.12 then "None" else "Valid",
        bac = bac,
        dui = bac >= C.LEGAL_BAC,
        contraband = contraband,
        carry = carry,
        honest = not guilty or rand() < 0.35,
        nervous = guilty and rand() < 0.7,
        evaded = false,
        checked = false,
        searched = false,
        plate_run = false,
        breath_tested = false,
        frisked = false,
    }
    if type(kind.record) == "table" then -- fixed fields from the call (lib/leonida_patrol_calls.luau)
        for k, v in kind.record do
            rec[k] = v
        end
    end
    return rec
end

local function arrest_justified(r: Record): boolean
    return r.warrant or r.stolen or r.dui or r.evaded
        or (r.contraband ~= nil and r.contraband.arrest)
        or (r.carry ~= nil and r.carry.arrest)
        or (V.foot_arrest_ok ~= nil and V.foot_arrest_ok(r))
end

-- Fine catalog. `applies` says whether the offence really happened; `proof`
-- names the check that shows it (a ticket backed by a check earns more).
C.OFFENSES = {
    { text = "Running a red light", fine = 150, proof = nil,
        applies = function(r: Record, kind: any): boolean
            return kind.violation == true or (kind.id == "self" and (r.event_kind == nil or r.event_kind == "redlight"))
        end },
    { text = "Speeding", fine = 180, proof = nil,
        applies = function(r: Record, kind: any): boolean
            return kind.id == "self" and (r.event_kind == nil or r.event_kind == "speed")
        end },
    { text = "Reckless driving", fine = 350, proof = nil,
        applies = function(r: Record, kind: any): boolean return kind.id == "dui" or r.evaded or r.event_kind == "reckless" end },
    { text = "Driving on a suspended license", fine = 500, proof = "checked",
        applies = function(r: Record, kind: any): boolean return r.license == "Suspended" end },
    { text = "Expired driver's license", fine = 120, proof = "checked",
        applies = function(r: Record, kind: any): boolean return r.license == "Expired" end },
    { text = "Driving without a license", fine = 300, proof = "checked",
        applies = function(r: Record, kind: any): boolean return r.license == "None" end },
    { text = "No proof of insurance", fine = 300, proof = "plate_run",
        applies = function(r: Record, kind: any): boolean return r.insurance ~= "Valid" end },
    { text = "Expired registration", fine = 100, proof = "plate_run",
        applies = function(r: Record, kind: any): boolean return r.registration ~= "Valid" end },
    { text = "Open container", fine = 200, proof = "searched",
        applies = function(r: Record, kind: any): boolean
            return r.contraband ~= nil and not r.contraband.arrest
        end },
    { text = "Driving under the influence", fine = 1000, proof = "breath_tested",
        applies = function(r: Record, kind: any): boolean return r.dui end },
}

local function citation_justified(r: Record, kind: any): boolean
    for _, o in (if kind.on_foot then C.FOOT_OFFENSES else C.OFFENSES) do
        if o.applies(r, kind) then
            return true
        end
    end
    return false
end

-- Checks at a traffic stop (plate, ID, questions, breath test, frisk) and the document cards: lib/leonida_patrol_checks.luau
require("leonida_patrol_checks")({ C = C, V = V, rand_int = rand_int, pick = pick, hint = hint })


-- ---------------------------------------------------------------------------
-- Vehicle control
-- ---------------------------------------------------------------------------

local function hold_vehicle(veh: string)
    call("VEHICLE::BRING_VEHICLE_TO_HALT", "h,f32,i32,b,b->", veh, 10.0, 5, false, false)
    call("VEHICLE::SET_VEHICLE_HANDBRAKE", "h,b->", veh, true)
end

-- engine off + handbrake. NOT SET_VEHICLE_UNDRIVEABLE: the game's AI makes a
-- driver leave an undriveable car and walk off.
local function lock_vehicle(veh: string)
    call("VEHICLE::SET_VEHICLE_ENGINE_ON", "h,b,b,b->", veh, false, true, true)
    call("VEHICLE::SET_VEHICLE_HANDBRAKE", "h,b->", veh, true)
end

-- EXPERIMENTAL (user-approved 2026-12-11): driving AI for stops and pursuits.
-- Research signatures ("corroborated" in VISE 0.4.0 docs, not game-tested):
--   TASK_VEHICLE_DRIVE_TO_COORD      h,h,v3,f32,i32,u64,i32,f32,f32->
--   TASK_VEHICLE_MISSION_PED_TARGET  h,h,h,i32,f32,u32,f32,f32,b->  (mission 8 = flee)
--   TASK_VEHICLE_DRIVE_WANDER        h,h,f32,u32,b->
--   SET_BLOCKING_OF_NON_TEMPORARY_EVENTS / SET_PED_KEEP_TASK  h,b->
-- Each group switches itself off for the session after its first error.
V.ai_off = {} :: { [string]: boolean }

function V.ai(group: string, name: string, sig: string, ...: any): boolean
    if V.ai_off[group] then
        return false
    end
    local ok, err = pcall(vise.native.call, name, sig, ...)
    if not ok then
        V.ai_off[group] = true
        log("driving ai '" .. group .. "' off for this session: " .. name .. ": " .. tostring(err))
    end
    return ok
end

-- the driver ignores honking, crashes, being shot at: stays in the car
function V.keep_driver(drv: string, on: boolean)
    V.ai("keep", "PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS", "h,b->", drv, on)
    V.ai("keep", "PED::SET_PED_KEEP_TASK", "h,b->", drv, on)
end

-- drive a little ahead and to the right of the lane, then stop there
function V.pull_aside(veh: string, drv: string): boolean
    local x, y, z = pos(veh)
    local ok, fx, fy = call("ENTITY::GET_ENTITY_FORWARD_VECTOR", "h->v3", veh)
    if x == nil or not ok or type(fx) ~= "number" or type(fy) ~= "number" then
        return false
    end
    local ahead = math.clamp(speed(veh) * 2.5, 15, 40)
    local r = C.PULL_ASIDE_RIGHT_M
    -- right of the heading (fx, fy) is (fy, -fx)
    local tx = (x :: number) + fx * ahead + fy * r
    local ty = (y :: number) + fy * ahead - fx * r
    V.keep_driver(drv, true)
    local done = V.ai("pull", "TASK::TASK_VEHICLE_DRIVE_TO_COORD", "h,h,v3,f32,i32,u64,i32,f32,f32->",
        drv, veh, tx, ty, z :: number, 8.0, 1, 0, C.STYLE_NORMAL, 2.5, 12.0)
    log(string.format("pull aside: task %s, target %.1f m ahead, %.1f m right", tostring(done), ahead, r))
    return done
end

-- drive away from the player as fast as the road allows. `try` escalates when the
-- car does not get going (0-1 flee mission, 2 far drive-to point, 3+ fast wander).
V.flee_tries = 0

function V.flee_far(veh: string, drv: string, me: string): boolean
    local x, y, z = pos(veh)
    local mx, my = pos(me)
    if x == nil or mx == nil then
        return false
    end
    local dx, dy = (x :: number) - (mx :: number), (y :: number) - (my :: number)
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 1 then
        dx, dy, len = 1, 0, 1
    end
    local tx, ty = (x :: number) + dx / len * 350, (y :: number) + dy / len * 350
    return V.ai("flee_far", "TASK::TASK_VEHICLE_DRIVE_TO_COORD", "h,h,v3,f32,i32,u64,i32,f32,f32->",
        drv, veh, tx, ty, z :: number, C.FLEE_SPEED, 1, 0, C.STYLE_FLEE, 10.0, 12.0)
end

function V.flee(veh: string, drv: string, me: string, try: number?): boolean
    local n = try or 0
    V.keep_driver(drv, true)
    local done = false
    if n < 2 then
        done = V.ai("flee", "TASK::TASK_VEHICLE_MISSION_PED_TARGET", "h,h,h,i32,f32,u32,f32,f32,b->",
            drv, veh, me, 8, C.FLEE_SPEED, C.STYLE_FLEE, 0.0, 0.0, false)
    end
    if not done and n < 3 then
        done = V.flee_far(veh, drv, me)
    end
    if not done then
        done = V.ai("wander", "TASK::TASK_VEHICLE_DRIVE_WANDER", "h,h,f32,u32,b->", drv, veh, 30.0, C.STYLE_FLEE, false)
    end
    log(string.format("flee task (try %d): %s", n, tostring(done)))
    return done
end

V.pending_drive = nil -- { veh, drv, wait }: a reseated driver, driven on shortly
V.drive_watch = nil -- { veh, drv, wait, tries }: a released car that must really get going

local function free_vehicle_and_driver(veh: string, drv: string)
    if valid(veh) then
        call("ENTITY::SET_ENTITY_AS_NO_LONGER_NEEDED", "buf->", handle_buf(veh))
    end
    if valid(drv) then
        call("ENTITY::SET_ENTITY_AS_NO_LONGER_NEEDED", "buf->", handle_buf(drv))
    end
end

-- every tick
function V.update_drive_on(dt: number)
    local pd = V.pending_drive
    if pd ~= nil then
        pd.wait -= dt
        if pd.wait <= 0 then
            V.pending_drive = nil
            if valid(pd.drv) and valid(pd.veh) and not is_dead(pd.drv) then
                log("order out: driver back in the car: " .. tostring(vehicle_of(pd.drv) == pd.veh))
                V.drive_on(pd.veh, pd.drv)
            end
        end
    end
    local w = V.drive_watch
    if w == nil then
        return
    end
    w.wait -= dt
    if w.wait > 0 then
        return
    end
    if not valid(w.veh) or not valid(w.drv) or is_dead(w.drv) then
        V.drive_watch = nil
        return
    end
    local v = speed(w.veh)
    if v >= 2 or w.tries >= 4 then
        log(string.format("drive on: done after %d retries, %.1f m/s", w.tries, v))
        V.drive_watch = nil
        free_vehicle_and_driver(w.veh, w.drv)
        return
    end
    w.tries += 1
    w.wait = 2.5
    log(string.format("drive on: car still at %.1f m/s, retry %d", v, w.tries))
    V.drive_on(w.veh, w.drv, w)
end

-- hand a released driver back to normal traffic. The engine and brake are
-- released first, the driver keeps the task, and V.update_drive_on checks that
-- the car really rolls (cars used to stay parked after the stop).
function V.drive_on(veh: string, drv: string, watch: any?)
    V.keep_driver(drv, false)
    if vehicle_of(drv) == veh then
        call("VEHICLE::SET_VEHICLE_HANDBRAKE", "h,b->", veh, false)
        call("VEHICLE::SET_VEHICLE_ENGINE_ON", "h,b,b,b->", veh, true, true, false)
        V.ai("wander", "TASK::TASK_VEHICLE_DRIVE_WANDER", "h,h,f32,u32,b->", drv, veh, 12.0, C.STYLE_NORMAL, false)
        V.ai("keep", "PED::SET_PED_KEEP_TASK", "h,b->", drv, true)
    end
    if watch == nil then
        V.drive_watch = { veh = veh, drv = drv, wait = 2.5, tries = 0 }
    end
end

local function release_vehicle(veh: string)
    if not valid(veh) then
        return
    end
    call("VEHICLE::SET_VEHICLE_UNDRIVEABLE", "h,b->", veh, false)
    call("VEHICLE::SET_VEHICLE_HANDBRAKE", "h,b->", veh, false)
    call("VEHICLE::SET_VEHICLE_ENGINE_ON", "h,b,b,b->", veh, true, true, false)
end

-- ---------------------------------------------------------------------------
-- Ending a stop
-- ---------------------------------------------------------------------------

local function clear_stop(release: boolean)
    V.card = nil
    local s = stop
    if s == nil then
        return
    end
    remove_blip(s.blip)
    remove_prompt(s.prompt)
    if V.talk_open then
        if V.stop_page ~= nil then
            V.close_stop_page()
        else
            GameUI.close_menu()
        end
        V.talk_open = false
    end
    if release and s.foot then
        V.release_foot(s)
    elseif release then
        release_vehicle(s.vehicle)
        if s.driver_out and valid(s.driver) and valid(s.vehicle) and not is_dead(s.driver) then
            call("VEHICLE::SET_VEHICLE_DOORS_LOCKED", "h,i32->", s.vehicle, 1)
            call("PED::SET_PED_INTO_VEHICLE", "h,h,i32->", s.driver, s.vehicle, -1)
            -- the seat change shows a frame or so later: drive on in a second
            V.pending_drive = { veh = s.vehicle, drv = s.driver, wait = 1.0 }
        elseif valid(s.driver) and valid(s.vehicle) and not is_dead(s.driver) then
            V.drive_on(s.vehicle, s.driver)
        end
    end
    -- the car was ours (mission entity): hand it back unless it is being driven on
    if not s.foot and s.vehicle ~= s.driver and valid(s.vehicle)
        and not (release and valid(s.driver) and not is_dead(s.driver)) then
        call("ENTITY::SET_ENTITY_AS_NO_LONGER_NEEDED", "buf->", handle_buf(s.vehicle))
    end
    stop = nil
    next_callout = rand_int(C.CALLOUT_MIN_S, C.CALLOUT_MAX_S)
end

-- ---------------------------------------------------------------------------
-- Prisoners
-- ---------------------------------------------------------------------------

-- EXPERIMENTAL: prisoners walk after you and get into your car by themselves.
-- AI task natives are not verified for 1.0.2.1; these two have research
-- signatures ("corroborated"): TASK_GO_TO_ENTITY "h,h,i32,f32,f32->" (ped,
-- target, duration ms or -1, stop distance, speed 1 walk / 2 run) and
-- TASK_ENTER_VEHICLE "h,h,i32,i32,f32,i32->" (ped, car, timeout ms, seat,
-- speed, flags). If either errors, prisoners stand frozen and are seated
-- directly, as before.
V.tasks_broken = false

local function task_call(name: string, sig: string, ...: any): boolean
    if V.tasks_broken then
        return false
    end
    local ok, err = pcall(vise.native.call, name, sig, ...)
    if not ok then
        V.tasks_broken = true
        log("prisoner tasks off for this session: " .. name .. ": " .. tostring(err))
    end
    return ok
end

local function prisoner_follow(p: Prisoner, me: string)
    local d = dist_between(me, p.ped)
    local speed = if d > 8 then 2.0 else 1.0
    task_call("TASK::TASK_GO_TO_ENTITY", "h,h,i32,f32,f32->", p.ped, me, -1, 2.0, speed)
end

local function take_into_custody(ped: string, name: string, case: any?)
    local car = vehicle_of(ped)
    if car ~= nil then
        call("PED::_WARP_PED_OUT_OF_VEHICLE", "h->", ped)
    end
    if V.tasks_broken then
        call("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", ped, true)
    end
    -- ours now: a plain traffic ped went back to its own AI once seated, got
    -- out again and walked off (seen 2026-12-11). Keep it and make it ignore
    -- what happens around it.
    call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", ped, true, true)
    V.keep_driver(ped, true)
    local blip = follow_blip(ped, C.COLOR_YELLOW)
    table.insert(prisoners, {
        ped = ped, stage = "cuffed", blip = blip, timer = 0, seat_try = 1, name = name, task_timer = 0, case = case,
    })
end

local function free_prisoner(p: Prisoner)
    remove_blip(p.blip)
    if valid(p.ped) then
        call("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", p.ped, false)
        V.keep_driver(p.ped, false)
        call("ENTITY::SET_ENTITY_AS_NO_LONGER_NEEDED", "buf->", handle_buf(p.ped))
    end
end

local function book_prisoner(p: Prisoner, by_transport: boolean)
    remove_blip(p.blip)
    if valid(p.ped) then
        call("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", p.ped, false)
        V.delete_entity(p.ped)
    end
    arrests += 1
    vise.storage.set("arrests", arrests)
    if by_transport then
        add_xp(40, p.name .. " picked up by prisoner transport")
    else
        add_xp(80, p.name .. " booked at the station")
    end
    V.note("booked", p.case)
end

-- ---------------------------------------------------------------------------
-- Talking to the driver
-- ---------------------------------------------------------------------------

local function finish_with_arrest(s: Stop)
    local r = s.record
    local case = nil
    if arrest_justified(r) then
        local bonus = if r.evaded then 40 else 0
        add_xp(100 + bonus, "lawful arrest of " .. r.name)
        V.note("arrest", true)
        case = V.make_case(r)
    else
        add_xp(-50, "wrongful arrest, " .. r.name .. " had done nothing to justify it")
        V.note("arrest", false)
    end
    take_into_custody(s.driver, r.name, case)
    V.say({ "j_custody", "custody" })
    hint("ARREST", r.name .. " is cuffed and follows you. Get in your car: they get in too. Then drive to the station. Or call transport (" .. ctl("transport") .. ").", 9)
    clear_stop(false)
    -- the car stays where it is; leave it to the game
    if not s.foot then
        call("ENTITY::SET_VEHICLE_AS_NO_LONGER_NEEDED", "buf->", handle_buf(s.vehicle))
    end
end

local function finish_with_citation(s: Stop, o: any)
    local r = s.record
    if o.applies(r, s.kind) then
        citations += 1
        vise.storage.set("citations", citations)
        local backed = o.proof == nil or (r :: any)[o.proof] == true
        add_xp(if backed then 50 else 35, string.format("$%d ticket to %s: %s", o.fine, r.name, string.lower(o.text)))
        V.note("ticket", true, backed)
    else
        add_xp(-10, string.format("ticket for %s, %s will contest it", string.lower(o.text), r.name))
        V.note("ticket", false)
    end
    if arrest_justified(r) then
        hint("DISPATCH", "Heads up: " .. r.name .. " should have been arrested.", 6)
    end
    V.radio_clear()
    clear_stop(true)
end

-- Expanded: what the K-9 and dirty cop modules need from the stop
V.clear_stop = clear_stop
V.finish_arrest = finish_with_arrest
V.finish_release = finish_with_release

-- Jason clears the stop (10-98)
function V.radio_clear()
    V.say({ "j_clear", V.voice_pick("copy") })
end

local function finish_with_release(s: Stop)
    local r = s.record
    if arrest_justified(r) then
        add_xp(-25, "you let " .. r.name .. " go with a reason to arrest them")
        V.note("release", "bad")
    elseif citation_justified(r, s.kind) then
        add_xp(5, "verbal warning for " .. r.name)
        V.note("release", "warn")
    else
        add_xp(15, "polite stop, " .. r.name .. " was clean")
        V.note("release", "clean")
    end
    V.radio_clear()
    clear_stop(true)
end

-- out of the car and stay out: the driver's old drive task (kept with
-- SET_PED_KEEP_TASK) took them straight back in, so clear it and lock up
-- The driver gets out through the door (TASK_LEAVE_ANY_VEHICLE "h,i32,i32->", research signature, group
-- "leave": an error switches it off and the old warp is used). The doors are locked once the driver is out.
function V.warp_out(s: Stop)
    call("PED::_WARP_PED_OUT_OF_VEHICLE", "h->", s.driver)
    call("TASK::CLEAR_PED_TASKS_IMMEDIATELY", "h,b,b->", s.driver, false, false)
    call("VEHICLE::SET_VEHICLE_DOORS_LOCKED", "h,i32->", s.vehicle, 2)
    s.leaving = nil
end

function V.order_out(s: Stop)
    V.keep_driver(s.driver, true)
    s.driver_out = true
    if vehicle_of(s.driver) ~= nil and V.ai("leave", "TASK::TASK_LEAVE_ANY_VEHICLE", "h,i32,i32->", s.driver, 0, 0) then
        s.leaving = 0.0
        log("order out: the driver leaves through the door")
    else
        V.warp_out(s)
    end
end

-- every tick of a stop: waits for the driver to be out, then locks the doors (warp as the last resort)
function V.update_leaving(s: Stop, dt: number)
    if s.leaving == nil then
        return
    end
    s.leaving += dt
    if not valid(s.driver) or vehicle_of(s.driver) == nil then
        s.leaving = nil
        if valid(s.vehicle) then
            call("VEHICLE::SET_VEHICLE_DOORS_LOCKED", "h,i32->", s.vehicle, 2)
        end
        log("order out: the driver is out")
    elseif s.leaving > 5 then
        log("order out: the driver did not get out, warping")
        V.warp_out(s)
    end
end

-- a menu to open on the next tick (one menu closes before the next opens)
V.menu_next = nil

local function open_talk_menu()
    local s = stop
    if s == nil or s.stage ~= "stopped" or V.talk_open then
        return
    end
    if s.foot then
        V.open_foot_menu(s)
        return
    end
    if V.use_stop_page and V.open_stop_page(s) then
        return
    end
    local r = s.record
    local rows = {
        "Ask for license and ID",
        "Run the plate",
        "Ask questions",
        "Breathalyzer test",
        { text = "Frisk the driver", enabled = s.driver_out },
        "Search the vehicle",
        { text = "Order out of the vehicle", enabled = not s.driver_out },
        "Issue a citation",
        "Arrest",
        "Let them go",
    }
    -- Expanded: K-9 and dirty cop rows (V.stop_extra) after the normal ones
    local extra = if V.stop_extra ~= nil then V.stop_extra(s) else {}
    for _, e in extra do
        table.insert(rows, e[1])
    end
    local ok, err = GameUI.menu(rows, {
        on_select = function(index: number)
            V.talk_open = false
            local cur = stop
            if cur == nil or cur ~= s then
                return
            end
            if index > 10 and extra[index - 10] ~= nil then
                extra[index - 10][2]()
                return
            end
            if index == 1 then
                r.checked = true
                hint("DRIVER CHECK", V.id_text(r), 12)
                V.show_license(r)
                V.radio_id(r)
            elseif index == 2 then
                V.run_plate(r)
            elseif index == 3 then
                V.menu_next = function()
                    V.questions_menu(s)
                end
            elseif index == 4 then
                V.breath_test(r)
            elseif index == 5 then
                V.frisk(r)
            elseif index == 6 then
                r.searched = true
                local c = r.contraband
                if c ~= nil then
                    hint("SEARCH", "You found " .. c.text .. " in the car.", 8)
                else
                    hint("SEARCH", "Nothing illegal in the car.", 6)
                end
            elseif index == 7 then
                V.order_out(s)
                hint("TRAFFIC STOP", r.name .. " steps out of the car.", 5)
            elseif index == 8 then
                V.menu_next = function()
                    V.citation_menu(s)
                end
            elseif index == 9 then
                finish_with_arrest(s)
            elseif index == 10 then
                finish_with_release(s)
            end
        end,
        on_cancel = function()
            V.talk_open = false
        end,
    })
    if ok then
        V.talk_open = true
    else
        log("talk menu: " .. tostring(err))
    end
end

-- ---------------------------------------------------------------------------
-- Traffic stop page (UI kit): actions on the left, the driver's record on the
-- right. Fields stay "not checked" until the matching action was used.
-- ---------------------------------------------------------------------------
V.stop_page = nil -- the open page tree (main page), or nil
V.stop_result = nil -- { title, text }: the last answer / finding, shown on the card
V.ui_busy = false -- cached on the tick for the render-thread HUD

C.CARD_RED = { 232, 92, 92, 1 }
C.CARD_AMBER = { 240, 190, 80, 1 }
C.CARD_GREEN = { 140, 210, 140, 1 }

function V.result(title: string, text: string)
    V.stop_result = { title = title, text = text }
    hint(title, text, 8) -- also in the log and as a notice once the page closes
end

-- label, value, colour for each line of the record card
function V.card_lines(r: Record): { { any } }
    local grey = V.UI.look.colors.footer
    local function unknown(label: string): { any }
        return { label, "not checked", grey }
    end
    local lines = {}
    if r.checked then
        table.insert(lines, { "License", string.upper(r.license), if r.license == "Valid" then C.CARD_GREEN else C.CARD_RED })
        table.insert(lines, { "Priors", if #r.priors > 0 then tostring(#r.priors) .. " on file" else "none",
            if #r.priors > 0 then C.CARD_AMBER else nil })
    else
        table.insert(lines, unknown("License"))
        table.insert(lines, unknown("Warrant"))
        table.insert(lines, unknown("Priors"))
    end
    if r.plate_run then
        table.insert(lines, { "Registration", string.upper(r.registration), if r.registration == "Valid" then nil else C.CARD_AMBER })
        table.insert(lines, { "Insurance", if r.insurance == "Valid" then "VALID" else "NONE", if r.insurance == "Valid" then nil else C.CARD_AMBER })
        table.insert(lines, { "Vehicle", if r.stolen then "REPORTED STOLEN" else "not stolen", if r.stolen then C.CARD_RED else nil })
    else
        table.insert(lines, unknown("Registration"))
        table.insert(lines, unknown("Insurance"))
        table.insert(lines, unknown("Vehicle"))
    end
    if r.breath_tested then
        table.insert(lines, { "BAC", string.format("%.2f %%", r.bac), if r.dui then C.CARD_RED else C.CARD_GREEN })
    else
        table.insert(lines, { "BAC", "not tested", grey })
    end
    if r.frisked then
        table.insert(lines, { "Frisk", if r.carry ~= nil then "FOUND ITEM" else "nothing", if r.carry ~= nil then C.CARD_RED else nil })
    else
        table.insert(lines, { "Frisk", "not done", grey })
    end
    if r.searched then
        table.insert(lines, { "Car search", if r.contraband ~= nil then "FOUND ITEM" else "nothing",
            if r.contraband ~= nil then C.CARD_RED else nil })
    else
        table.insert(lines, { "Car search", "not done", grey })
    end
    return lines
end

-- draws the record card on the right of the screen (inside the kit's frame)
function V.draw_card(s: Stop)
    local UI = V.UI
    local Draw, Look, Parts = UI.draw, UI.look, UI.parts
    local r = s.record
    local P = Look.pause
    local w = 600
    local x = Draw.width() - w - 70
    local y = 120
    local pad = 28
    local pitch = 40
    local lines = V.card_lines(r)
    local res = V.stop_result
    local body_size = Draw.cap_size(P.text_cap * 0.85, "plain")
    local res_h = 0
    if res ~= nil then
        local _, th = Draw.text(res.text, 0, 0, { size = body_size, wrap = w - pad * 2, measure = true })
        res_h = 70 + th
    end
    local h = pad + 74 + #lines * pitch + 16 + res_h + pad
    Draw.rect(x, y, w, h, Look.colors.panel)
    Draw.rect(x, y, w, 4, Look.colors.pink)
    local cy = y + pad
    Parts.heading(r.name, x + pad, cy, P.text_cap * 1.3)
    Draw.text(string.format("%d  ·  %s  ·  TAG %s", r.age, string.upper(r.address), r.plate), x + pad, cy + 40,
        { size = body_size, color = Look.colors.footer, capline = true })
    cy += 74
    local row_size = Draw.cap_size(P.text_cap, "plain")
    for _, ln in lines do
        Draw.rect(x + pad, cy + pitch - 8, w - pad * 2, 1.5, Look.colors.divider)
        Draw.text(ln[1], x + pad, cy + 8, { size = row_size, color = Look.colors.footer, capline = true })
        Draw.text(ln[2], x + w - pad, cy + 8, { size = row_size, color = ln[3] or Look.colors.text, capline = true,
            align = "right", face = if ln[3] ~= nil then "bold" else "plain" })
        cy += pitch
    end
    if res ~= nil then
        cy += 24
        Parts.heading(res.title, x + pad, cy, P.text_cap)
        Draw.text(res.text, x + pad, cy + 38, { size = body_size, color = Look.colors.text, wrap = w - pad * 2 })
    end
end

-- a kit page that also draws the card
function V.with_card(page: any, s: Stop): any
    local base = page.draw
    page.draw = function(self_: any, on_top: boolean?)
        base(self_, on_top)
        if stop == s then
            local ok, err = pcall(V.draw_card, s)
            if not ok and not V.card_failed then
                V.card_failed = true
                log("stop card: " .. tostring(err))
            end
        end
    end
    return page
end

function V.close_stop_page()
    if V.stop_page ~= nil and V.UI ~= nil then
        V.UI.close_all()
    end
    V.stop_page = nil
    V.talk_open = false
end

-- the rows of the main page (rebuilt after every action: badges, locks)
function V.stop_rows(s: Stop, questions: any, tickets: any): { any }
    local UI = V.UI
    local r = s.record
    local function act(label: string, fn: () -> (), opts: { [string]: any }?): { [string]: any }
        return UI.action(label, function()
            if stop ~= s then
                V.close_stop_page()
                return
            end
            fn()
            if V.stop_page ~= nil and stop == s then
                V.stop_page:set_rows(V.stop_rows(s, questions, tickets))
            end
        end, opts)
    end
    local function done(flag: boolean): { [string]: any }?
        return if flag then { badge = "Done" } else nil
    end
    local rows = {
        act("Ask for license and ID", function()
            r.checked = true
            V.result("DRIVER CHECK", V.id_text(r))
            V.radio_id(r)
        end, done(r.checked)),
        act("Run the plate", function()
            r.plate_run = true
            V.result("PLATE CHECK", V.plate_text(r))
        end, done(r.plate_run)),
        UI.submenu("Ask questions", questions),
        act("Breathalyzer test", function()
            V.breath_test(r)
        end, done(r.breath_tested)),
        act("Frisk the driver", function()
            V.frisk(r)
        end, { disabled = not s.driver_out, badge = if r.frisked then "Done" elseif not s.driver_out then "Order out first" else nil }),
        act("Search the vehicle", function()
            r.searched = true
            local c = r.contraband
            V.result("SEARCH", if c ~= nil then "You found " .. c.text .. " in the car." else "Nothing illegal in the car.")
        end, done(r.searched)),
        act("Order out of the vehicle", function()
            V.order_out(s)
            V.result("TRAFFIC STOP", r.name .. " steps out of the car.")
        end, { disabled = s.driver_out, badge = if s.driver_out then "Done" else nil }),
        UI.submenu("Issue a citation", tickets),
        UI.action("Arrest", function()
            V.close_stop_page()
            if stop == s then
                finish_with_arrest(s)
            end
        end),
        UI.action("Let them go", function()
            V.close_stop_page()
            if stop == s then
                finish_with_release(s)
            end
        end),
    }
    -- Expanded: K-9 and dirty cop rows (V.stop_extra): { label, fn, ends_stop }
    if V.stop_extra ~= nil then
        for _, e in V.stop_extra(s) do
            local fn, ends = e[2], e[3]
            if ends then
                table.insert(rows, UI.action(e[1], function()
                    V.close_stop_page()
                    if stop == s then
                        fn()
                    end
                end))
            else
                table.insert(rows, act(e[1], fn))
            end
        end
    end
    return rows
end

-- opens the stop page (kit); false when the kit is missing or failed
function V.open_stop_page(s: Stop): boolean
    local UI = V.UI
    if UI == nil then
        return false
    end
    local r = s.record
    local ok, err = pcall(function()
        local qrows = {}
        for i, q in C.QUESTIONS do
            table.insert(qrows, UI.action(q, function()
                if stop == s then
                    V.result(string.upper(r.name), V.answer(r, s.kind, i))
                end
            end))
        end
        local questions = V.with_card(UI.menu("Questions", qrows), s)
        local trows = {}
        for _, o in C.OFFENSES do
            table.insert(trows, UI.action(o.text, function()
                V.close_stop_page()
                if stop == s then
                    finish_with_citation(s, o)
                end
            end, { badge = string.format("$%d", o.fine) }))
        end
        local tickets = V.with_card(UI.menu("Citation", trows), s)
        local area = V.voice_place_name()
        local page = UI.menu("Traffic stop", {}, {
            footer = string.upper(area) .. "  ·  TAG " .. r.plate,
            on_close = function()
                -- B on the main page: the whole page closes
                if V.stop_page ~= nil and not UI.is_open(V.stop_page) then
                    V.stop_page = nil
                    V.talk_open = false
                end
            end,
        })
        page:set_rows(V.stop_rows(s, questions, tickets))
        V.with_card(page, s)
        V.stop_page = page
        V.stop_result = nil
        page:open()
    end)
    if not ok then
        log("stop page failed, plain menu instead: " .. tostring(err))
        V.UI = nil
        V.stop_page = nil
        return false
    end
    V.talk_open = true
    return true
end

-- Patrol HUD, messages and screen markers (drawn by the UI kit): lib/leonida_patrol_hud.luau
require("leonida_patrol_hud")({ C = C, V = V, log = log, toasts = toasts, clock_s = function() return clock_s end, show_hud = function() return show_hud end, icon_draws = function() return icon_draws end })


-- back to the main talk menu after a sub menu
function V.back_to_talk()
    V.menu_next = function()
        open_talk_menu()
    end
end

function V.questions_menu(s: Stop)
    if stop ~= s or V.talk_open then
        return
    end
    local rows: { any } = table.clone(C.QUESTIONS)
    table.insert(rows, "Back")
    local ok, err = GameUI.menu(rows, {
        on_select = function(index: number)
            V.talk_open = false
            if stop ~= s then
                return
            end
            if index <= #C.QUESTIONS then
                hint(string.upper(s.record.name), V.answer(s.record, s.kind, index), 7)
                V.menu_next = function()
                    V.questions_menu(s)
                end
            else
                V.back_to_talk()
            end
        end,
        on_cancel = function()
            V.talk_open = false
            V.back_to_talk()
        end,
    })
    if ok then
        V.talk_open = true
    else
        log("questions menu: " .. tostring(err))
    end
end

function V.citation_menu(s: Stop)
    if stop ~= s or V.talk_open then
        return
    end
    local rows: { any } = {}
    for _, o in C.OFFENSES do
        table.insert(rows, string.format("%s  ($%d)", o.text, o.fine))
    end
    table.insert(rows, "Back")
    local ok, err = GameUI.menu(rows, {
        on_select = function(index: number)
            V.talk_open = false
            if stop ~= s then
                return
            end
            local o = C.OFFENSES[index]
            if o ~= nil then
                finish_with_citation(s, o)
            else
                V.back_to_talk()
            end
        end,
        on_cancel = function()
            V.talk_open = false
            V.back_to_talk()
        end,
    })
    if ok then
        V.talk_open = true
    else
        log("citation menu: " .. tostring(err))
    end
end

-- ---------------------------------------------------------------------------
-- Starting stops and pursuits
-- ---------------------------------------------------------------------------

C.SELF_STOP = { id = "self", title = "Traffic stop", flee = 0.1, warrant = 0.08, contraband = 0.2 }

-- How the suspect reacts (2026-12-11, "the NPCs do nothing"): rolled per stop
-- from the call's flee chance.
--   flee_early: runs as soon as it sees police lights within C.SPOT_M, or at the pull-over
--   flee_late : pulls over, then floors it when the officer walks up to the car
--   stall     : ignores the pull-over until the siren sounds (or the 3rd try)
--   comply    : pulls over and waits
C.SPOT_M = 45
C.FLOOR_IT_M = 7
-- a call by weight (C.CALLOUTS[i].weight, default 1); `night` / `day` scale it
-- by the game clock (CLOCK::GET_CLOCK_HOURS, verified "->i32"; night 21-5 h)
function V.kind_weight(k: any, night: boolean): number
    local w = k.weight or 1
    if night then
        w *= k.night or 1
    else
        w *= k.day or 1
    end
    return w
end

function V.pick_kind(): any
    if V.forced_kind ~= nil then -- Expanded: e.g. the gang's revenge after an informant deal
        local fk = V.forced_kind()
        if fk ~= nil then
            return fk
        end
    end
    local ok_h, hour = call("CLOCK::GET_CLOCK_HOURS", "->i32")
    local night = ok_h and type(hour) == "number" and (hour >= 21 or hour < 5)
    -- Expanded: the unit you serve in decides which calls come in (lib/leonida_patrol_units.luau)
    local function w(k: any): number
        local u = if V.unit_weight ~= nil then V.unit_weight(k) else (if k.unit == nil then 1 else 0)
        return V.kind_weight(k, night) * V.rep_weight(k) * u
    end
    local total = 0
    for _, k in C.CALLOUTS do
        total += w(k)
    end
    if total <= 0 then
        return C.CALLOUTS[1]
    end
    local r = rand() * total
    for _, k in C.CALLOUTS do
        r -= w(k)
        if r <= 0 and w(k) > 0 then
            return k
        end
    end
    return C.CALLOUTS[1]
end

-- A call can change on the way (kind.twists: { chance, after, text, record,
-- mood }): dispatch passes on a new report, the record or mood changes. One per
-- call, while the suspect is being located, after `after` seconds (default 20).
function V.update_twist(s: Stop, dt: number)
    if s.twist_done or s.stage ~= "locate" or type(s.kind.twists) ~= "table" then
        return
    end
    s.twist_timer = (s.twist_timer or 0) + dt
    for _, t in s.kind.twists do
        if s.twist_timer >= (t.after or 20) then
            s.twist_done = true
            if rand() < (t.chance or 0.3) then
                if type(t.record) == "table" then
                    for k, v in t.record do
                        (s.record :: any)[k] = v
                    end
                end
                if t.mood ~= nil then
                    s.mood = t.mood
                end
                log("call twist: " .. t.text)
                hint("DISPATCH", t.text, 7)
            end
            return
        end
    end
end

function V.roll_mood(kind: any): string
    if V.force_mood ~= nil then -- a test call chose it
        local m = V.force_mood
        V.force_mood = nil
        return m
    end
    local mo = kind.moods
    if type(mo) == "table" then
        local r = rand()
        for _, m in { "flee_early", "flee_late", "stall" } do
            r -= mo[m] or 0
            if r < 0 then
                return m
            end
        end
        return "comply"
    end
    local f = kind.flee or 0
    local r = rand()
    if r < f * 0.55 then
        return "flee_early"
    elseif r < f then
        return "flee_late"
    elseif r < f + 0.18 then
        return "stall"
    end
    return "comply"
end

-- Lethal force (2026-12-11): a suspect or prisoner who dies within
-- C.SHOT_WINDOW_S of the player firing (PED::IS_PED_SHOOTING, verified "h->b")
-- and within C.SHOT_RANGE_M counts as shot by the player. Only a fleeing suspect
-- with a warrant is a reviewable shooting; anything else (stopped, pulling over,
-- in custody, no warrant) is misconduct: big XP loss, suspension from duty.
C.SHOT_WINDOW_S = 4
C.SHOT_RANGE_M = 120
C.SUSPEND_S = 300
V.last_shot = nil :: number?
V.suspended_until = 0
V.misconduct = vise.storage.get("misconduct")
if type(V.misconduct) ~= "number" then
    V.misconduct = 0
end
function V.shot_by_player(me: string, victim: string): boolean
    return V.last_shot ~= nil and clock_s - (V.last_shot :: number) <= C.SHOT_WINDOW_S
        and dist_between(me, victim) <= C.SHOT_RANGE_M
end
function V.use_of_force(me: string, stage_in: string, r: any)
    if V.sniper_review ~= nil and V.sniper_review(me, r) then
        return -- Expanded: SWAT sniper overwatch judges its own shots
    end
    if stage_in == "armed_fight" or stage_in == "armed_run" then
        -- an armed suspect who attacked or ran: the shooting is reviewed, but it is no misconduct
        log("use of force: armed suspect, reviewed")
        add_xp(-100, "use of force under review")
        V.note("force", "review")
        hint("INTERNAL AFFAIRS", "An armed suspect was shot after attacking or fleeing. The shooting is under review.", 8)
        return
    end
    local stage = if stage_in == "foot_chase" then "pursuit" else stage_in
    if stage == "pursuit" and r ~= nil and r.warrant then
        log("use of force: fleeing suspect with a warrant, reviewed")
        add_xp(-100, "use of force under review")
        V.note("force", "review")
        hint("INTERNAL AFFAIRS", "A fleeing suspect with a warrant was shot. The shooting is under review.", 8)
        return
    end
    V.misconduct += 1
    vise.storage.set("misconduct", V.misconduct)
    log(string.format("use of force: unjustified (stage %s), misconduct %d", stage, V.misconduct))
    local why = if stage == "custody" then "You killed a prisoner in your custody."
        elseif stage == "pursuit" then "You shot a fleeing suspect who posed no deadly threat."
        else "You shot a suspect who posed no threat."
    add_xp(-500, "unjustified use of deadly force")
    V.note("force", "bad")
    hint("INTERNAL AFFAIRS", why .. string.format(" You are suspended for %d minutes.", C.SUSPEND_S // 60), 10)
    V.want_suspend = true
end

-- Reputation, evidence in court, shift report: lib/leonida_patrol_career.luau
require("leonida_patrol_career")({ C = C, V = V, log = log, hint = hint, add_xp = add_xp })

local function begin_stop(kind: any, veh: string, drv: string, stage: string)
    local blip = follow_blip(veh, C.COLOR_RED)
    stop = {
        kind = kind, stage = stage, vehicle = veh, driver = drv,
        record = make_record(kind), blip = blip, prompt = nil,
        timer = 0, lost_timer = 0, boxed_timer = 0, driver_out = false,
        ai_ok = false, ai_timer = 0, held = false,
        mood = V.roll_mood(kind), mood_done = false, stall_tries = 0,
        max_v = 0, news_timer = 12, news_x = nil, news_y = nil,
    }
    log("suspect mood: " .. (stop :: Stop).mood)
    if V.plate_of ~= nil and veh ~= drv then
        (stop :: Stop).record.plate = V.plate_of(veh) -- the tag the radar showed
    end
    if veh ~= drv then
        -- ours from the start: plain traffic AI retasked the driver (no stop, no flight)
        -- and could despawn the car. Handed back in clear_stop / free_vehicle_and_driver.
        call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", veh, true, true)
        call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", drv, true, true)
        V.keep_driver(drv, true)
    end
end

local function start_pursuit(s: Stop, me: string)
    s.stage = "pursuit"
    s.record.evaded = true
    s.timer = 0
    s.ai_timer = 0
    V.flee_tries = 0
    s.ai_ok = V.flee(s.vehicle, s.driver, me, 0)
    if not s.kind.start_pursuit then -- a stop that turned into a chase: Jason calls it
        V.say({ "j_pursuit", "j_place_" .. V.area_of(me), "j_end", "pursuit" })
    end
    hint("PURSUIT", "The suspect is fleeing! Ram the car until it is disabled, or box it in.", 8)
end

local function try_pull_over(me: string)
    local s = stop
    log("pull over pressed; stage " .. (if s ~= nil then s.stage else "none"))
    if s == nil then
        return
    end
    if s.foot then
        hint("STOP", "This one is on foot: walk up to the person marked in red.", 4)
        return
    end
    if s.stage == "pursuit" then
        hint("PURSUIT", "The suspect is fleeing: ram or box in the car to stop it.", 4)
        return
    end
    if s.stage ~= "locate" then
        hint("TRAFFIC STOP", "This car is already stopped. Walk up to the driver.", 4)
        return
    end
    if dist_between(me, s.vehicle) > C.PULLOVER_RANGE_M then
        hint("TRAFFIC STOP", string.format("Get within %d feet of the suspect car first.", math.floor(C.PULLOVER_RANGE_M * 0.328) * 10), 4)
        return
    end
    if s.mood == "flee_early" then
        start_pursuit(s, me)
    elseif s.mood == "stall" and not V.siren_sound and s.stall_tries < 2 then
        s.stall_tries += 1
        hint("TRAFFIC STOP", "The driver ignores you. Turn on the siren (L3 once, or Alt+K) and try again.", 5)
    else
        s.stage = "halting"
        s.timer = 0
        s.ai_ok = V.pull_aside(s.vehicle, s.driver)
        s.held = false
        if not s.ai_ok then
            hold_vehicle(s.vehicle)
            s.held = true
        end
        hint("TRAFFIC STOP", "The driver is pulling over.", 4)
        V.run_plate(s.record)
        V.radio_stop(s.record)
    end
end

local function self_initiated_stop(me: string)
    if stop ~= nil then
        try_pull_over(me)
        return
    end
    if search ~= nil then
        return -- a search is already running
    end
    if not start_search(me, "ahead", C.SELF_STOP) then
        hint("TRAFFIC STOP", "Traffic stops are unavailable right now.", 4)
    end
end

local function accept_offer(me: string)
    local kind = offer
    if kind == nil or search ~= nil then
        return
    end
    offer = nil
    local place = V.offer_place
    V.offer_place = nil
    if place ~= nil then
        V.begin_respond(me, kind, place)
        return
    end
    if kind.scene then
        if not V.begin_scene(me, kind, nil) then
            hint("DISPATCH", "Nothing found at the scene. Call closed.", 5)
            next_callout = rand_int(C.CALLOUT_MIN_S, C.CALLOUT_MAX_S)
        end
        V.say({ "j_enroute" })
        return
    end
    if kind.on_foot then
        if not V.find_foot_suspect(me, kind) then
            hint("DISPATCH", "Nobody matching the description around here. Call closed.", 5)
            next_callout = rand_int(C.CALLOUT_MIN_S, C.CALLOUT_MAX_S)
        end
        V.say({ "j_enroute" })
        return
    end
    if not start_search(me, "callout", kind) then
        hint("DISPATCH", "Dispatch cannot locate suspects right now.", 5)
        next_callout = rand_int(C.CALLOUT_MIN_S, C.CALLOUT_MAX_S)
        return
    end
    hint("DISPATCH", "Responding. Dispatch is locating the suspect...", 3)
    V.say({ "j_enroute" })
end

-- Calls spread over the map (2026-12-11): dispatch names a real place (shop,
-- gas station, bar, bank from the VISE POI catalog, lib/leonida_patrol_places)
-- between C.CALL_MIN_M and C.CALL_MAX_M away. The player drives there (yellow
-- map marker + on-screen marker); within C.CALL_ARRIVE_M the usual search for a
-- driver in the traffic starts. Without a place in range the call is local.
C.CALL_MIN_M = 300
C.CALL_MAX_M = 1500
C.CALL_ARRIVE_M = 110
C.CALL_ARRIVE_FOOT_M = 45 -- calls on foot: the suspect is picked near the place itself
C.CALL_RESPOND_S = 300
C.BLIP_YELLOW = 0x96085F9C
do
    local ok, places = pcall(require, "leonida_patrol_places")
    V.places = if ok and type(places) == "table" then places else {}
    if not ok then
        log("call places not available, calls stay local: " .. tostring(places))
    end
end
V.offer_place = nil
V.respond = nil

function V.fmt_dist(m: number): string
    -- feet and miles, as the game's own route hints
    local ft = m * 3.28084
    if ft < 1000 then
        return string.format("%d FT", math.floor(ft / 10 + 0.5) * 10)
    end
    return string.format(if ft < 5280 then "%.2f MI" else "%.1f MI", ft / 5280)
end

function V.pick_call_place(me: string?, kinds: { string }?): any
    if me == nil or #V.places == 0 then
        return nil
    end
    local px, py = pos(me)
    if px == nil then
        return nil
    end
    local fits = {}
    for _, pl in V.places do
        local dx, dy = pl[2] - (px :: number), pl[3] - (py :: number)
        local d = math.sqrt(dx * dx + dy * dy)
        if d >= C.CALL_MIN_M and d <= C.CALL_MAX_M and (kinds == nil or table.find(kinds, pl[5]) ~= nil) then
            table.insert(fits, pl)
        end
    end
    if #fits == 0 then
        return nil
    end
    local pl = pick(fits)
    return { name = pl[1], x = pl[2], y = pl[3], z = pl[4] }
end

function V.place_dist(me: string, pl: any): number
    local px, py = pos(me)
    if px == nil then
        return 0
    end
    local dx, dy = pl.x - (px :: number), pl.y - (py :: number)
    return math.sqrt(dx * dx + dy * dy)
end

-- GPS route on the minimap: a player waypoint at the call (HUD::_SET_NEW_WAYPOINT_AT_COORD,
-- "f32,f32,f32,i32->" unpacked in 1.0.2.1, VISE cookbook / vise_helpers). Cleared on arrival
-- or cancel (MAP::SET_WAYPOINT_OFF, verified) only while it is still ours: a waypoint the
-- player set on their own since then stays.
function V.set_route(x: number, y: number, z: number)
    local ok, err = pcall(vise.native.call, "HUD::_SET_NEW_WAYPOINT_AT_COORD", "f32,f32,f32,i32->", x, y, z, 0)
    if ok then
        V.route = { x = x, y = y }
    else
        log("route waypoint failed: " .. tostring(err))
    end
end

function V.clear_route()
    local r = V.route
    if r == nil then
        return
    end
    V.route = nil
    local ok_a, active = call("MAP::IS_WAYPOINT_ACTIVE", "->b")
    if not ok_a or active ~= true then
        return
    end
    local ok, wx, wy = call("MAP::_GET_WAYPOINT_COORDS", "->v3")
    if ok and type(wx) == "number" and type(wy) == "number" and (wx - r.x) ^ 2 + (wy - r.y) ^ 2 < 25 ^ 2 then
        call("MAP::SET_WAYPOINT_OFF", "->")
    end
end

function V.begin_respond(me: string, kind: any, place: any)
    local id, err = GameUI.blip({ coords = { x = place.x, y = place.y, z = place.z },
        style = C.BLIP_STYLE_WAYPOINT, color = C.BLIP_YELLOW })
    if id == nil then
        log("call marker failed: " .. tostring(err))
    end
    V.respond = { kind = kind, place = place, blip = id, timer = 0 }
    V.set_route(place.x, place.y, place.z)
    log(string.format("respond: %s at %s (%.0f, %.0f), %.0f m", kind.id, place.name, place.x, place.y,
        V.place_dist(me, place)))
    hint("DISPATCH", string.format("Respond to %s, %s away. Marked in yellow on your map.", place.name,
        string.lower(V.fmt_dist(V.place_dist(me, place)))), 7)
    V.say({ "j_enroute" })
end

function V.cancel_respond(why: string?)
    local r = V.respond
    if r == nil then
        return
    end
    remove_blip(r.blip)
    V.respond = nil
    V.clear_route()
    if why ~= nil then
        hint("DISPATCH", why, 5)
    end
end

function V.update_respond(me: string, dt: number)
    local r = V.respond
    if r == nil then
        return
    end
    r.timer += dt
    if r.timer > C.CALL_RESPOND_S then
        V.cancel_respond("You took too long. Call reassigned to another unit.")
        next_callout = rand_int(C.CALLOUT_MIN_S, C.CALLOUT_MAX_S)
        return
    end
    if search ~= nil or V.place_dist(me, r.place) > (if r.kind.on_foot then C.CALL_ARRIVE_FOOT_M else C.CALL_ARRIVE_M) then
        return
    end
    V.cancel_respond(nil)
    if r.kind.scene then
        if not V.begin_scene(me, r.kind, r.place) then
            hint("DISPATCH", "On scene at " .. r.place.name .. ", but the accident has already been cleared. Call closed.", 6)
            next_callout = rand_int(C.CALLOUT_MIN_S, C.CALLOUT_MAX_S)
        end
        return
    end
    if r.kind.on_foot then
        if not V.find_foot_suspect(me, r.kind, r.place) and not V.find_foot_suspect(me, r.kind) then
            hint("DISPATCH", "On scene at " .. r.place.name .. ", but nobody matches the description. Call closed.", 6)
            next_callout = rand_int(C.CALLOUT_MIN_S, C.CALLOUT_MAX_S)
        end
        return
    end
    if not start_search(me, "callout", r.kind) then
        hint("DISPATCH", "Dispatch cannot locate suspects right now.", 5)
        next_callout = rand_int(C.CALLOUT_MIN_S, C.CALLOUT_MAX_S)
        return
    end
    hint("DISPATCH", "On scene at " .. r.place.name .. ". Dispatch is locating the suspect...", 4)
end

-- called every tick: finishes a running search and starts the stop
local function update_search(me: string)
    if search == nil or not step_search(me) then
        return
    end
    local s = search :: Search
    log(string.format("search %s flags %s: %d hits, %d people, %d in cars, %d drivers, suspect %s",
        s.mode, tflags_text(s.flags), s.hits, s.people, s.in_cars, s.drivers, if s.best_veh ~= nil then "yes" else "no"))
    -- nobody found with these flags: try the next set (until one has worked once)
    if s.best_veh == nil and not V.traffic_flags_known and s.probe < 31 then
        s.probe += 1
        s.flags = mask_flags(s.probe)
        s.index, s.hits, s.people, s.in_cars, s.drivers, s.seen = 1, 0, 0, 0, 0, {}
        return
    end
    search = nil
    if s.best_veh ~= nil and not V.traffic_flags_known then
        V.traffic_flags, V.traffic_flags_known = s.flags, true
        vise.storage.set("traffic_ped_flags", s.flags)
        log("traffic search: using flags " .. tflags_text(s.flags) .. " from now on")
    end
    local veh, drv = s.best_veh, s.best_drv
    if s.mode == "ahead" then
        if veh == nil or drv == nil then
            hint("TRAFFIC STOP", "No car with a driver right in front of you.", 4)
            return
        end
        begin_stop(C.SELF_STOP, veh, drv, "locate")
        try_pull_over(me)
        return
    end
    local kind = s.kind
    if veh == nil or drv == nil then
        hint("DISPATCH", "Dispatch lost track of the suspect. Stand by for the next call.", 6)
        next_callout = rand_int(20, 40)
        return
    end
    begin_stop(kind, veh, drv, "locate")
    V.say({ V.voice_pick("accept") }, true) -- "suspect is marked on your map": only now it is
    local st = stop :: Stop
    if kind.start_pursuit then
        start_pursuit(st, me)
    else
        hint(string.upper(kind.title), "Suspect car marked in red on your map. Get close and press " .. ctl("stop") .. " to pull it over.", 9)
    end
end

-- Calls on foot: lib/leonida_patrol_foot.luau
require("leonida_patrol_foot")({ C = C, V = V, GameUI = GameUI, log = log, hint = hint, pick = pick, rand = rand,
    call = call, valid = valid, is_dead = is_dead, vehicle_of = vehicle_of, dist_between = dist_between, pos = pos,
    is_cop_quiet = is_cop_quiet, ctl = ctl, begin_stop = begin_stop, clear_stop = clear_stop,
    handle_buf = handle_buf, finish_with_arrest = finish_with_arrest, finish_with_citation = finish_with_citation,
    finish_with_release = finish_with_release, add_xp = add_xp,
    stop = function() return stop end, prisoners = function() return prisoners end })

-- Personalities, bigger answer pools, more questions, running people on foot: lib/leonida_patrol_talk.luau
require("leonida_patrol_talk")({ C = C, V = V, log = log, pick = pick, rand = rand })
-- Stress and warning signs before a person on foot runs: lib/leonida_patrol_mind.luau
require("leonida_patrol_mind")({ C = C, V = V, log = log, hint = hint, pick = pick, rand = rand, call = call, valid = valid,
    dist_between = dist_between, vehicle_of = vehicle_of })

-- Emergency lights and siren, light bar kept on while the player is out (engine kept running): lib/leonida_patrol_lights.luau (repair: last car first, refuel)
local lights_mod: any = { C = C, V = V, log = log, call = call, valid = valid, dist_between = dist_between, vehicle_of = vehicle_of, is_dead = is_dead, hint = hint, pos = pos, handle_buf = handle_buf }
require("leonida_patrol_lights")(lights_mod)
local toggle_emergency = lights_mod.toggle_emergency


-- ---------------------------------------------------------------------------
-- EXPERIMENTAL: become an officer standing at the station
-- ---------------------------------------------------------------------------

-- On going on duty the player takes over the nearest police officer on foot
-- (PLAYER::_CHANGE_PLAYER_TO_PED, the call VISE's protagonist_switcher example
-- makes: "i32,h,b,b,b->b", 0, ped, false, false, false). Jason is made a
-- mission entity so the game keeps him, and on going off duty (or when the
-- script unloads) the player switches back to him.
-- Not verified for 1.0.2.1: PED::GET_CLOSEST_PED's arguments (research note
-- "v3,f32,b,b,u64,b,b,b,b->b"; the u64 is taken as the out-pointer for the
-- ped) and PED::_IS_PED_A_COP ("h->b"). Off by default; F4 menu toggle.
V.morph_enabled = vise.storage.get("morph_on_duty") == true
V.morph_broken = false -- set once a call errors; the feature then stays off
V.story_ped = nil -- the character the player was before the morph
V.post_morph_timer = -1.0 -- seconds until the new body gets the duty kit
V.closest_buf = buffer.create(16)

-- GET_CLOSEST_PED's last argument is most likely the ped type filter (as in
-- earlier games: -1 any, 6 cop), not a bool; passing false (0) asked for player
-- types only. We try the cop type, then any type, and log what each returns.
C.PED_TYPE_VARIANTS = { 6, -1 }
C.COP_GROUP = vise.joaat("COP")

-- GET_CLOSEST_PED's five bool flags are not documented. The first set found
-- walking officers but not officers busy in a scenario (phone, notepad), so a
-- failed search tries every combination once and remembers the one that finds
-- an officer (storage "closest_ped_flags").
type PedFlags = { boolean }
C.DEFAULT_PED_FLAGS = { true, false, false, false, true } -- "10001": found 7 people in game; "11010" found only the player
V.saved_flags = vise.storage.get("closest_ped_flags")
V.ped_flags = C.DEFAULT_PED_FLAGS
if type(V.saved_flags) == "table" and #V.saved_flags == 5 then
    V.ped_flags = V.saved_flags :: any
end

local function flags_text(f: PedFlags): string
    local t = {}
    for _, v in f do
        table.insert(t, if v then "1" else "0")
    end
    return table.concat(t)
end

local function closest_ped_at(x: number, y: number, z: number, radius: number, ped_type: number, flags: PedFlags?): string?
    local f = flags or V.ped_flags
    buffer.fill(V.closest_buf, 0, 0)
    local ok, found = pcall(vise.native.call, "PED::GET_CLOSEST_PED", "v3,f32,b,b,buf,b,b,b,i32->b",
        x, y, z, radius, f[1], f[2], V.closest_buf, f[3], f[4], f[5], ped_type)
    if not ok then
        V.morph_broken = true
        log("morph: GET_CLOSEST_PED failed, morph off for this session: " .. tostring(found))
        return nil
    end
    if found ~= true then
        return nil
    end
    local h = buffer.readstring(V.closest_buf, 0, 16)
    return if valid(h) then h else nil
end

-- is this ped police? asks the game two ways and logs both
local function is_cop(ped: string): boolean
    local ok_c, cop = pcall(vise.native.call, "PED::_IS_PED_A_COP", "h->b", ped)
    local ok_g, group = pcall(vise.native.call, "PED::GET_PED_RELATIONSHIP_GROUP_HASH", "h->i32", ped)
    local ok_m, model = pcall(vise.native.call, "ENTITY::GET_ENTITY_MODEL", "h->u64", ped)
    local group_u32 = if ok_g and type(group) == "number" then group % 0x100000000 else -1
    log(string.format("morph: ped model %s, is_cop %s, group 0x%08X (COP is 0x%08X)",
        if ok_m then tostring(model) else "?", if ok_c then tostring(cop) else "error",
        group_u32, C.COP_GROUP % 0x100000000))
    return (ok_c and cop == true) or group_u32 == C.COP_GROUP % 0x100000000
end

-- the nearest officer on foot within about 50 m
local function officer_spots(rings: { number }): { { number } }
    -- GET_CLOSEST_PED gives one ped per query, and near the player that ped is
    -- the player. So every query circle sits on a ring around the player and is
    -- smaller than the ring: the player is never inside it.
    local spots = {}
    for _, ring in rings do
        local rr = math.max(1.5, ring * 0.45)
        local n = math.max(6, math.ceil(2 * math.pi * ring / (1.6 * rr)))
        for i = 0, n - 1 do
            local a = (i + 0.5 * (ring % 2)) / n * math.pi * 2
            table.insert(spots, { math.cos(a) * ring, math.sin(a) * ring, rr })
        end
    end
    return spots
end

-- one pass over the spots; returns the nearest officer, people seen, hits
local function scan_officers(me: string, px: number, py: number, pz: number, spots: { { number } },
    ped_type: number, flags: PedFlags, seen: { [string]: boolean }, quiet: boolean): (string?, number, number)
    local best, best_d = nil, math.huge
    local people, hits = 0, 0
    for _, spot in spots do
        local ped = closest_ped_at(px + spot[1], py + spot[2], pz, spot[3], ped_type, flags)
        if V.morph_broken then
            return nil, people, hits
        end
        if ped ~= nil then
            hits += 1
        end
        if ped ~= nil and ped ~= me and dist_between(me, ped) > 1.0 then
            if not seen[ped] then
                seen[ped] = true
                people += 1
                if not is_dead(ped) and vehicle_of(ped) == nil and (if quiet then is_cop_quiet(ped) else is_cop(ped))
                    and (V.officer_filter == nil or V.officer_filter(ped)) then
                    local d = dist_between(me, ped)
                    if d < best_d then
                        best, best_d = ped, d
                    end
                end
            end
        end
    end
    return best, people, hits
end

-- the nearest officer on foot within about 50 m
local function find_officer(me: string): string?
    local px, py, pz = pos(me)
    if px == nil then
        return nil
    end
    local x, y, z = px :: number, py :: number, pz :: number
    local spots = officer_spots({ 3.5, 7, 11, 16, 22, 30, 40, 50 })
    local seen: { [string]: boolean } = {}
    for _, ped_type in C.PED_TYPE_VARIANTS do
        local best, people, hits = scan_officers(me, x, y, z, spots, ped_type, V.ped_flags, seen, false)
        log(string.format("morph: flags %s type %d -> %d hits, %d people", flags_text(V.ped_flags), ped_type, hits, people))
        if best ~= nil then
            return best
        end
        if V.morph_broken then
            return nil
        end
    end
    if V.officer_filter ~= nil then
        return nil -- the uniform search retries later; skip the costly flag probe
    end
    -- nothing: try every flag combination close by and keep the one that works
    local near = officer_spots({ 3.5, 7, 11 })
    for mask = 0, 31 do
        local f: PedFlags = {}
        for bit = 0, 4 do
            table.insert(f, (mask // (2 ^ bit)) % 2 == 1)
        end
        local best, people, hits = scan_officers(me, x, y, z, near, -1, f, {}, true)
        if V.morph_broken then
            return nil
        end
        if hits > 0 then
            log(string.format("morph: flags %s -> %d hits, %d people, officer %s", flags_text(f), hits, people,
                if best ~= nil then "yes" else "no"))
        end
        if best ~= nil then
            V.ped_flags = f
            vise.storage.set("closest_ped_flags", f)
            log("morph: using flags " .. flags_text(f) .. " from now on")
            return best
        end
    end
    log("morph: no flag combination found an officer")
    return nil
end

local function switch_player_to(ped: string): boolean
    local ok, swapped = pcall(vise.native.call, "PLAYER::_CHANGE_PLAYER_TO_PED", "i32,h,b,b,b->b", 0, ped, false, false, false)
    log("morph: switch " .. (if ok then tostring(swapped) else "error " .. tostring(swapped)))
    if not ok then
        V.morph_broken = true
    end
    return ok and swapped == true
end

-- returns true when the player is now the officer
local function become_officer(me: string): boolean
    if not V.morph_enabled or V.morph_broken or V.story_ped ~= nil or V.resuming then
        return false
    end
    local cop = find_officer(me)
    if cop == nil then
        hint("PATROL", "No officer on foot within 50 m to take over. You stay yourself.", 5)
        return false
    end
    -- keep both bodies: the game must not clean up Jason while we are the officer
    call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", me, true, true)
    call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", cop, true, true)
    if not switch_player_to(cop) then
        hint("PATROL", "The game refused the switch. You stay yourself.", 5)
        return false
    end
    V.story_ped = me
    V.post_morph_timer = 0.5 -- do not touch the new body on the switch tick
    hint("PATROL", "You are now the officer. Do not save the game until you go off duty.", 8)
    return true
end

-- While the player is the officer the game parks the left-behind story
-- character in a safehouse (the motel). So before switching back we bring him
-- to the officer's spot, wait a few ticks (as vise-menu does: 3), then switch.
V.return_ped = nil
V.return_ticks = 0

local function bring_story_character(back: string, me: string)
    local x, y, z = pos(me)
    if x == nil then
        return
    end
    local ok_h, hdg = call("ENTITY::GET_ENTITY_HEADING", "h->f32", me)
    call("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", back, false)
    call("ENTITY::SET_ENTITY_COLLISION", "h,b,b,b->", back, true, true, false)
    call("TASK::CLEAR_PED_TASKS_IMMEDIATELY", "h,b,b->", back, false, false)
    call("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", "h,v3,b,b,b,f32->", back, x, y, (z :: number) + 0.05, false, false, false, 0.0)
    if ok_h and type(hdg) == "number" then
        call("ENTITY::SET_ENTITY_HEADING", "h,f32->", back, hdg)
    end
    log(string.format("morph: brought the story character to (%.1f, %.1f)", x :: number, y :: number))
end

-- back to the story character. `now` = this tick (script unload), else in 3 ticks
local function become_story_character(now: boolean?)
    local back = V.story_ped
    if back == nil then
        return
    end
    V.story_ped = nil
    V.post_morph_timer = -1
    if not valid(back) then
        log("morph: the story character is gone; staying as the officer")
        hint("PATROL", "Could not find your character to switch back to. Reload your last save.", 10)
        return
    end
    local me = player_ped()
    if me ~= nil then
        bring_story_character(back, me)
    end
    if now then
        if not switch_player_to(back) then
            hint("PATROL", "Switching back failed. Reload your last save before saving.", 10)
        end
        return
    end
    V.return_ped = back
    V.return_ticks = 3
end

-- runs every tick: finishes a delayed switch back
local function update_return()
    if V.return_ped == nil then
        return
    end
    V.return_ticks -= 1
    if V.return_ticks > 0 then
        return
    end
    local back = V.return_ped :: string
    V.return_ped = nil
    if not valid(back) or not switch_player_to(back) then
        hint("PATROL", "Switching back failed. Reload your last save before saving.", 10)
        return
    end
    -- the story character was flagged on the way in; off duty he is a normal target again
    if not on_duty then
        call("PLAYER::SET_POLICE_IGNORE_PLAYER", "h,b->", back, false)
    end
end

-- ---------------------------------------------------------------------------
-- Duty
-- ---------------------------------------------------------------------------

-- The duty kit: full health, body armour on all 6 zones, a full magazine.
-- Luau cannot hand out weapons (vise-menu does); the uniform is below (0.4.0).
C.ARMOUR_PER_ZONE = 100.0

local function issue_duty_kit(me: string)
    local ok_max, max_hp = call("ENTITY::GET_ENTITY_MAX_HEALTH", "h->i32", me)
    if ok_max and type(max_hp) == "number" and max_hp > 0 then
        call("ENTITY::SET_ENTITY_HEALTH", "h,i32,u64,u64,b,b->", me, max_hp,
            "0x0000000000000000", "0x0000000000000000", false, false)
    end
    for zone = 0, 5 do
        call("PED::_FORCE_SET_PED_ARMOUR_ON_BODY_PART", "h,f32,i32,b->", me, C.ARMOUR_PER_ZONE, zone, false)
    end
    call("WEAPON::_REFILL_AMMO_IN_CURRENT_PED_WEAPON", "h->b", me)
end

-- Locker room (gear for duty pay, patrol car): lib/leonida_patrol_locker.luau
require("leonida_patrol_locker")({ C = C, V = V, GameUI = GameUI, log = log, hint = hint, call = call, pos = pos,
    valid = valid, driver_of = driver_of, dist_between = dist_between, vehicle_of = vehicle_of,
    nearby_vehicles = nearby_vehicles, go_off_duty = function() want_duty = true end,
    get_xp = function() return xp end })

-- Uniform on duty and the police settings (ignore flags): lib/leonida_patrol_uniform.luau
require("leonida_patrol_uniform")({ C = C, V = V, log = log, call = call, dist_between = dist_between, vehicle_of = vehicle_of, is_dead = is_dead, is_cop_quiet = is_cop_quiet, hint = hint, find_officer = find_officer, on_duty = function() return on_duty end })


local function set_duty(me: string, on: boolean)
    if on == on_duty then
        return
    end
    on_duty = on
    vise.storage.set("on_duty_saved", on)
    V.note("duty", on)
    V.stamp_session()
    if on then
        if become_officer(me) then
            -- the rest of the kit goes onto the new body a few ticks later
            call("PLAYER::SET_MAX_WANTED_LEVEL", "i32->", 0)
        end
    else
        V.cancel_respond(nil)
        V.offer_place = nil
        V.drop_fuel_prompt()
        V.release_backup(nil, false)
        V.clear_scene(false, nil)
        V.close_showroom(false)
        V.release_partner(if V.partner ~= nil then (V.partner :: any).name .. " goes back to their beat." else nil)
        V.forget_cop_near()
        become_story_character()
        local now = player_ped()
        if now ~= nil then
            me = now
        end
        pcall(V.confiscate_weapons, me)
    end
    call("PLAYER::SET_POLICE_IGNORE_PLAYER", "h,b->", me, on)
    V.join_police(me, on)
    if on then
        local ok_max, max_level = call("PLAYER::GET_MAX_WANTED_LEVEL", "->i32")
        if ok_max and type(max_level) == "number" and max_level > 0 then
            saved_max_wanted = max_level
        end
        call("PLAYER::SET_MAX_WANTED_LEVEL", "i32->", 0)
    else
        call("PLAYER::SET_MAX_WANTED_LEVEL", "i32->", saved_max_wanted)
    end
    if on then
        call("PLAYER::CLEAR_PLAYER_WANTED_LEVEL", "h->", me)
        issue_duty_kit(me)
        V.uniform_tries = 0
        V.wear_uniform(me)
        next_callout = rand_int(15, 35)
        local rank = rank_of(xp)
        if V.resuming then
            hint("PATROL", "Mod updated: you are still on duty.", 4)
            return
        end
        banner("ON DUTY", rank .. ", you are on patrol. Health, armour and ammo restocked.", 3)
        V.say({ "j_on_duty", "on_duty" })
    else
        V.take_off_uniform()
        clear_stop(true)
        for _, p in prisoners do
            free_prisoner(p)
        end
        prisoners = {}
        offer = nil
        search = nil
        V.say({ "j_off_duty", "off_duty" })
        banner("OFF DUTY", "Shift over. Good work out there.", 2)
    end
end

-- the closest station to the player: its index and distance
local function nearest_station(me: string): (number?, number)
    local x, y, z = pos(me)
    if x == nil then
        return nil, math.huge
    end
    local best, best_d = nil, math.huge
    for i, s in stations do
        local d = dist(x :: number, y :: number, z :: number, s.x, s.y, s.z)
        if d < best_d then
            best, best_d = i, d
        end
    end
    return best, best_d
end

local function near_station(me: string): boolean
    if #stations == 0 then
        return true -- no station chosen yet: duty works anywhere
    end
    local _, d = nearest_station(me)
    return d <= C.STATION_RADIUS_M
end

local function toggle_duty(me: string)
    if not on_duty and V.fired then -- Expanded: fired (lib/leonida_patrol_dirty.luau)
        hint("FIRED", "You no longer work for the department. F4 > Leonida Patrol: Career has the ways back.", 7)
        return
    end
    if not on_duty and clock_s < V.suspended_until then
        hint("INTERNAL AFFAIRS", string.format("You are suspended for another %d s.",
            math.ceil(V.suspended_until - clock_s)), 5)
        return
    end
    if not on_duty and not near_station(me) then
        hint("PATROL", "Go to a police station or sheriff's department (marked on your map) to start your shift.", 6)
        return
    end
    set_duty(me, not on_duty)
end

local function add_station(me: string, kind: string)
    local x, y, z = pos(me)
    if x == nil then
        return
    end
    local i, d = nearest_station(me)
    if i ~= nil and d < C.SAME_SPOT_M then
        hint("PATROL", "There is already a station marked here. Remove it first to change it.", 5)
        return
    end
    if #stations >= C.MAX_STATIONS then
        hint("PATROL", string.format("You can mark up to %d stations.", C.MAX_STATIONS), 5)
        return
    end
    local s = { x = x :: number, y = y :: number, z = z :: number, kind = kind }
    table.insert(stations, s)
    save_stations()
    set_station_labels()
    refresh_station_blips()
    hint("PATROL", station_name(s) .. " added. Start shifts and book prisoners here.", 6)
end

local function remove_nearest_station(me: string)
    local i, d = nearest_station(me)
    if i == nil or d > 60 then
        hint("PATROL", "No station within 60 m to remove.", 4)
        return
    end
    local s = table.remove(stations, i) :: Station
    if s.builtin ~= nil then
        hidden_builtins[s.builtin :: string] = true
    end
    save_stations()
    set_station_labels()
    refresh_station_blips()
    hint("PATROL", station_name(s) .. " removed.", 4)
end

-- ---------------------------------------------------------------------------
-- Menu (F4 -> Extensions & Custom Menus)
-- ---------------------------------------------------------------------------

-- The pages: lib/leonida_patrol_menu.luau (built on the first ticks, not at load: every entry costs VM steps)
function V.cheat_xp(n: number)
    local before = rank_of(xp)
    xp = math.max(0, xp + n)
    vise.storage.set("xp", xp)
    local after = rank_of(xp)
    log("cheat: " .. n .. " XP -> " .. xp)
    hint("PATROL", string.format("%s%d XP (menu). Now %d XP, %s.", if n >= 0 then "+" else "", n, xp, after), 4)
    if after ~= before then
        hint(if n >= 0 then "PROMOTION" else "DEMOTION", "You are now " .. after .. ".", 6)
    end
end
function V.cheat_pay(n: number)
    V.pay = math.max(0, V.pay + n)
    vise.storage.set("duty_pay", V.pay)
    log("cheat: " .. n .. " $ -> " .. V.pay)
    hint("PATROL", string.format("%s$%d duty pay (menu). Now $%d.", if n >= 0 then "+" else "-", math.abs(n), V.pay), 4)
end
require("leonida_patrol_menu")({ C = C, V = V, log = log, MenuBridge = MenuBridge, screen_name = screen_preset_name,
    get = function(what: string): boolean
        if what == "duty" then
            return on_duty
        elseif what == "hud" then
            return show_hud
        elseif what == "icons" then
            return show_icons
        end
        return callouts_enabled
    end,
    want = function(what: string, value: any)
        if what == "duty" then
            want_duty = true
        elseif what == "callout" then
            want_callout_now = true
        elseif what == "accept" then
            want_accept = true
        elseif what == "stop" then
            want_stop = true
        elseif what == "end" then
            want_end = true
        elseif what == "transport" then
            want_transport = true
        elseif what == "station" then
            want_add_station = value
        elseif what == "remove_station" then
            want_remove_station = true
        elseif what == "set_callouts" then
            callouts_enabled = value
            vise.storage.set("callouts_enabled", value)
        elseif what == "set_hud" then
            show_hud = value
            vise.storage.set("show_hud", value)
        elseif what == "set_icons" then
            show_icons = value
            vise.storage.set("show_station_icons", value)
        end
    end })

local key_duty = MenuBridge.bind_key("P", { alt = true })
local key_accept = MenuBridge.bind_key("Y", { alt = true })
local key_stop = MenuBridge.bind_key("E", { alt = true })
local key_end = MenuBridge.bind_key("X", { alt = true })
local key_transport = MenuBridge.bind_key("T", { alt = true })
local key_hud = MenuBridge.bind_key("H", { alt = true })
local key_lights = MenuBridge.bind_key("L", { alt = true })
local key_siren = MenuBridge.bind_key("K", { alt = true })
V.key_backup = MenuBridge.bind_key("B", { alt = true })
local key_command = MenuBridge.bind_key("G", { alt = true })

local function pad_chord(button: string): boolean
    return vise.input.pad_is_down("LB") and vise.input.pad_just_pressed(button)
end

-- second layer on RB (RB + D-pad Left stays free: it opens VISE's F4 menu)
local function pad_chord_rb(button: string): boolean
    return vise.input.pad_is_down("RB") and not vise.input.pad_is_down("LB") and vise.input.pad_just_pressed(button)
end

-- ---------------------------------------------------------------------------
-- Per-tick updates
-- ---------------------------------------------------------------------------

-- the GO ON DUTY / GO OFF DUTY prompt at every station within 60 m
local function update_station_prompts(me: string)
    local x, y, z = pos(me)
    if x == nil then
        return
    end
    -- on duty the station door is the locker room: gear, and going off duty
    local text = if on_duty then "LOCKER ROOM" else "GO ON DUTY"
    for i, s in stations do
        local p = station_prompts[i]
        local d = dist(x :: number, y :: number, z :: number, s.x, s.y, s.z)
        if d < 60 then
            if type(p) ~= "table" or not p:exists() then
                remove_prompt(p)
                station_prompts[i] = GameUI.prompt_at(s.x, s.y, s.z, text, function()
                    if on_duty then
                        V.want_locker = true
                    else
                        want_duty = true
                    end
                end)
            else
                pcall(function()
                    p:set_text(text)
                end)
            end
        elseif p ~= nil then
            remove_prompt(p)
            station_prompts[i] = nil
        end
    end
end

C.ICON_MAX_M = 100 -- icons show up to this far away (only near the station)
C.ICON_MIN_M = 6 -- and hide when you stand at the station (the prompt is there)
local ICON_NEAR_PX, ICON_FAR_PX = 56, 26
local proj_x, proj_y = buffer.create(8), buffer.create(8)

local function read_screen_size()
    local bw, bh = buffer.create(8), buffer.create(8)
    local ok, err = pcall(vise.native.call, "GRAPHICS::GET_ACTUAL_SCREEN_RESOLUTION", "buf,buf->", bw, bh)
    local w, h = buffer.readi32(bw, 0), buffer.readi32(bh, 0)
    local preset = C.SCREEN_PRESETS[V.screen_preset]
    if preset.w > 0 then
        screen_w, screen_h = preset.w, preset.h
    elseif ok and w >= 320 and h >= 200 and w <= 16384 and h <= 16384 then
        screen_w, screen_h = w, h
    end
    log(string.format("screen size: game says %s, icons use %dx%d",
        if ok then string.format("%dx%d", w, h) else "error " .. tostring(err), screen_w, screen_h))
end

V.icon_log_accum = 0.0

-- where each station's icon goes on screen this frame
-- every 0.25 s: map markers follow the suspect and prisoners; the on-screen
-- suspect marker is placed every tick
-- On duty, police cars near you are unlocked, so you get in instead of
-- breaking a window. No police model list exists for 1.0.2.1, so the mod
-- learns models: any car a cop is driving is a police model (storage
-- "police_models"), and empty cars parked at one of your stations count too.
V.saved_models = vise.storage.get("police_models")
V.police_models = {}
if type(V.saved_models) == "table" then
    for _, m in V.saved_models do
        if type(m) == "string" then
            V.police_models[m] = true
        end
    end
end
V.unlock_accum = 0.0
V.unlocked = {}
-- Parked police cars stay locked; yours comes from the patrol car shop.
V.owned_models = {}
do
    local saved = vise.storage.get("owned_models")
    if type(saved) == "table" then
        for _, m in saved do
            if type(m) == "string" then
                V.owned_models[m] = true
            end
        end
    end
end
function V.own_model(model: string)
    V.owned_models[model] = true
    local list = {}
    for m in V.owned_models do
        table.insert(list, m)
    end
    table.sort(list)
    vise.storage.set("owned_models", list)
    V.unlocked = {} -- every parked car of the model is looked at again
end
C.STATION_LOT_M = 70

local function learn_police_model(model: string)
    if V.police_models[model] then
        return
    end
    V.police_models[model] = true
    local list = {}
    for m in V.police_models do
        table.insert(list, m)
    end
    table.sort(list)
    vise.storage.set("police_models", list)
    log("learned police car model " .. model)
end

-- police car? (a learned police model, or its light bar is on right now)
function V.is_police_car(veh: string): boolean
    local ok_m, model = call("ENTITY::GET_ENTITY_MODEL", "h->u64", veh)
    if ok_m and type(model) == "string" and V.police_models[model] then
        return true
    end
    local ok, on = call("VEHICLE::IS_VEHICLE_SIREN_ON", "h->b", veh)
    return ok and on == true
end

function V.learn_car(veh: string)
    local ok_m, model = call("ENTITY::GET_ENTITY_MODEL", "h->u64", veh)
    if ok_m and type(model) == "string" then
        learn_police_model(model)
    end
end

local function update_police_cars(me: string, dt: number)
    V.unlock_accum += dt
    if not on_duty or V.unlock_accum < 1.0 or vehicle_of(me) ~= nil then
        return
    end
    V.unlock_accum = 0
    local _, station_d = nearest_station(me)
    for _, veh in nearby_vehicles(me) do
        local ok_m, model = call("ENTITY::GET_ENTITY_MODEL", "h->u64", veh)
        if ok_m and type(model) == "string" then
            local drv = driver_of(veh)
            if drv ~= nil then
                local ok_c, cop = pcall(vise.native.call, "PED::_IS_PED_A_COP", "h->b", drv)
                if ok_c and cop == true then
                    learn_police_model(model)
                end
            elseif not V.unlocked[veh] then
                if V.police_models[model] then
                    -- parked patrol cars stay locked; only your car from the shop (or the one you drove last) is open
                    local ok_v, last = call("PLAYER::GET_PLAYERS_LAST_VEHICLE", "->h")
                    local want = if veh == V.my_car or (ok_v and veh == last) then 1 else 2
                    local ok_l, lock = call("VEHICLE::GET_VEHICLE_DOOR_LOCK_STATUS", "h->i32", veh)
                    if not ok_l or lock ~= want then
                        call("VEHICLE::SET_VEHICLE_DOORS_LOCKED", "h,i32->", veh, want)
                        log(string.format("police car %s: %s (lock was %s)", model,
                            if want == 1 then "unlocked, your car" else "locked",
                            if ok_l then tostring(lock) else "?"))
                    end
                    V.unlocked[veh] = true
                end
            end
        end
    end
end

local function update_targets(me: string, dt: number)
    V.follow_accum += dt
    if V.follow_accum >= 0.25 then
        V.follow_accum = 0
        local st = stop
        if st ~= nil then
            move_blip(st.blip, if st.driver_out then st.driver else st.vehicle)
        end
        for _, p in prisoners do
            move_blip(p.blip, p.ped)
        end
    end
    local st = stop
    local rc = V.respond
    if st == nil and rc ~= nil then
        local pl = rc.place
        local ok, on = pcall(vise.native.call, "GRAPHICS::GET_SCREEN_COORD_FROM_WORLD_COORD", "v3,buf,buf->b",
            pl.x, pl.y, pl.z + 6, proj_x, proj_y)
        if ok and on == true then
            local sx, sy = buffer.readf32(proj_x, 0), buffer.readf32(proj_y, 0)
            if sx >= 0 and sx <= 1 and sy >= 0 and sy <= 1 then
                local d = V.place_dist(me, pl)
                V.suspect_draw = { x = sx * screen_w, y = sy * screen_h, fx = sx, fy = sy, call = true,
                    label = "CALL  " .. V.fmt_dist(d), klabel = "CALL  ·  " .. V.fmt_dist(d) }
                return
            end
        end
        V.suspect_draw = nil
        return
    end
    if st == nil or not valid(st.vehicle) then
        V.suspect_draw = nil
        return
    end
    local target = if st.driver_out and valid(st.driver) then st.driver else st.vehicle
    local tx, ty, tz = pos(target)
    local px, py, pz = pos(me)
    if tx == nil or px == nil then
        V.suspect_draw = nil
        return
    end
    local d = dist(px :: number, py :: number, pz :: number, tx :: number, ty :: number, tz :: number)
    local ok, on = pcall(vise.native.call, "GRAPHICS::GET_SCREEN_COORD_FROM_WORLD_COORD", "v3,buf,buf->b",
        tx, ty, (tz :: number) + 2.2, proj_x, proj_y)
    if ok and on == true then
        local sx, sy = buffer.readf32(proj_x, 0), buffer.readf32(proj_y, 0)
        if sx >= 0 and sx <= 1 and sy >= 0 and sy <= 1 then
            V.suspect_draw = { x = sx * screen_w, y = sy * screen_h, fx = sx, fy = sy,
                label = "SUSPECT  " .. V.fmt_dist(d),
                klabel = "SUSPECT  ·  " .. V.fmt_dist(d) }
            return
        end
    end
    V.suspect_draw = nil
end

local function update_station_icons(me: string, dt: number)
    V.icon_log_accum += dt
    if not show_icons or #stations == 0 then
        icon_draws = {}
        return
    end
    local x, y, z = pos(me)
    if x == nil then
        icon_draws = {}
        return
    end
    local draws: { IconDraw } = {}
    for _, s in stations do
        local d = dist(x :: number, y :: number, z :: number, s.x, s.y, s.z)
        if d >= C.ICON_MIN_M and d <= C.ICON_MAX_M then
            local ok, on = pcall(vise.native.call, "GRAPHICS::GET_SCREEN_COORD_FROM_WORLD_COORD", "v3,buf,buf->b",
                s.x, s.y, s.z + 4.0, proj_x, proj_y)
            if ok and on == true then
                local sx, sy = buffer.readf32(proj_x, 0), buffer.readf32(proj_y, 0)
                if V.icon_log_accum > 3 then -- diagnostics for the icon position, every 3 s
                    V.icon_log_accum = 0
                    log(string.format("icon: %.0f m away, projected (%.3f, %.3f) -> pixel (%.0f, %.0f)",
                        d, sx, sy, sx * screen_w, sy * screen_h))
                end
                if sx >= 0 and sx <= 1 and sy >= 0 and sy <= 1 then
                    local t = math.clamp((d - 20) / 80, 0, 1)
                    local label = V.fmt_dist(d)
                    table.insert(draws, {
                        x = sx * screen_w,
                        y = sy * screen_h,
                        size = ICON_NEAR_PX + (ICON_FAR_PX - ICON_NEAR_PX) * t,
                        image = if s.kind == "sheriff" then "leonida_patrol/sheriff_station.png" else "leonida_patrol/police_station.png",
                        label = label,
                        fx = sx,
                        fy = sy,
                        klabel = (if s.kind == "sheriff" then "SHERIFF  ·  " else "POLICE  ·  ") .. string.upper(label),
                    })
                end
            end
        end
    end
    icon_draws = draws
end

-- Dispatch talks during a chase: every C.NEWS_S the suspect's heading, area and
-- speed (from its own movement since the last update).
C.NEWS_S = 15
C.COMPASS = { "east", "northeast", "north", "northwest", "west", "southwest", "south", "southeast" }
function V.pursuit_news(s: Stop, dt: number)
    s.news_timer -= dt
    if s.news_timer > 0 then
        return
    end
    s.news_timer = C.NEWS_S
    local x, y = pos(s.vehicle)
    if x == nil then
        return
    end
    local lx, ly = s.news_x, s.news_y
    s.news_x, s.news_y = x, y
    if lx == nil or ly == nil then
        return
    end
    local dx, dy = (x :: number) - lx, (y :: number) - ly
    if dx * dx + dy * dy < 400 then
        if s.stage == "pursuit" then
            hint("DISPATCH", "Suspect vehicle has stopped moving. Approach with caution.", 5)
        end
        return
    end
    local a = math.atan2(dy, dx) -- 0 = east (+x), counter-clockwise; +y is north on the map
    local i = (math.floor(a / (math.pi / 4) + 0.5) % 8) + 1
    local place = V.voice_place(x :: number, y :: number)
    local area = C.PLACE_NAMES[place] or "the area"
    hint("DISPATCH", string.format("Suspect heading %s through %s, about %d mph.", C.COMPASS[i], area,
        math.floor(speed(s.vehicle) * 2.23694 / 5 + 0.5) * 5), 5)
end

local function update_stop(me: string, dt: number)
    local s = stop
    if s == nil then
        return
    end
    s.timer += dt

    if not valid(s.driver) or not valid(s.vehicle) then
        log(string.format("stop closed after %.1f s: driver valid %s, vehicle valid %s",
            s.timer, tostring(valid(s.driver)), tostring(valid(s.vehicle))))
        hint("DISPATCH", "The suspect is gone. Callout closed.", 5)
        clear_stop(false)
        return
    end
    if is_dead(s.driver) then
        if V.shot_by_player(me, s.driver) then
            -- an armed suspect who is still fighting (s.armed set) counts as armed_fight whatever the stage says
            V.use_of_force(me, if s.armed ~= nil then "armed_fight" else s.stage, s.record)
        else
            add_xp(-25, "the suspect did not survive")
        end
        clear_stop(false)
        return
    end

    local d = dist_between(me, s.vehicle)

    V.update_twist(s, dt)
    if s.foot then
        V.update_foot_stop(s, me, dt, d)
        if stop ~= s or s.stage ~= "stopped" then
            return
        end
    end
    if s.leaving ~= nil then
        V.update_leaving(s, dt)
    end
    if V.update_armed ~= nil and V.update_armed(s, me, dt, d) then
        return
    end

    if s.stage == "locate" then
        V.pursuit_news(s, dt) -- dispatch keeps telling where the car goes
        s.ai_timer += dt
        if s.mood == "flee_early" and s.ai_timer > 1 then
            s.ai_timer = 0
            local car = vehicle_of(me)
            if car ~= nil and d < C.SPOT_M then
                local ok_l, lit = call("VEHICLE::IS_VEHICLE_SIREN_ON", "h->b", car)
                if ok_l and lit == true then
                    hint("PURSUIT", "The suspect spotted your lights and is running!", 5)
                    start_pursuit(s, me)
                    return
                end
            end
        end
        if s.timer > 240 then
            hint("DISPATCH", "Too slow, another unit took the call.", 5)
            clear_stop(true)
        end
    elseif s.stage == "pursuit" then
        -- keep the suspect car moving fast while it is healthy
        local ok_h, eng = call("VEHICLE::GET_VEHICLE_ENGINE_HEALTH", "h->f32", s.vehicle)
        local ok_d, drivable = call("VEHICLE::IS_VEHICLE_DRIVEABLE", "h,b,b->b", s.vehicle, false, false)
        local disabled = (ok_h and type(eng) == "number" and eng < 0.3) or (ok_d and drivable == false)
        local still_driving = vehicle_of(s.driver) == s.vehicle
        local v = speed(s.vehicle)
        s.ai_timer += dt
        s.max_v = math.max(s.max_v, v)
        V.pursuit_news(s, dt)
        if not disabled and still_driving then
            -- the flee task drives; if the car sits still, re-issue it with an escalating
            -- fallback (flee mission, far drive-to point, fast wander): every 2.5 s while
            -- it never got going, else every 4 s away from us
            local stuck = (s.max_v < 8 and s.ai_timer > 2.5) or (s.ai_timer > 4 and d > 20)
            if stuck and v < 3 then
                s.ai_timer = 0
                V.flee_tries += 1
                log(string.format("flee: car at %.1f m/s, new try %d", v, V.flee_tries))
                s.ai_ok = V.flee(s.vehicle, s.driver, me, V.flee_tries)
            elseif not s.ai_ok and s.ai_timer > 0.5 and v > 5 and v < C.PURSUIT_SPEED * 0.7 then
                -- no flee task: a gentle push twice a second, only with all
                -- four wheels on the road (the old +6 m/s every frame flung cars around)
                s.ai_timer = 0
                local ok_w, grounded = call("VEHICLE::IS_VEHICLE_ON_ALL_WHEELS", "h->b", s.vehicle)
                if ok_w and grounded == true then
                    call("VEHICLE::SET_VEHICLE_FORWARD_SPEED", "h,f32,b->", s.vehicle, v + 1.5, false)
                end
            end
        end
        -- boxed in only counts once the car got going (or tried for 10 s): a fresh
        -- flee task needs a moment, and ended the chase after 3 s before
        if d < 15 and v < 3 and (s.max_v >= 8 or s.timer > 10) then
            s.boxed_timer += dt
        else
            s.boxed_timer = 0
        end
        if d > C.PURSUIT_LOST_M then
            s.lost_timer += dt
        else
            s.lost_timer = 0
        end
        if disabled or s.boxed_timer > 3 or not still_driving then
            pursuits_won += 1
            vise.storage.set("pursuits_won", pursuits_won)
            add_xp(50, "pursuit ended")
            V.note("pursuit")
            s.stage = "halting"
            s.timer = 0
            s.ai_ok = false
            s.held = true
            hold_vehicle(s.vehicle)
            hint("PURSUIT", "Suspect stopped! Walk up and talk to the driver, then arrest them.", 7)
        elseif s.lost_timer > C.PURSUIT_LOST_S then
            hint("PURSUIT", "You lost the suspect. Callout failed.", 6)
            clear_stop(true)
        end
    elseif s.stage == "halting" then
        local v = speed(s.vehicle)
        local parked = false
        if s.ai_ok and s.timer < 8 then
            -- the pull-aside task is steering to the kerb; done once it stands still
            parked = s.timer > 2.5 and v < 1.0
        else
            if not s.held then
                -- task took too long (or never braked): stop where the car is
                log(string.format("pull aside: car still at %.1f m/s after %.0f s, halting it", v, s.timer))
                hold_vehicle(s.vehicle)
                s.held = true
            end
            parked = v < 1.0 or s.timer > 20
        end
        if parked then
            lock_vehicle(s.vehicle)
            s.stage = "stopped"
            s.timer = 0
        end
    elseif s.stage == "stopped" and s.mood == "flee_late" and not s.mood_done and not s.driver_out and not s.foot
        and not V.talk_open and vehicle_of(me) == nil and d <= C.FLOOR_IT_M then
        s.mood_done = true
        remove_prompt(s.prompt)
        s.prompt = nil
        release_vehicle(s.vehicle)
        hint("PURSUIT", "The driver floors it!", 5)
        start_pursuit(s, me)
    elseif s.stage == "stopped" then
        -- keep the engine off so the AI driver does not drive away
        -- and (re)make the TALK prompt; checked every 1.5 s, not every frame
        if s.timer > 1.5 or s.prompt == nil then
            s.timer = 0
            if not s.foot then
                lock_vehicle(s.vehicle)
            end
            if not s.foot and s.driver_out and s.leaving == nil and valid(s.driver) and vehicle_of(s.driver) == s.vehicle then
                log("order out: driver got back in, out again")
                V.order_out(s)
            end
            local p = s.prompt
            if type(p) ~= "table" or not p:exists() then
                remove_prompt(p)
                s.prompt = GameUI.prompt_on(s.driver, "TALK", { x = 0, y = 0, z = 1 }, function()
                    open_talk_menu()
                end) or false -- false: failed, try again on the next 1.5 s check
            end
        end
    end
end

local function seat_free(veh: string, seat: number): boolean
    local ok, free = call(C.SEAT_FREE_NATIVE, "h,i32->b", veh, seat)
    return ok and free == true
end

C.SEATS = { 1, 2, 0 }

C.BOOK_AT_DOOR_M = 8 -- prisoner this close to the station point = booked
C.ESCORT_MAX_S = 60 -- booked anyway after this long at the station

-- at the station: out of the car (warp; no verified leave-vehicle task), then the escort
function V.unload_prisoner(p: Prisoner)
    if vehicle_of(p.ped) ~= nil then
        call("PED::_WARP_PED_OUT_OF_VEHICLE", "h->", p.ped)
    end
    p.stage = "escort"
    p.timer = 0
    p.task_timer = 99
    hint("PRISONER", p.name .. " is out of the car. Walk them to the station door to book them.", 6)
end

local function update_prisoners(me: string, dt: number)
    local my_car = vehicle_of(me)
    local keep: { Prisoner } = {}
    for _, p in prisoners do
        local alive = valid(p.ped) and not is_dead(p.ped)
        local done = false
        if not alive and valid(p.ped) and V.shot_by_player(me, p.ped) then
            V.use_of_force(me, "custody", nil)
        end
        if not alive then
            remove_blip(p.blip)
            done = true
        else
            p.timer += dt
            if p.stage == "cuffed" and not V.tasks_broken then
                -- walk after the officer; get in once the officer sits in a car nearby
                local d = dist_between(me, p.ped)
                p.task_timer = (p.task_timer or 0) + dt
                if my_car ~= nil and d < 30 then
                    while p.seat_try <= #C.SEATS and not seat_free(my_car, C.SEATS[p.seat_try]) do
                        p.seat_try += 1
                    end
                    if p.seat_try <= #C.SEATS then
                        task_call("TASK::TASK_ENTER_VEHICLE", "h,h,i32,i32,f32,i32->",
                            p.ped, my_car, 15000, C.SEATS[p.seat_try], 2.0, 1)
                        p.stage = "boarding"
                        p.timer = 0
                        hint("PRISONER", p.name .. " is getting into your car.", 3)
                    end
                elseif (p.task_timer :: number) > 2.5 and d < 60 then
                    p.task_timer = 0
                    prisoner_follow(p, me)
                end
            elseif p.stage == "boarding" then
                local ok_in, inside = call("PED::IS_PED_IN_ANY_VEHICLE", "h,b,b,b->b", p.ped, false, false, false)
                if ok_in and inside then
                    p.stage = "loading"
                    p.timer = 2 -- the loading stage confirms it at once
                elseif my_car == nil then
                    p.stage = "cuffed" -- the officer got out again: follow
                    p.task_timer = 99
                elseif p.timer > 15 then
                    -- walking in did not work: seat them directly
                    call("PED::SET_PED_INTO_VEHICLE", "h,h,i32->", p.ped, my_car, C.SEATS[p.seat_try])
                    p.stage = "loading"
                    p.timer = 0
                    log("prisoner seated directly after 15 s")
                end
            elseif p.stage == "cuffed" then
                if my_car ~= nil and dist_between(me, p.ped) < C.LOAD_IN_CAR_M then
                    -- find a free seat and put the prisoner in it
                    while p.seat_try <= #C.SEATS and not seat_free(my_car, C.SEATS[p.seat_try]) do
                        p.seat_try += 1
                    end
                    if p.seat_try <= #C.SEATS then
                        call("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", p.ped, false)
                        call("PED::SET_PED_INTO_VEHICLE", "h,h,i32->", p.ped, my_car, C.SEATS[p.seat_try])
                        p.stage = "loading"
                        p.timer = 0
                    end
                end
            elseif p.stage == "loading" then
                if p.timer > 1.0 then
                    local ok_in, inside = call("PED::IS_PED_IN_ANY_VEHICLE", "h,b,b,b->b", p.ped, false, false, false)
                    if ok_in and inside then
                        p.stage = "in_car"
                        if #stations > 0 then
                            hint("PRISONER", p.name .. " is in your car. Drive to any of your stations.", 6)
                        else
                            hint("PRISONER", p.name .. " is in your car. No station set: call transport (" .. ctl("transport") .. ").", 6)
                        end
                    else
                        p.seat_try += 1 -- that seat did not work, try the next one
                        if V.tasks_broken then
                            call("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", p.ped, true)
                        end
                        p.stage = "cuffed"
                        if p.seat_try > #C.SEATS then
                            p.seat_try = 1
                            hint("PRISONER", "Could not seat the prisoner. Call transport (" .. ctl("transport") .. ").", 5)
                        end
                    end
                end
            elseif p.stage == "in_car" then
                local ok_in, inside = call("PED::IS_PED_IN_ANY_VEHICLE", "h,b,b,b->b", p.ped, false, false, false)
                if ok_in and not inside then
                    log(string.format("prisoner %s left the car by itself (officer in a car: %s)", p.name,
                        tostring(my_car ~= nil)))
                    if V.tasks_broken then
                        call("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", p.ped, true)
                    end
                    p.stage = "cuffed"
                    p.seat_try = 1
                    p.task_timer = 99
                elseif #stations > 0 and near_station(me) and (my_car == nil or speed(my_car) < 1.5) then
                    V.unload_prisoner(p)
                end
            elseif p.stage == "escort" then
                -- out of the car at the station: follows you to the door, booked there
                local si = nearest_station(me)
                local st = if si ~= nil then stations[si] else nil
                local qx, qy, qz = pos(p.ped)
                local to_door = if st ~= nil and qx ~= nil
                    then dist(qx :: number, qy :: number, qz :: number, st.x, st.y, st.z) else 0
                if to_door <= C.BOOK_AT_DOOR_M or p.timer > C.ESCORT_MAX_S or (V.tasks_broken and p.timer > 3) then
                    log(string.format("prisoner %s booked, %.0f m from the station point after %.0f s", p.name, to_door, p.timer))
                    book_prisoner(p, false)
                    done = true
                elseif my_car ~= nil and not near_station(me) then
                    p.stage = "cuffed" -- you drove off again: they get back in
                    p.seat_try = 1
                    p.task_timer = 99
                else
                    p.task_timer = (p.task_timer or 0) + dt
                    if (p.task_timer :: number) > 2.5 then
                        p.task_timer = 0
                        prisoner_follow(p, me)
                    end
                end
            elseif p.stage == "transport" then
                if p.timer > C.TRANSPORT_WAIT_S then
                    book_prisoner(p, true)
                    done = true
                end
            end
        end
        if not done then
            table.insert(keep, p)
        end
    end
    prisoners = keep
end

local function call_transport()
    for _, p in prisoners do
        if p.stage == "cuffed" or p.stage == "in_car" or p.stage == "escort" then
            p.stage = "transport"
            p.timer = 0
            hint("DISPATCH", "Prisoner transport is on the way for " .. p.name .. ".", 5)
            return
        end
    end
    hint("DISPATCH", "You have no prisoner waiting for transport.", 4)
end

-- Patrol partner: talk to officers, ride together: lib/leonida_patrol_partner.luau
require("leonida_patrol_partner")({ C = C, V = V, GameUI = GameUI, pick = pick, log = log, call = call, valid = valid, handle_buf = handle_buf, pos = pos, dist_between = dist_between, vehicle_of = vehicle_of, is_dead = is_dead, is_cop_quiet = is_cop_quiet, hint = hint, follow_blip = follow_blip, remove_blip = remove_blip, remove_prompt = remove_prompt, task_call = task_call, officer_spots = officer_spots, scan_officers = scan_officers, seat_free = seat_free, stop = function() return stop end })

-- Backup unit and radio traffic: lib/leonida_patrol_backup.luau
require("leonida_patrol_backup")({ C = C, V = V, log = log, hint = hint, call = call, pos = pos, valid = valid,
    dist_between = dist_between, vehicle_of = vehicle_of, is_dead = is_dead, handle_buf = handle_buf,
    follow_blip = follow_blip, remove_blip = remove_blip, driver_of = driver_of, rand = rand, pick = pick,
    nearby_vehicles = nearby_vehicles, stop = function() return stop end, clock = function() return clock_s end })

-- Accident scene, tow truck, ambulance: lib/leonida_patrol_scene.luau
require("leonida_patrol_scene")({ C = C, V = V, GameUI = GameUI, log = log, hint = hint, call = call, pos = pos, valid = valid,
    dist_between = dist_between, vehicle_of = vehicle_of, is_dead = is_dead, handle_buf = handle_buf,
    follow_blip = follow_blip, remove_blip = remove_blip, driver_of = driver_of, rand = rand, pick = pick,
    add_xp = add_xp, make_record = make_record, is_cop_quiet = is_cop_quiet, nearby_vehicles = nearby_vehicles })

-- Patrol car showroom (camera, browse, buy by rank): lib/leonida_patrol_showroom.luau
require("leonida_patrol_showroom")({ C = C, V = V, log = log, hint = hint, call = call, pos = pos, valid = valid,
    vehicle_of = vehicle_of, is_dead = is_dead, handle_buf = handle_buf, driver_of = driver_of,
    nearby_vehicles = nearby_vehicles, xp = function() return xp end, GameUI = GameUI,
    on_duty = function() return on_duty end, player = player_ped })
-- Police parts and paint of a bought patrol car: lib/leonida_patrol_shop.luau
require("leonida_patrol_shop")({ C = C, V = V, log = log, hint = hint, call = call, valid = valid, driver_of = driver_of,
    nearby_vehicles = nearby_vehicles })


-- Dispatch and officer radio voice clips: lib/leonida_patrol_voice.luau
require("leonida_patrol_voice")({ C = C, V = V, log = log, hint = hint, player_ped = player_ped, pos = pos, on_duty = function() return on_duty end })


local function update_dispatch(dt: number)
    if offer ~= nil then
        offer_timer -= dt
        if offer_timer <= 0 then
            offer = nil
            V.offer_place = nil
            next_callout = rand_int(C.CALLOUT_MIN_S, C.CALLOUT_MAX_S)
            hint("DISPATCH", "Call reassigned to another unit.", 4)
            V.say({ V.voice_pick("gone") })
        end
        return
    end
    if stop ~= nil or search ~= nil or V.respond ~= nil or V.scene ~= nil or not callouts_enabled then
        return
    end
    next_callout -= dt
    if next_callout <= 0 then
        offer = V.pick_kind()
        offer_timer = C.CALLOUT_ACCEPT_S
        local me = player_ped()
        local place = if offer.far == false then nil else V.pick_call_place(me, offer.places)
        V.offer_place = place
        local brief = offer.brief
        local where = V.area_of(me)
        if place ~= nil and me ~= nil then
            local b = (brief:gsub(" near you%.$", "."))
            b = (b:gsub(" in your area%.$", "."))
            brief = string.format("%s Near %s, %s away.", b, place.name,
                string.lower(V.fmt_dist(V.place_dist(me, place))))
            where = V.voice_place(place.x, place.y)
        end
        -- stays until the call is taken or runs out (update_hud closes it)
        V.offer_toast = hint("DISPATCH: " .. string.upper(offer.title), brief, C.CALLOUT_ACCEPT_S,
            { key = "accept", label = "Accept call" })
        V.say({ V.voice_pick("intro"), "kind_" .. offer.id, "place_" .. where, V.voice_pick("ask") })
    end
end

C.STAGE_TEXT = {
    locate = "Find the red marker and pull the car over",
    pursuit = "PURSUIT: ram or box in the suspect",
    halting = "The driver is pulling over",
    stopped = "Walk up and TALK to the driver",
}

C.TALK_KEY_M = 6 -- the stop key talks to a stopped driver this close (also high truck cabs)
C.STAGE_NEXT = {
    locate = "Find the red marker and pull the car over",
    pursuit = "Ram or box in the suspect",
    halting = "The driver is pulling over",
    stopped = "Walk up and talk to the driver",
}

-- Armed drivers who get out after the stop (fists or a run on foot): lib/leonida_patrol_armed.luau
require("leonida_patrol_armed")({ C = C, V = V, log = log, hint = hint, call = call, valid = valid, is_dead = is_dead,
    dist_between = dist_between, vehicle_of = vehicle_of, rand = rand, pick = pick, add_xp = add_xp, clear_stop = clear_stop })

-- A gun pointed at a person: fear, hands up, and the command button (X): lib/leonida_patrol_command.luau
require("leonida_patrol_command")({ C = C, V = V, log = log, hint = hint, call = call, valid = valid, is_dead = is_dead,
    dist_between = dist_between, vehicle_of = vehicle_of, rand = rand, pos = pos, stop = function() return stop end })

-- Bridge to our own native plugin (give weapons): lib/leonida_patrol_native.luau
require("leonida_patrol_teleport")({ C = C, V = V, log = log, hint = hint, call = call, valid = valid, pos = pos, vehicle_of = vehicle_of,
    get_stations = function(): { Station } return stations end, station_name = station_name })
require("leonida_patrol_modscan")({ C = C, V = V, log = log, hint = hint, pos = pos, handle_buf = handle_buf, call = call, valid = valid, dist_between = dist_between,
    vehicle_of = vehicle_of, nearby_vehicles = nearby_vehicles })
require("leonida_patrol_native")({ C = C, V = V, log = log, call = call, valid = valid, pos = pos, dist_between = dist_between,
    is_cop_quiet = is_cop_quiet, hex = function(h: string): string return V.hex(h) end })
require("leonida_patrol_group")({ C = C, V = V, log = log, hint = hint, call = call, valid = valid, dist_between = dist_between,
    vehicle_of = vehicle_of, driver_of = driver_of, is_dead = is_dead, is_cop_quiet = is_cop_quiet, handle_buf = handle_buf,
    stop = function() return stop end })

-- Full panels: locker room, weapon store, shift report (UI kit): lib/leonida_patrol_screens.luau
require("leonida_patrol_screens")({ C = C, V = V, log = log, toasts = toasts, clock_s = function() return clock_s end,
    on_duty = function() return on_duty end, vehicle_of = vehicle_of, get_xp = function() return xp end })

-- First tasks for new players: lib/leonida_patrol_intro.luau
require("leonida_patrol_intro")({ C = C, V = V, log = log, hint = hint, on_duty = function() return on_duty end,
    stop = function() return stop end, vehicle_of = vehicle_of, get_xp = function() return xp end,
    show_hud = function() return show_hud end,
    station = function(me: string): (any, number)
        local i, d = nearest_station(me)
        return if i ~= nil then stations[i] else nil, d
    end })

-- Patrol radar and random traffic events: lib/leonida_patrol_radar.luau
require("leonida_patrol_radar")({ C = C, V = V, log = log, hint = hint, call = call, valid = valid, is_dead = is_dead,
    pos = pos, speed = speed, rand_int = rand_int, pick = pick, driver_of = driver_of, vehicle_of = vehicle_of,
    dist_between = dist_between, follow_blip = follow_blip, move_blip = move_blip, remove_blip = remove_blip,
    nearby_vehicles = nearby_vehicles, is_cop_quiet = is_cop_quiet, add_xp = add_xp, free = free_vehicle_and_driver,
    on_duty = function() return on_duty end, stop = function() return stop end,
    search = function() return search end, offer = function() return offer end })

-- Expanded edition: units of the force and the service record
require("leonida_patrol_units")({ C = C, V = V, log = log, hint = hint, call = call, valid = valid, is_dead = is_dead,
    dist_between = dist_between, vehicle_of = vehicle_of, player_ped = player_ped, add_xp = add_xp,
    xp = function() return xp end, on_duty = function() return on_duty end, stop = function() return stop end })
require("leonida_patrol_record")({ C = C, V = V, log = log, hint = hint, add_xp = add_xp, rand_int = rand_int, pick = pick,
    player_ped = player_ped, GameUI = GameUI, xp = function() return xp end })
require("leonida_patrol_k9")({ C = C, V = V, log = log, hint = hint, add_xp = add_xp, xp = function() return xp end })
require("leonida_patrol_dirty")({ C = C, V = V, log = log, hint = hint, add_xp = add_xp, rand = rand,
    xp = function() return xp end, on_duty = function() return on_duty end })
V.near_station = near_station
require("leonida_patrol_disguise")({ C = C, V = V, log = log, hint = hint, call = call, valid = valid,
    dist_between = dist_between, player_ped = player_ped, on_duty = function() return on_duty end })
require("leonida_patrol_underworld")({ C = C, V = V, log = log, hint = hint, call = call, pos = pos, rand = rand, pick = pick, add_xp = add_xp,
    GameUI = GameUI, vehicle_of = vehicle_of, on_duty = function() return on_duty end })

local function update_hud(me: string)
    V.pad = pad_in_use() -- cached for the drawing code
    -- the dispatch message goes as soon as the call is taken or gone
    local ot = V.offer_toast
    if ot ~= nil and offer == nil then
        ot.expires = math.min(ot.expires, clock_s + 0.2)
        V.offer_toast = nil
    end
    -- the patrol box only shows during a shift
    if not on_duty then
        hud_lines = {}
        V.hud = nil
        return
    end
    local lines = {}
    local rank, next_xp = rank_of(xp)
    local h: { [string]: any } = {
        rank = rank, xp = xp, next_xp = next_xp, arrests = arrests, citations = citations, pay = V.pay, rep = V.rep,
        pursuits = pursuits_won, prisoners = #prisoners, status = "", alert = false,
    }
    V.hud = h
    table.insert(lines, "LEONIDA PATROL  -  ON DUTY")
    if next_xp ~= nil then
        table.insert(lines, string.format("%s   %d / %d XP", rank, xp, next_xp))
    else
        table.insert(lines, string.format("%s   %d XP", rank, xp))
    end
    table.insert(lines, string.format("Arrests %d   Citations %d   Pursuits %d", arrests, citations, pursuits_won))
    if on_duty then
        local s = stop
        if s ~= nil then
            table.insert(lines, string.format("%s  (%.0f m)", s.kind.title, dist_between(me, s.vehicle)))
            table.insert(lines, C.STAGE_TEXT[s.stage] or s.stage)
            h.head = string.upper(s.kind.title)
            h.dist = V.fmt_dist(dist_between(me, s.vehicle))
            if s.foot then
                h.sub = s.record.name
                h.status = C.FOOT_STAGE_NEXT[s.stage] or s.stage
            else
                h.sub = "Tag " .. s.record.plate
                h.status = C.STAGE_NEXT[s.stage] or s.stage
            end
            h.alert = s.stage == "pursuit" or s.stage == "foot_chase"
            h.alert_text = if h.alert then "PURSUIT" else nil
            if s.stage == "stopped" then
                -- the game's TALK prompt is out of reach on tall cars (trucks): the stop key talks too
                h.prompt = { key = "stop", label = if s.foot then "Talk to the person" else "Talk to the driver" }
                h.prompt2 = V.command_prompt() or { key = "finish", label = "End stop" }
            else
                h.prompt = { key = "finish", label = "End stop" }
            end
        elseif V.scene ~= nil then
            table.insert(lines, "Traffic accident: talk to the drivers")
            V.scene_hud(h, me)
            local cp = V.command_prompt()
            if cp ~= nil then
                h.prompt2 = cp
            end
        elseif V.respond ~= nil then
            local r = V.respond
            local d = V.place_dist(me, r.place)
            table.insert(lines, string.format("%s: drive to %s (%s)", r.kind.title, r.place.name, V.fmt_dist(d)))
            h.head = string.upper(r.kind.title)
            h.sub, h.dist = r.place.name, V.fmt_dist(d)
            h.status = "Drive to the yellow marker"
            h.prompt = { key = "finish", label = "Cancel call" }
        elseif offer ~= nil then
            table.insert(lines, string.format("DISPATCH: %s  - %s to respond (%ds)", offer.title, ctl("accept"), math.ceil(offer_timer)))
            h.head = string.upper(offer.title)
            h.status = "Dispatch needs an answer"
            local op = V.offer_place
            if op ~= nil then
                h.sub, h.dist = op.name, V.fmt_dist(V.place_dist(me, op))
            end
            h.alert = true
            h.alert_text = string.format("CALL WAITING  %dS", math.ceil(offer_timer))
            h.prompt = { key = "accept", label = "Accept call" }
        else
            table.insert(lines, "Patrolling. " .. ctl("stop") .. " stops the car in front of you.")
            h.head = "ON PATROL"
            if V.cop_near ~= nil then
                h.status = "An officer is right here"
                h.prompt = { key = "stop", label = "Talk to the officer" }
            else
                h.status = "Pull over any car in front of you"
                h.prompt = { key = "stop", label = "Pull over" }
            end
        end
        if #prisoners > 0 then
            table.insert(lines, string.format("Prisoners in custody: %d", #prisoners))
        end
    end
    if #stations == 0 then
        table.insert(lines, "No station set: F4 > Extensions > Leonida Patrol: Places")
    end
    h.area = string.upper(V.voice_place_name())
    local pt = V.partner
    if pt ~= nil then
        h.partner = string.upper(pt.name) .. (if pt.waiting then "  ·  WAITING" else "")
    end
    hud_lines = lines
end

function V.run_test(me: string)
    local t = V.test
    V.test = nil
    if stop ~= nil or search ~= nil or V.respond ~= nil or V.scene ~= nil then
        hint("TEST", "Finish the current call first (" .. ctl("finish") .. ").", 4)
        return
    end
    offer = nil
    V.offer_place = nil
    local kind = V.kind_by_id(t.kind)
    log("test call: " .. t.label)
    V.force_armed = t.armed == true
    if t.mood == "far" then
        local place = V.pick_call_place(me, kind.places)
        if place == nil then
            hint("TEST", "No place 300 m - 1.5 km from here.", 4)
            return
        end
        V.begin_respond(me, kind, place)
        return
    end
    if kind.scene then
        if not V.begin_scene(me, kind, nil) then
            hint("TEST", "Fewer than two cars with drivers 8-95 m from you.", 4)
        end
        return
    end
    V.force_mood = t.mood
    if kind.on_foot then
        if not V.find_foot_suspect(me, kind) then
            V.force_mood = nil
            hint("TEST", "Nobody on foot 8-90 m from you.", 4)
        end
        return
    end
    if not start_search(me, "callout", kind) then
        V.force_mood = nil
        hint("TEST", "Dispatch cannot search right now.", 4)
        return
    end
    hint("TEST", t.label .. ": dispatch is looking for a driver near you.", 4)
end

-- ---------------------------------------------------------------------------
-- Work survives a script reload (2026-12-11: every mod update threw the running
-- stop away). The tick saves the stop, the prisoners, the partner and the call
-- being driven to into storage "work" every C.WORK_SAVE_S (writes made in
-- on_unload are lost in VISE 0.4.0). On a reload the old version keeps the
-- people (cleanup with reason "reload") and the new one takes them over on its
-- first tick when the session stamp says "same game".
-- Handles are 16 raw bytes; storage is JSON, so they are kept as hex.
-- ---------------------------------------------------------------------------
C.WORK_SAVE_S = 1
V.work_timer = 0
V.work_empty_saved = false

function V.hex(h: string): string
    return (h:gsub(".", function(c: string): string
        return string.format("%02x", string.byte(c))
    end))
end

function V.unhex(t: any): string?
    if type(t) ~= "string" or #t ~= 32 then
        return nil
    end
    local ok, h = pcall(function()
        return (t:gsub("%x%x", function(b: string): string
            return string.char(tonumber(b, 16) :: number)
        end))
    end)
    return if ok then h else nil
end

function V.kind_by_id(id: any): any
    for _, k in C.CALLOUTS do
        if k.id == id then
            return k
        end
    end
    return C.SELF_STOP
end

function V.save_work()
    local data: { [string]: any } = {}
    local s = stop
    if s ~= nil then
        data.stop = {
            kind = s.kind.id, stage = s.stage, veh = V.hex(s.vehicle), drv = V.hex(s.driver),
            record = s.record, doc = V.doc_extra and V.doc_extra[s.record], mood = s.mood,
            mood_done = s.mood_done, stall_tries = s.stall_tries, driver_out = s.driver_out, max_v = s.max_v,
            foot = s.foot, twist_done = s.twist_done,
        }
    end
    if #prisoners > 0 then
        local list = {}
        for _, p in prisoners do
            table.insert(list, { ped = V.hex(p.ped), stage = p.stage, name = p.name, seat_try = p.seat_try })
        end
        data.prisoners = list
    end
    local pt = V.partner
    if pt ~= nil then
        data.partner = { ped = V.hex(pt.ped), name = pt.name, stage = pt.stage, waiting = pt.waiting,
            at_wheel = pt.at_wheel }
    end
    local r = V.respond
    if r ~= nil then
        data.respond = { kind = r.kind.id, place = r.place, timer = r.timer }
    end
    if next(data) == nil then
        if not V.work_empty_saved then
            vise.storage.remove("work")
            V.work_empty_saved = true
        end
        return
    end
    V.work_empty_saved = false
    vise.storage.set("work", data)
end

function V.load_work(me: string)
    local data = vise.storage.get("work")
    vise.storage.remove("work")
    if type(data) ~= "table" then
        return
    end
    local told = {}
    local sd = data.stop
    if type(sd) == "table" then
        local veh, drv = V.unhex(sd.veh), V.unhex(sd.drv)
        if veh ~= nil and drv ~= nil and valid(veh) and valid(drv) and not is_dead(drv) then
            local kind = V.kind_by_id(sd.kind)
            begin_stop(kind, veh, drv, sd.stage or "locate")
            local st = stop :: Stop
            if type(sd.record) == "table" then
                st.record = sd.record
                if V.doc_extra ~= nil and type(sd.doc) == "table" then
                    V.doc_extra[st.record] = sd.doc
                end
            end
            st.mood = sd.mood or st.mood
            st.mood_done = sd.mood_done == true
            st.stall_tries = sd.stall_tries or 0
            st.driver_out = sd.driver_out == true
            st.max_v = sd.max_v or 0
            st.foot = sd.foot == true
            st.twist_done = sd.twist_done == true
            if st.driver_out then
                move_blip(st.blip, drv)
            end
            if st.stage == "pursuit" then
                st.ai_ok = V.flee(veh, drv, me)
            elseif st.stage == "halting" then
                hold_vehicle(veh)
                st.held = true
            elseif st.stage == "stopped" and not st.foot then
                lock_vehicle(veh)
            end
            table.insert(told, "the stop")
        else
            log("work: the stopped car or driver is gone")
        end
    end
    if type(data.prisoners) == "table" then
        for _, pd in data.prisoners do
            local ped = V.unhex(pd.ped)
            if ped ~= nil and valid(ped) and not is_dead(ped) then
                table.insert(prisoners, {
                    ped = ped, stage = pd.stage or "cuffed", blip = follow_blip(ped, C.COLOR_YELLOW), timer = 0,
                    seat_try = pd.seat_try or 1, name = pd.name or "Prisoner", task_timer = nil,
                })
            end
        end
        if #prisoners > 0 then
            table.insert(told, string.format("%d prisoner(s)", #prisoners))
        end
    end
    local pd = data.partner
    if type(pd) == "table" then
        local ped = V.unhex(pd.ped)
        if ped ~= nil and valid(ped) and not is_dead(ped) then
            V.partner = {
                ped = ped, name = pd.name or "Officer", stage = pd.stage or "follow", timer = 0, task_timer = 99,
                seat_try = 1, blip = follow_blip(ped, C.COLOR_WHITE), waiting = pd.waiting == true,
                at_wheel = pd.at_wheel,
            }
            table.insert(told, pd.name or "your partner")
        end
    end
    local rd = data.respond
    if type(rd) == "table" and type(rd.place) == "table" and stop == nil then
        local pl = rd.place
        local id = GameUI.blip({ coords = { x = pl.x, y = pl.y, z = pl.z }, style = C.BLIP_STYLE_WAYPOINT,
            color = C.BLIP_YELLOW })
        V.respond = { kind = V.kind_by_id(rd.kind), place = pl, blip = id, timer = rd.timer or 0 }
        V.set_route(pl.x, pl.y, pl.z)
        table.insert(told, "the call")
    end
    if #told > 0 then
        log("work resumed: " .. table.concat(told, ", "))
        hint("PATROL", "Mod updated: you kept " .. table.concat(told, ", ") .. ".", 5)
    end
end

-- ---------------------------------------------------------------------------
-- Main tick
-- ---------------------------------------------------------------------------

local started = false
local hud_accum = 0.0
local blip_check_accum = 0.0
local slow_accum = 0.0

C.UI_WAIT_S = 10 -- the game must be on screen this long before the UI kit loads its pictures
V.ui_ready = false
V.ui_go = nil :: number? -- set by the main tick, taken by the UI kit tick
V.ui_missed = 0
V.tick_body = function(dt: number)
    local step = if dt > 0 and dt < 0.5 then dt else (1 / 60)
    clock_s += step
    -- the HUD draws nothing on loading screens / fades (the overlay's fonts are
    -- not ready there and showed as blocks)
    V.hud_frames = 0
    V.screen_check = (V.screen_check or 0) - step
    if V.screen_check <= 0 then
        V.screen_check = 0.25
        local ok_fade, faded_in = call("CAMERA::IS_SCREEN_FADED_IN", "->b")
        V.screen_shown = not ok_fade or faded_in == true
    end
    -- seconds the game has been on screen without a break (see V.ui_ready)
    V.shown_s = if V.screen_shown then (V.shown_s or 0) + step else 0
    -- frame times differ every run, so they make a good random seed
    rng_state = (rng_state + math.floor(step * 1e6)) % 2147483646 + 1

    -- the shop's handler stopped while the shop was open: do not leave the player frozen and invisible
    V.shop_beat = (V.shop_beat or 0) + 1
    if V.shop_beat > 90 and V.show ~= nil then
        log("showroom: its handler stopped, closing")
        V.close_showroom(false, true)
    end

    if V.menu_build() then
        return -- a menu page was built: that is enough work for one tick
    end
    V.menu_tick(step)
    pcall(V.tp_sync, step)
    if V.radio_want ~= nil then
        local id = V.radio_want
        V.radio_want = nil
        pcall(V.radio_code, id)
    end
    if V.cheat_want ~= nil then
        local e = V.cheat_want
        V.cheat_want = nil
        local ok, err = pcall(function()
            if e[3] == "xp" then
                V.cheat_xp(if e[4] ~= nil then e[4] else -xp)
            else
                V.cheat_pay(if e[4] ~= nil then e[4] else -V.pay)
            end
        end)
        if not ok then
            log("cheat failed: " .. tostring(err))
        end
    end
    -- keys work even before natives are ready; they only queue work
    if key_duty() or pad_chord("DPAD_DOWN") then want_duty = true end
    -- a pending dispatch call is taken with a single D-pad Right press
    -- (only while one is waiting, so the game keeps D-pad Right otherwise)
    local plain_right = offer ~= nil and V.show == nil and not vise.input.pad_is_down("LB")
        and not vise.input.pad_is_down("RB") and vise.input.pad_just_pressed("DPAD_RIGHT")
    if key_accept() or pad_chord("DPAD_RIGHT") or plain_right then want_accept = true end
    -- pull over: D-pad Left alone while on duty. LB + D-pad Up still works.
    -- a menu the game closed by itself leaves talk_open set: that must not block the key for good
    local menu_really_open = V.talk_open and (GameUI.is_menu_open() or V.cop_menu_open)
    local plain_left = on_duty and V.show == nil and not menu_really_open and not vise.input.pad_is_down("LB")
        and not vise.input.pad_is_down("RB") and vise.input.pad_just_pressed("DPAD_LEFT")
    if key_stop() or pad_chord("DPAD_UP") or plain_left then want_stop = true end
    if key_end() or pad_chord("DPAD_LEFT") then want_end = true end
    if key_transport() or pad_chord_rb("DPAD_RIGHT") then want_transport = true end
    if V.key_backup() and on_duty then V.want_backup = true end
    -- command button: X on the pad (only while a gun is pointed at somebody), Alt+G on the keyboard
    if on_duty and V.show == nil and (key_command() or (V.threat ~= nil and not vise.input.pad_is_down("LB")
            and not vise.input.pad_is_down("RB") and vise.input.pad_just_pressed("X"))) then
        V.want_command = true
    end
    if key_lights() or pad_chord_rb("DPAD_UP") then V.want_lights = true end
    if key_siren() or pad_chord_rb("DPAD_DOWN") then V.want_siren = true end
    if V.panel ~= nil then -- a full panel is open (locker, store, shift report): its buttons are not ours
        want_accept, want_stop, want_end, want_transport = false, false, false, false
        V.want_backup, V.want_lights, V.want_siren, V.want_command = false, false, false, false
    elseif vise.input.pad_just_pressed("L3") then
        V.l3_taps += 1
        V.l3_timer = C.DOUBLE_TAP_S
    end
    if key_hud() then
        show_hud = not show_hud
        vise.storage.set("show_hud", show_hud)
    end

    if not vise.native.available() then
        return
    end

    if not V.first_native_logged then
        V.first_native_logged = true
        log("first tick: natives available, GameUI.update")
    end
    GameUI.update()

    local me = player_ped()
    if me == nil then
        return
    end
    V.update_teleport(me, step) -- works on and off duty (the menu click is handled here)
    V.update_group(me, step) -- the partner (or the F4 test officer) in the player's ped group

    if not V.player_logged then
        V.player_logged = true
        log("first tick: player found, ui kit waits for the loading screen to end")
    end
    -- The kit's first ticks make two big textures. During the loading screen the game sometimes refuses one and
    -- crashes (0x80000003, E_INVALIDARG in create_texture, 2026-12-11 and 2026-12-12), so they wait until it is over.
    if not V.ui_ready and V.shown_s >= C.UI_WAIT_S then
        V.ui_ready = true
        log(string.format("ui kit starts now (%.0f s after the first tick)", clock_s))
    end
    -- V.UI.tick itself runs in its own handler (see "UI kit tick" below): drawing has its own step budget
    if V.UI ~= nil and V.ui_ready then
        if V.ui_go ~= nil then -- not taken since the last tick
            V.ui_missed += 1
            if V.ui_missed > 30 then
                log("ui kit tick stopped, plain menus from now on")
                V.UI = nil
                V.stop_page = nil
                V.talk_open = false
            end
        else
            V.ui_missed = 0
        end
        V.ui_go = step
    end
    V.ui_busy = V.UI ~= nil and V.UI.busy()
    if V.UI ~= nil and not V.kit_hud_on then
        V.kit_hud_on = pcall(V.UI.hud, V.kit_hud)
    end
    V.update_screens(me, step)
    V.update_intro(me, step)
    -- Expanded: career ladder, sniper overwatch, service record (lib/leonida_patrol_units.luau, _record.luau)
    if V.update_units ~= nil then
        local ok_u, err_u = pcall(V.update_units, me, step)
        if not ok_u and not V.units_err then
            V.units_err = true
            log("units: " .. tostring(err_u))
        end
    end
    if on_duty and V.update_record ~= nil then
        pcall(V.update_record, me, step)
    end
    if V.update_k9 ~= nil then
        pcall(V.update_k9, me, step)
    end
    if V.update_disguise ~= nil then
        pcall(V.update_disguise, me, step)
    end
    if V.update_underworld ~= nil then
        local ok_w, err_w = pcall(V.update_underworld, me, step)
        if not ok_w and not V.uw_err then
            V.uw_err = true
            log("underworld: " .. tostring(err_w))
        end
    end
    if V.update_dirty ~= nil then
        local ok_d, err_d = pcall(V.update_dirty, me, step)
        if not ok_d and not V.dirty_err then
            V.dirty_err = true
            log("dirty: " .. tostring(err_d))
        end
    end
    if V.card_error ~= nil then
        log("document card failed: " .. V.card_error)
        V.card_error = nil
    end
    if V.card ~= nil and (stop == nil or stop.record ~= V.card.rec) then
        V.card = nil
    end
    if V.stop_page ~= nil and not V.ui_busy then
        V.stop_page = nil -- closed by the kit (B on the main page)
        V.talk_open = false
    end

    if V.menu_next ~= nil and not GameUI.is_menu_open() then
        local open_next = V.menu_next
        V.menu_next = nil
        open_next()
    end

    if not started then
        started = true
        log("first tick: sweep blips")
        V.sweep_blips(V.same_session())
        log("first tick: screen size")
        read_screen_size()
        log("first tick: station labels")
        set_station_labels()
        log("first tick: station blips")
        refresh_station_blips()
        log(string.format("loaded; %d station(s)", #stations))
        if V.same_session() then
            V.resume_duty = V.saved_on_duty
        else
            V.forget_uniform()
            vise.storage.set("on_duty_saved", false)
        end
        if not V.resume_duty then
            V.join_police(me, false) -- a reload that ended off duty left the police settings on
        end
        V.stamp_session()
        if V.resume_duty then
            V.resume_duty = false
            V.resuming = true
            set_duty(me, true)
            V.resuming = false
            log("back on duty after the script reload")
            V.load_work(me)
        else
            vise.storage.remove("work") -- a new game: the people of the last one are gone
        end
    end

    if V.want_screen_read then
        V.want_screen_read = false
        read_screen_size()
    end
    update_return()
    V.update_shop_place(me, step)
    V.update_places(me)
    V.stamp_timer += step
    if V.stamp_timer >= C.STAMP_EVERY_S then
        V.stamp_timer = 0
        V.stamp_session()
        if V.save_loaded then
            V.save_loaded = false
            V.dress = nil
            V.forget_uniform()
            if on_duty then
                V.uniform_tries = 0
                V.wear_uniform(me)
            end
        end
    end
    V.update_uniform(me, step)
    if V.post_morph_timer >= 0 then
        V.post_morph_timer -= step
        if V.post_morph_timer < 0 and on_duty then
            call("PLAYER::SET_POLICE_IGNORE_PLAYER", "h,b->", me, true)
            call("PLAYER::CLEAR_PLAYER_WANTED_LEVEL", "h->", me)
            issue_duty_kit(me)
        end
    end
    V.lights_timer -= step
    if V.lights_timer <= 0 then
        V.lights_timer = 0.5
        if on_duty then
            V.keep_lights(me)
        else
            V.lights_veh = nil
            V.drop_ghost("off duty")
        end
    end
    -- lights only: keep the siren muted (re-applied each second)
    if V.mute_veh ~= nil then
        V.mute_timer -= step
        if V.mute_timer <= 0 then
            V.mute_timer = 1.0
            if valid(V.mute_veh) then
                call("VEHICLE::SET_VEHICLE_HAS_MUTED_SIRENS", "h,b->", V.mute_veh, true)
            else
                V.mute_veh = nil
            end
        end
    end
    if V.siren_check_timer >= 0 then
        V.siren_check_timer -= step
        if V.siren_check_timer < 0 and V.siren_check_veh ~= nil and valid(V.siren_check_veh) then
            local ok_l, now_l = call("VEHICLE::IS_VEHICLE_SIREN_ON", "h->b", V.siren_check_veh)
            local ok_a, now_a = call("VEHICLE::IS_VEHICLE_SIREN_AUDIO_ON", "h->b", V.siren_check_veh)
            log(string.format("siren: later the car says lights=%s sound=%s (wanted lights=%s)",
                if ok_l then tostring(now_l) else "?", if ok_a then tostring(now_a) else "?", tostring(V.siren_want_lights)))
            -- the game's own button flips the bar too, sometimes late: switch again (at most twice)
            if ok_l and now_l ~= V.siren_want_lights and (V.siren_retry or 0) < 2 and vehicle_of(me) == V.siren_check_veh then
                V.siren_retry = (V.siren_retry or 0) + 1
                call("VEHICLE::SET_VEHICLE_HAS_MUTED_SIRENS", "h,b->", V.siren_check_veh, V.siren_want_lights and not V.siren_want_sound)
                call("VEHICLE::SET_VEHICLE_SIREN", "h,b->", V.siren_check_veh, V.siren_want_lights)
                V.siren_check_timer = 0.8
                log("siren: not as wanted, switched again")
            end
        end
    end
    V.update_emergency(me, step)
    if V.want_lights or V.want_siren then
        local lights, siren = V.want_lights, V.want_siren
        V.want_lights, V.want_siren = false, false
        if siren then
            V.press_stage(me)
        else
            toggle_emergency(me, lights, false)
        end
    end
    if V.l3_taps > 0 then
        V.l3_timer -= step
        -- wait out the window even after two presses: the game flips the
        -- lights on each press, and those flips must be done before we read
        if V.l3_timer <= 0 then
            local taps = V.l3_taps
            V.l3_taps = 0
            local car = vehicle_of(me)
            if car ~= nil and V.is_police_car(car) then
                toggle_emergency(me, false, false, taps)
            end
        end
    end
    -- adding / removing a station needs the same menu row twice within 5 s, so
    -- a stray press while navigating the menu with a pad changes nothing
    local kind = want_add_station
    if kind ~= nil then
        want_add_station = nil
        if confirm("add_" .. kind) then
            add_station(me, kind)
        else
            hint("PATROL", "Select \"Add " .. (if kind == "sheriff" then "sheriff's department" else "police station") .. " here\" again within 5 s to confirm.", 5)
        end
    end
    if want_remove_station then
        want_remove_station = false
        if confirm("remove") then
            remove_nearest_station(me)
        else
            hint("PATROL", "Select \"Remove nearest station\" again within 5 s to confirm.", 5)
        end
    end
    if V.want_restock or V.want_locker then
        V.want_restock, V.want_locker = false, false
        if not on_duty then
            hint("PATROL", "Go on duty first (" .. ctl("duty") .. ").", 4)
        elseif not near_station(me) then
            hint("PATROL", "The locker room is at your stations.", 4)
        else
            V.open_locker(me)
        end
    end
    if V.locker_pick ~= nil then
        local pick_i = V.locker_pick
        V.locker_pick = nil
        if on_duty then
            V.locker_buy(me, pick_i)
        end
    end
    if want_duty then
        want_duty = false
        toggle_duty(me)
    end

    if on_duty then
        if V.test ~= nil then
            V.run_test(me)
        end
        if want_callout_now then
            want_callout_now = false
            if stop == nil and offer == nil then
                next_callout = 0
            end
        end
        if want_accept then
            want_accept = false
            accept_offer(me)
        end
        if want_stop then
            want_stop = false
            local s = stop
            if s ~= nil and s.stage == "stopped" then
                -- the game's TALK prompt hangs over the driver and is out of reach in tall
                -- cars (trucks, 2026-12-11), so the stop key opens the talk menu as well
                -- a menu the game closed by itself leaves talk_open behind: heal it
                if V.talk_open and not GameUI.is_menu_open() and not V.cop_menu_open then
                    log("talk menu: flag was stuck, menu not open; reset")
                    V.talk_open = false
                end
                -- trucks: the driver sits high in the cab, so the car counts as well
                local d_drv = if valid(s.driver) then dist_between(me, s.driver) else 999
                local d_car = if valid(s.vehicle) then dist_between(me, s.vehicle) else 999
                log(string.format("stop key at stopped car: driver %.1f m, car %.1f m, talk_open %s",
                    d_drv, d_car, tostring(V.talk_open)))
                if V.talk_open then
                    -- already talking
                elseif math.min(d_drv, d_car) <= C.TALK_KEY_M then
                    open_talk_menu()
                else
                    hint("TRAFFIC STOP", "Walk up to the driver first.", 3)
                end
            elseif V.scene ~= nil and V.scene_near ~= nil and V.open_scene_talk() then
                -- on foot next to a driver of the accident scene: its talk menu opened
            elseif vehicle_of(me) == nil and V.cop_near ~= nil and valid(V.cop_near) then
                V.open_cop_menu(V.cop_near :: string) -- on foot next to an officer: talk
            else
                self_initiated_stop(me)
            end
        end
        if want_end and V.respond ~= nil then
            want_end = false
            V.cancel_respond("Call cancelled.")
            next_callout = rand_int(C.CALLOUT_MIN_S, C.CALLOUT_MAX_S)
        end
        if want_end then
            want_end = false
            if stop ~= nil then
                clear_stop(true)
                hint("DISPATCH", "Callout ended.", 4)
            elseif V.scene ~= nil then
                V.clear_scene(false, "You left the call.")
                next_callout = rand_int(C.CALLOUT_MIN_S, C.CALLOUT_MAX_S)
            end
        end
        if want_transport then
            want_transport = false
            call_transport()
        end

        -- the game puts the wanted level back sometimes; keep it clear on duty
        slow_accum += step
        if slow_accum > 2 then
            slow_accum = 0
            call("PLAYER::CLEAR_PLAYER_WANTED_LEVEL", "h->", me)
            V.join_police(me, true) -- again after a morph, respawn or reload
        end

        -- lethal force check: remember when the player last fired
        local ok_sh, shooting = call("PED::IS_PED_SHOOTING", "h->b", me)
        if ok_sh and shooting == true then
            V.last_shot = clock_s
        end
        if V.want_suspend then
            V.want_suspend = false
            V.suspended_until = clock_s + C.SUSPEND_S
            set_duty(me, false)
            end
        V.update_respond(me, step)
        V.update_locker(me, step)
        V.update_backup(me, step)
        V.update_scene(me, step)
        V.update_command(me, step)
        V.update_native(me, step)
        V.update_radar(me, step)
        V.update_events(me, step)
        V.shop_me, V.shop_dt = me, step -- done by the shop's own handler below
        V.update_chatter(step)
        V.shift_tick(step)
        V.work_timer -= step
        if V.work_timer <= 0 then
            V.work_timer = C.WORK_SAVE_S
            V.save_work()
        end
        update_search(me)
        update_dispatch(step)
        update_stop(me, step)
        update_prisoners(me, step)
        V.update_partner(me, step) -- also keeps nearby officers calm (V.calm_cops)
    else
        -- Off duty too (2026-12-12): the officers around the station reacted to the player getting into a police car
        -- (it looks like a carjack to the game) and attacked. Calm them the same way as on duty.
        V.calm_timer = (V.calm_timer or 0) - step
        if V.calm_timer <= 0 then
            V.calm_timer = 1.5
            V.calm_cops(me)
        end
        if want_accept or want_stop or want_end or want_transport or want_callout_now or V.test ~= nil then
            V.test = nil
            hint("PATROL", "You are off duty. Go on duty first (" .. ctl("duty") .. ").", 4)
        end
        want_accept, want_stop, want_end, want_transport, want_callout_now = false, false, false, false, false
    end

    V.update_voice(step)
    V.update_drive_on(step)

    hud_accum += step
    if hud_accum > 0.25 then
        hud_accum = 0
        update_station_prompts(me)
        update_hud(me)
    end
    blip_check_accum += step
    if blip_check_accum > 10 then
        blip_check_accum = 0
        check_station_blips()
    end
    -- every tick, so the icons stay pinned to the stations while the camera turns
    update_station_icons(me, step)
    update_targets(me, step)
    update_police_cars(me, step)
end

-- UI kit tick: its own handler, registered before the main one. VISE gives every handler 20000 steps per tick; sharing
-- them with the mod's work stopped everything when a long message was drawn (2026-12-12).
vise.on_tick(function(_dt: number)
    local step = V.ui_go
    if step == nil then
        return
    end
    V.ui_go = nil
    if V.UI == nil then
        return
    end
    local ok_ui, err_ui = pcall(V.UI.tick, step)
    if not ok_ui then
        log("ui kit tick failed, plain menus from now on: " .. tostring(err_ui))
        V.UI = nil
        V.stop_page = nil
        V.talk_open = false
    end
end)

-- Own cost per tick (os.clock, when the sandbox has it): one log line every 30 s,
-- "perf: ... ms" (roadmap 0.C: the log shows 36-44 Hz instead of 144 Hz, is it us?)
do
    local clk: (() -> number)? = nil
    if os ~= nil and (os :: any).clock ~= nil then
        clk = (os :: any).clock
    end
    local sum, worst, count, since = 0.0, 0.0, 0, 0.0
    vise.on_tick(function(dt: number)
        local t0 = if clk ~= nil then (clk :: any)() else 0
        V.tick_body(dt)
        if clk ~= nil then
            local ms = ((clk :: any)() - t0) * 1000
            sum += ms
            if ms > worst then
                worst = ms
            end
        end
        count += 1
        since += dt
        if since >= 30 then
            if clk ~= nil then
                log(string.format("perf: own tick %.2f ms average, %.1f ms worst, %d ticks in %.0f s (%.0f Hz)",
                    sum / math.max(count, 1), worst, count, since, count / since))
            else
                log(string.format("perf: no os.clock in this sandbox; %d ticks in %.0f s (%.0f Hz)", count, since, count / since))
            end
            sum, worst, count, since = 0.0, 0.0, 0, 0.0
        end
    end)
end
-- Patrol car shop: its own handler and step budget (a patrol car has ~150 parts to read and compare).
vise.on_tick(function(dt: number)
    V.shop_beat = 0
    V.shop_raw = dt -- the real frame time, for the hitch log
    local me = V.shop_me
    V.shop_me = nil
    if me ~= nil then
        V.update_showroom(me, V.shop_dt)
    end
    V.shop_settle(dt)
end)
-- ---------------------------------------------------------------------------
-- HUD (render thread: reads text only, never calls natives)
-- ---------------------------------------------------------------------------

vise.ui.on_hud(function()
    -- nothing on a loading screen: the tick stops there, or the screen is faded
    V.hud_frames = (V.hud_frames or 0) + 1
    if V.screen_shown == false or V.hud_frames > 20 then
        return
    end
    if V.ui_busy then
        return -- the stop page covers the screen; its card shows the results
    end
    V.draw_showroom()
    -- labels and the suspect marker come from the UI kit (V.draw_markers) when it runs
    local kit = V.kit_hud_on and not V.hud_failed and V.UI ~= nil
    for _, icon in icon_draws do
        local half = icon.size / 2
        vise.ui.draw_image(icon.image, icon.x - half, icon.y - icon.size, icon.size, icon.size, 1, 1, 1, 0.95)
        if not kit then
            local text_w = #icon.label * 7
            vise.ui.draw_rect(icon.x - text_w / 2 - 5, icon.y + 2, text_w + 10, 18, 0.03, 0.06, 0.16, 0.7, 4.0)
            vise.ui.draw_text(icon.x - text_w / 2, icon.y + 3, icon.label, 1, 1, 1, 1)
        end
    end

    local sd = V.suspect_draw
    if sd ~= nil and not kit then
        -- red diamond (two rotated-looking bars) with a label under it
        vise.ui.draw_rect(sd.x - 9, sd.y - 22, 18, 18, 0.9, 0.12, 0.12, 0.95, 4.0)
        vise.ui.draw_rect(sd.x - 4, sd.y - 17, 8, 8, 1, 1, 1, 0.95, 2.0)
        local w = #sd.label * 7
        vise.ui.draw_rect(sd.x - w / 2 - 5, sd.y + 2, w + 10, 18, 0.35, 0.03, 0.03, 0.8, 4.0)
        vise.ui.draw_text(sd.x - w / 2, sd.y + 3, sd.label, 1, 1, 1, 1)
    end

    if kit then
        return -- the kit draws the patrol HUD, the messages and the card
    end
    -- messages, stacked under the patrol box (or where it would be)
    local ty = 260 + (if show_hud and #hud_lines > 0 then 24 + #hud_lines * 20 else 0)
    for _, t in toasts do
        if t.expires > clock_s then
            local th = 34 + #t.lines * 18 + (if t.prompt ~= nil then 18 else 0)
            vise.ui.draw_rect(24, ty, 420, th, 0.03, 0.06, 0.16, 0.85, 6.0)
            vise.ui.draw_rect(24, ty, 4, th, 0.95, 0.75, 0.25, 1.0, 2.0)
            vise.ui.draw_text(38, ty + 7, t.title, 0.98, 0.8, 0.35, 1.0)
            for i, line in t.lines do
                vise.ui.draw_text(38, ty + 9 + i * 18, line, 0.92, 0.94, 1.0, 1.0)
            end
            local p = t.prompt
            local c = if p ~= nil then C.CONTROLS[p.key] else nil
            if p ~= nil and c ~= nil then
                vise.ui.draw_text(38, ty + 9 + (#t.lines + 1) * 18, (if V.pad then c[2] else c[1]) .. ": " .. p.label,
                    0.98, 0.8, 0.35, 1.0)
            end
            ty += th + 8
        end
    end

    if not show_hud or #hud_lines == 0 then
        return
    end
    local x, y = 24, 260
    local w = 380
    local h = 14 + #hud_lines * 20
    vise.ui.draw_rect(x, y, w, h, 0.03, 0.06, 0.16, 0.82, 6.0)
    vise.ui.draw_rect(x, y, 4, h, if on_duty then 0.2 else 0.5, if on_duty then 0.45 else 0.5, if on_duty then 1.0 else 0.5, 1.0, 2.0)
    for i, line in hud_lines do
        local r, g, b = 0.9, 0.93, 1.0
        if i == 1 then
            r, g, b = 0.45, 0.68, 1.0
        elseif string.sub(line, 1, 8) == "PURSUIT:" or string.sub(line, 1, 9) == "DISPATCH:" then
            r, g, b = 1.0, 0.45, 0.4
        end
        vise.ui.draw_text(x + 14, y + 7 + (i - 1) * 20, line, r, g, b, 1.0)
    end
end)

-- ---------------------------------------------------------------------------
-- Cleanup
-- ---------------------------------------------------------------------------

local function cleanup(reason: string?)
    if reason == "reload" then
        -- the new version takes the work over (V.load_work): keep the suspect, the
        -- prisoners and the partner as they are; only this version's marks go
        local s = stop
        if s ~= nil then
            remove_blip(s.blip)
            remove_prompt(s.prompt)
            if V.talk_open then
                GameUI.close_menu()
                V.talk_open = false
            end
            stop = nil
        end
        for _, p in prisoners do
            remove_blip(p.blip)
        end
        prisoners = {}
        if V.partner ~= nil then
            remove_blip((V.partner :: any).blip)
            V.partner = nil
        end
    else
        clear_stop(true)
        for _, p in prisoners do
            free_prisoner(p)
        end
        prisoners = {}
        V.release_partner(nil)
    end
    V.group_unload(reason)
    V.drop_ghost("unload")
    V.close_showroom(false, true)
    V.shop_settle(99)
    V.shop_place_unload()
    if V.car_mark ~= nil then
        GameUI.remove_blip(V.car_mark.blip)
        V.car_mark = nil
    end
    V.release_backup(nil, true)
    V.clear_scene(true, nil)
    V.drop_fuel_prompt()
    V.cancel_respond(nil)
    V.forget_cop_near()
    clear_station_markers()
    clear_station_labels()
    icon_draws = {}
    if V.return_ped ~= nil then
        V.story_ped, V.return_ped = V.return_ped, nil
    end
    become_story_character(true)
    local me = player_ped()
    -- on a script reload the new version goes straight back on duty: keep the
    -- police group and the ignore flag, or officers aim at the armed player in
    -- the gap between the two versions (seen 2026-12-11)
    if me ~= nil and on_duty and reason ~= "reload" then
        V.join_police(me, false)
        call("PLAYER::SET_POLICE_IGNORE_PLAYER", "h,b->", me, false)
        call("PLAYER::SET_MAX_WANTED_LEVEL", "i32->", saved_max_wanted)
    end
    on_duty = false
end

vise.on_unload(function(reason: string)
    if reason == "shutdown" then
        return -- natives are not available while the game closes
    end
    -- (storage writes here are lost in VISE 0.4.0; the tick keeps the state)
    cleanup(reason)
end)

vise.events.on("vise.mods.restore_all", function()
    want_end = true
end)
-- uniform: retry without cap
-- locker: patrol car row removed
-- probe
-- probe2
-- garage
-- lights: staged siren button
-- lights: slower flips
-- lights: L3 back to game semantics
-- calls added
-- reload: shorter driver-check text, fewer shade bands (kit piece budget)
-- reload: accident scene module
-- reload: radar and events
-- reload: radar look
-- reload: mph
-- reload: accident spacing
-- reload: radar v3
-- reload: partner rebuilt on the ped group
-- reload: menu module, car shop rework
-- build: 2026-12-12 introduction
-- build: 2026-12-13 siren default, car shop row
