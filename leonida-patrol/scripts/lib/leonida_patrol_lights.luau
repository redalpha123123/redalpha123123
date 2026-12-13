-- Leonida Patrol: emergency lights and siren, light bar kept on while the player is out.
-- Part of leonida_patrol.luau (moved out to stay under the script size
-- limit). The main script calls the returned function once, at the place
-- the code used to stand, with the helpers it needs.

return function(M: any)
    local C: any, V: any = M.C, M.V
    local log = M.log
    local call = M.call
    local valid = M.valid
    local dist_between = M.dist_between
    local vehicle_of = M.vehicle_of
    local is_dead = M.is_dead
    local hint = M.hint
    local pos = M.pos

    -- ---------------------------------------------------------------------------
    -- Emergency lights and siren (separately)
    -- ---------------------------------------------------------------------------

    -- The game ties the siren sound to the light bar: SET_VEHICLE_SIREN turns both
    -- on, SET_VEHICLE_HAS_MUTED_SIRENS silences the sound and keeps the lights.
    -- Signatures as vise-menu 0.3.2 calls them (natives.hpp: Vehicle, bool).
    V.siren_sound = false -- the player's choice, kept across cars
    V.siren_check_timer = -1.0 -- one more read-back a second later
    V.siren_check_veh = nil
    V.mute_veh = nil -- car whose siren is kept muted (lights only)
    V.mute_timer = 0.0
    -- the game turns the light bar off when the player gets out; keep it on
    -- (siren muted while nobody is inside, the player's choice back on return)
    V.lights_veh = nil -- car whose lights the player switched on
    V.lights_left = false -- player is out of that car
    V.lights_tries = 0
    V.lights_timer = 0.0
    V.lights_out_s = 0.0 -- seconds since the player got out
    C.LIGHTS_KEEP_M = 250

    -- The game darkens the light bar when the driver gets out, and while nobody sits
    -- at the wheel it ignores every switch (2026-12-11: SET_VEHICLE_SIREN "off ->
    -- car says true"; SET_SIREN_WITH_NO_DRIVER and SET_SIREN_BYPASS_MP_DRIVER_CHECK
    -- ran without error and changed nothing, so they are gone). With the patrol
    -- partner in the car, the partner slides behind the wheel and the bar is
    -- restarted with a driver present (off, then on at the next check:
    -- SET_VEHICLE_SIREN is a toggle). Back to the passenger side when the player
    -- comes within C.WHEEL_BACK_M; getting in restarts the bar once more.
    C.WHEEL_BACK_M = 3.5
    V.lights_restart_veh = nil :: string? -- second half of a restart due
    V.wheel_pending = false -- partner just took the wheel: restart at the next check

    function V.partner_in(veh: string): any
        local p: any = V.partner
        if p ~= nil and valid(p.ped) and not is_dead(p.ped) and vehicle_of(p.ped) == veh then
            return p
        end
        return nil
    end

    -- the game stops the engine when the player gets out, and with the engine off the
    -- bar stays dark although IS_VEHICLE_SIREN_ON says true (seen 2026-12-11)
    -- SET_VEHICLE_ENGINE_ON "h,b,b,b->" and SET_VEHICLE_KEEP_ENGINE_ON_WHEN_ABANDONED
    -- "h,b->" (both verified): the lit car keeps its engine when the player gets out.
    V.engine_kept = nil :: string?
    function V.engine_on(veh: string)
        call("VEHICLE::SET_VEHICLE_ENGINE_ON", "h,b,b,b->", veh, true, true, false)
        log("lights: engine on")
    end

    -- a car from the shop was never started: engine on before its lights (GET_IS_VEHICLE_ENGINE_RUNNING "h->b")
    function V.engine_start(veh: string)
        local ok, runs = call("VEHICLE::GET_IS_VEHICLE_ENGINE_RUNNING", "h->b", veh)
        log("lights: engine runs: " .. (if ok then tostring(runs) else "?"))
        if not ok or runs ~= true then
            V.engine_on(veh)
        end
        V.shop_light_log(veh)
    end

    function V.restart_lights(veh: string, why: string)
        call("VEHICLE::SET_VEHICLE_SIREN", "h,b->", veh, false) -- toggle: off
        local _, now = call("VEHICLE::IS_VEHICLE_SIREN_ON", "h->b", veh)
        V.lights_restart_veh = veh
        log("lights: restart (" .. why .. "), off -> car says " .. tostring(now))
    end

    -- the partner leaves the wheel for a free passenger seat
    function V.partner_off_wheel(p: any, veh: string)
        for _, seat in { 0, 1, 2 } do
            local ok, free = call(C.SEAT_FREE_NATIVE, "h,i32->b", veh, seat)
            if ok and free == true then
                call("PED::SET_PED_INTO_VEHICLE", "h,h,i32->", p.ped, veh, seat)
                p.at_wheel = false
                log("lights: partner back to seat " .. seat)
                return
            end
        end
    end

    -- Alone in the car (no partner): a hidden officer takes the wheel. VISE::_CREATE_PED
    -- ("u64,v3,f32->i32", VISE 0.4.0 cookbook §10) spawns him behind the car; he is found
    -- in the nearby list by model and distance, made a mission entity, invisible and
    -- invincible, seated at -1, and deleted (ENTITY::DELETE_ENTITY) when the player
    -- comes back within C.WHEEL_BACK_M, goes off duty, or the script unloads.
    C.GHOST_MODEL = "0x48FA43A3052A9F80" -- vise-validate: model-hash; s_m_x_kl_policedispatch_00 (Key Lento officer)
    C.GHOST_SPAWN_M = 6 -- player at least this far from the car
    C.GHOST_WAIT_S = 6 -- give up looking for the spawned ped after this
    C.GHOST_TRIES = 3 -- spawns per exit from the car
    V.ghost = nil :: any -- { ped, veh } or { asked, veh, x, y, z, waited }
    V.ghost_tries = 0
    V.ghost_broken = false

    function V.drop_ghost(why: string)
        local g = V.ghost
        if g == nil then
            return
        end
        V.ghost = nil
        if g.ped ~= nil and valid(g.ped) then
            V.keep_driver(g.ped, false)
            local ok, err = V.delete_entity(g.ped)
            log("lights: hidden driver removed (" .. why .. ")" .. (if ok then "" else ": " .. tostring(err)))
        end
    end

    local function ghost_seat(g: any, ped: string)
        g.ped = ped
        call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", ped, true, true)
        call("ENTITY::SET_ENTITY_VISIBLE", "h,b->", ped, false)
        call("ENTITY::SET_ENTITY_INVINCIBLE", "h,b->", ped, true)
        V.keep_driver(ped, true)
        local ok, free = call(C.SEAT_FREE_NATIVE, "h,i32->b", g.veh, -1)
        if ok and free == true then
            call("PED::SET_PED_INTO_VEHICLE", "h,h,i32->", ped, g.veh, -1)
            V.wheel_pending = true -- restart at the next check, the seat change shows a frame later
            log("lights: hidden driver at the wheel to keep the bar on")
        else
            V.drop_ghost("driver seat taken")
        end
    end

    -- every 0.5 s while the player is out of the lit car, alone
    local function update_ghost(me: string, veh: string, d: number)
        local g = V.ghost
        if g ~= nil and g.veh ~= veh then
            V.drop_ghost("other car")
            g = nil
        end
        if g == nil then
            if V.show ~= nil or V.ghost_broken or V.ghost_tries >= C.GHOST_TRIES or V.lights_out_s < 1.0 or d < C.GHOST_SPAWN_M then
                return
            end
            local x, y, z = pos(veh)
            local okf, fx, fy = call("ENTITY::GET_ENTITY_FORWARD_VECTOR", "h->v3", veh)
            if x == nil or not okf or type(fx) ~= "number" or type(fy) ~= "number" then
                return
            end
            local sx, sy = (x :: number) - fx * 3.5, (y :: number) - fy * 3.5
            local ok, taken = pcall(vise.native.call, "VISE::_CREATE_PED", "u64,v3,f32->i32",
                C.GHOST_MODEL, sx, sy, z, 0.0)
            if not ok then
                V.ghost_broken = true
                log("lights: hidden driver off for this session: " .. tostring(taken))
                return
            end
            if taken == 1 then
                V.ghost_tries += 1
                V.ghost = { veh = veh, x = sx, y = sy, z = z, waited = 0 }
                log("lights: hidden driver asked for")
            end
            return
        end
        if g.ped ~= nil then
            if not valid(g.ped) or is_dead(g.ped) then
                V.ghost = nil
            elseif d <= C.WHEEL_BACK_M then
                V.drop_ghost("player back at the car") -- make room: the player is about to get in
            elseif V.wheel_pending then
                V.wheel_pending = false
                V.engine_on(veh)
                V.restart_lights(veh, "hidden driver")
            end
            return
        end
        -- spawned: find him in the nearby list
        g.waited += 0.5
        for _, h in V.nearby_peds(me) do
            local ok_m, model = call("ENTITY::GET_ENTITY_MODEL", "h->u64", h)
            if ok_m and type(model) == "string" and model:upper() == C.GHOST_MODEL:upper() and vehicle_of(h) == nil then
                local px, py = pos(h)
                if px ~= nil and ((px :: number) - g.x) ^ 2 + ((py :: number) - g.y) ^ 2 < 16 then
                    ghost_seat(g, h)
                    return
                end
            end
        end
        if g.waited >= C.GHOST_WAIT_S then
            V.ghost = nil
            log("lights: hidden driver not found after " .. C.GHOST_WAIT_S .. " s")
        end
    end

    -- every 0.5 s while on duty
    function V.keep_lights(me: string)
        local veh = V.lights_veh
        if veh == nil then
            V.drop_ghost("lights off")
            return
        end
        if not valid(veh) or dist_between(me, veh) > C.LIGHTS_KEEP_M then
            V.lights_veh = nil
            V.drop_ghost("car left behind")
            return
        end
        if V.lights_restart_veh == veh then
            V.lights_restart_veh = nil
            local ok, on = call("VEHICLE::IS_VEHICLE_SIREN_ON", "h->b", veh)
            if ok and on ~= true then
                call("VEHICLE::SET_VEHICLE_SIREN", "h,b->", veh, true) -- toggle: on
            end
            local _, now = call("VEHICLE::IS_VEHICLE_SIREN_ON", "h->b", veh)
            log("lights: restart, on -> car says " .. tostring(now))
            return
        end
        if vehicle_of(me) == veh then
            V.drop_ghost("player in the car")
            if V.engine_kept ~= veh then
                V.engine_kept = veh
                call("VEHICLE::SET_VEHICLE_KEEP_ENGINE_ON_WHEN_ABANDONED", "h,b->", veh, true)
                log("lights: engine kept on when the player gets out")
            end
            if V.lights_left then
                V.lights_left = false
                V.ghost_tries = 0
                local ok, on = call("VEHICLE::IS_VEHICLE_SIREN_ON", "h->b", veh)
                if ok and on == true then
                    call("VEHICLE::SET_VEHICLE_HAS_MUTED_SIRENS", "h,b->", veh, not V.siren_sound)
                    V.mute_veh = if V.siren_sound then nil else veh
                    V.restart_lights(veh, "back in") -- the bar went dark when the driver left
                else
                    V.lights_veh = nil -- the player switched them off on the way in
                end
            end
            return
        end
        if not V.lights_left then
            V.lights_left, V.lights_out_s = true, 0.0
            log("lights: player out of the lit car")
        end
        V.lights_out_s += 0.5
        call("VEHICLE::SET_VEHICLE_HAS_MUTED_SIRENS", "h,b->", veh, true)
        local p = V.partner_in(veh)
        local d = dist_between(me, veh)
        if p == nil then
            update_ghost(me, veh, d)
            return
        end
        V.drop_ghost("partner in the car")
        if p.at_wheel then
            if V.wheel_pending then
                V.wheel_pending = false
                V.engine_on(veh)
                V.restart_lights(veh, "partner at the wheel")
            elseif d <= C.WHEEL_BACK_M then
                V.partner_off_wheel(p, veh) -- make room: the player is about to get in
            end
            return
        end
        if V.show == nil and V.lights_out_s >= 1.0 and d > C.WHEEL_BACK_M + 1 then
            local ok, free = call(C.SEAT_FREE_NATIVE, "h,i32->b", veh, -1)
            if ok and free == true then
                call("PED::SET_PED_INTO_VEHICLE", "h,h,i32->", p.ped, veh, -1)
                p.at_wheel = true
                V.wheel_pending = true -- the seat change shows a frame later
                log("lights: partner takes the wheel to keep the bar on")
            end
        end
    end

    -- L3 in a car: once = lights + siren (or all off), twice = siren sound off / on. The siren
    -- key (V.press_stage) cycles lights + siren -> lights only -> off. On foot L3 stays the game's.
    C.DOUBLE_TAP_S = 0.35
    V.l3_taps = 0
    V.l3_timer = 0.0

    -- `taps` (L3) sets a state; else lights_key / siren_key toggle
    local function toggle_emergency(me: string, lights_key: boolean, siren_key: boolean, taps: number?)
        local veh = vehicle_of(me)
        if veh == nil then
            hint("PATROL", "Get in a police car first.", 3)
            return
        end
        local ok, on = call("VEHICLE::IS_VEHICLE_SIREN_ON", "h->b", veh)
        local lights_on = ok and on == true
        -- L3 in a police car is the game's own light bar button: each press has
        -- already flipped the lights by now. Undo that in our view of "before".
        if taps ~= nil and taps % 2 == 1 then
            lights_on = not lights_on
        end
        local now_on = ok and on == true -- what the car shows right now
        -- L3 is the game's own light-bar button, so it cannot be staged: after the
        -- game flipped the bar off, a script switch-on does not take (seen 2026-12-11).
        -- Expanded edition: one tap works like the game itself, lights AND siren
        -- (or all off when on). Two quick taps switch the siren sound off or on
        -- with the lights kept (silent run). Traffic only yields to a sounding siren.
        if taps == 1 then
            if lights_on then
                lights_on, V.siren_sound = false, false
            else
                lights_on, V.siren_sound = true, true
            end
        elseif taps ~= nil and taps >= 2 then
            if lights_on then
                V.siren_sound = not V.siren_sound
            else
                lights_on, V.siren_sound = true, false
            end
        end
        if lights_key then
            lights_on = not lights_on
            V.siren_sound = lights_on -- on = lights and siren, like the game
        end
        -- vise-menu's toggle (only SET_VEHICLE_SIREN, unmuted) works in game; muting
        -- first left the car dark. So: unmute, switch, and mute only afterwards.
        local function says(): string
            local ok_l, now_l = call("VEHICLE::IS_VEHICLE_SIREN_ON", "h->b", veh)
            local ok_a, now_a = call("VEHICLE::IS_VEHICLE_SIREN_AUDIO_ON", "h->b", veh)
            return string.format("lights=%s sound=%s", if ok_l then tostring(now_l) else "?", if ok_a then tostring(now_a) else "?")
        end
        if lights_on then
            V.engine_start(veh)
        end
        -- mute first when only the lights are wanted (and again after the switch)
        call("VEHICLE::SET_VEHICLE_HAS_MUTED_SIRENS", "h,b->", veh, lights_on and not V.siren_sound)
        -- In game 2026-12-11 SET_VEHICLE_SIREN turned out to be a TOGGLE: every call
        -- flips the light bar whatever bool it gets (once per frame; a second call in
        -- the same frame does nothing). IS_VEHICLE_SIREN_ON matches the screen. So
        -- call it only when the car is not already in the wanted state.
        local after_switch = "unchanged"
        if now_on ~= lights_on then
            call("VEHICLE::SET_VEHICLE_SIREN", "h,b->", veh, lights_on)
            after_switch = says()
        end
        local after_mute = "-"
        if lights_on and not V.siren_sound then
            call("VEHICLE::SET_VEHICLE_HAS_MUTED_SIRENS", "h,b->", veh, true)
            after_mute = says()
        end
        log(string.format("siren: asked lights=%s sound=%s; after switch %s; after mute %s",
            tostring(lights_on), tostring(V.siren_sound), after_switch, after_mute))
        V.siren_check_timer = 0.8
        V.siren_want_lights, V.siren_want_sound, V.siren_retry = lights_on, V.siren_sound, 0
        V.siren_check_veh = veh
        V.mute_veh = if lights_on and not V.siren_sound then veh else nil
        V.mute_timer = 1.0
        V.lights_veh = if lights_on then veh else nil
        V.lights_left, V.lights_tries = false, 0
        if lights_on then
            V.learn_car(veh) -- a car with a light bar is a police car
        end
        local text = if not lights_on then "Lights off." elseif V.siren_sound then "Lights and siren on." else "Lights on, siren off."
        hint("PATROL", text, 2)
    end
    M.toggle_emergency = toggle_emergency

    -- ---------------------------------------------------------------------------
    -- One button, three stages: off -> lights + siren -> lights only -> off.
    -- Reading the car right after L3 is unreliable (the game flips the bar by itself,
    -- sometimes late, and IS_VEHICLE_SIREN_ON lags a frame or more). So the stage is
    -- ours: a press only moves V.em_stage; V.update_emergency then steers the car to
    -- it, one flip at a time with a pause, and keeps checking for 1.5 s after the
    -- last press so a late flip of the game is corrected too.
    -- ---------------------------------------------------------------------------
    V.em_stage = 0
    V.em_target = nil :: number?
    V.em_veh = nil :: string?
    V.em_t = 0.0 -- own clock (seconds)
    V.em_last_press = -10.0
    V.em_last_flip = -10.0
    V.em_flips = 0
    V.em_idle = 0.0

    local function derive_stage(veh: string): number?
        local ok, on = call("VEHICLE::IS_VEHICLE_SIREN_ON", "h->b", veh)
        if not ok then
            return nil
        end
        if on ~= true then
            return 0
        end
        local ok_a, snd = call("VEHICLE::IS_VEHICLE_SIREN_AUDIO_ON", "h->b", veh)
        if ok_a and snd == true then
            return 2
        end
        return 1
    end

    function V.press_stage(me: string)
        local veh = vehicle_of(me)
        if veh == nil then
            hint("PATROL", "Get in a police car first.", 3)
            return
        end
        if V.em_veh ~= veh then
            V.em_veh = veh
            V.em_stage = derive_stage(veh) or 0
        end
        -- off -> lights + siren -> lights only -> off (the siren comes first)
        V.em_stage = if V.em_stage == 0 then 2 elseif V.em_stage == 2 then 1 else 0
        if V.em_stage > 0 then
            V.engine_start(veh)
        end
        V.em_target = V.em_stage
        V.em_last_press = V.em_t
        V.em_flips = 0
        local text = if V.em_stage == 0 then "Lights off." elseif V.em_stage == 1 then "Lights on, siren off." else "Lights and siren on."
        hint("PATROL", text, 2)
        log("emergency: stage " .. V.em_stage)
    end

    -- every tick, with the player ped
    function V.update_emergency(me: string, dt: number)
        V.em_t += dt
        local veh = vehicle_of(me)
        if veh == nil or V.l3_taps > 0 then
            return
        end
        if V.em_veh ~= veh then
            V.em_veh, V.em_target = veh, nil
            V.em_stage = derive_stage(veh) or 0
            return
        end
        local since = V.em_t - V.em_last_press
        if since < 0.5 then
            return -- let the game's own flip land first
        end
        local target = V.em_target
        if target == nil then
            -- nothing pending: follow what the car shows (other keys, the game's own button)
            V.em_idle += dt
            if V.em_idle >= 0.5 then
                V.em_idle = 0
                local d = derive_stage(veh)
                if d ~= nil then
                    V.em_stage = d
                end
            end
            return
        end
        V.em_idle = 0
        local want_lights, want_sound = target >= 1, target == 2
        local ok, on = call("VEHICLE::IS_VEHICLE_SIREN_ON", "h->b", veh)
        if not ok then
            return
        end
        if (on == true) ~= want_lights then
            if V.em_t - V.em_last_flip >= 1.1 and V.em_flips < 4 then
                V.em_last_flip = V.em_t
                V.em_flips += 1
                -- unmute first (muting first left the car dark), then the toggle
                call("VEHICLE::SET_VEHICLE_HAS_MUTED_SIRENS", "h,b->", veh, false)
                call("VEHICLE::SET_VEHICLE_SIREN", "h,b->", veh, want_lights)
                log(string.format("emergency: flip %d towards stage %d (car says lights=%s)", V.em_flips, target, tostring(on)))
            end
        else
            -- lights are right: set the sound, then keep it (muted bar = lights only)
            call("VEHICLE::SET_VEHICLE_HAS_MUTED_SIRENS", "h,b->", veh, want_lights and not want_sound)
            V.siren_sound = want_sound
            V.mute_veh = if want_lights and not want_sound then veh else nil
            V.mute_timer = 1.0
            V.lights_veh = if want_lights then veh else nil
            V.lights_left, V.lights_tries = false, 0
            if want_lights then
                V.learn_car(veh)
            end
            if since >= 1.5 then
                log("emergency: car is at stage " .. target)
                V.em_target = nil
            end
        end
        if V.em_flips >= 4 and since >= 1.5 then
            log("emergency: could not reach stage " .. target .. ", giving up")
            V.em_target = nil
        end
    end
end
