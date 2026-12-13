-- Leonida Patrol: patrol radar (its numbers are drawn by V.draw_unit in the HUD module) and random events (user wish 2026-12-11, untested).
-- Radar: on duty in a car it shows the patrol car's speed, the speed of the car right ahead
-- (same lane, up to 70 m) and its tag. No tag native is verified, so each car gets a made-up tag
-- that stays the same for that car (V.plate_of) and is the one the stop's record uses later.
-- Random events: every 50-120 s, while nothing else is going on, a traffic car near you starts
-- driving badly (red light runner, speeder, weaving driver): wander task with the aggressive style
-- (V.ai group "event", an error switches it off). A yellow marker follows it. Pull it over and the
-- stop is justified (+XP, the matching offence on the ticket).
-- Speeds are shown in mph. The speed limit is unknown, so a car over
-- C.RADAR_FAST_KMH is shown red.

return function(M: any)
    local C: any, V: any = M.C, M.V
    local log, hint, call, valid, is_dead = M.log, M.hint, M.call, M.valid, M.is_dead
    local pos, speed, rand_int, pick = M.pos, M.speed, M.rand_int, M.pick
    local driver_of, vehicle_of, dist_between = M.driver_of, M.vehicle_of, M.dist_between
    local follow_blip, move_blip, remove_blip = M.follow_blip, M.move_blip, M.remove_blip

    C.RADAR_RANGE_M = 70
    C.RADAR_LANE_M = 2.8
    C.RADAR_FAST_KMH = 60 -- mph
    C.EVENT_MIN_S = 50
    C.EVENT_MAX_S = 120
    C.EVENT_LIFE_S = 100
    C.EVENT_GONE_M = 180

    V.radar = { own = 0.0, tgt = nil :: any, t = 0.0, show = false, blink = 0.0, fast = 0.0, fast_t = 0.0, fast_h = nil :: any }
    V.plates = {} :: { [string]: string }
    V.plate_count = 0

    -- one stable tag per car handle
    function V.plate_of(veh: string): string
        local p = V.plates[veh]
        if p == nil then
            if V.plate_count > 300 then
                V.plates, V.plate_count = {}, 0
            end
            p = V.make_plate()
            V.plates[veh] = p
            V.plate_count += 1
        end
        return p
    end

    local function kmh(h: string): number
        return speed(h) * 2.23694 -- mph
    end

    function V.update_radar(me: string, dt: number)
        local R = V.radar
        local mine = if M.on_duty() then vehicle_of(me) else nil
        if mine == nil then
            R.show, R.tgt = false, nil
            return
        end
        R.show = true
        R.blink = (R.blink + dt) % 1.0
        R.own = kmh(mine)
        local tg = R.tgt
        if tg ~= nil then
            if not valid(tg.h) then
                R.tgt = nil
            else
                tg.kmh = kmh(tg.h)
                if R.fast_h ~= tg.h then
                    R.fast_h, R.fast = tg.h, 0.0
                end
                if tg.kmh > R.fast then
                    R.fast = tg.kmh
                end
                R.fast_t = 8.0
            end
        elseif R.fast_t > 0 then
            R.fast_t -= dt
            if R.fast_t <= 0 then
                R.fast, R.fast_h = 0.0, nil
            end
        end
        R.t -= dt
        if R.t > 0 then
            return
        end
        R.t = 0.25
        local mx, my = pos(mine)
        local ok, fx, fy = call("ENTITY::GET_ENTITY_FORWARD_VECTOR", "h->v3", mine)
        if mx == nil or not ok or type(fx) ~= "number" or type(fy) ~= "number" then
            R.tgt = nil
            return
        end
        local best: any = nil
        for _, h in M.nearby_vehicles(me) do
            if h ~= mine and valid(h) then
                local x, y = pos(h)
                if x ~= nil then
                    local dx, dy = (x :: number) - (mx :: number), (y :: number) - (my :: number)
                    local along = dx * (fx :: number) + dy * (fy :: number)
                    local side = math.abs(dx * (fy :: number) - dy * (fx :: number))
                    if along > 3 and along < C.RADAR_RANGE_M and side < C.RADAR_LANE_M
                        and (best == nil or along < best.d) then
                        best = { h = h, d = along }
                    end
                end
            end
        end
        if best == nil then
            R.tgt = nil
        else
            local tag = V.plate_of(best.h)
            local st = M.stop()
            if st ~= nil and st.vehicle == best.h then
                tag = st.record.plate
                V.plates[best.h] = tag
            end
            R.tgt = { h = best.h, d = best.d, kmh = kmh(best.h), plate = tag }
        end
    end

    -- ---------------------------------------------------------------------------
    -- random events
    -- ---------------------------------------------------------------------------
    C.EVENTS = {
        { id = "redlight", text = "A car is running red lights ahead.", speed = 17.0, xp = 30 },
        { id = "speed", text = "A car is doing way over the limit.", speed = 34.0, xp = 35 },
        { id = "reckless", text = "A car is weaving through traffic.", speed = 26.0, xp = 40 },
    }
    V.event = nil :: any
    V.ev_timer = 30.0

    local function end_event(why: string)
        local e = V.event
        if e == nil then
            return
        end
        remove_blip(e.blip)
        if valid(e.drv) and M.stop() == nil then
            V.keep_driver(e.drv, false)
            M.free(e.car, e.drv)
        end
        log("event: ended (" .. why .. ")")
        V.event = nil
        V.ev_timer = rand_int(C.EVENT_MIN_S, C.EVENT_MAX_S)
    end
    V.end_event = end_event

    local function busy(): boolean
        return M.stop() ~= nil or M.search() ~= nil or M.offer() ~= nil or V.respond ~= nil or V.scene ~= nil
    end

    local function start_event(me: string)
        local mine = vehicle_of(me)
        local cands: { any } = {}
        for _, h in M.nearby_vehicles(me) do
            if h ~= mine and valid(h) then
                local drv = driver_of(h)
                if drv ~= nil and drv ~= me and not M.is_cop_quiet(drv) and not is_dead(drv) then
                    local d = dist_between(me, h)
                    if d >= 20 and d <= 75 and speed(h) > 3 then
                        table.insert(cands, { h = h, drv = drv, d = d })
                    end
                end
            end
        end
        if #cands == 0 then
            V.ev_timer = 15
            return
        end
        local c = pick(cands)
        local def = pick(C.EVENTS)
        call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", c.h, true, true)
        call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", c.drv, true, true)
        V.keep_driver(c.drv, true)
        local ok = V.ai("event", "TASK::TASK_VEHICLE_DRIVE_WANDER", "h,h,f32,u32,b->", c.drv, c.h, def.speed, C.STYLE_FLEE, false)
        if not ok then
            M.free(c.h, c.drv)
            V.ev_timer = 120
            return
        end
        V.event = { def = def, car = c.h, drv = c.drv, t = 0.0, blip = follow_blip(c.h, C.COLOR_YELLOW), re = 6.0 }
        V.plate_of(c.h)
        log(string.format("event: %s started, car %.0f m away", def.id, c.d))
        hint("TRAFFIC EVENT", def.text .. " Pull it over.", 7)
    end

    function V.update_events(me: string, dt: number)
        local e = V.event
        if not M.on_duty() then
            if e ~= nil then
                end_event("off duty")
            end
            return
        end
        if e == nil then
            if busy() then
                return
            end
            V.ev_timer -= dt
            if V.ev_timer <= 0 then
                start_event(me)
            end
            return
        end
        e.t += dt
        if not valid(e.car) or not valid(e.drv) then
            end_event("car gone")
            return
        end
        local st = M.stop()
        if st ~= nil then
            if st.vehicle == e.car then
                -- the officer pulled it over: the stop is justified, the offence is on the record
                st.record.event_kind = e.def.id
                M.add_xp(e.def.xp, "witnessed " .. e.def.id .. ", car stopped")
                hint("JUSTIFIED STOP", "You saw it yourself. +" .. tostring(e.def.xp) .. " XP", 5)
                remove_blip(e.blip)
                log("event: " .. e.def.id .. " car stopped by the player")
                V.event = nil
                V.ev_timer = rand_int(C.EVENT_MIN_S, C.EVENT_MAX_S)
            else
                end_event("other stop")
            end
            return
        end
        e.re -= dt
        if e.re <= 0 then -- keep it driving the same way
            e.re = 6.0
            V.ai("event", "TASK::TASK_VEHICLE_DRIVE_WANDER", "h,h,f32,u32,b->", e.drv, e.car, e.def.speed, C.STYLE_FLEE, false)
        end
        move_blip(e.blip, e.car)
        if dist_between(me, e.car) > C.EVENT_GONE_M then
            end_event("too far")
        elseif e.t > C.EVENT_LIFE_S then
            end_event("timeout")
        end
    end
end
