-- Leonida Patrol: the locker room at the station (2026-12-11). On duty the
-- station prompt reads LOCKER ROOM and opens the game's list menu: buy gear
-- with duty pay (earned with every XP the mod hands out, see add_xp), or go
-- off duty. Weapons come from the weapon store (rank loadouts, 2026-12-12): the
-- native plugin (lib/leonida_patrol_native.luau) gives them, Luau cannot.
-- Part of leonida_patrol.luau; the main script calls the returned function once
-- with the helpers it needs.

return function(M: any)
    local C: any, V: any = M.C, M.V
    local GameUI = M.GameUI
    local log, hint, call, pos, valid = M.log, M.hint, M.call, M.pos, M.valid
    local driver_of, dist_between, vehicle_of = M.driver_of, M.dist_between, M.vehicle_of

    C.PAY_START = 500 -- duty pay on a fresh save
    C.PAY_PER_XP = 1.5 -- dollars for each XP earned
    C.CAR_SPAWN_BACK_M = 7 -- a new patrol car is put this far behind the player
    C.CAR_MARK_S = 120 -- the marker on your patrol car stays this long

    V.pay = vise.storage.get("duty_pay")
    if type(V.pay) ~= "number" then
        V.pay = C.PAY_START
    end

    -- earned or lost with XP (called by add_xp); returns the dollars
    function V.earn(xp_amount: number): number
        local cash = if xp_amount > 0 then math.floor(xp_amount * C.PAY_PER_XP + 0.5) else xp_amount
        V.pay = math.max(0, V.pay + cash)
        vise.storage.set("duty_pay", V.pay)
        return cash
    end

    local function charge(price: number, what: string): boolean
        if V.pay < price then
            hint("LOCKER ROOM", string.format("%s costs $%d, you have $%d. Earn more on patrol.", what, price, V.pay), 5)
            return false
        end
        V.pay -= price
        vise.storage.set("duty_pay", V.pay)
        log(string.format("locker: bought %s for $%d, $%d left", what, price, V.pay))
        return true
    end

    local function armour(me: string)
        for zone = 0, 5 do
            call("PED::_FORCE_SET_PED_ARMOUR_ON_BODY_PART", "h,f32,i32,b->", me, C.ARMOUR_PER_ZONE, zone, false)
        end
    end

    local function heal(me: string)
        local ok_max, max_hp = call("ENTITY::GET_ENTITY_MAX_HEALTH", "h->i32", me)
        if ok_max and type(max_hp) == "number" and max_hp > 0 then
            call("ENTITY::SET_ENTITY_HEALTH", "h,i32,u64,u64,b,b->", me, max_hp,
                "0x0000000000000000", "0x0000000000000000", false, false)
        end
    end

    local function ammo(me: string)
        call("WEAPON::_REFILL_AMMO_IN_CURRENT_PED_WEAPON", "h->b", me)
    end

    -- ---------------------------------------------------------------------
    -- Patrol car: the nearest empty police car around the station gets a
    -- marker and is unlocked; with none in sight a new one is put behind the
    -- player (VISE::_CREATE_VEHICLE "u64,v3,f32->i32", VISE 0.4.0 cookbook;
    -- experimental in this mod).
    -- ---------------------------------------------------------------------
    V.car_order = nil -- { phase, model, waited, x, y, z, h }
    V.car_mark = nil -- { blip, veh, t }

    local function police_model(): string?
        if V.fav_model ~= nil and V.police_models[V.fav_model] ~= nil then
            return V.fav_model
        end
        for m in V.police_models do
            return m
        end
        return nil
    end

    local function mark_car(me: string, veh: string)
        local x, y, z = pos(veh)
        if x == nil then
            return
        end
        call("VEHICLE::SET_VEHICLE_DOORS_LOCKED", "h,i32->", veh, 1)
        if V.car_mark ~= nil then
            GameUI.remove_blip(V.car_mark.blip)
        end
        local id = GameUI.blip({ coords = { x = x, y = y, z = z }, style = C.BLIP_STYLE_WAYPOINT, color = C.COLOR_WHITE })
        V.car_mark = { blip = id, veh = veh, t = 0 }
        hint("LOCKER ROOM", string.format("Your patrol car is parked %s away, marked in white.",
            string.lower(V.fmt_dist(dist_between(me, veh)))), 6)
    end

    V.mark_car = mark_car
    V.charge = charge

    -- Garage: the patrol car you bought (or the nearest free one of a model you own,
    -- any parked patrol car has the police look; a spawned one has not) is put 8 m
    -- behind you, unlocked and marked. ENTITY::SET_ENTITY_COORDS_NO_OFFSET
    -- "h,v3,b,b,b,f32->" (verified signature), SET_ENTITY_HEADING "h,f32->" (degrees).
    function V.bring_car(me: string)
        local owned = false
        for _ in V.owned_models do
            owned = true
            break
        end
        if not owned then
            hint("GARAGE", "You own no patrol car yet. Buy one at the patrol car shop first.", 6)
            return
        end
        local car: string? = V.my_car
        if car ~= nil and (not valid(car) or driver_of(car) ~= nil) then
            car = nil
        end
        if car == nil and V.shop_ready() then
            V.shop_route()
            hint("GARAGE", "Your car is not around. Pick one up at the patrol car shop, cars you own are free there.", 7)
            return
        end
        if car == nil then
            local best_d = math.huge
            for _, veh in M.nearby_vehicles(me) do
                local ok, m = call("ENTITY::GET_ENTITY_MODEL", "h->u64", veh)
                if ok and type(m) == "string" and V.owned_models[m] and driver_of(veh) == nil then
                    local d = dist_between(me, veh)
                    if d < best_d then
                        car, best_d = veh, d
                    end
                end
            end
        end
        if car == nil then
            hint("GARAGE", "None of your patrol cars is nearby. Go to the station parking lot.", 6)
            return
        end
        local x, y, z = pos(me)
        local ok, fx, fy = call("ENTITY::GET_ENTITY_FORWARD_VECTOR", "h->v3", me)
        if x == nil or not ok or type(fx) ~= "number" or type(fy) ~= "number" then
            return
        end
        local tx, ty = (x :: number) - fx * 8, (y :: number) - fy * 8
        call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", car, true, true)
        call("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", "h,v3,b,b,b,f32->", car, tx, ty, (z :: number) + 0.2, false, false, false, 0.0)
        call("ENTITY::SET_ENTITY_HEADING", "h,f32->", car, math.deg(math.atan2(-fx, fy)))
        -- snap it onto the road: a car put on a raised spot (steps, car port) otherwise hangs in the air
        -- (VEHICLE::SET_VEHICLE_ON_GROUND_PROPERLY, verified 5-cell form: veh, false, 0, false)
        call("VEHICLE::SET_VEHICLE_ON_GROUND_PROPERLY", "h,b,i32,b->b", car, false, 0, false)
        call("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", car, false)
        call("VEHICLE::SET_VEHICLE_DOORS_LOCKED", "h,i32->", car, 1)
        V.my_car = car
        V.shop_apply(car) -- the look you paid for in the shop
        log("garage: brought the patrol car")
        mark_car(me, car)
    end

    local function find_parked_car(me: string): string?
        local best, best_d = nil, math.huge
        for _, veh in M.nearby_vehicles(me) do
            if V.is_police_car(veh) and driver_of(veh) == nil then
                local d = dist_between(me, veh)
                if d < best_d then
                    best, best_d = veh, d
                end
            end
        end
        return best
    end

    -- Repair: the nearest police car within C.REPAIR_M that nobody else drives.
    -- VEHICLE::SET_VEHICLE_FIXED "h->" (verified, vise-menu trainer). The player's last
    -- car comes first; it is always repaired (dents do not show in the health values).
    C.REPAIR_M = 60
    local function find_repair_car(me: string): string?
        local mine = vehicle_of(me)
        if mine ~= nil and V.is_police_car(mine) then
            return mine
        end
        -- the car the player drove last (PLAYER::GET_PLAYERS_LAST_VEHICLE, verified "->h"),
        -- else the lit or marked one; only then the nearest police car
        local ok_l, last = call("PLAYER::GET_PLAYERS_LAST_VEHICLE", "->h")
        for _, veh in { if ok_l then last else nil, V.lights_veh, V.car_mark and V.car_mark.veh, V.engine_kept } do
            if type(veh) == "string" and valid(veh) and dist_between(me, veh) <= C.REPAIR_M then
                local drv = driver_of(veh)
                if drv == nil or drv == me or (V.ghost ~= nil and drv == V.ghost.ped)
                    or (V.partner ~= nil and drv == V.partner.ped) then
                    return veh
                end
            end
        end
        local best, best_d = nil, math.huge
        for _, veh in M.nearby_vehicles(me) do
            local drv = driver_of(veh)
            if V.is_police_car(veh) and (drv == nil or drv == me) then
                local d = dist_between(me, veh)
                if d < best_d and d <= C.REPAIR_M then
                    best, best_d = veh, d
                end
            end
        end
        return best
    end

    -- health is 0-1 in this build (in game: 0.87 / 0.82 on a crashed car) and does not
    -- see dents, so the repair always runs; this only logs the state
    local function log_health(veh: string, when: string)
        local _, eng = call("VEHICLE::GET_VEHICLE_ENGINE_HEALTH", "h->f32", veh)
        local _, body = call("VEHICLE::GET_VEHICLE_BODY_HEALTH", "h->f32", veh)
        log(string.format("locker: repair %s, car %s, engine %s, body %s", when, string.sub(V.hex(veh), 1, 16),
            tostring(eng), tostring(body)))
    end

    local function order_car(me: string): boolean
        local model = police_model()
        local x, y, z = pos(me)
        if model == nil or x == nil then
            hint("LOCKER ROOM", "No patrol car model known yet: drive near a police car once.", 5)
            return false
        end
        local ok, fx, fy = call("ENTITY::GET_ENTITY_FORWARD_VECTOR", "h->v3", me)
        if not ok or type(fx) ~= "number" then
            fx, fy = 0, 1
        end
        -- the player faces the station door: behind them is the street side
        local cx = (x :: number) - fx * C.CAR_SPAWN_BACK_M
        local cy = (y :: number) - (fy :: number) * C.CAR_SPAWN_BACK_M
        call("STREAMING::REQUEST_MODEL", "u64->", model)
        V.car_order = { phase = "load", model = model, waited = 0, x = cx, y = cy, z = (z :: number) + 0.5,
            h = math.atan2(-fx, fy :: number) }
        log(string.format("locker: ordering patrol car %s at (%.1f, %.1f)", model, cx, cy))
        return true
    end

    -- every tick on duty
    -- ---------------------------------------------------------------------
    -- Refuel: the game's pump does not take police cars (seen 2026-12-11). At a gas
    -- station (V.places kind "gas" within C.FUEL_PLACE_M), the player on foot and the
    -- car they drove last (PLAYER::GET_PLAYERS_LAST_VEHICLE, verified) within
    -- C.FUEL_CAR_M gets a REFUEL prompt. Filling = VEHICLE::_SET_MIN_PETROL_LEVEL_FRACTION (verified as _SET_MIN_FUEL_LEVEL,
    -- "h,f32->"; raising the minimum raises the level) to 1,
    -- a moment later back to 0 so the tank empties again as usual.
    -- ---------------------------------------------------------------------
    C.FUEL_PRICE = 25
    C.FUEL_PLACE_M = 45
    C.FUEL_CAR_M = 7
    V.fuel_prompt = nil :: any
    V.fuel_car = nil :: string?
    V.fuel_timer = 0.0
    V.want_refuel = nil :: string?
    V.fuel_reset = nil :: string?

    local function near_gas(me: string): boolean
        local x, y = pos(me)
        if x == nil or V.places == nil then
            return false
        end
        for _, pl in V.places do
            if pl[5] == "gas" and ((pl[2] - (x :: number)) ^ 2 + (pl[3] - (y :: number)) ^ 2) <= C.FUEL_PLACE_M ^ 2 then
                return true
            end
        end
        return false
    end

    local function drop_fuel_prompt()
        if V.fuel_prompt ~= nil then
            pcall(function()
                V.fuel_prompt:remove()
            end)
        end
        V.fuel_prompt, V.fuel_car = nil, nil
    end
    V.drop_fuel_prompt = drop_fuel_prompt

    local function update_fuel(me: string, dt: number)
        if V.fuel_reset ~= nil then
            local veh = V.fuel_reset
            V.fuel_reset = nil
            if valid(veh) then
                call("VEHICLE::_SET_MIN_PETROL_LEVEL_FRACTION", "h,f32->", veh, 0.0)
            end
        end
        if V.want_refuel ~= nil then
            local veh = V.want_refuel
            V.want_refuel = nil
            if valid(veh) and charge(C.FUEL_PRICE, "Fuel") then
                call("VEHICLE::_SET_MIN_PETROL_LEVEL_FRACTION", "h,f32->", veh, 1.0)
                V.fuel_reset = veh
                log("fuel: patrol car filled up")
                hint("GAS STATION", string.format("Patrol car filled up. $%d left.", V.pay), 4)
            end
        end
        V.fuel_timer -= dt
        if V.fuel_timer > 0 then
            return
        end
        V.fuel_timer = 1.0
        local car: string? = nil
        if vehicle_of(me) == nil then
            local ok, last = call("PLAYER::GET_PLAYERS_LAST_VEHICLE", "->h")
            if ok and type(last) == "string" and valid(last) and V.is_police_car(last)
                and dist_between(me, last) <= C.FUEL_CAR_M and near_gas(me) then
                car = last
            end
        end
        if car == V.fuel_car and (car == nil or V.fuel_prompt ~= nil) then
            return
        end
        drop_fuel_prompt()
        if car == nil then
            return
        end
        local target: string = car
        local pr, err = GameUI.prompt_on(target, string.format("REFUEL  $%d", C.FUEL_PRICE), { x = 0, y = 0, z = 1 }, function()
            V.want_refuel = target
        end)
        if pr == nil then
            log("fuel prompt: " .. tostring(err))
        end
        V.fuel_prompt, V.fuel_car = pr, target
    end

    function V.update_locker(me: string, dt: number)
        if V.store_busy ~= nil then
            V.store_busy -= dt
            if V.store_busy <= 0 then
                V.store_busy = nil
            end
        end
        if V.store_pick ~= nil then
            local i = V.store_pick
            V.store_pick = nil
            V.store_buy(me, i)
        end
        update_fuel(me, dt)
        local mk = V.car_mark
        if mk ~= nil then
            mk.t += dt
            if mk.t > C.CAR_MARK_S or not valid(mk.veh) or vehicle_of(me) == mk.veh then
                GameUI.remove_blip(mk.blip)
                V.car_mark = nil
            end
        end
        local o = V.car_order
        if o == nil then
            return
        end
        o.waited += dt
        if o.phase == "made" then
            if o.waited > 3 then
                call("STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED", "u64->", o.model)
                V.car_order = nil
            end
            return
        end
        local ok_l, loaded = call("STREAMING::HAS_MODEL_LOADED", "u64->b", o.model)
        if not ok_l or loaded ~= true then
            if o.waited > 5 then
                log("locker: patrol car model did not load")
                hint("LOCKER ROOM", "The motor pool has no car right now. Your money was refunded.", 5)
                V.pay += C.LOCKER_CAR_PRICE
                vise.storage.set("duty_pay", V.pay)
                call("STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED", "u64->", o.model)
                V.car_order = nil
            end
            return
        end
        local ok, taken = pcall(vise.native.call, "VISE::_CREATE_VEHICLE", "u64,v3,f32->i32",
            o.model, o.x, o.y, o.z, o.h)
        if ok and taken == 0 then
            return -- the queue is busy: again next tick
        end
        if ok and taken == 1 then
            o.phase, o.waited = "made", 0
            log("locker: patrol car created")
            hint("LOCKER ROOM", "A patrol car was brought around behind you.", 5)
            return
        end
        log("locker: no patrol car: " .. (if ok then "the game refused the request" else tostring(taken)))
        hint("LOCKER ROOM", "The motor pool has no car right now. Your money was refunded.", 5)
        V.pay += C.LOCKER_CAR_PRICE
        vise.storage.set("duty_pay", V.pay)
        call("STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED", "u64->", o.model)
        V.car_order = nil
    end

    -- ---------------------------------------------------------------------
    -- The menu
    -- ---------------------------------------------------------------------
    C.LOCKER_CAR_PRICE = 300
    C.LOCKER = {
        { id = "armour", text = "Body armour", price = 150, info = "Fills all six armour zones." },
        { id = "heal", text = "First aid kit", price = 75, info = "Back to full health." },
        { id = "ammo", text = "Ammo for your weapon", price = 50, info = "Reloads the weapon in your hand." },
        { id = "full", text = "Full restock", price = 225, info = "Body armour, first aid and ammo in one go." },
        { id = "weapons", text = "Weapon store", closes = true, info = "Duty kits for your rank." },
        { id = "repair", text = "Repair patrol car", price = 100, info = "Fixes and washes your patrol car outside." },
        { id = "garage", text = "Bring my car", closes = true, info = "Puts the patrol car you own behind you." },
        { id = "showroom", text = "Patrol car shop", closes = true, info = "Sets a route to the shop." },
        { id = "controls", text = "Controls", closes = true, info = "All buttons at a glance." },
        { id = "off", text = "Go off duty", closes = true, info = "Ends your shift and shows the shift report." },
    }


    -- ---------------------------------------------------------------------
    -- Weapon store: duty loadouts by rank (untested in game). Rows stay greyed until the rank is reached.
    -- The plugin hands the weapons out one after the other, the pistol ends up in hand. No taser: the game refuses the
    -- Coil Shocker for the player on every route (log 2026-12-12), see zwischenstand.md.
    -- ---------------------------------------------------------------------
    C.LOADOUTS = {
        { id = "sidearm", text = "Sidearm kit", info = "Duty pistol.", rank = 1, price = 100, guns = { "pistol" } },
        { id = "patrol", text = "Patrol kit", info = "Pistol and knife.", rank = 2, price = 200, guns = { "knife", "pistol" } },
        { id = "shotgun", text = "Traffic kit", info = "Pistol and shotgun.", rank = 3, price = 400, guns = { "shotgun", "pistol" } },
        { id = "smg", text = "Response kit", info = "Pistol and SMG.", rank = 4, price = 600, guns = { "smg", "pistol" } },
        { id = "full", text = "Full kit", info = "Pistol, shotgun and SMG.", rank = 5, price = 900, guns = { "shotgun", "smg", "pistol" } },
    }

    -- Going off duty: the duty weapons are taken away. _REMOVE_ALL_PED_WEAPONS_OF_CATEGORY (verified h,i32,u32->)
    -- with the carry classes 1 to 3 (1.0.2.1 has no REMOVE_ALL_PED_WEAPONS). Switch: C.CONFISCATE ~= false.
    function V.confiscate_weapons(me: string)
        if C.CONFISCATE == false then
            return
        end
        local results = {}
        for cat = 1, 3 do
            local ok = call("WEAPON::_REMOVE_ALL_PED_WEAPONS_OF_CATEGORY", "h,i32,u32->", me, cat, 0)
            table.insert(results, tostring(ok))
        end
        log("off duty: weapons taken away (classes 1-3: " .. table.concat(results, ", ") .. ")")
    end

    local function rank_index(): number
        local points = M.get_xp()
        local idx = 1
        for i, r in C.RANKS do
            if points >= r.xp then
                idx = i
            end
        end
        return idx
    end

    function V.open_store(me: string)
        if V.talk_open or GameUI.is_menu_open() then
            return
        end
        local have = rank_index()
        if V.open_panel ~= nil and V.open_panel("store", have) then
            return
        end
        local rows: { any } = {}
        for _, l in C.LOADOUTS do
            local label = string.format("%s: %s  ($%d)", l.text, string.lower(string.sub(l.info, 1, -2)), l.price)
            if have >= l.rank then
                table.insert(rows, label)
            else
                table.insert(rows, { text = label .. "  [" .. C.RANKS[l.rank].name .. "]", enabled = false })
            end
        end
        local ok, err = GameUI.menu(rows, {
            on_select = function(index: number)
                V.talk_open = false
                V.store_pick = index
            end,
            on_cancel = function()
                V.talk_open = false
            end,
        })
        if ok then
            V.talk_open = true
            hint("WEAPON STORE", string.format("Duty pay: $%d. Rank: %s", V.pay, C.RANKS[have].name), 4)
        else
            log("weapon store menu: " .. tostring(err))
        end
    end

    function V.store_buy(me: string, index: number)
        local l = C.LOADOUTS[index]
        if l == nil or V.native_give == nil then
            return
        end
        if rank_index() < l.rank then
            hint("WEAPON STORE", "You need the rank " .. C.RANKS[l.rank].name .. " for this kit.", 5)
            return
        end
        if V.store_busy ~= nil then
            hint("WEAPON STORE", "Your last kit is still being handed out.", 4)
            return
        end
        if not charge(l.price, l.text) then
            return
        end
        V.store_busy = 30.0 -- seconds; cleared when the last weapon is out
        log("weapon store: loadout " .. l.id)
        local function step(i: number)
            if i > #l.guns then
                V.store_busy = nil
                local got: { string } = {}
                for _, id in l.guns do
                    table.insert(got, id .. "=" .. tostring(V.native_has(me, id)))
                end
                log("weapon store: on the player now: " .. table.concat(got, " "))
                if V.native_arm ~= nil then V.native_arm(me, "pistol") end -- not defined anywhere yet: guard (Expanded)
                hint("WEAPON STORE", string.format("%s handed out. $%d left.", l.text, V.pay), 5)
                return
            end
            local function next_gun()
                step(i + 1)
            end
            if not V.native_give(me, l.guns[i], { on_done = next_gun }) then
                next_gun()
            end
        end
        step(1)
    end

    function V.open_locker(me: string)
        if V.talk_open or GameUI.is_menu_open() then
            return
        end
        if V.open_panel ~= nil and V.open_panel("locker", 0) then
            return
        end
        local rows: { any } = {}
        for _, item in C.LOCKER do
            local label = if item.price ~= nil then string.format("%s  ($%d)", item.text, item.price) else item.text
            table.insert(rows, if item.disabled then { text = label, enabled = false } else label)
        end
        local ok, err = GameUI.menu(rows, {
            on_select = function(index: number)
                V.talk_open = false
                V.locker_pick = index
            end,
            on_cancel = function()
                V.talk_open = false
            end,
        })
        if ok then
            V.talk_open = true
            hint("LOCKER ROOM", string.format("Duty pay: $%d", V.pay), 4)
        else
            log("locker menu: " .. tostring(err))
        end
    end

    -- runs on the tick after a pick
    function V.locker_buy(me: string, index: number)
        local item = C.LOCKER[index]
        if item == nil or item.disabled then
            return
        end
        if item.id == "off" then
            M.go_off_duty()
            return
        end
        if item.id == "weapons" then
            V.open_store(me)
            return
        end
        if item.id == "controls" then
            V.controls_want = true
            return
        end
        if item.id == "showroom" then
            V.shop_route()
            return
        end
        if item.id == "garage" then
            V.bring_car(me)
            return
        end
        if item.id == "car" then
            if V.car_order ~= nil then
                hint("LOCKER ROOM", "Your car is on its way.", 4)
                return
            end
            local parked = find_parked_car(me)
            if parked ~= nil then
                if charge(item.price, item.text) then
                    mark_car(me, parked)
                end
                return
            end
            if charge(item.price, item.text) and not order_car(me) then
                V.pay += item.price -- nothing could be ordered: money back
                vise.storage.set("duty_pay", V.pay)
            end
            return
        end
        if item.id == "repair" then
            local veh = find_repair_car(me)
            if veh == nil then
                hint("LOCKER ROOM", "No patrol car near here. Park it by the station first.", 5)
                return
            end
            if charge(item.price, item.text) then
                log_health(veh, "before")
                call("VEHICLE::SET_VEHICLE_FIXED", "h->", veh)
                call("VEHICLE::SET_VEHICLE_DIRT_LEVEL", "h,f32->", veh, 0.0)
                log_health(veh, "after")
                hint("LOCKER ROOM", string.format("The motor pool fixed your patrol car. $%d left.", V.pay), 5)
            end
            return
        end
        if not charge(item.price, item.text) then
            return
        end
        if item.id == "armour" or item.id == "full" then
            armour(me)
        end
        if item.id == "heal" or item.id == "full" then
            heal(me)
        end
        if item.id == "ammo" or item.id == "full" then
            ammo(me)
        end
        hint("LOCKER ROOM", string.format("%s. $%d left.", item.text, V.pay), 4)
    end
end
