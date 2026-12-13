-- Leonida Patrol: patrol car shop at one fixed place (v4, 2026-12-12, untested in game).
-- One place is enough: the prompt and the car share it. While the shop is open the player is hidden and held still, so it
-- does not matter where he stands; taking a car puts him at the wheel. LB / RB brings the next model, A buys /
-- customizes it, X takes a car that is yours, B leaves. Park your own patrol car near the shop and it is the car on
-- show: you change the car you drive instead of getting a new one. Other models are spawned and deleted again.
-- A spawned car is an ordinary one of its model; V.shop_dress (shop module) gives it the police parts.
-- Each model has a price and a rank (XP), by its place in the list of models the mod has learned (V.police_models).
-- SET_ENTITY_VISIBLE / SET_ENTITY_COLLISION / SET_ENTITY_COORDS_NO_OFFSET / SET_PED_INTO_VEHICLE (verified).
-- Natives: CAMERA::CREATE_CAMERA_WITH_PARAMS / SET_CAM_COORD / SET_CAM_ROT / SET_CAM_ACTIVE / RENDER_SCRIPT_CAMS /
-- DESTROY_CAM (verified; rotations in RADIANS), ENTITY::FREEZE_ENTITY_POSITION, GET_ENTITY_FORWARD_VECTOR,
-- V.delete_entity (main script), VISE::_CREATE_VEHICLE (heading in RADIANS).
-- Part of leonida_patrol.luau; the main script calls the returned function once.

return function(M: any)
    local C: any, V: any = M.C, M.V
    local log, hint, call, pos, valid = M.log, M.hint, M.call, M.pos, M.valid
    local vehicle_of, is_dead, driver_of = M.vehicle_of, M.is_dead, M.driver_of
    local nearby_vehicles = M.nearby_vehicles

    C.SHOW_CAM_HASH = 0x19286A9 -- joaat("DEFAULT_SCRIPTED_CAMERA")
    -- The fixed place: { x, y, z, h }, h in RADIANS, the way the cars look. F4 page Places, "Put the patrol car shop here"
    -- saves your own, which comes first. C.SHOP_DOOR { x, y, z } only if the prompt has to be somewhere else.
    C.SHOP_DOOR = nil :: any
    C.SHOP_SPOT = { x = -2744.37, y = -6239.94, z = 4.07, h = -2.306 } :: any -- Key Lento police department (in game)
    C.SHOP_OWN_M = 25 -- your own patrol car within this distance of the place is the car on show
    C.SHOP_PROMPT_M = 40 -- the prompt at the door exists within this distance
    C.SHOP_CLEAR_M = 3.5 -- nothing else may stand this close to the car spot
    C.SHOP_LOAD_S = 10 -- a car that is not there after this long will not come
    -- short model -> offer; a model that is not listed gets the next free step of C.SHOP_OTHER
    C.SHOP_CARS = {
        D879B1C4 = { name = "VAPID MONTAGNE", price = 300, xp = 0 },
        ["3FEF4C16"] = { name = "VAPID LOWLINE", price = 500, xp = 250 },
    }
    C.SHOP_OTHER = { { price = 800, xp = 750 }, { price = 1200, xp = 1500 }, { price = 2000, xp = 3000 } }
    C.SHOW_INPUT_DELAY_S = 0.7 -- the A press that picked the menu row must not buy

    V.show = nil :: any -- { me, cam, models, idx, car, phase, wait, spot, t, note, shop, own }
    V.show_back = nil :: any -- { me, t }: the player is shown again in t seconds
    V.want_showroom = false
    V.fav_model = vise.storage.get("fav_police_model") -- the model you bought last

    local function rank_name(xp_needed: number): string
        local name = C.RANKS[1].name
        for _, r in C.RANKS do
            if r.xp <= xp_needed then
                name = r.name
            end
        end
        return name
    end

    local function short(model: string): string
        return string.upper(string.sub(model, -8))
    end

    -- name, price and rank of a model
    local function offer_of(model: string): any
        local fixed = C.SHOP_CARS[short(model)]
        if fixed ~= nil then
            return fixed
        end
        local others: { string } = {}
        for m in V.police_models do
            if C.SHOP_CARS[short(m)] == nil then
                table.insert(others, short(m))
            end
        end
        table.sort(others)
        local at = table.find(others, short(model)) or 1
        local step = C.SHOP_OTHER[math.min(at, #C.SHOP_OTHER)]
        return { name = string.format("PATROL CAR %d", at + 2), price = step.price, xp = step.xp }
    end
    V.shop_offer = offer_of

    -- ---------------------------------------------------------------------
    -- The place
    -- ---------------------------------------------------------------------
    V.shop_spot = vise.storage.get("shop_spot")
    V.shop_set_want = false -- F4 button, done on the tick
    V.shop_blip = nil :: any
    V.shop_prompt = nil :: any
    V.shop_place_t = 0.0

    local function spot_of(): any
        local p = V.shop_spot or C.SHOP_SPOT
        return if type(p) == "table" and type(p.x) == "number" then p else nil
    end
    local function door_of(): any
        return C.SHOP_DOOR or spot_of()
    end
    function V.shop_ready(): boolean
        return spot_of() ~= nil
    end

    local function drop_prompt()
        if V.shop_prompt ~= nil then
            pcall(function()
                V.shop_prompt:remove()
            end)
        end
        V.shop_prompt = nil
    end

    function V.shop_place_unload()
        drop_prompt()
        if V.shop_blip ~= nil then
            M.GameUI.remove_blip(V.shop_blip)
            V.shop_blip = nil
        end
    end

    -- locker room row: the way to the shop
    function V.shop_route()
        local d = door_of()
        if d == nil then
            hint("PATROL CAR SHOP", "The shop has no place yet: F4, Leonida Patrol: Places, \"Put the patrol car shop here\".", 7)
            return
        end
        -- Expanded edition: close enough to the shop, the row opens it right away
        -- (before, the locker row only ever set a route, even at the shop itself)
        local me = M.player()
        local x, y = nil, nil
        if me ~= nil then
            x, y = pos(me)
        end
        local sp = spot_of()
        if x ~= nil and sp ~= nil and V.show == nil and (x - sp.x) ^ 2 + ((y :: number) - sp.y) ^ 2 < 60 ^ 2 then
            V.want_showroom = true
            return
        end
        V.set_route(d.x, d.y, d.z)
        local miles = if x ~= nil then math.sqrt((x - d.x) ^ 2 + ((y :: number) - d.y) ^ 2) / 1609.34 else nil
        local far = if miles ~= nil then string.format(" (%.1f mi)", miles) else ""
        hint("PATROL CAR SHOP", "The shop is the white marker on your map" .. far .. ". Drive there on duty, get out and use the PATROL CAR SHOP prompt.", 8)
    end

    -- every tick, on and off duty
    function V.update_shop_place(me: string, dt: number)
        if V.shop_set_want then
            V.shop_set_want = false
            local x, y, z = pos(me)
            local ok, fx, fy = call("ENTITY::GET_ENTITY_FORWARD_VECTOR", "h->v3", me)
            if x ~= nil and ok and type(fx) == "number" and type(fy) == "number" then
                local p = { x = x, y = y, z = z, h = math.atan2(-fx, fy) }
                V.shop_spot = p
                vise.storage.set("shop_spot", p)
                log(string.format("shop place: { x = %.2f, y = %.2f, z = %.2f, h = %.3f }", x, y :: number, z :: number, p.h))
                hint("PATROL CAR SHOP", "The shop is here now. Cars look the way you look.", 5)
                if V.shop_blip ~= nil then
                    M.GameUI.remove_blip(V.shop_blip)
                    V.shop_blip = nil
                end
                drop_prompt()
            end
        end
        V.shop_place_t -= dt
        if V.shop_place_t > 0 then
            return
        end
        V.shop_place_t = 1.0
        local d = door_of()
        local x, y = pos(me)
        if d == nil or x == nil then
            return
        end
        if V.shop_blip == nil then
            V.shop_blip = M.GameUI.blip({ coords = { x = d.x, y = d.y, z = d.z }, style = C.BLIP_STYLE_WAYPOINT, color = C.COLOR_WHITE })
        end
        local near = (d.x - x) ^ 2 + (d.y - (y :: number)) ^ 2 < C.SHOP_PROMPT_M ^ 2
        if not near or not M.on_duty() or V.show ~= nil or vehicle_of(me) ~= nil then
            drop_prompt()
        elseif V.shop_prompt == nil or not V.shop_prompt:exists() then
            local pr, err = M.GameUI.prompt_at(d.x, d.y, d.z, "PATROL CAR SHOP", function()
                V.want_showroom = true
            end)
            if pr == nil then
                log("shop prompt: " .. tostring(err))
            end
            V.shop_prompt = pr
        end
    end

    -- aims the camera at the car spot (diagonally in front of it)
    -- view = { forward, right, up }: the shop looks at one part and keeps the car right of its panel
    local function aim(s: any, _car: string?, view: any?): boolean
        local px, py, pz = s.spot.x, s.spot.y, s.spot.z - 0.5 -- the spot is saved at the player's hips
        local fx, fy = -math.sin(s.spot.h), math.cos(s.spot.h)
        local rx, ry = fy, -fx
        local vf, vr, vu = 7, 4, 1.6
        if view ~= nil then
            vf, vr, vu = view[1], view[2], view[3]
        end
        local cx, cy, cz = px + fx * vf + rx * vr, py + fy * vf + ry * vr, pz + vu
        local dx, dy, dz = px - cx, py - cy, (pz + 0.9) - cz
        if view ~= nil then
            local len = math.max(0.1, math.sqrt(dx * dx + dy * dy))
            dx, dy = dx - dy / len * 1.7, dy + dx / len * 1.7 -- aim left of the car
        end
        local yaw = math.atan2(-dx, dy)
        local pitch = math.atan2(dz, math.sqrt(dx * dx + dy * dy))
        if s.cam == nil then
            local ok_c, cam = call("CAMERA::CREATE_CAMERA_WITH_PARAMS", "u32,v3,v3,f32,b,i32->i32",
                C.SHOW_CAM_HASH, cx, cy, cz, pitch, 0.0, yaw, 45.0, true, 2)
            if not ok_c or type(cam) ~= "number" or cam <= 0 then
                log("showroom: camera refused: " .. tostring(cam))
                return false
            end
            s.cam = cam
            call("CAMERA::SET_CAM_ACTIVE", "i32,b->", cam, true)
            call("CAMERA::RENDER_SCRIPT_CAMS", "b,b,i32,b,b,i32->", true, true, 800, true, false, 0)
        else
            call("CAMERA::SET_CAM_COORD", "i32,v3,b->", s.cam, cx, cy, cz, false)
            call("CAMERA::SET_CAM_ROT", "i32,v3,i32,b->", s.cam, pitch, 0.0, yaw, 2, false)
        end
        return true
    end
    V.show_aim = aim

    -- ---------------------------------------------------------------------
    -- The car on show
    -- ---------------------------------------------------------------------
    -- hidden = not drawn, nothing bumps into it, held in place (the player while the shop is open, your own car while
    -- another model is on show)
    local function hide(ent: string, on: boolean)
        call("ENTITY::SET_ENTITY_VISIBLE", "h,b->", ent, not on)
        call("ENTITY::SET_ENTITY_COLLISION", "h,b,b,b->", ent, not on, not on, false)
        call("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", ent, on)
    end
    -- Finished shop cars are kept: one per model, hidden while it is not on show, so switching back to it is instant.
    -- (Building one costs about 110 part changes = a hitch, and the game does not let us delete cars, 2026-12-12.)
    -- short model -> { car, look }. Storage "shop_pool" (handles as hex) finds them again after a script reload.
    V.shop_pool = nil :: any
    C.SHOP_STASH_M = 80 -- they wait this far below the shop while it is closed
    local function save_pool()
        local out: { [string]: string } = {}
        for key, p in V.shop_pool do
            out[key] = V.hex(p.car)
        end
        vise.storage.set("shop_pool", out)
    end
    local function load_pool()
        V.shop_pool = {}
        local saved = vise.storage.get("shop_pool")
        if type(saved) ~= "table" then
            return
        end
        for key, text in saved do
            local car = if type(text) == "string" then V.unhex(text) else nil
            if car ~= nil and valid(car) and driver_of(car) == nil then
                local ok, m = call("ENTITY::GET_ENTITY_MODEL", "h->u64", car)
                if ok and type(m) == "string" and short(m) == key then
                    V.shop_pool[key] = { car = car, look = nil }
                    V.unlocked[car], V.shop_touched[car] = true, true
                end
            end
        end
    end
    local function is_pooled(car: string): boolean
        for _, p in V.shop_pool or {} do
            if p.car == car then
                return true
            end
        end
        return false
    end
    V.shop_is_stashed = is_pooled -- other modules must not take these for parked patrol cars

    V.shop_gone = {} :: { [string]: number } -- deleted cars -> seconds until we look whether they are really gone
    V.shop_stuck = {} :: { [string]: boolean } -- did not go: hidden, and they never block the car spot
    local function drop_car(s: any)
        local car = s.car
        s.car = nil
        if car ~= nil and valid(car) and not (s.own ~= nil and s.own.car == car) then
            hide(car, true) -- out of sight at once
            if not is_pooled(car) then
                local ok, err = V.delete_entity(car)
                if not ok then
                    log("showroom: delete failed: " .. tostring(err))
                end
                V.shop_gone[car] = 3.0 -- checked by V.shop_settle
            end
        end
        if s.asked ~= nil then
            call("STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED", "u64->", s.asked)
            s.asked = nil
        end
    end
    local function near_spot(s: any, veh: string, r: number): boolean
        local x, y = pos(veh)
        return x ~= nil and (x - s.spot.x) ^ 2 + ((y :: number) - s.spot.y) ^ 2 < r * r
    end
    local function model_of(car: string): string?
        local ok, m = call("ENTITY::GET_ENTITY_MODEL", "h->u64", car)
        return if ok and type(m) == "string" then m else nil
    end

    local function put(car: string, x: number, y: number, z: number, h: number)
        call("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", "h,v3,b,b,b,f32->", car, x, y, z, false, false, false, 0.0)
        call("ENTITY::SET_ENTITY_HEADING", "h,f32->", car, math.deg(h)) -- degrees, as the garage does
    end
    local function own_home(s: any)
        local own = s.own
        s.own = nil
        if own ~= nil and valid(own.car) then
            put(own.car, own.x, own.y, own.z, own.h)
            hide(own.car, false)
            call("VEHICLE::SET_VEHICLE_ON_GROUND_PROPERLY", "h,b,i32,b->b", own.car, false, 0, false)
        end
    end

    -- your patrol car, when it stands near the shop. Second value: why the shop cannot open
    local function find_own(spot: any): (any, string?)
        local car = V.my_car
        if car == nil or not valid(car) then
            local ok, last = call("PLAYER::GET_PLAYERS_LAST_VEHICLE", "->h") -- V.my_car is forgotten on a script reload
            car = if ok and valid(last) then last else nil
        end
        if car == nil then
            return nil, nil
        end
        local model = model_of(car)
        local x, y, z = pos(car)
        if is_pooled(car) or model == nil or x == nil or not V.police_models[model] or not V.owned_models[model] then
            return nil, nil
        end
        local d2 = (x - spot.x) ^ 2 + ((y :: number) - spot.y) ^ 2
        if d2 > C.SHOP_OWN_M ^ 2 then
            return nil, nil
        end
        local g = V.ghost
        if g ~= nil and g.veh == car then
            V.drop_ghost("car shop") -- the hidden driver that keeps the lights on
        elseif driver_of(car) ~= nil then
            return nil, "Somebody sits in your patrol car."
        end
        for seat = 0, 2 do
            local ok, free = call(C.SEAT_FREE_NATIVE, "h,i32->b", car, seat)
            if ok and free ~= true then
                return nil, "Somebody sits in your patrol car. Let them out first."
            end
        end
        local ok, fx, fy = call("ENTITY::GET_ENTITY_FORWARD_VECTOR", "h->v3", car)
        local h = if ok and type(fx) == "number" and type(fy) == "number" then math.atan2(-fx, fy) else spot.h
        return { car = car, model = model, x = x, y = y, z = z, h = h }, nil
    end

    -- starts loading the model at s.idx; the car appears a moment later (see load_step)
    local function bring_model(s: any)
        drop_car(s)
        s.phase, s.wait, s.note = "load", 0.0, nil
        local own = s.own
        if own ~= nil and valid(own.car) then
            hide(own.car, true)
            if own.model == s.models[s.idx] then
                s.phase = "own"
                return
            end
        end
        local kept = V.shop_pool[short(s.models[s.idx])]
        if kept ~= nil then
            if valid(kept.car) and driver_of(kept.car) == nil then
                s.phase = "pool"
                return
            end
            V.shop_pool[short(s.models[s.idx])] = nil
            save_pool()
        end
        s.asked = s.models[s.idx]
        call("STREAMING::REQUEST_MODEL", "u64->", s.asked)
    end

    local function fail(s: any, note: string, why: string)
        log("showroom: no car: " .. why)
        drop_car(s)
        s.phase, s.note = "failed", note
    end

    local function load_step(me: string, dt: number, s: any)
        s.wait += dt
        local model = s.models[s.idx]
        if s.phase == "own" then
            local own = s.own
            if own == nil or not valid(own.car) then
                fail(s, "Your car is gone. Try the next one.", "own car vanished")
            elseif s.wait >= 0.4 and s.car == nil then -- the car before needs a moment to be gone
                s.car = own.car
                V.shop_touched[own.car] = true
                put(own.car, s.spot.x, s.spot.y, s.spot.z + 0.3, s.spot.h)
                hide(own.car, false)
            elseif s.wait >= 1.2 then
                call("VEHICLE::SET_VEHICLE_ON_GROUND_PROPERLY", "h,b,i32,b->b", own.car, false, 0, false)
                call("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", own.car, true)
                s.phase = "ready"
                log("showroom: your own car is on show, model " .. model)
            end
            return
        end
        if s.phase == "pool" then
            local kept = V.shop_pool[short(model)]
            if kept == nil or not valid(kept.car) then
                fail(s, "The car is gone. Try the next one.", "kept car vanished")
            elseif s.car == nil then
                s.car = kept.car
                put(kept.car, s.spot.x, s.spot.y, s.spot.z + 0.3, s.spot.h)
                hide(kept.car, false)
                call("VEHICLE::SET_VEHICLE_DOORS_LOCKED", "h,i32->", kept.car, 2)
            elseif s.wait >= 0.5 then
                call("VEHICLE::SET_VEHICLE_ON_GROUND_PROPERLY", "h,b,i32,b->b", kept.car, false, 0, false)
                call("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", kept.car, true)
                if kept.look ~= V.shop_looks[short(model)] then
                    kept.look = V.shop_looks[short(model)]
                    V.shop_apply(kept.car)
                end
                s.phase = "ready"
            end
            return
        end
        if s.phase == "load" then
            if s.wait > C.SHOP_LOAD_S then
                fail(s, "The car did not arrive. Try the next one.", "model " .. model .. " did not load")
                return
            end
            local ok_l, loaded = call("STREAMING::HAS_MODEL_LOADED", "u64->b", model)
            if s.wait < 0.4 or not ok_l or loaded ~= true then
                return -- the car before needs a moment to be gone, too
            end
            s.known = {}
            for _, veh in nearby_vehicles(me) do
                s.known[veh] = true
                if near_spot(s, veh, C.SHOP_CLEAR_M) and not V.shop_stuck[veh] and V.shop_gone[veh] == nil and not is_pooled(veh) and not (s.own ~= nil and s.own.car == veh) then
                    fail(s, "A car is parked in the way. Move it and come back.", "spot blocked")
                    return
                end
            end
            local ok, taken = pcall(vise.native.call, "VISE::_CREATE_VEHICLE", "u64,v3,f32->i32",
                model, s.spot.x, s.spot.y, s.spot.z + 0.3, s.spot.h)
            if ok and taken == 0 then
                return -- the queue is busy: again next tick
            end
            if not ok or taken ~= 1 then
                fail(s, "The car did not arrive. Try the next one.", "create said " .. tostring(taken))
                return
            end
            s.phase, s.wait = "find", 0.0
        elseif s.phase == "find" then
            if s.wait > C.SHOP_LOAD_S then
                fail(s, "The car did not arrive. Try the next one.", "created, but not found near the spot")
                return
            end
            for _, veh in nearby_vehicles(me) do
                if not s.known[veh] and near_spot(s, veh, 6) and model_of(veh) == model then
                    s.car, s.phase, s.wait = veh, "settle", 0.0
                    V.unlocked[veh] = true -- the door lock is ours, not update_police_cars'
                    V.shop_touched[veh] = true -- never learn police parts from it
                    call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", veh, true, true)
                    call("VEHICLE::SET_VEHICLE_DOORS_LOCKED", "h,i32->", veh, 2)
                    return
                end
            end
        elseif not valid(s.car) then
            fail(s, "The car is gone. Try the next one.", "car vanished in phase " .. s.phase)
        elseif s.phase == "settle" then
            if s.wait < 1.0 then
                return -- its parts need a moment, and it drops onto its wheels
            end
            call("VEHICLE::SET_VEHICLE_ON_GROUND_PROPERLY", "h,b,i32,b->b", s.car, false, 0, false)
            call("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", s.car, true)
            s.dress = V.shop_dress(s.car, model)
            s.phase = "dress"
        elseif s.phase == "dress" then
            if V.shop_dress_step(s.dress) then
                s.note = s.dress.note
                s.phase = "look"
            end
        elseif s.phase == "look" then
            V.shop_apply(s.car) -- the look you paid for, if any (a tick of its own: step budget)
            V.shop_pool[short(model)] = { car = s.car, look = V.shop_looks[short(model)] }
            save_pool()
            s.phase = "ready"
            log("showroom: car ready, model " .. model)
        end
    end

    -- keep: the car on show is taken. now: show the player at once (unload), else after the car has had time to go
    function V.close_showroom(keep: boolean?, now: boolean?)
        local s = V.show
        if s == nil then
            return
        end
        V.show = nil
        if s.shop ~= nil then
            V.shop_revert(s) -- the car stays in the world: nobody paid for these changes
        end
        s.shop = nil
        if keep then
            s.car = nil
        else
            drop_car(s)
            own_home(s)
        end
        for _, p in V.shop_pool do
            if valid(p.car) and p.car ~= V.my_car then
                hide(p.car, true)
                put(p.car, s.spot.x, s.spot.y, s.spot.z - C.SHOP_STASH_M, s.spot.h)
            end
        end
        log(string.format("showroom: slowest tick while browsing %.0f ms, building %.0f ms (%d ticks), usual %.0f ms",
            s.lag_ready * 1000, s.lag_build * 1000, s.build_n, if s.usual_n > 0 then s.usual / s.usual_n * 1000 else 0))
        local slow: { string } = {}
        for phase, note in s.slow do
            table.insert(slow, string.format("%s %d x, up to %.0f ms", phase, note.n, note.max * 1000))
        end
        if #slow > 0 then
            log("showroom: slow ticks by step: " .. table.concat(slow, "; "))
        end
        if s.cam ~= nil then
            call("CAMERA::RENDER_SCRIPT_CAMS", "b,b,i32,b,b,i32->", false, true, 600, true, false, 0)
            call("CAMERA::SET_CAM_ACTIVE", "i32,b->", s.cam, false)
            call("CAMERA::DESTROY_CAM", "i32,b->", s.cam, false)
        end
        V.show_back = { me = s.me, t = if keep or now then 0 else 0.5 }
        if keep or now then
            V.shop_settle(0)
        end
        log("showroom: closed" .. (if keep then ", the player took the car" else ""))
    end

    -- every tick, on and off duty: the hidden player comes back
    function V.shop_settle(dt: number)
        for car, t in V.shop_gone do
            if not valid(car) then
                V.shop_gone[car] = nil
            elseif t > dt then
                V.shop_gone[car] = t - dt
            else
                V.shop_gone[car] = nil
                V.shop_stuck[car] = true
                log("showroom: a car could not be deleted, moved away and left to the game")
                hide(car, true)
                local spot = spot_of()
                if spot ~= nil then
                    put(car, spot.x + 250, spot.y + 250, spot.z - 40, 0) -- the game clears cars out of sight
                end
                call("ENTITY::SET_VEHICLE_AS_NO_LONGER_NEEDED", "buf->", M.handle_buf(car))
            end
        end
        local go = V.start_car
        if go ~= nil then
            go.t -= dt
            if go.t <= 0 then
                V.start_car = nil
                if valid(go.car) then
                    V.engine_start(go.car)
                end
            end
        end
        local b = V.show_back
        if b == nil then
            return
        end
        b.t -= dt
        if b.t <= 0 then
            V.show_back = nil
            if valid(b.me) then
                hide(b.me, false)
            end
        end
    end

    -- the car on show becomes the player's car: open, marked, the player at the wheel
    function V.take_show_car(me: string, s: any)
        local car = s.car
        if car == nil or not valid(car) then
            return
        end
        local own, old = s.own, V.my_car
        if own ~= nil and own.car ~= car then
            s.car = own.car -- your last car is hidden on the same spot: the new one takes its place
            s.own = nil
            drop_car(s)
        elseif own == nil and old ~= nil and old ~= car and valid(old) and driver_of(old) == nil then
            call("VEHICLE::SET_VEHICLE_DOORS_LOCKED", "h,i32->", old, 2)
            call("ENTITY::SET_VEHICLE_AS_NO_LONGER_NEEDED", "buf->", M.handle_buf(old)) -- the game may clear the last one
        end
        s.car = car
        for key, p in V.shop_pool do
            if p.car == car then
                V.shop_pool[key] = nil -- it is the player's now
                save_pool()
            end
        end
        V.my_car = car
        V.fav_model = s.models[s.idx]
        vise.storage.set("fav_police_model", V.fav_model)
        call("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", car, false)
        call("VEHICLE::SET_VEHICLE_DOORS_LOCKED", "h,i32->", car, 1)
        V.close_showroom(true)
        if V.mark_car ~= nil then
            V.mark_car(me, car)
        end
        call("PED::SET_PED_INTO_VEHICLE", "h,h,i32->", me, car, -1)
        V.start_car = { car = car, t = 1.0 } -- the seat change shows a moment later
        hint("PATROL CAR SHOP", string.format("Your patrol car is ready. $%d left.", V.pay), 6)
    end

    local function open(me: string)
        if V.show ~= nil then
            return
        end
        if vehicle_of(me) ~= nil then
            hint("PATROL CAR SHOP", "Get out of the car first.", 4)
            return
        end
        local spot = spot_of()
        local x, y = pos(me)
        if spot == nil or x == nil then
            V.shop_route()
            return
        end
        local d2 = (x - spot.x) ^ 2 + ((y :: number) - spot.y) ^ 2
        if d2 > 60 ^ 2 then
            V.shop_route() -- too far away: the car would not be found
            return
        end
        if V.shop_pool == nil then
            load_pool()
        end
        local own, why = find_own(spot)
        if why ~= nil then
            hint("PATROL CAR SHOP", why, 5)
            return
        end
        local models: { string } = {}
        for m in V.police_models do
            table.insert(models, m)
        end
        table.sort(models, function(a: string, b: string): boolean
            local pa, pb = offer_of(a).price, offer_of(b).price
            return if pa ~= pb then pa < pb else a < b
        end)
        if #models == 0 then
            hint("PATROL CAR SHOP", "No patrol car model known yet: drive near a police car once.", 6)
            return
        end
        local s: any = { me = me, cam = nil, models = models, idx = 1, car = nil, t = 0, spot = spot, own = own,
            slow = {}, lag_ready = 0.0, lag_build = 0.0, build_n = 0, usual = 0.0, usual_n = 0 }
        for i, m in models do
            if m == (if own ~= nil then own.model else V.fav_model) then
                s.idx = i
            end
        end
        if not aim(s) then
            hint("PATROL CAR SHOP", "The camera could not be created.", 5)
            return
        end
        V.show_back = nil
        hide(me, true)
        V.show = s
        drop_prompt()
        bring_model(s)
        log(string.format("showroom: open, %d model(s), camera %d", #models, s.cam))
    end

    local function buy(me: string, s: any)
        local model = s.models[s.idx]
        if V.owned_models[model] then
            V.shop_start(s, s.car, model)
            return
        end
        local offer = offer_of(model)
        local name = offer.name
        if M.xp() < offer.xp then
            s.note = string.format("You need the rank %s.", rank_name(offer.xp))
            return
        end
        if V.pay < offer.price then
            s.note = string.format("Not enough duty pay: $%d missing.", offer.price - V.pay)
            return
        end
        if not V.charge(offer.price, name) then
            return
        end
        V.own_model(model)
        V.unlocked[s.car] = true -- own_model forgot all cars; this one stays locked until it is taken
        log("showroom: bought " .. name .. " model " .. model)
        V.shop_start(s, s.car, model) -- it is yours: straight on to its equipment
    end

    local function step(me: string, dt: number, s: any)
        s.t += dt
        local raw = V.shop_raw or dt
        if s.phase == "ready" then
            s.usual += raw
            s.usual_n += 1
            s.lag_ready = math.max(s.lag_ready, raw)
        else
            s.lag_build = math.max(s.lag_build, raw)
            s.build_n += 1
            if raw >= 0.08 then -- which step hitches (VISE reports at most 250 ms per tick)
                local note = s.slow[s.phase] or { n = 0, max = 0.0 }
                note.n += 1
                note.max = math.max(note.max, raw)
                s.slow[s.phase] = note
            end
        end
        if s.shop ~= nil then
            V.shop_step(me, dt, s)
            return
        end
        local loading = s.phase ~= "ready" and s.phase ~= "failed"
        if loading then
            load_step(me, dt, s)
        elseif s.phase == "ready" and (not valid(s.car) or driver_of(s.car) ~= nil) then
            fail(s, "The car is gone. Try the next one.", "car vanished or driven off")
            return
        end
        if s.t < C.SHOW_INPUT_DELAY_S then
            return
        end
        local inp = vise.input
        if inp.pad_just_pressed("B") or inp.just_pressed("BACKSPACE") then
            V.close_showroom(false)
            return
        end
        if loading then
            return
        end
        local nxt = inp.pad_just_pressed("RB") or inp.just_pressed("RIGHT")
        local prv = inp.pad_just_pressed("LB") or inp.just_pressed("LEFT")
        if (nxt or prv) and (#s.models > 1 or s.phase == "failed") then
            s.idx = if nxt then s.idx % #s.models + 1 else (s.idx - 2) % #s.models + 1
            bring_model(s)
        elseif s.phase ~= "ready" then
            return
        elseif inp.pad_just_pressed("A") or inp.just_pressed("ENTER") then
            buy(me, s)
        elseif (inp.pad_just_pressed("X") or inp.just_pressed("SPACE")) and V.owned_models[s.models[s.idx]] then
            V.take_show_car(me, s)
        end
    end

    -- every tick on duty
    function V.update_showroom(me: string, dt: number)
        V.shop_scan(me, dt)
        if V.want_showroom then
            V.want_showroom = false
            local ok, err = pcall(open, me)
            if not ok then
                log("showroom: open failed: " .. tostring(err))
                V.close_showroom(false)
            end
        end
        local s = V.show
        if s == nil then
            return
        end
        if is_dead(me) or vehicle_of(me) ~= nil then
            V.close_showroom(false)
            return
        end
        local ok, err = pcall(step, me, dt, s)
        if not ok then
            log("showroom: error, closing: " .. tostring(err))
            V.close_showroom(false)
            hint("PATROL CAR SHOP", "The shop closed after an error.", 4)
        end
    end

    -- The panel in the game's own look (UI kit, called from V.kit_hud).
    function V.draw_showroom_kit()
        local s = V.show
        if s == nil then
            return
        end
        if s.shop ~= nil then
            V.draw_shop_kit(s.shop)
            return
        end
        local model = s.models[s.idx]
        local offer = offer_of(model)
        local locked = M.xp() < offer.xp
        local UI = V.UI
        local Draw = UI.draw
        local cx = Draw.width() / 2
        local top = Draw.height() - 330
        V.draw_shade("mid", cx - 520, 1040, top - 40, top + 250, 0.7)
        local kicker = string.format("PATROL CAR SHOP  ·  %d / %d", s.idx, #s.models)
        local kw = V.draw_chip(kicker, 0, 0, 13, C.HUD_CHIP_BLUE, false, true)
        V.draw_chip(kicker, cx - kw / 2, top, 13, C.HUD_CHIP_BLUE, false)
        UI.text(offer.name, cx, top + 54, { size = Draw.cap_size(34, "condensed"),
            face = "condensed", capline = true, tracking = 1.0, align = "center" })
        local price = string.format("$%d", offer.price)
        local rank = "RANK  " .. string.upper(rank_name(offer.xp))
        local csize = Draw.cap_size(18, "condensed")
        UI.text(price .. "     ·     " .. rank, cx, top + 112, { size = csize, face = "condensed", capline = true,
            tracking = 1.4, align = "center", color = if locked then C.HUD_RED else C.HUD_SOFT })
        local owned = V.owned_models[model] == true
        local state = if s.own ~= nil and s.own.model == model then "YOUR CAR" elseif owned then "YOURS" elseif locked then "LOCKED" else string.format("YOU HAVE $%d", V.pay)
        UI.text(state, cx, top + 146, { size = csize, face = "condensed", capline = true, tracking = 1.4,
            align = "center", color = if locked and not owned then C.HUD_RED else { 120, 220, 150, 1 } })
        local psize = Draw.cap_size(15, "plain")
        local keys = if s.phase == "failed" then "LB / RB  next car      B  leave"
            elseif s.phase ~= "ready" then "The car is on its way...      B  leave"
            elseif owned then "LB / RB  next car      A  customize      X  take it      B  leave"
            else "LB / RB  next car      A  buy      B  leave"
        if s.note ~= nil then
            UI.text(s.note, cx, top + 232, { size = psize, capline = true, align = "center", color = { 255, 190, 120, 1 } })
        end
        UI.text(keys, cx, top + 200, { size = psize, capline = true,
            align = "center", color = C.HUD_SOFT })
    end

    -- plain overlay panel, only when the kit HUD is off
    function V.draw_showroom()
        local s = V.show
        if s == nil or (V.kit_hud_on and not V.hud_failed and V.UI ~= nil) then
            return
        end
        if s.shop ~= nil then
            V.draw_shop_plain(s.shop)
            return
        end
        local model = s.models[s.idx]
        local offer = offer_of(model)
        local vw, vh = vise.ui.viewport_size()
        if vw <= 0 then
            vw, vh = 1920, 1080
        end
        local x0, y0 = math.floor((vw - 520) / 2), vh - 170
        vise.ui.draw_rect(x0, y0, 520, 110, 0.03, 0.04, 0.055, 0.82, 10)
        vise.ui.draw_text(x0 + 20, y0 + 14, string.format("%s   ·   $%d   ·   rank %s", offer.name, offer.price,
            rank_name(offer.xp)), 0.95, 0.957, 0.969, 1)
        vise.ui.draw_text(x0 + 20, y0 + 70, "LB / RB next car   ·   A buy / customize   ·   X take yours   ·   B leave", 0.79, 0.81, 0.83, 1)
    end
end
