-- Leonida Patrol: backup unit and radio traffic.
-- Part of leonida_patrol.luau (moved out to stay under the script size
-- limit). The main script calls the returned function once, at the place
-- the code used to stand, with the helpers it needs.
--
-- Backup (experimental): a patrol car (VISE::_CREATE_VEHICLE, as the locker) and an
-- officer (VISE::_CREATE_PED, as the hidden driver) appear C.BACKUP_SPAWN_M behind
-- the player, the officer is seated at the wheel, lights on, and drives to the
-- player (TASK_VEHICLE_DRIVE_TO_COORD, the pull-over task) or, in a pursuit, to the
-- suspect car. On scene it parks with the lights on. It clears when the call ends,
-- after C.BACKUP_STAY_S on scene, or when the player is far away.
--
-- Radio: other units talk on the radio now and then (text), and the player can
-- send short codes from the F4 menu (10-4, Code 4, 10-8, status).

return function(M: any)
    local C: any, V: any = M.C, M.V
    local log, hint, call, pos, valid = M.log, M.hint, M.call, M.pos, M.valid
    local dist_between, vehicle_of, is_dead = M.dist_between, M.vehicle_of, M.is_dead
    local handle_buf, follow_blip, remove_blip = M.handle_buf, M.follow_blip, M.remove_blip
    local driver_of, rand, pick = M.driver_of, M.rand, M.pick

    C.BACKUP_SPAWN_M = 70
    C.BACKUP_COOLDOWN_S = 90
    C.BACKUP_ARRIVE_M = 22
    C.BACKUP_STAY_S = 180
    C.BACKUP_FAR_M = 400
    C.BACKUP_GIVE_UP_S = 150 -- not on scene after this: clears
    C.BACKUP_UNITS = { "2-Adam-12", "3-Lincoln-7", "1-Mary-4", "4-Edward-9", "2-Tom-3" }

    V.backup = nil :: any -- { phase, car, ped, model, x, y, z, h, t, unit, blip, task_t }
    V.backup_ready_at = 0.0
    V.want_backup = false

    local function delete(h: string?)
        if h ~= nil and valid(h) then
            V.keep_driver(h, false)
            V.delete_entity(h)
        end
    end

    -- the unit leaves: drives off on its own (DRIVE_WANDER) and is left to the game
    function V.release_backup(why: string?, gone: boolean?)
        local b = V.backup
        if b == nil then
            return
        end
        V.backup = nil
        remove_blip(b.blip)
        if b.model ~= nil then
            call("STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED", "u64->", b.model)
        end
        if gone then
            delete(b.ped)
            delete(b.car)
        else
            if b.ped ~= nil and valid(b.ped) and b.car ~= nil and valid(b.car) then
                call("VEHICLE::SET_VEHICLE_HANDBRAKE", "h,b->", b.car, false)
                V.ai("release", "TASK::TASK_VEHICLE_DRIVE_WANDER", "h,h,f32,u32,b->", b.ped, b.car, 12.0, C.STYLE_NORMAL, false)
                V.keep_driver(b.ped, false)
                call("ENTITY::SET_ENTITY_AS_NO_LONGER_NEEDED", "buf->", handle_buf(b.ped))
                call("ENTITY::SET_VEHICLE_AS_NO_LONGER_NEEDED", "buf->", handle_buf(b.car))
            else
                delete(b.ped)
                delete(b.car)
            end
        end
        log("backup: released (" .. tostring(why) .. ")")
        if why ~= nil and not gone then
            hint("RADIO", b.unit .. ": Code 4, clearing the scene.", 5)
        end
    end

    function V.request_backup(me: string)
        if V.backup ~= nil then
            hint("RADIO", "Backup is already on the way.", 3)
            return
        end
        local now = M.clock()
        if now < V.backup_ready_at then
            hint("RADIO", string.format("Dispatch: all units are busy. Try again in %d s.", math.ceil(V.backup_ready_at - now)), 4)
            return
        end
        local model: string? = nil
        for m in V.police_models do
            model = m
            break
        end
        local x, y, z = pos(me)
        if model == nil or x == nil then
            hint("RADIO", "Dispatch: no unit available (drive near a police car once).", 5)
            return
        end
        local src = vehicle_of(me) or me
        local ok, fx, fy = call("ENTITY::GET_ENTITY_FORWARD_VECTOR", "h->v3", src)
        if not ok or type(fx) ~= "number" or type(fy) ~= "number" then
            fx, fy = 0, 1
        end
        local bx = (x :: number) - (fx :: number) * C.BACKUP_SPAWN_M
        local by = (y :: number) - (fy :: number) * C.BACKUP_SPAWN_M
        call("STREAMING::REQUEST_MODEL", "u64->", model)
        V.backup = { phase = "load", model = model, x = bx, y = by, z = (z :: number) + 0.5,
            h = math.atan2(-(fx :: number), fy :: number), t = 0, unit = pick(C.BACKUP_UNITS), task_t = 99 }
        V.backup_ready_at = now + C.BACKUP_COOLDOWN_S
        log(string.format("backup: requested, model %s at (%.0f, %.0f)", model, bx, by))
        hint("RADIO", "You: requesting backup at my location.", 4)
        V.say({ "j_enroute" })
    end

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

    local function drive_to(b: any, tx: number, ty: number, tz: number, fast: boolean)
        V.ai("pull", "TASK::TASK_VEHICLE_DRIVE_TO_COORD", "h,h,v3,f32,i32,u64,i32,f32,f32->",
            b.ped, b.car, tx, ty, tz, if fast then 30.0 else 20.0, 1, 0,
            if fast then C.STYLE_FLEE else C.STYLE_NORMAL, 6.0, 12.0)
    end

    -- every tick on duty
    function V.update_backup(me: string, dt: number)
        if V.want_backup then
            V.want_backup = false
            V.request_backup(me)
        end
        local b = V.backup
        if b == nil then
            return
        end
        b.t += dt
        if b.phase == "load" then
            local ok_l, loaded = call("STREAMING::HAS_MODEL_LOADED", "u64->b", b.model)
            if ok_l and loaded == true then
                local ok, taken = pcall(vise.native.call, "VISE::_CREATE_VEHICLE", "u64,v3,f32->i32", b.model, b.x, b.y, b.z, b.h)
                if ok and taken == 0 then
                    return
                end
                if ok and taken == 1 then
                    b.phase, b.t = "find_car", 0
                    return
                end
                log("backup: car refused: " .. tostring(taken))
            elseif b.t < 6 then
                return
            end
            V.release_backup(nil, true)
            hint("RADIO", "Dispatch: no unit available right now.", 4)
            return
        end
        if b.phase == "find_car" then
            local car = find_near(M.nearby_vehicles(me), b.model, b.x, b.y, 10, true)
            if car ~= nil then
                b.car = car
                call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", car, true, true)
                local ok, taken = pcall(vise.native.call, "VISE::_CREATE_PED", "u64,v3,f32->i32", C.GHOST_MODEL, b.x + 2.5, b.y, b.z, 0.0)
                if ok and taken == 1 then
                    b.phase, b.t = "find_ped", 0
                else
                    log("backup: officer refused: " .. tostring(taken))
                    V.release_backup(nil, true)
                    hint("RADIO", "Dispatch: no unit available right now.", 4)
                end
            elseif b.t > 6 then
                log("backup: car not found")
                V.release_backup(nil, true)
                hint("RADIO", "Dispatch: no unit available right now.", 4)
            end
            return
        end
        if b.phase == "find_ped" then
            local ped = find_near(V.nearby_peds(me), C.GHOST_MODEL, b.x, b.y, 8, false)
            if ped ~= nil and vehicle_of(ped) == nil then
                b.ped = ped
                call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", ped, true, true)
                call("ENTITY::SET_ENTITY_INVINCIBLE", "h,b->", ped, true)
                V.keep_driver(ped, true)
                call("PED::SET_PED_INTO_VEHICLE", "h,h,i32->", ped, b.car, -1)
                call("VEHICLE::SET_VEHICLE_ENGINE_ON", "h,b,b,b->", b.car, true, true, false)
                b.blip = follow_blip(b.car, C.COLOR_WHITE)
                b.phase, b.t, b.task_t = "lights", 0, 99
                log("backup: officer at the wheel")
                hint("RADIO", b.unit .. ": 10-4, en route to your location.", 5)
            elseif b.t > 6 then
                log("backup: officer not found")
                V.release_backup(nil, true)
                hint("RADIO", "Dispatch: no unit available right now.", 4)
            end
            return
        end
        if b.ped == nil or b.car == nil or not valid(b.ped) or not valid(b.car) or is_dead(b.ped) then
            V.release_backup(nil, true)
            return
        end
        if b.phase == "lights" then
            lights_on(b.car) -- a frame after the seat change
            b.phase = "drive"
            return
        end
        local d = dist_between(me, b.car)
        if d > C.BACKUP_FAR_M then
            V.release_backup("far away", true)
            return
        end
        local s = M.stop()
        if b.phase == "drive" then
            -- target: the suspect car in a pursuit, else the player
            local target = me
            local chase = s ~= nil and s.stage == "pursuit" and not s.foot
            if chase then
                target = s.vehicle
            end
            local td = dist_between(target, b.car)
            if not chase and td <= C.BACKUP_ARRIVE_M then
                call("VEHICLE::BRING_VEHICLE_TO_HALT", "h,f32,i32,b,b->", b.car, 8.0, 5, false, false)
                call("VEHICLE::SET_VEHICLE_HANDBRAKE", "h,b->", b.car, true)
                b.phase, b.t = "scene", 0
                log(string.format("backup: on scene after %.0f m drive", td))
                hint("RADIO", b.unit .. ": on scene.", 4)
                return
            end
            if b.t > C.BACKUP_GIVE_UP_S then
                V.release_backup("could not reach you", false)
                return
            end
            b.task_t += dt
            if b.task_t >= (if chase then 2 else 5) then
                b.task_t = 0
                local tx, ty, tz = pos(target)
                if tx ~= nil then
                    drive_to(b, tx :: number, ty :: number, tz :: number, chase or d > 150)
                end
            end
            return
        end
        if b.phase == "scene" then
            -- back on the road for a chase; else clear after a while or when the call ends
            if s ~= nil and s.stage == "pursuit" and not s.foot then
                call("VEHICLE::SET_VEHICLE_HANDBRAKE", "h,b->", b.car, false)
                b.phase, b.t, b.task_t = "drive", 0, 99
                hint("RADIO", b.unit .. ": joining the pursuit.", 4)
                return
            end
            if b.t > C.BACKUP_STAY_S or (s == nil and b.t > 20 and vehicle_of(me) ~= nil) then
                V.release_backup("done", false)
            end
        end
    end

    -- ---------------------------------------------------------------------
    -- Radio traffic
    -- ---------------------------------------------------------------------
    C.CHATTER = {
        "%s: 10-8, back in service.",
        "%s: show me 10-97 at the gas station on the highway.",
        "%s: running a plate, stand by.",
        "%s: traffic stop, white sedan, two occupants.",
        "%s: Code 4, one in custody.",
        "%s: 10-7 for meal break.",
        "%s: disregard, wrong vehicle.",
        "Dispatch: any unit near the marina, report of a loud party.",
        "Dispatch: be on the lookout for a red pickup, last seen southbound.",
        "%s: 10-15, en route to the station.",
        "Dispatch: %s, copy your last?",
        "%s: 10-4, clearing the scene.",
        "Dispatch: attention all units, the bridge is closed for repairs.",
        "%s: requesting a tow truck, two-car collision, no injuries.",
    }
    -- the voice clip of each line above: { "u", line number of the unit clips }, { "d", clip id } or { "dcopy" }
    C.CHATTER_CLIP = {
        { "u", 1 }, { "u", 2 }, { "u", 3 }, { "u", 4 }, { "u", 5 }, { "u", 6 }, { "u", 7 },
        { "d", "ch_d1" }, { "d", "ch_d2" }, { "u", 8 }, { "dcopy" }, { "u", 9 }, { "d", "ch_d3" }, { "u", 10 },
    }
    C.CHATTER_MIN_S, C.CHATTER_MAX_S = 70, 160
    V.chatter_t = 90.0
    V.radio_chatter = vise.storage.get("radio_chatter") ~= false

    function V.update_chatter(dt: number)
        if not V.radio_chatter then
            return
        end
        V.chatter_t -= dt
        if V.chatter_t > 0 then
            return
        end
        V.chatter_t = C.CHATTER_MIN_S + rand() * (C.CHATTER_MAX_S - C.CHATTER_MIN_S)
        local s = M.stop()
        if s ~= nil and (s.stage == "pursuit" or s.stage == "stopped") then
            return -- the channel stays clear for the player
        end
        local i = math.floor(rand() * #C.CHATTER) + 1
        local ui = math.floor(rand() * #C.BACKUP_UNITS) + 1
        hint("RADIO", (string.gsub(C.CHATTER[i], "%%s", C.BACKUP_UNITS[ui])), 5)
        -- spoken too (clips made by tools/make_dispatch_voice.py: other units and dispatch)
        local c = C.CHATTER_CLIP[i]
        if c ~= nil and V.say ~= nil then
            local id = if c[1] == "u" then string.format("ch_u%d_%d", ui, c[2])
                elseif c[1] == "dcopy" then string.format("ch_dcopy_%d", ui) else c[2]
            V.say({ id }, true)
        end
    end

    -- the player's codes from the F4 menu
    C.CODES = {
        copy = { text = "You: 10-4, copy.", voice = { "j_clear" } },
        code4 = { text = "You: Code 4, scene is safe. No further units needed.", voice = { "j_clear" } },
        inservice = { text = "You: 10-8, back in service.", voice = { "j_on_duty" } },
        status = { text = "You: dispatch, show me status?", voice = nil },
    }
    function V.radio_code(id: string)
        local c = C.CODES[id]
        if c == nil then
            return
        end
        hint("RADIO", c.text, 4)
        if c.voice ~= nil then
            V.say(c.voice)
        end
        if id == "code4" and V.backup ~= nil then
            V.release_backup("code 4", false)
        elseif id == "status" then
            local s = M.stop()
            local what = if s ~= nil then "on a call, " .. string.lower(s.kind.title or "call")
                elseif V.respond ~= nil then "en route to " .. V.respond.place.name
                else "available"
            hint("RADIO", "Dispatch: copy, you show " .. what .. ".", 5)
        end
    end
end
