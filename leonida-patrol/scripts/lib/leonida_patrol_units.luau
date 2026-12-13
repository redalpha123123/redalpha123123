-- Leonida Patrol: the career ladder through the units of the force (Expanded edition).
-- Part of leonida_patrol.luau; the main script calls the returned function once, after the other modules.
--
-- Six units, each a level of its own: Patrol, Traffic & Highway, Air Unit, Detective, SWAT, National Guard.
-- A unit opens with XP and reputation; once open you can transfer there (and back) in the F4 page
-- "Leonida Patrol: Career". The unit decides
--   * which dispatch calls come in (calls carry `unit = "swat"` etc. in lib/leonida_patrol_calls.luau;
--     calls without a unit are general patrol work and still come up, less often, in the other units),
--   * an XP bonus for its own calls, and a free duty kit when you go on duty (needs the native plugin),
--   * its jobs: the sniper overwatch of SWAT (below) and the air bonus of the Air Unit.
--
-- Sniper overwatch (SWAT): calls with record.sniper. Get between C.SNIPER_MIN_M and C.SNIPER_MAX_M away from the
-- suspect and hold. After C.SNIPER_HOLD_S seconds in position the team lead gives the green light. A shot on the green
-- light is a clean shot (no Internal Affairs). A shot before it is a breach of orders. The main script asks
-- V.sniper_review from V.use_of_force.
--
-- Everything here is text, storage and the call pool; the only natives are guarded and switch themselves off.

type Stop = any

return function(M: any)
    local C: any, V: any = M.C, M.V
    local log, hint, call, valid = M.log, M.hint, M.call, M.valid
    local dist_between, is_dead = M.dist_between, M.is_dead
    local get_xp, on_duty, get_stop = M.xp, M.on_duty, M.stop

    C.UNITS = {
        {
            id = "patrol", level = 1, name = "Patrol", title = "Patrol Officer", xp = 0, rep = 0,
            about = "Traffic stops, calls on foot, accidents. Where every career starts.",
            general = 1.0, bonus = 1.0, kit = {},
        },
        {
            id = "highway", level = 2, name = "Traffic & Highway", title = "Trooper", xp = 400, rep = 45,
            about = "Speeders, wrong-way drivers, DUI checkpoint runners, street racers and big crashes.",
            general = 0.5, bonus = 1.15, kit = { "pistol" },
            -- general calls this unit still likes
            likes = { traffic = 2, reckless = 2, racing = 2, dui = 2, hitrun = 2, accident = 2, pursuit = 2 },
        },
        {
            id = "air", level = 3, name = "Air Unit", title = "Air Observer", xp = 1000, rep = 50,
            about = "Pursuits across the map, fugitives hiding at night, getaway cars. A helicopter pays extra.",
            general = 0.3, bonus = 1.2, kit = { "pistol", "smg" },
            likes = { pursuit = 3, stolen = 1.5, fugitive = 1.5 },
        },
        {
            id = "detective", level = 4, name = "Detective", title = "Detective", xp = 2000, rep = 55,
            about = "Warrants, stakeouts, car-theft stings and follow-ups. Proof in court counts double.",
            general = 0.3, bonus = 1.25, kit = { "pistol" },
            likes = { fugitive = 2, dealing = 2, suspicious = 1.5 },
        },
        {
            id = "swat", level = 5, name = "SWAT", title = "SWAT Operator", xp = 3500, rep = 60,
            about = "Bank robberies, hostage takers, raids, armored truck heists and sniper overwatch.",
            general = 0.2, bonus = 1.35, kit = { "pistol", "smg", "shotgun" },
            likes = { shooter = 2, robbery = 2, weapon = 2 },
        },
        {
            id = "guard", level = 6, name = "National Guard", title = "Guardsman", xp = 6000, rep = 65,
            about = "Called up for the big ones: looting after a hurricane, riots, escaped prisoners, gang wars.",
            general = 0.2, bonus = 1.5, kit = { "pistol", "smg", "shotgun", "knife" },
            likes = { shooter = 1.5, robbery = 1.5 },
        },
    }
    C.UNIT_BY_ID = {}
    for i, u in C.UNITS do
        u.index = i
        C.UNIT_BY_ID[u.id] = u
    end

    C.SNIPER_MIN_M = 40
    C.SNIPER_MAX_M = 115 -- the main script only counts a death as our shot within C.SHOT_RANGE_M (120 m)
    C.SNIPER_HOLD_S = 12
    C.SNIPER_XP = 150
    C.AIR_PURSUIT_XP = 40

    local saved = vise.storage.get("unit")
    V.unit_id = if type(saved) == "string" and C.UNIT_BY_ID[saved] ~= nil then saved else "patrol"
    local seen = vise.storage.get("units_open")
    V.units_open = if type(seen) == "table" then seen else { patrol = true }
    V.unit_want = nil :: string?
    V.career_want = nil :: string?

    function V.unit(): any
        return C.UNIT_BY_ID[V.unit_id] or C.UNITS[1]
    end

    -- is the unit open for this XP and reputation
    function V.unit_unlocked(u: any): boolean
        return get_xp() >= u.xp and (V.rep or 50) >= u.rep
    end

    local function unit_of_kind(k: any): string?
        return if type(k.unit) == "string" then k.unit else nil
    end

    -- weight factor of a dispatch call in the current unit (0 = never)
    function V.unit_weight(k: any): number
        local u = V.unit()
        local own = unit_of_kind(k)
        if own ~= nil then
            return if own == u.id then 1.6 else 0
        end
        local like = if u.likes ~= nil then u.likes[k.id] else nil
        return u.general * (like or 1)
    end

    -- XP for this unit's own work is worth more; long shifts make you tired (C.TIRED_S)
    C.TIRED_S = 90 * 60
    function V.unit_xp_scale(amount: number): number
        if amount <= 0 then
            return amount
        end
        local f = V.unit().bonus
        if V.shift ~= nil and (V.shift.secs or 0) > C.TIRED_S then
            f *= 0.8
        end
        return math.floor(amount * f + 0.5)
    end

    function V.unit_callsign(): string
        local u = V.unit()
        local word = ({ patrol = "Adam", highway = "Lincoln", air = "Air", detective = "David", swat = "Sierra", guard = "Guard" })[u.id]
        return string.format("%s-%d", word or "Adam", (V.badge or 1000) % 100)
    end

    local function say(id: string)
        if V.say ~= nil then
            pcall(V.say, { id })
        end
    end

    local function stop_busy(): boolean
        return get_stop() ~= nil
    end

    local function transfer(id: string)
        local u = C.UNIT_BY_ID[id]
        if u == nil then
            return
        end
        if not V.unit_unlocked(u) then
            hint("CAREER", string.format("%s opens at %d XP and %d reputation. You have %d XP and %d reputation.",
                u.name, u.xp, u.rep, get_xp(), V.rep or 50), 7)
            return
        end
        if stop_busy() then
            hint("CAREER", "Finish the call you are on before you transfer.", 5)
            return
        end
        V.unit_id = id
        vise.storage.set("unit", id)
        log("career: transferred to " .. id)
        hint("TRANSFER", string.format("You are now %s, %s. Callsign %s.", u.title, u.name, V.unit_callsign()), 8)
        say("unit_" .. id)
        if V.record_note ~= nil then
            V.record_note("unit", id)
        end
        if on_duty() then
            V.give_unit_kit()
        end
    end

    -- free duty kit of the unit, one weapon after the other (the plugin does one at a time)
    function V.give_unit_kit()
        local me = M.player_ped()
        local kit = V.unit().kit
        if me == nil or #kit == 0 or V.native_give == nil then
            return
        end
        local function step(i: number)
            if i > #kit then
                if V.native_arm ~= nil then
                    pcall(V.native_arm, me, "pistol")
                end
                return
            end
            local ok, started = pcall(V.native_give, me, kit[i], { on_done = function() step(i + 1) end })
            if not ok or not started then
                step(i + 1)
            end
        end
        step(1)
        hint("ARMORY", V.unit().name .. " duty kit handed out.", 4)
    end

    -- new units opened by XP or reputation: tell the player once
    local check_t = 0.0
    local function check_unlocks()
        for _, u in C.UNITS do
            if not V.units_open[u.id] and V.unit_unlocked(u) then
                V.units_open[u.id] = true
                vise.storage.set("units_open", V.units_open)
                hint("CAREER", string.format("Level %d open: %s. Transfer in F4 > Leonida Patrol: Career.", u.level, u.name), 9)
                say("open_" .. u.id)
            end
        end
    end

    -- ---------------------------------------------------------------------
    -- Sniper overwatch
    -- ---------------------------------------------------------------------
    V.sniper = nil :: any -- { rec, hold, green, said_pos }

    local function update_sniper(me: string, dt: number)
        local s = get_stop()
        if s == nil or type(s.record) ~= "table" or s.record.sniper ~= true then
            V.sniper = nil
            return
        end
        local sn = V.sniper
        if sn == nil or sn.rec ~= s.record then
            sn = { rec = s.record, hold = 0.0, green = false, said_pos = false }
            V.sniper = sn
            hint("SWAT", string.format("Sniper overwatch. Take a position %d to %d m from the suspect and hold your fire.",
                C.SNIPER_MIN_M, C.SNIPER_MAX_M), 9)
            say("snp_brief")
        end
        if sn.green or not valid(s.driver) or is_dead(s.driver) then
            return
        end
        local d = dist_between(me, s.driver)
        if d >= C.SNIPER_MIN_M and d <= C.SNIPER_MAX_M then
            if not sn.said_pos then
                sn.said_pos = true
                hint("SWAT", "In position. Hold. Wait for the green light.", 5)
                say("snp_hold")
            end
            sn.hold += dt
            if sn.hold >= C.SNIPER_HOLD_S then
                sn.green = true
                hint("SWAT", "GREEN LIGHT. You are cleared to take the shot.", 8)
                say("snp_green")
            end
        else
            sn.hold = math.max(0, sn.hold - dt * 2)
        end
    end

    -- asked by V.use_of_force before anything else. True = handled here.
    function V.sniper_review(me: string, r: any): boolean
        if type(r) ~= "table" or r.sniper ~= true then
            return false
        end
        local sn = V.sniper
        if sn ~= nil and sn.rec == r and sn.green then
            log("sniper: clean shot on the green light")
            M.add_xp(C.SNIPER_XP, "clean shot on the green light")
            if V.change_rep ~= nil then
                V.change_rep(3, "sniper overwatch")
            end
            say("snp_clean")
            if V.record_note ~= nil then
                V.record_note("sniper", true)
            end
        else
            log("sniper: shot without a green light")
            M.add_xp(-150, "you fired without a green light")
            if V.change_rep ~= nil then
                V.change_rep(-6, "fired without orders")
            end
            hint("SWAT", "You fired before the green light. The team lead is writing you up.", 8)
            if V.record_note ~= nil then
                V.record_note("sniper", false)
            end
        end
        V.sniper = nil
        return true
    end

    -- ---------------------------------------------------------------------
    -- Air Unit: a pursuit won from an aircraft pays extra (experimental natives, off after the first error)
    -- ---------------------------------------------------------------------
    local air_broken = false
    function V.in_aircraft(me: string): boolean
        if air_broken then
            return false
        end
        local veh = if M.vehicle_of ~= nil then M.vehicle_of(me) else nil
        if veh == nil then
            return false
        end
        local ok_m, model = call("ENTITY::GET_ENTITY_MODEL", "h->u32", veh)
        if not ok_m or type(model) ~= "number" then
            air_broken = true
            log("air unit: model check off")
            return false
        end
        local ok_h, heli = call("VEHICLE::IS_THIS_MODEL_A_HELI", "u32->b", model)
        local ok_p, plane = call("VEHICLE::IS_THIS_MODEL_A_PLANE", "u32->b", model)
        if not ok_h and not ok_p then
            air_broken = true
            log("air unit: aircraft check off")
            return false
        end
        return heli == true or plane == true
    end

    function V.unit_event(event: string, a: any)
        if event == "pursuit" and V.unit_id == "air" then
            local me = M.player_ped()
            if me ~= nil and V.in_aircraft(me) then
                M.add_xp(C.AIR_PURSUIT_XP, "pursuit tracked from the air")
            end
        elseif event == "duty" and a == true then
            V.give_unit_kit()
            hint("ON DUTY", string.format("%s, %s. Callsign %s.", V.unit().title, V.unit().name, V.unit_callsign()), 6)
        end
    end

    -- ---------------------------------------------------------------------
    -- F4 page "Leonida Patrol: Career"
    -- ---------------------------------------------------------------------
    V.menu_extra = V.menu_extra or {}
    table.insert(V.menu_extra, function(bridge: any)
        local page = bridge:add_menu("leonida_patrol_career", "Leonida Patrol: Career", "Units, service record, goals.")
        page:add_action("career_record", "Service record", "Badge, rank, unit, medals and lifetime numbers.", function()
            V.career_want = "record"
        end)
        page:add_action("career_goals", "Shift goals", "Three goals for this shift. Bonus XP for each.", function()
            V.career_want = "goals"
        end)
        page:add_action("career_crime", "Crime in the neighborhoods", "Where crime is high. Arrests there pay extra.", function()
            V.career_want = "crime"
        end)
        for _, u in C.UNITS do
            local id = u.id
            page:add_action("unit_" .. id, string.format("Level %d: transfer to %s", u.level, u.name),
                string.format("%s Opens at %d XP, reputation %d.", u.about, u.xp, u.rep), function()
                    V.unit_want = id
                end)
        end
    end)

    -- every tick from the main script (guarded by pcall there)
    function V.update_units(me: string, dt: number)
        if V.unit_want ~= nil then
            local id = V.unit_want
            V.unit_want = nil
            transfer(id)
        end
        if V.career_want ~= nil then
            local what = V.career_want
            V.career_want = nil
            if V.show_career ~= nil then
                V.show_career(what)
            end
        end
        check_t += dt
        if check_t >= 3 then
            check_t = 0
            check_unlocks()
        end
        if on_duty() then
            update_sniper(me, dt)
        end
    end
end
