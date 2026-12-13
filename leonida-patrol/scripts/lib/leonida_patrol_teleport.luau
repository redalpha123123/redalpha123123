-- Leonida Patrol: the F4 page "Leonida Patrol: Places": saved positions and teleport to a station.
-- "Save my position" writes x, y, z and the heading to storage "saved_places" and to the log ("position:"), so that a
-- place can be used in the mod later.
-- One menu entry per station you marked (the built-in one too). menu_bridge cannot remove entries, so the slots
-- stay and an unused one reads "(no station)". Entries are added a couple per call (every one costs VM steps).
-- The jump itself runs on the tick: coordinates of the station, the car if you sit in one, a short freeze while
-- the game loads the ground (collision request) so nobody falls through the map.

return function(M: any)
    local C: any, V: any = M.C, M.V
    local log, hint, call, valid, pos = M.log, M.hint, M.call, M.valid, M.pos
    local vehicle_of = M.vehicle_of

    C.TP_FREEZE_S = 2.5 -- hold still this long at the target while the ground loads
    C.TP_LIFT_M = 0.6 -- arrive a little above the station's z

    C.PLACES_MAX = 100

    V.place_want = nil :: string? -- "save" / "drop": F4 buttons, done on the tick
    function V.update_places(me: string)
        local want = V.place_want
        if want == nil then
            return
        end
        V.place_want = nil
        local list: any = vise.storage.get("saved_places")
        if type(list) ~= "table" then
            list = {}
        end
        local last = list[#list]
        if want == "drop" then
            if last == nil then
                hint("POSITION", "No position is saved.", 4)
                return
            end
            table.remove(list, #list)
            vise.storage.set("saved_places", list)
            log("position: " .. tostring(last.n) .. " deleted")
            hint("POSITION", string.format("Position %d deleted.", last.n), 4)
            return
        end
        if #list >= C.PLACES_MAX then
            hint("POSITION", "The list is full. Delete the last position first.", 5)
            return
        end
        local car = vehicle_of(me)
        local ent = car or me
        local x, y, z = pos(ent)
        local ok, fx, fy = call("ENTITY::GET_ENTITY_FORWARD_VECTOR", "h->v3", ent)
        if x == nil or not ok or type(fx) ~= "number" or type(fy) ~= "number" then
            hint("POSITION", "Your position could not be read. Try again.", 4)
            return
        end
        local h = math.atan2(-fx, fy) -- radians, as the spawn natives want it
        local n = if last ~= nil then last.n + 1 else 1
        local area = C.PLACE_NAMES[V.area_of(me)] or "Leonida"
        table.insert(list, { n = n, x = x, y = y, z = z, h = h, area = area, car = car ~= nil })
        vise.storage.set("saved_places", list)
        log(string.format("position: %d = { x = %.2f, y = %.2f, z = %.2f, h = %.3f } %s%s", n, x :: number, y :: number, z :: number, h,
            area, if car ~= nil then ", in a car" else ", on foot"))
        hint("POSITION", string.format("Position %d saved: %.1f, %.1f, %.1f (%s)", n, x :: number, y :: number, z :: number, area), 8)
    end

    V.tp_want = nil :: number?
    V.tp_page = nil :: any
    V.tp_slots = 0
    V.tp_labels = {} :: { [number]: string }
    V.tp_accum = 0.0
    V.tp_job = nil :: any

    local function label_for(i: number): string
        local list = M.get_stations()
        local s = list[i]
        if s == nil then
            return "Teleport: (no station)"
        end
        return "Teleport: " .. M.station_name(s)
    end

    -- keeps the menu page in step with the station list; called from the tick once the main page exists
    function V.tp_sync(dt: number)
        V.tp_accum += dt
        if V.tp_accum < 0.5 then
            return
        end
        V.tp_accum = 0.0
        if V.tp_page == nil then
            V.tp_page = V.places_page -- made by the menu module
            return
        end
        local n = #M.get_stations()
        local added = 0
        while V.tp_slots < n and added < 2 do
            V.tp_slots += 1
            local i = V.tp_slots
            local text = label_for(i)
            V.tp_labels[i] = text
            V.tp_page:add_action("tp_" .. tostring(i), text, "Jumps to this station, with your car if you sit in one.", function()
                V.tp_want = i -- done in the tick (menu_bridge swallows errors in callbacks)
                log("teleport: menu click, slot " .. tostring(i))
            end)
            added += 1
        end
        if added > 0 then
            return
        end
        for i = 1, V.tp_slots do
            local text = label_for(i)
            if V.tp_labels[i] ~= text then
                V.tp_labels[i] = text
                V.tp_page:set_label("tp_" .. tostring(i), text)
                return -- one change per call
            end
        end
    end

    function V.update_teleport(me: string, dt: number)
        local job = V.tp_job
        if job ~= nil then
            job.t += dt
            if valid(job.ent) then
                call("STREAMING::REQUEST_COLLISION_AT_COORD", "v3->", job.x, job.y, job.z)
            end
            if job.t >= C.TP_FREEZE_S or not valid(job.ent) then
                if valid(job.ent) then
                    call("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", job.ent, false)
                end
                log("teleport: arrived at " .. job.name)
                V.tp_job = nil
            end
            return
        end
        local want = V.tp_want
        if want == nil then
            return
        end
        V.tp_want = nil
        log("teleport: handling slot " .. tostring(want) .. ", stations " .. tostring(#M.get_stations()))
        local s = M.get_stations()[want]
        if s == nil then
            log("teleport: no station in slot " .. tostring(want))
            return
        end
        local ent = vehicle_of(me) or me
        local x, y, z = s.x, s.y, s.z + C.TP_LIFT_M
        call("STREAMING::REQUEST_COLLISION_AT_COORD", "v3->", x, y, z)
        local ok = call("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", "h,v3,b,b,b,f32->", ent, x, y, z, false, false, false, 0.0)
        if not ok then
            log("teleport: the jump failed")
            return
        end
        call("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", ent, true)
        V.tp_job = { ent = ent, x = x, y = y, z = z, t = 0.0, name = M.station_name(s) }
        log(string.format("teleport: to %s (%.1f, %.1f, %.1f)%s", V.tp_job.name, x, y, z, if ent ~= me then " in the car" else ""))
    end
end
