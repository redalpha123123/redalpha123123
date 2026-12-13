-- Leonida Patrol: pointing a gun at a person, and shouting commands (user wish 2026-12-11, untested).
-- While the officer holds a gun (WEAPON::IS_PED_ARMED, verified) and aims (CAMERA::IS_AIM_CAM_ACTIVE,
-- research signature) at the person of the stop or the accident scene, the person gets scared: by
-- personality they raise their hands (TASK_HANDS_UP "h,i32,h,i32,i32->", research signature, group
-- "hands") or they stand defiant. The HUD then offers the command button (D-pad Down, Alt+G):
--   1 "Police! Show me your hands!"   2 "Step out of the vehicle!" (car)   3 "Don't move!"
-- Each press shouts the line (officer voice clip, text) and makes a scared person obey.
-- A person who obeys does not attack or run (the armed module skips them).
-- Aiming is judged from the officer's facing: forward vector against the direction to the person.

type Stop = any

return function(M: any)
    local C: any, V: any = M.C, M.V
    local log, hint, call, valid, is_dead = M.log, M.hint, M.call, M.valid, M.is_dead
    local dist_between, vehicle_of, rand, pos = M.dist_between, M.vehicle_of, M.rand, M.pos

    C.AIM_RANGE_M = 25
    C.AIM_DOT = 0.9 -- cos of about 25 degrees
    C.AIM_HOLD_S = 0.4 -- aiming this long counts as a threat
    C.AIM_LOSE_S = 6 -- the threat lasts this long after the gun comes down
    C.HANDS_MS = 10000

    C.COMMANDS = {
        { text = "Police! Show me your hands!", clip = "j_cmd_hands", label = "Show me your hands" },
        { text = "Step out of the vehicle! Slowly! Keep your hands where I can see them!", clip = "j_cmd_out",
            label = "Step out of the vehicle", car = true },
        { text = "Don't move! Stay right where you are!", clip = "j_cmd_still", label = "Don't move" },
    }

    -- the chance a person raises their hands when a gun is pointed at them, by personality
    C.HANDS_CHANCE = { panicked = 0.95, polite = 0.85, tired = 0.8, chatty = 0.8, drunk = 0.6, annoyed = 0.55, cocky = 0.35 }

    V.threat = nil :: any -- { ped, rec, s, t, lost, n, hands, said }
    V.want_command = false
    V.aim_debug_t = 0.0

    local function officer_armed(me: string): boolean
        local ok, armed = call("WEAPON::IS_PED_ARMED", "h,i32->b", me, 4)
        return ok and armed == true
    end

    local function aim_active(): boolean
        local ok, on = call("CAMERA::IS_AIM_CAM_ACTIVE", "->b")
        return ok and on == true
    end

    local function facing(me: string, target: string): (boolean, number)
        local ok, fx, fy = call("ENTITY::GET_ENTITY_FORWARD_VECTOR", "h->v3", me)
        local mx, my = pos(me)
        local tx, ty = pos(target)
        if not ok or type(fx) ~= "number" or mx == nil or tx == nil then
            return false, 0
        end
        local dx, dy = (tx :: number) - (mx :: number), (ty :: number) - (my :: number)
        local len = math.sqrt(dx * dx + dy * dy)
        if len < 0.5 then
            return true, 1
        end
        local dot = (fx :: number * dx + (fy :: number) * dy) / len
        return dot >= C.AIM_DOT, dot
    end

    -- who the officer could be pointing at: the person of the stop, or the people of an accident
    local function candidates(): { any }
        local list: { any } = {}
        local s = M.stop()
        if s ~= nil and valid(s.driver) and not is_dead(s.driver) and s.stage ~= "pursuit" and s.stage ~= "foot_chase"
            and s.stage ~= "armed_fight" then
            table.insert(list, { ped = s.driver, rec = s.record, s = s })
        end
        local sc = V.scene
        if sc ~= nil then
            for _, a in sc.actors do
                if a.ped ~= nil and valid(a.ped) and not is_dead(a.ped) then
                    table.insert(list, { ped = a.ped, rec = a.rec, actor = a })
                end
            end
        end
        return list
    end

    local function hands_up(th: any, me: string)
        local ok = V.ai("hands", "TASK::TASK_HANDS_UP", "h,i32,h,i32,i32->", th.ped, C.HANDS_MS, me, 0, 0)
        th.hands = true
        if th.s ~= nil then
            th.s.compliant = true
        end
        return ok
    end

    local function scared(th: any, me: string)
        local persona = if V.persona_of ~= nil then V.persona_of(th.rec) else "polite"
        local chance = C.HANDS_CHANCE[persona] or 0.6
        if V.is_armed ~= nil and V.is_armed(th.rec) then
            chance -= 0.2
        end
        if rand() < chance then
            hands_up(th, me)
            hint(string.upper(th.rec.name), "(raises their hands, wide-eyed)", 4)
            log("command: " .. th.rec.name .. " is scared (" .. persona .. ") and raises their hands")
        else
            hint(string.upper(th.rec.name), "(stares you down, does not move)", 4)
            log("command: " .. th.rec.name .. " stays defiant (" .. persona .. ")")
        end
    end

    local function obey(th: any, me: string)
        local persona = if V.persona_of ~= nil then V.persona_of(th.rec) else "polite"
        local chance = (C.HANDS_CHANCE[persona] or 0.6) + 0.25 -- an order helps
        if th.hands or rand() < math.min(chance, 0.97) then
            hands_up(th, me)
            return true
        end
        return false
    end

    local function run_command(me: string)
        local th = V.threat
        if th == nil or not valid(th.ped) then
            return
        end
        -- skip a command that does not fit (leaving a car when nobody is in one)
        local n = th.n
        local tries = 0
        while tries < #C.COMMANDS do
            local c = C.COMMANDS[n]
            if c.car and (th.s == nil or th.s.foot or th.s.driver_out or vehicle_of(th.ped) == nil) then
                n = n % #C.COMMANDS + 1
                tries += 1
            else
                break
            end
        end
        local cmd = C.COMMANDS[n]
        th.n = n % #C.COMMANDS + 1
        V.say({ cmd.clip })
        hint("OFFICER", cmd.text, 4)
        local ok = obey(th, me)
        if ok then
            hint(string.upper(th.rec.name), if cmd.car then "(slowly opens the door)" else "(keeps their hands up)", 4)
            if cmd.car and th.s ~= nil and not th.s.driver_out then
                V.order_out(th.s)
                th.hands_after_exit = true
            end
        else
            hint(string.upper(th.rec.name), "(does not obey)", 4)
        end
        log(string.format("command: '%s' -> %s %s", cmd.label, th.rec.name, if ok then "obeys" else "refuses"))
    end

    -- every tick on duty
    function V.update_command(me: string, dt: number)
        local th = V.threat
        local aimed: any = nil
        if officer_armed(me) and aim_active() then
            for _, cnd in candidates() do
                if dist_between(me, cnd.ped) <= C.AIM_RANGE_M then
                    local f, dot = facing(me, cnd.ped)
                    if f then
                        aimed = cnd
                        break
                    elseif V.aim_debug_t <= 0 then
                        V.aim_debug_t = 5
                        log(string.format("command: aiming but not at %s (dot %.2f)", cnd.rec.name, dot))
                    end
                end
            end
        end
        V.aim_debug_t -= dt
        if aimed ~= nil then
            if th == nil or th.ped ~= aimed.ped then
                th = { ped = aimed.ped, rec = aimed.rec, s = aimed.s, t = 0, lost = 0, n = 1, hands = false }
                V.threat = th
            end
            th.lost = 0
            th.t += dt
            if not th.said and th.t >= C.AIM_HOLD_S then
                th.said = true
                log("command: gun pointed at " .. th.rec.name)
                scared(th, me)
            end
        elseif th ~= nil then
            th.lost += dt
            if th.lost > C.AIM_LOSE_S or not valid(th.ped) or is_dead(th.ped) then
                V.threat = nil
                th = nil
            end
        end
        if th ~= nil and th.hands_after_exit and th.s ~= nil and th.s.leaving == nil then
            th.hands_after_exit = false
            hands_up(th, me)
        end
        if V.want_command then
            V.want_command = false
            if th ~= nil and th.said then
                run_command(me)
            else
                hint("COMMAND", "Point your gun at the person first, then give the command.", 3)
            end
        end
    end

    -- the button label for the HUD while a threat is active
    function V.command_prompt(): any
        local th = V.threat
        if th == nil or not th.said then
            return nil
        end
        local cmd = C.COMMANDS[th.n]
        return { key = "command", label = cmd.label }
    end
end
