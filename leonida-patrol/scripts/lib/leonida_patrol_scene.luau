-- Leonida Patrol: accident scene (a call with a staged scene, not a suspect), tow truck and
-- ambulance. Part of leonida_patrol.luau; the main script calls the returned function once.
--
-- The accident is built from two real traffic cars near the player (no spawn needed): the
-- second car is moved against the first, both are frozen where they stand, damaged
-- (engine health) and the drivers get out and wait beside them. The player talks to both
-- drivers (what happened, ID, breath test, injuries), examines the scene, cites the
-- driver at fault, and asks for an ambulance and a tow truck. Those two units are spawned
-- 40 m behind the scene (VISE::_CREATE_VEHICLE / _CREATE_PED, as the backup unit), drive up
-- with TASK_VEHICLE_DRIVE_TO_COORD, work for a while and leave. A tow truck that cannot be
-- spawned still takes the cars (they are deleted after a delay). Experimental, untested.

return function(M: any)
    local C: any, V: any = M.C, M.V
    local GameUI = M.GameUI
    local log, hint, call, pos, valid = M.log, M.hint, M.call, M.pos, M.valid
    local dist_between, vehicle_of, is_dead, handle_buf = M.dist_between, M.vehicle_of, M.is_dead, M.handle_buf
    local follow_blip, remove_blip, driver_of, rand, pick = M.follow_blip, M.remove_blip, M.driver_of, M.rand, M.pick
    local add_xp, make_record, is_cop_quiet = M.add_xp, M.make_record, M.is_cop_quiet

    C.SCENE_TALK_M = 4.5 -- walk this close to a driver and the stop key talks
    C.SCENE_MAX_S = 900 -- a scene nobody clears is reassigned after this
    C.SCENE_ABANDON_M = 350
    C.SCENE_UNIT_BEHIND_M = 40
    C.SCENE_TOW_DELAY_S = 30
    C.SCENE_EMS_DELAY_S = 20
    C.SCENE_TOW_WORK_S = 7
    C.SCENE_EMS_WORK_S = 15
    C.SCENE_FINE = 350
    -- vise-validate: model-hash (vehicle catalog of vise-menu: Declasse Ambulance, '80 Interstate Yankee tow truck)
    C.EMS_MODEL = "0x3B0670BEA7102573" -- vise-validate: model-hash
    C.TOW_MODEL = "0x3F0D910B190DB6FC" -- vise-validate: model-hash
    C.MEDIC_PED = "0x7462BBDCEB2B8C3B" -- vise-validate: model-hash; s_m_x_aa_medicalstaff_00
    C.TOW_PED = "0x2BEBCC7A03E6177A" -- vise-validate: model-hash; cs_construction_boss

    V.scene = nil :: any
    V.scene_near = nil :: any -- the driver the player stands next to (talk key)

    local function delete(h: string?)
        if h ~= nil and valid(h) then
            V.keep_driver(h, false)
            V.delete_entity(h)
        end
    end

    local function release_ped(h: string?)
        if h ~= nil and valid(h) and not is_dead(h) then
            V.keep_driver(h, false)
            call("ENTITY::SET_ENTITY_AS_NO_LONGER_NEEDED", "buf->", handle_buf(h))
        end
    end

    -- ---------------------------------------------------------------------
    -- Service units (ambulance, tow truck)
    -- ---------------------------------------------------------------------
    local function find_near(list: { string }, model: string, x: number, y: number, r: number, want_empty: boolean): string?
        for _, h in list do
            local ok_m, m = call("ENTITY::GET_ENTITY_MODEL", "h->u64", h)
            if ok_m and type(m) == "string" and m:upper() == model:upper() then
                local hx, hy = pos(h)
                if hx ~= nil and ((hx :: number) - x) ^ 2 + ((hy :: number) - y) ^ 2 < r * r then
                    if not want_empty or driver_of(h) == nil then
                        return h
                    end
                end
            end
        end
        return nil
    end

    local function lights_on(car: string)
        local ok, on = call("VEHICLE::IS_VEHICLE_SIREN_ON", "h->b", car)
        if ok and on ~= true then
            call("VEHICLE::SET_VEHICLE_SIREN", "h,b->", car, true) -- toggle
        end
        call("VEHICLE::SET_VEHICLE_HAS_MUTED_SIRENS", "h,b->", car, true)
    end

    local function end_unit(u: any, gone: boolean)
        remove_blip(u.blip)
        for _, m in { u.model, u.ped_model } do
            if m ~= nil then
                call("STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED", "u64->", m)
            end
        end
        if gone or u.car == nil or u.ped == nil or not valid(u.car) or not valid(u.ped) then
            delete(u.ped)
            delete(u.car)
        else
            call("VEHICLE::SET_VEHICLE_HANDBRAKE", "h,b->", u.car, false)
            V.ai("release", "TASK::TASK_VEHICLE_DRIVE_WANDER", "h,h,f32,u32,b->", u.ped, u.car, 12.0, C.STYLE_NORMAL, false)
            V.keep_driver(u.ped, false)
            call("ENTITY::SET_ENTITY_AS_NO_LONGER_NEEDED", "buf->", handle_buf(u.ped))
            call("ENTITY::SET_VEHICLE_AS_NO_LONGER_NEEDED", "buf->", handle_buf(u.car))
        end
    end

    -- a unit on its way: waits `delay` s (the ETA), then spawns behind the scene and drives up
    local function new_unit(sc: any, role: string)
        local ems = role == "ems"
        local u: any = {
            role = role, phase = "wait", t = 0, delay = if ems then C.SCENE_EMS_DELAY_S else C.SCENE_TOW_DELAY_S,
            model = if ems then C.EMS_MODEL else C.TOW_MODEL,
            ped_model = if ems then C.MEDIC_PED else C.TOW_PED,
            task_t = 99,
        }
        sc.units[role] = u
        hint("DISPATCH", string.format("%s is on the way, about %d seconds.",
            if ems then "An ambulance" else "A tow truck", u.delay), 6)
        V.say({ "j_enroute" })
        return u
    end

    local function fail_unit(_sc: any, u: any, text: string)
        log("scene: " .. u.role .. " unit failed: " .. text)
        end_unit(u, true)
        u.car, u.ped = nil, nil
        -- no vehicle: the job is done anyway, a little later
        u.phase, u.t = "fake", 0
        if u.role == "tow" then
            hint("DISPATCH", "The tow truck is delayed. The cars will be removed shortly.", 5)
        else
            hint("DISPATCH", "No ambulance available. Paramedics are walking over.", 5)
        end
    end

    local function tow_away(sc: any)
        for _, a in sc.actors do
            if a.car ~= nil and valid(a.car) then
                call("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", a.car, false)
                delete(a.car)
                a.car = nil
            end
        end
        sc.towed = true
        hint("DISPATCH", "Both cars were towed away.", 4)
    end

    local function treat(sc: any)
        for _, a in sc.actors do
            if a.injured then
                a.treated = true
            end
        end
        sc.ems_done = true
        hint("PARAMEDICS", "The injured driver was treated at the scene.", 5)
    end

    local function update_unit(sc: any, u: any, me: string, dt: number)
        u.t += dt
        if u.phase == "wait" then
            if u.t < u.delay then
                return
            end
            u.x = sc.x - sc.fx * C.SCENE_UNIT_BEHIND_M
            u.y = sc.y - sc.fy * C.SCENE_UNIT_BEHIND_M
            u.z = sc.z + 0.5
            u.h = sc.heading
            call("STREAMING::REQUEST_MODEL", "u64->", u.model)
            call("STREAMING::REQUEST_MODEL", "u64->", u.ped_model)
            u.phase, u.t = "load", 0
            return
        end
        if u.phase == "fake" then
            local work = if u.role == "tow" then C.SCENE_TOW_DELAY_S * 0.5 else 15
            if u.t >= work then
                if u.role == "tow" then
                    tow_away(sc)
                else
                    treat(sc)
                end
                u.phase = "done"
            end
            return
        end
        if u.phase == "load" then
            local ok_l, loaded = call("STREAMING::HAS_MODEL_LOADED", "u64->b", u.model)
            local ok_p, ped_loaded = call("STREAMING::HAS_MODEL_LOADED", "u64->b", u.ped_model)
            if ok_l and loaded == true and ok_p and ped_loaded == true then
                local ok, taken = pcall(vise.native.call, "VISE::_CREATE_VEHICLE", "u64,v3,f32->i32", u.model, u.x, u.y, u.z, u.h)
                if ok and taken == 0 then
                    return
                end
                if ok and taken == 1 then
                    u.phase, u.t = "find_car", 0
                    return
                end
                fail_unit(sc, u, "vehicle refused: " .. tostring(taken))
            elseif u.t > 8 then
                fail_unit(sc, u, "model did not load")
            end
            return
        end
        if u.phase == "find_car" then
            local car = find_near(M.nearby_vehicles(me), u.model, u.x, u.y, 12, true)
            if car ~= nil then
                u.car = car
                call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", car, true, true)
                local ok, taken = pcall(vise.native.call, "VISE::_CREATE_PED", "u64,v3,f32->i32", u.ped_model, u.x + 2.5, u.y, u.z, 0.0)
                if ok and taken == 1 then
                    u.phase, u.t = "find_ped", 0
                else
                    fail_unit(sc, u, "driver refused: " .. tostring(taken))
                end
            elseif u.t > 8 then
                fail_unit(sc, u, "vehicle not found")
            end
            return
        end
        if u.phase == "find_ped" then
            local ped = find_near(V.nearby_peds(me), u.ped_model, u.x, u.y, 10, false)
            if ped ~= nil and vehicle_of(ped) == nil then
                u.ped = ped
                call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", ped, true, true)
                call("ENTITY::SET_ENTITY_INVINCIBLE", "h,b->", ped, true)
                V.keep_driver(ped, true)
                call("PED::SET_PED_INTO_VEHICLE", "h,h,i32->", ped, u.car, -1)
                call("VEHICLE::SET_VEHICLE_ENGINE_ON", "h,b,b,b->", u.car, true, true, false)
                u.blip = follow_blip(u.car, C.COLOR_WHITE)
                u.phase, u.t, u.task_t = "lights", 0, 99
                log("scene: " .. u.role .. " unit at the wheel")
            elseif u.t > 8 then
                fail_unit(sc, u, "driver not found")
            end
            return
        end
        if u.phase == "done" or u.phase == "failed" then
            return
        end
        if u.ped == nil or u.car == nil or not valid(u.ped) or not valid(u.car) or is_dead(u.ped) then
            fail_unit(sc, u, "unit lost")
            return
        end
        if u.phase == "lights" then
            if u.role == "ems" then
                lights_on(u.car)
            end
            u.phase = "drive"
            return
        end
        local tx, ty, tz = sc.x - sc.fx * 12, sc.y - sc.fy * 12, sc.z
        if u.phase == "drive" then
            local d = math.huge
            local cx, cy = pos(u.car)
            if cx ~= nil then
                d = math.sqrt(((cx :: number) - tx) ^ 2 + ((cy :: number) - ty) ^ 2)
            end
            if d <= 25 then
                call("VEHICLE::BRING_VEHICLE_TO_HALT", "h,f32,i32,b,b->", u.car, 8.0, 5, false, false)
                call("VEHICLE::SET_VEHICLE_HANDBRAKE", "h,b->", u.car, true)
                u.phase, u.t = "work", 0
                hint("RADIO", if u.role == "ems" then "Paramedics are on scene." else "The tow truck is on scene.", 4)
                return
            end
            if u.t > 120 then
                fail_unit(sc, u, "could not reach the scene")
                return
            end
            u.task_t += dt
            if u.task_t >= 5 then
                u.task_t = 0
                V.ai("pull", "TASK::TASK_VEHICLE_DRIVE_TO_COORD", "h,h,v3,f32,i32,u64,i32,f32,f32->",
                    u.ped, u.car, tx, ty, tz, 20.0, 1, 0, C.STYLE_NORMAL, 6.0, 12.0)
            end
            return
        end
        if u.phase == "work" then
            local work = if u.role == "tow" then C.SCENE_TOW_WORK_S else C.SCENE_EMS_WORK_S
            if u.t >= work then
                if u.role == "tow" then
                    tow_away(sc)
                else
                    treat(sc)
                end
                end_unit(u, false)
                u.phase = "done"
                u.car, u.ped = nil, nil
            end
        end
    end

    -- ---------------------------------------------------------------------
    -- The scene
    -- ---------------------------------------------------------------------
    C.SCENE_BLAME = {
        "He braked out of nowhere!",
        "The light was green for me, I swear.",
        "She cut me off, I had no time to react.",
        "I didn't even see them.",
    }

    local function new_actor(car: string, ped: string, at_fault: boolean): any
        local rec = make_record({ contraband = 0.05, warrant = 0.06 })
        if at_fault then
            if rand() < 0.28 then
                rec.bac = math.floor((0.09 + rand() * 0.09) * 100 + 0.5) / 100
                rec.dui = true
            end
            if rand() < 0.15 then
                rec.license = "Suspended"
            end
            rec.honest = rand() < 0.25
            rec.nervous = rand() < 0.7
        else
            rec.bac, rec.dui = 0.0, false
            rec.honest, rec.nervous = true, false
        end
        return { car = car, ped = ped, rec = rec, at_fault = at_fault, injured = false, treated = false,
            cited = false, out = false, told = false, examined = false }
    end

    function V.begin_scene(me: string, kind: any, _place: any?): boolean
        if V.scene ~= nil then
            return false
        end
        local mine = vehicle_of(me)
        local cands: { any } = {}
        for _, h in M.nearby_vehicles(me) do
            if h ~= mine and valid(h) and (V.backup == nil or h ~= (V.backup :: any).car) then
                local drv = driver_of(h)
                if drv ~= nil and drv ~= me and not is_cop_quiet(drv) then
                    local d = dist_between(me, h)
                    if d >= 8 and d <= 95 then
                        table.insert(cands, { h = h, drv = drv, d = d })
                    end
                end
            end
        end
        if #cands < 2 then
            log(string.format("scene: only %d usable cars near, no accident", #cands))
            return false
        end
        table.sort(cands, function(a: any, b: any): boolean return a.d < b.d end)
        local A, B = cands[1], cands[2]
        local ax, ay, az = pos(A.h)
        local ok_f, fx, fy = call("ENTITY::GET_ENTITY_FORWARD_VECTOR", "h->v3", A.h)
        if ax == nil or not ok_f or type(fx) ~= "number" or type(fy) ~= "number" then
            return false
        end
        local f_x, f_y = fx :: number, fy :: number
        local heading = math.deg(math.atan2(-f_x, f_y))
        for _, c in { A, B } do
            call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", c.h, true, true)
            call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", c.drv, true, true)
            V.keep_driver(c.drv, true)
        end
        -- car B ends up against the back of car A, a little turned and to the right
        local bx = (ax :: number) - f_x * 6.2 + f_y * 0.4
        local by = (ay :: number) - f_y * 6.2 - f_x * 0.4
        call("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", "h,v3,b,b,b,f32->", B.h, bx, by, (az :: number) + 0.3, false, false, false, 0.0)
        call("ENTITY::SET_ENTITY_HEADING", "h,f32->", B.h, heading + 7)
        for _, c in { A, B } do
            call("VEHICLE::SET_VEHICLE_ENGINE_ON", "h,b,b,b->", c.h, false, true, true)
            call("VEHICLE::SET_VEHICLE_HANDBRAKE", "h,b->", c.h, true)
            call("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", c.h, true)
        end
        call("VEHICLE::SET_VEHICLE_ENGINE_HEALTH", "h,f32->", A.h, 250.0)
        call("VEHICLE::SET_VEHICLE_ENGINE_HEALTH", "h,f32->", B.h, 400.0)

        local rear = rand() < 0.7 -- B hit A from behind, else A backed into B
        local fault_i = if rear then 2 else 1
        local actors = {
            new_actor(A.h, A.drv, fault_i == 1),
            new_actor(B.h, B.drv, fault_i == 2),
        }
        -- somebody may be hurt, more likely the driver who is not at fault
        local hurt = if rand() < 0.65 then (if rand() < 0.7 then 3 - fault_i else fault_i) else 0
        if hurt > 0 then
            actors[hurt].injured = true
        end
        V.scene = {
            kind = kind, actors = actors, rear = rear, fault_i = fault_i, t = 0, phase = "settle",
            x = ax :: number, y = ay :: number, z = az :: number, fx = f_x, fy = f_y, heading = heading,
            units = {}, towed = false, ems_done = false, blip = follow_blip(A.h, C.COLOR_RED), mistakes = 0,
        }
        log(string.format("scene: accident staged, %s, fault %d, hurt %d", if rear then "rear-end" else "reversed", fault_i, hurt))
        hint("TRAFFIC ACCIDENT", "Two cars collided. Talk to both drivers.", 7)
        return true
    end

    local function actor_label(sc: any, i: number): string
        return sc.actors[i].rec.name
    end

    -- drivers get out through the door a moment after the cars were put in place
    -- (TASK_LEAVE_ANY_VEHICLE, group "leave"); anyone still inside after 5 s is warped out
    local function settle(sc: any)
        for _, a in sc.actors do
            if valid(a.ped) and not is_dead(a.ped) then
                V.keep_driver(a.ped, true)
                if not V.ai("leave", "TASK::TASK_LEAVE_ANY_VEHICLE", "h,i32,i32->", a.ped, 0, 0) then
                    call("PED::_WARP_PED_OUT_OF_VEHICLE", "h->", a.ped)
                    call("TASK::CLEAR_PED_TASKS_IMMEDIATELY", "h,b,b->", a.ped, false, false)
                end
            end
        end
        sc.phase, sc.t = "exiting", 0
    end

    local function finish_exit(sc: any)
        for _, a in sc.actors do
            if valid(a.ped) and not is_dead(a.ped) then
                if vehicle_of(a.ped) ~= nil then
                    call("PED::_WARP_PED_OUT_OF_VEHICLE", "h->", a.ped)
                    call("TASK::CLEAR_PED_TASKS_IMMEDIATELY", "h,b,b->", a.ped, false, false)
                    V.keep_driver(a.ped, true)
                end
                a.out = true
            end
            if a.car ~= nil and valid(a.car) then
                call("VEHICLE::SET_VEHICLE_DOOR_OPEN", "h,i32,b,b->", a.car, 0, false, false)
            end
        end
        sc.phase = "active"
    end

    -- the scene ends: persons and cars are handed back to the game (frozen cars must be unfrozen!)
    function V.clear_scene(gone: boolean, why: string?)
        local sc = V.scene
        if sc == nil then
            return
        end
        V.scene, V.scene_near = nil, nil
        remove_blip(sc.blip)
        for _, a in sc.actors do
            if a.car ~= nil and valid(a.car) then
                call("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", a.car, false)
                call("VEHICLE::SET_VEHICLE_HANDBRAKE", "h,b->", a.car, false)
                call("ENTITY::SET_VEHICLE_AS_NO_LONGER_NEEDED", "buf->", handle_buf(a.car))
            end
            release_ped(a.ped)
        end
        for _, u in sc.units do
            if u.phase ~= "done" and u.phase ~= "failed" and u.phase ~= "fake" and u.phase ~= "wait" then
                end_unit(u, gone)
            end
        end
        log("scene: cleared (" .. tostring(why) .. ")")
        if why ~= nil then
            hint("DISPATCH", why, 5)
        end
    end

    -- the player says the scene is done: rate what was done
    local function finish(sc: any)
        local fa = sc.actors[sc.fault_i]
        local xpv, notes = 30, {}
        if fa.cited then
            xpv += 40
            table.insert(notes, "right driver cited")
        else
            local wrong = false
            for i, a in sc.actors do
                if i ~= sc.fault_i and a.cited then
                    wrong = true
                end
            end
            if wrong then
                xpv -= 60
                table.insert(notes, "wrong driver cited")
            else
                V.change_rep(-2, "no citation at an accident")
                table.insert(notes, "nobody cited")
            end
        end
        for _, a in sc.actors do
            if a.injured and not a.treated then
                xpv -= 50
                V.change_rep(-6, "left an injured person without an ambulance")
                table.insert(notes, "injured driver not treated")
                break
            elseif a.injured then
                xpv += 30
            end
        end
        if sc.towed then
            xpv += 20
        end
        log("scene: finished, " .. table.concat(notes, ", ") .. string.format(", %d XP", xpv))
        add_xp(xpv, "accident scene cleared")
        V.clear_scene(false, "Scene cleared. Dispatch thanks you, officer.")
        V.say({ "j_clear" })
    end

    local function cite(sc: any, i: number)
        local a = sc.actors[i]
        if a.cited then
            hint("CITATION", a.rec.name .. " already has a citation.", 4)
            return
        end
        a.cited = true
        local right = i == sc.fault_i
        V.note("ticket", right, right and a.examined)
        hint("CITATION", string.format("%s: failure to control vehicle ($%d).%s", a.rec.name, C.SCENE_FINE,
            if right then "" else " (the other driver was at fault)"), 6)
    end

    local function story(sc: any, i: number): string
        local a = sc.actors[i]
        local other = sc.actors[3 - i]
        local text: string
        if a.at_fault then
            text = if a.rec.honest then "I looked down at my phone for a second. It's my fault."
                else pick(C.SCENE_BLAME)
        elseif sc.rear then
            text = "I was stopped for the light and " .. other.rec.name .. " drove right into the back of me."
        else
            text = other.rec.name .. " suddenly backed up into my car. I couldn't get out of the way."
        end
        if a.injured then
            text ..= " (holds their neck)"
        end
        if a.rec.bac >= 0.05 and a.at_fault then
            text ..= " (smells of alcohol)"
        end
        return text
    end

    local function open_scene_menu(i: number)
        local sc = V.scene
        if sc == nil or V.talk_open then
            return
        end
        local a = sc.actors[i]
        local rows = {
            "What happened?",
            "Ask for license and ID",
            "Breathalyzer test",
            "Check for injuries",
            "Examine the scene",
            { text = "Send an ambulance", enabled = sc.units.ems == nil and not sc.ems_done },
            { text = "Request a tow truck", enabled = sc.units.tow == nil and not sc.towed },
            { text = string.format("Cite this driver ($%d)", C.SCENE_FINE), enabled = not a.cited },
            { text = "Arrest (DUI)", enabled = a.rec.bac >= C.LEGAL_BAC and not a.arrested },
            "Clear the scene",
        }
        local ok, err = GameUI.menu(rows, {
            on_select = function(index: number)
                V.talk_open = false
                local cur = V.scene
                if cur == nil or cur ~= sc then
                    return
                end
                if index == 1 then
                    a.told = true
                    hint(string.upper(a.rec.name), story(sc, i), 9)
                elseif index == 2 then
                    a.rec.checked = true
                    hint("ID CHECK", V.id_text(a.rec), 12)
                    V.show_license(a.rec)
                    V.radio_id(a.rec)
                elseif index == 3 then
                    V.breath_test(a.rec)
                elseif index == 4 then
                    if a.injured then
                        hint("INJURIES", a.rec.name .. " has neck pain and a cut on the head. Needs an ambulance.", 7)
                    else
                        hint("INJURIES", a.rec.name .. " says they are not hurt.", 5)
                    end
                elseif index == 5 then
                    for _, x in sc.actors do
                        x.examined = true
                    end
                    local n1, n2 = actor_label(sc, 1), actor_label(sc, 2)
                    if sc.rear then
                        hint("THE SCENE", string.format("%s's front is crushed and the skid marks end behind %s's car. %s hit %s from behind.",
                            n2, n1, n2, n1), 10)
                    else
                        hint("THE SCENE", string.format("%s's rear is crushed against %s's front and there are no skid marks. %s backed into %s.",
                            n1, n2, n1, n2), 10)
                    end
                elseif index == 6 then
                    new_unit(sc, "ems")
                elseif index == 7 then
                    new_unit(sc, "tow")
                elseif index == 8 then
                    cite(sc, i)
                elseif index == 9 then
                    a.arrested = true
                    V.note("arrest", a.rec.breath_tested == true)
                    add_xp(if a.rec.breath_tested then 80 else 20, "DUI arrest at an accident")
                    hint("ARREST", a.rec.name .. " is taken away by transport.", 5)
                    release_ped(a.ped)
                    delete(a.ped)
                    a.ped = nil
                    V.scene_near = nil
                elseif index == 10 then
                    finish(sc)
                end
            end,
            on_cancel = function()
                V.talk_open = false
            end,
        })
        if ok then
            V.talk_open = true
        else
            log("scene menu: " .. tostring(err))
        end
    end

    -- the stop key next to a driver of the scene
    function V.open_scene_talk()
        local sc = V.scene
        local near = V.scene_near
        if sc == nil or near == nil then
            return false
        end
        for i, a in sc.actors do
            if a == near then
                open_scene_menu(i)
                return true
            end
        end
        return false
    end

    -- the HUD block of an active scene
    function V.scene_hud(h: any, me: string)
        local sc = V.scene
        if sc == nil then
            return
        end
        h.head = "TRAFFIC ACCIDENT"
        local parts = {}
        local function unit_text(role: string, name: string, done: boolean)
            local u = sc.units[role]
            if done then
                table.insert(parts, name .. " DONE")
            elseif u ~= nil then
                table.insert(parts, name .. (if u.phase == "work" then " ON SCENE" else " EN ROUTE"))
            end
        end
        unit_text("ems", "AMBULANCE", sc.ems_done)
        unit_text("tow", "TOW", sc.towed)
        local px, py = pos(me)
        local dm = if px ~= nil then math.sqrt(((px :: number) - sc.x) ^ 2 + ((py :: number) - sc.y) ^ 2) else 0
        h.sub = if #parts > 0 then table.concat(parts, "  ·  ") else nil
        h.dist = V.fmt_dist(dm)
        if V.scene_near ~= nil then
            local near: any = V.scene_near
            h.status = "Talk to " .. near.rec.name
            h.prompt = { key = "stop", label = "Talk to the driver" }
        else
            h.status = "Walk up to the drivers beside the cars"
        end
        h.prompt2 = { key = "finish", label = "Leave the call" }
    end

    function V.update_scene(me: string, dt: number)
        local sc = V.scene
        if sc == nil then
            return
        end
        sc.t += dt
        if sc.phase == "settle" then
            if sc.t >= 0.6 then
                settle(sc)
            end
            return
        end
        if sc.phase == "exiting" then
            local all_out = true
            for _, a in sc.actors do
                if valid(a.ped) and not is_dead(a.ped) and vehicle_of(a.ped) ~= nil then
                    all_out = false
                end
            end
            if all_out or sc.t > 5 then
                finish_exit(sc)
            end
            return
        end
        if sc.t > C.SCENE_MAX_S then
            V.clear_scene(false, "The accident was handled by another unit.")
            return
        end
        local mx, my = pos(me)
        if mx ~= nil and math.sqrt(((mx :: number) - sc.x) ^ 2 + ((my :: number) - sc.y) ^ 2) > C.SCENE_ABANDON_M and sc.t > 30 then
            V.clear_scene(false, "You left the accident. Another unit took over.")
            V.change_rep(-3, "left an accident scene")
            return
        end
        for _, u in sc.units do
            update_unit(sc, u, me, dt)
        end
        -- which driver is the player next to (on foot)
        local near = nil
        if vehicle_of(me) == nil then
            local best = C.SCENE_TALK_M
            for _, a in sc.actors do
                if a.ped ~= nil and valid(a.ped) and not is_dead(a.ped) then
                    local d = dist_between(me, a.ped)
                    if d <= best then
                        best, near = d, a
                    end
                end
            end
        end
        V.scene_near = near
    end
end
