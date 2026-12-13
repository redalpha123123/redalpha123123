-- Leonida Patrol: read-only scan of a vehicle's mod items (experiment, user approved 2026-12-12).
-- GTA VI 1.0.2.1 has no SET_VEHICLE_LIVERY / _EXTRA / _COLOURS; looks are mod items (hashes) added with
-- VEHICLE::_ADD_MOD_ITEM_TO_VEHICLE. Before a car shop can offer paints and parts we need to know the hashes of
-- the cop cars. This only READS: it asks the car for its mod slots, fitted items and kit items. The natives that
-- return script arrays write a pointer (like GET_PED_NEARBY_VEHICLES), so the first bytes are dumped to the log
-- as 32-bit words ("modscan:" lines) and the layout is worked out from there.
-- Unverified natives: each runs once in its own pcall, the first error switches the scan off for the session.

return function(M: any)
    local C: any, V: any = M.C, M.V
    local log, call, valid, hint = M.log, M.call, M.valid, M.hint
    local vehicle_of, nearby_vehicles, dist_between = M.vehicle_of, M.nearby_vehicles, M.dist_between

    V.modscan_want = false
    V.modscan_off = false
    local out = buffer.create(8)

    -- slot hashes named by joaat against the doc vocabulary (2026-12-12)
    C.MODSCAN_SLOTS = {
        { "PAINT1", 0xFDB508CB }, { "PAINT2", 0x96853611 }, { "PAINT3", 0x5A3D8325 }, { "PAINT4", 0x32A87BF6 },
    }

    -- script array layout seen in game 2026-12-12: +0x08 u32 count, +0x28 first u32 element
    local function read_hashes(label: string, native: string, sig: string, veh: string): { number }?
        buffer.fill(out, 0, 0)
        local ok, err = pcall(vise.native.call, native, sig, veh, out)
        if not ok then
            V.modscan_off = true
            log("modscan: " .. label .. " FAILED, scan off: " .. tostring(err))
            return nil
        end
        local addr = buffer.readu32(out, 4) * 4294967296 + buffer.readu32(out, 0)
        if addr < 65536 then
            log("modscan: " .. label .. ": no array")
            return nil
        end
        local head = vise.memory.read(addr, 64)
        if head == nil then
            log("modscan: " .. label .. ": header not readable")
            return nil
        end
        local count = buffer.readu32(head, 8)
        if count > 2000 then
            log("modscan: " .. label .. ": odd count " .. tostring(count))
            return nil
        end
        local mem = vise.memory.read(addr, 0x28 + count * 4)
        if mem == nil then
            log("modscan: " .. label .. ": data not readable")
            return nil
        end
        local list: { number } = {}
        for k = 0, count - 1 do
            table.insert(list, buffer.readu32(mem, 0x28 + k * 4))
        end
        log(string.format("modscan: %s: %d entries", label, count))
        return list
    end

    local function log_hashes(label: string, list: { number })
        local row: { string } = {}
        for k, h in list do
            table.insert(row, string.format("%08X", h))
            if #row == 12 or k == #list then
                log("modscan: " .. label .. " " .. table.concat(row, " "))
                row = {}
            end
        end
    end

    local function begin(me: string)
        local veh = vehicle_of(me)
        if veh == nil then
            local best, best_d = nil, 15.0
            for _, v in nearby_vehicles(me) do
                local d = dist_between(me, v)
                if d < best_d then
                    best, best_d = v, d
                end
            end
            veh = best
        end
        if veh == nil or not valid(veh) then
            log("modscan: no vehicle (sit in one or stand within 15 m)")
            return
        end
        local okm, model = call("ENTITY::GET_ENTITY_MODEL", "h->u32", veh)
        log("modscan: vehicle model " .. (if okm then string.format("%08X", model) else "?"))
        for _, s in C.MODSCAN_SLOTS do
            local ok, item = call("VEHICLE::_GET_CURRENT_MOD_ITEM_IN_SLOT_ON_VEHICLE", "h,u32->u32", veh, s[2])
            log(string.format("modscan: slot %s (%08X) current item %s", s[1], s[2], if ok then string.format("%08X", item) else "error"))
        end
        local slots = read_hashes("slots", "VEHICLE::_GET_MOD_SLOTS_FOR_VEHICLE", "h,buf->", veh)
        if slots ~= nil then
            log_hashes("slot-list", slots)
        end
        if V.modscan_off then
            return
        end
        local items = read_hashes("items", "VEHICLE::_GET_MOD_ITEMS_ON_VEHICLE", "h,buf->", veh)
        if items == nil then
            return
        end
        -- group by slot over the next ticks (2 native calls per item)
        -- presets the game offers for this car (liveries may be presets)
        local presets = read_hashes("presets", "VEHICLE::_GET_POSSIBLE_PRESETS_FOR_VEHICLE", "h,buf->", veh)
        if presets ~= nil then
            log_hashes("preset", presets)
        end
        -- NOT _GET_MOD_ITEMS_FOR_SLOT: with a null filter it crashed the game (access violation, 2026-12-12)
        local kit = read_hashes("kit", "VEHICLE::_GET_MOD_KIT_ITEMS", "h,buf->b", veh)
        V.modscan_job = { kit = kit, veh = veh, items = items, i = 1, by_slot = {} :: { [number]: { string } }, order = {} :: { number } }
    end

    function V.modscan_tick()
        local j = V.modscan_job
        if j == nil then
            return
        end
        local last = math.min(j.i + 39, #j.items)
        for k = j.i, last do
            local item = j.items[k]
            local ok, slot = pcall(vise.native.call, "VEHICLE::_GET_VEHICLE_MOD_ITEM_SLOT", "u32->u32", item)
            local oki, inst = pcall(vise.native.call, "VEHICLE::_IS_MOD_INSTALLED_ON_VEHICLE", "h,u32->b", j.veh, item)
            if not ok or type(slot) ~= "number" then
                slot = 0
            end
            if j.by_slot[slot] == nil then
                j.by_slot[slot] = {}
                table.insert(j.order, slot)
            end
            table.insert(j.by_slot[slot], string.format("%08X%s", item, if oki and inst == true then "*" else ""))
        end
        j.i = last + 1
        if j.i > #j.items then
            local phase = if j.phase == nil then 1 else j.phase
            for _, slot in j.order do
                log(string.format("modscan: %s slot %08X: %d items: %s", if phase == 1 then "installed" else "kit", slot,
                    #j.by_slot[slot], table.concat(j.by_slot[slot], " ", 1, math.min(#j.by_slot[slot], 20))))
            end
            if phase == 1 and j.kit ~= nil then
                -- second pass: everything the car's mod kit offers
                j.phase, j.items, j.i, j.by_slot, j.order = 2, j.kit, 1, {}, {}
                log("modscan: installed items done (* = installed); now the kit items (what could be fitted)")
            else
                V.modscan_job = nil
                log("modscan: done")
            end
        end
    end


    -- ---------------------------------------------------------------------------------------------------
    -- Removal test (user approved 2026-12-12, write natives, reversible): each click takes the next
    -- model-specific part off the car (the parts both police cars share are left alone), "restore" puts all
    -- back. Natives: VEHICLE::_REMOVE_MOD_ITEM_FROM_VEHICLE h,u32-> / _ADD_MOD_ITEM_TO_VEHICLE h,u32,b->.
    -- ---------------------------------------------------------------------------------------------------
    V.modtest_want = nil :: string?
    V.modtest = nil :: any -- { veh, cand = { {slot,item} }, idx, removed = { {slot,item} } }
    -- slots of the group (parts 11 to 20) where the user stopped the run of 2026-12-12: checked one by one first
    C.MODTEST_FOCUS = { 0x814A6407, 0x07FD5385, 0xE68E11F7, 0x6DE8311A, 0xAD04B881, 0x8DE64860, 0x0C11AE5A, 0x3C1EC8FF, 0x18EC47FB, 0x40F88895 }
    C.MODTEST_AUTO_S = 6.0
    V.modtest_auto = nil :: number?
    -- slots to step through one by one (items differ per car and spawn, slots do not); nil = whole car in groups of 10
    V.modtest_focus = C.MODTEST_FOCUS :: { number }?
    C.MODTEST_SKIP = { 0xD418625E, 0x75939B79, 0x216993EA, 0x89FF4ACF, 0x6E24E5B7, 0x0D18AAB9, 0x24CA341C, 0x35C7E31D, 0x341C88CA, 0x228A800E }

    local function target_vehicle(me: string): string?
        local veh = vehicle_of(me)
        if veh == nil then
            local best, best_d = nil, 15.0
            for _, v in nearby_vehicles(me) do
                local d = dist_between(me, v)
                if d < best_d then
                    best, best_d = v, d
                end
            end
            veh = best
        end
        if veh ~= nil and valid(veh) then
            return veh
        end
        return nil
    end

    -- auto: one click starts a walk through the parts (one off at a time, C.MODTEST_AUTO_S seconds each);
    -- the next click stops it and leaves the current part off (the log names it), "restore" puts it back
    function V.modtest_auto_tick(me: string, dt: number)
        if V.modtest_auto == nil then
            return
        end
        V.modtest_auto -= dt
        if V.modtest_auto <= 0 then
            V.modtest_auto = C.MODTEST_AUTO_S
            local t = V.modtest
            if t ~= nil and t.idx > #t.cand then
                -- the last part had its full time too
                V.modtest_run(me, "restore") -- also ends the auto run
                log("modtest: auto run finished (nothing stopped it)")
                hint("MOD TEST", if t.chunk == 1 then "Finished, every part is back. The next run checks the whole car in groups." else "Finished, every part is back.", 8)
                V.modtest_focus = nil
                return
            end
            V.modtest_run(me, "next")
            if V.modscan_off or V.modtest == nil then
                V.modtest_auto = nil -- an error or no car: do not repeat it every few seconds
            end
        end
    end

    -- ---------------------------------------------------------------------------------------------------
    -- Compare (2026-12-12): the patrol cars are ordinary models (Vapid Montagne, Vapid Lowline) that only become
    -- patrol cars through mod items, and a spawned one has no police look. So: read the patrol car, spawn the same
    -- model, read that too; what only the patrol car has is the police equipment. Those parts then come off one by
    -- one (same walk as the auto run). The chassis is only logged, never removed.
    -- ---------------------------------------------------------------------------------------------------
    C.MODCMP_KEEP = { 0xD418625E, 0x75939B79, 0x5F826643, 0x18824E6B, 0x32A87BF6 } -- chassis, wear (2), dirt, paint 4 (random)
    V.modcmp = nil :: any -- { car, model, items, x, y, z, known, phase, t }

    local function installed(veh: string, label: string): { any }?
        local items = read_hashes(label, "VEHICLE::_GET_MOD_ITEMS_ON_VEHICLE", "h,buf->", veh)
        if items == nil then
            return nil
        end
        local list: { any } = {}
        for _, item in items do
            local ok, slot = pcall(vise.native.call, "VEHICLE::_GET_VEHICLE_MOD_ITEM_SLOT", "u32->u32", item)
            local oki, inst = pcall(vise.native.call, "VEHICLE::_IS_MOD_INSTALLED_ON_VEHICLE", "h,u32->b", veh, item)
            if ok and type(slot) == "number" and oki and inst == true then
                table.insert(list, { slot, item })
            end
        end
        return list
    end

    -- Police parts by slot (the item in a slot may differ per model). Montagne, seen by the user in game 2026-12-12.
    -- The compare list is ordered differently on every run: go by the slot, never by the part number.
    C.POLICE_PARTS = {
        { name = "roof light bar", slot = 0x3B15E7E2 },
        { name = "inside lights", slot = 0x216993EA },
        { name = "push bar", slot = 0x7057084C },
        { name = "prisoner cage", slot = 0xD628C6AD },
        { name = "police livery", slot = 0x805D8F10 },
        { name = "livery, second part", slot = 0x8AC08784 },
        { name = "paint (off = black)", slot = 0xFDB508CB },
    }
    V.parts_off = {} :: { [string]: { [number]: { number } } } -- car -> slot -> items taken off

    function V.part_toggle(me: string, at: number)
        local part = C.POLICE_PARTS[at]
        if V.modtest_auto ~= nil or V.modcmp ~= nil or V.modscan_off then
            hint("POLICE PARTS", if V.modscan_off then "Switched off after an error (see log)." else "Stop the running test first.", 4)
            return
        end
        local car = target_vehicle(me)
        if car == nil then
            hint("POLICE PARTS", "No car within 15 m.", 4)
            return
        end
        local off = V.parts_off[car]
        if off == nil then
            off = {}
            V.parts_off[car] = off
        end
        local items: { number } = {}
        local back = off[part.slot] ~= nil
        if back then
            items = off[part.slot]
        else
            for _, e in installed(car, "car parts") or {} do
                if e[1] == part.slot then
                    table.insert(items, e[2])
                end
            end
        end
        if #items == 0 then
            log(string.format("part: %s: slot %08X is empty on this car", part.name, part.slot))
            hint("POLICE PARTS", "This car does not have part " .. part.name .. ".", 5)
            return
        end
        for _, item in items do
            local ok, err
            if back then
                ok, err = pcall(vise.native.call, "VEHICLE::_ADD_MOD_ITEM_TO_VEHICLE", "h,u32,b->", car, item, false)
            else
                ok, err = pcall(vise.native.call, "VEHICLE::_REMOVE_MOD_ITEM_FROM_VEHICLE", "h,u32->", car, item)
            end
            log(string.format("part: %s: slot %08X item %08X %s: %s", part.name, part.slot, item, if back then "on" else "off", tostring(if ok then true else err)))
            if not ok then
                V.modscan_off = true
                return
            end
        end
        off[part.slot] = if back then nil else items
        hint("POLICE PARTS", "Part " .. part.name .. (if back then " is back ON." else " is OFF."), 6)
    end

    V.installed_mods = installed -- the car shop reads cars with it

    local function modcmp_start(me: string)
        if vehicle_of(me) ~= nil then
            hint("POLICE PARTS", "Get out and stand next to the patrol car.", 5)
            return
        end
        if V.modtest ~= nil then
            V.modtest_run(me, "restore")
            V.modtest = nil
        end
        local car = target_vehicle(me)
        local x, y, z = M.pos(me)
        if car == nil or x == nil or not V.is_police_car(car) then
            hint("POLICE PARTS", "No patrol car next to you (the nearest car must be the patrol car).", 5)
            return
        end
        local okm, model = call("ENTITY::GET_ENTITY_MODEL", "h->u64", car)
        local cx, cy = M.pos(car)
        local items = installed(car, "patrol car")
        if not okm or type(model) ~= "string" or cx == nil or items == nil then
            hint("POLICE PARTS", "Could not read the patrol car.", 5)
            return
        end
        -- the normal car appears on the side away from the patrol car
        local dx, dy = x - cx, y - cy
        local len = math.max(0.5, math.sqrt(dx * dx + dy * dy))
        local known: { [string]: boolean } = {}
        for _, v in nearby_vehicles(me) do
            known[v] = true
        end
        call("STREAMING::REQUEST_MODEL", "u64->", model)
        V.modcmp = { car = car, model = model, items = items, known = known, phase = "load", t = 0.0,
            x = x + dx / len * 7, y = y + dy / len * 7, z = z + 0.5 }
        log(string.format("modcmp: patrol car model %s: %d parts; spawning the same car without police look", model, #items))
        hint("POLICE PARTS", "Reading the patrol car. A normal car of the same model appears behind you.", 6)
    end

    local function modcmp_done(c: any)
        V.modcmp = nil
        call("STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED", "u64->", c.model)
    end

    local function modcmp_result(c: any, twin: string)
        local other = installed(twin, "normal car")
        call("ENTITY::SET_VEHICLE_AS_NO_LONGER_NEEDED", "buf->", M.handle_buf(twin))
        modcmp_done(c)
        if other == nil or #other == 0 then
            hint("POLICE PARTS", "Could not read the normal car.", 5)
            return
        end
        local has_item: { [number]: boolean }, has_slot: { [number]: number } = {}, {}
        for _, e in other do
            has_item[e[2]], has_slot[e[1]] = true, e[2]
        end
        local keep: { [number]: boolean } = {}
        for _, h in C.MODCMP_KEEP do
            keep[h] = true
        end
        local extra: { any }, changed: { any }, police_items: { [number]: boolean } = {}, {}, {}
        for _, e in c.items do
            police_items[e[2]] = true
            if not has_item[e[2]] then
                local theirs = has_slot[e[1]]
                log(string.format("modcmp: patrol only: slot %08X item %08X (%s)%s", e[1], e[2],
                    if theirs == nil then "slot empty on the normal car" else string.format("normal car has %08X", theirs),
                    if keep[e[1]] then " not tested" else ""))
                if not keep[e[1]] then
                    table.insert(if theirs == nil then extra else changed, e)
                end
            end
        end
        for _, e in other do
            if not police_items[e[2]] then
                log(string.format("modcmp: normal only: slot %08X item %08X", e[1], e[2]))
            end
        end
        local cand: { any } = extra
        for _, e in changed do
            table.insert(cand, e)
        end
        log(string.format("modcmp: normal car %d parts; %d parts only on the patrol car to test", #other, #cand))
        if #cand == 0 then
            hint("POLICE PARTS", "Both cars have the same parts (see log).", 8)
            return
        end
        V.modtest = { veh = c.car, cand = cand, idx = 1, removed = {}, chunk = 1 }
        V.modtest_auto = 3.0
        hint("POLICE PARTS", string.format("%d parts only the patrol car has. They come off one by one now: watch the patrol car.", #cand), 5)
    end

    function V.modcmp_tick(me: string, dt: number)
        local c = V.modcmp
        c.t += dt
        if not valid(c.car) then
            log("modcmp: the patrol car is gone")
            modcmp_done(c)
            return
        end
        if c.phase == "load" then
            local ok, loaded = call("STREAMING::HAS_MODEL_LOADED", "u64->b", c.model)
            if ok and loaded == true then
                local okc, taken = pcall(vise.native.call, "VISE::_CREATE_VEHICLE", "u64,v3,f32->i32", c.model, c.x, c.y, c.z, 0.0)
                if okc and taken == 1 then
                    c.phase, c.t = "find", 0.0
                    return
                elseif not okc or taken ~= 0 then
                    c.t = 99
                end
            end
        elseif c.t >= 1.5 then -- its parts need a moment
            for _, v in nearby_vehicles(me) do
                local okm, model = call("ENTITY::GET_ENTITY_MODEL", "h->u64", v)
                local vx, vy = M.pos(v)
                if not c.known[v] and v ~= c.car and okm and model == c.model and vx ~= nil
                    and (vx - c.x) ^ 2 + (vy - c.y) ^ 2 < 64 then
                    modcmp_result(c, v)
                    return
                end
            end
        end
        if c.t > 8 then
            log("modcmp: no normal car (phase " .. c.phase .. ")")
            hint("POLICE PARTS", "The normal car did not appear. Try again with more room behind you.", 6)
            modcmp_done(c)
        end
    end

    function V.modtest_run(me: string, what: string)
        if what == "compare" then
            if V.modtest_auto ~= nil then
                what = "auto" -- a second click stops the walk
            elseif V.modcmp ~= nil or V.modscan_off then
                hint("POLICE PARTS", if V.modscan_off then "Switched off after an error (see log)." else "Already running.", 4)
                return
            else
                modcmp_start(me)
                return
            end
        end
        if what == "auto" then
            if V.modtest_auto ~= nil then
                V.modtest_auto = nil
                local t = V.modtest
                local last = if t ~= nil and #t.removed > 0 then t.removed[#t.removed] else nil
                log(string.format("modtest: auto STOPPED, %d part(s) off, last: slot %08X item %08X", if t then #t.removed else 0, if last then last[1] else 0, if last then last[2] else 0))
                if t ~= nil and t.chunk > 1 and #t.removed > 0 then
                    local focus: { number } = {}
                    V.modtest_focus = focus
                    for _, r in t.removed do
                        table.insert(focus, r[1])
                        log(string.format("modtest: focus group: slot %08X item %08X", r[1], r[2]))
                    end
                    hint("MOD TEST", "Stopped in a group of " .. tostring(#t.removed) .. ". Put the parts back, then run auto again: it goes through that group one by one.", 8)
                else
                    if last ~= nil and t ~= nil then
                        local okm, model = call("ENTITY::GET_ENTITY_MODEL", "h->u32", t.veh)
                        local prev = t.cand[t.idx - 2]
                        log(string.format("modtest: FOUND candidate: model %s slot %08X item %08X (part before it: slot %08X)",
                            if okm then string.format("%08X", model) else "?", last[1], last[2], if prev then prev[1] else 0))
                    end
                    hint("MOD TEST", "Stopped. The current part stays off (see log). Use 'put the parts back' when done.", 6)
                end
            else
                if V.modtest ~= nil then
                    V.modtest_run(me, "restore") -- start clean: everything back, fresh candidate list
                    V.modtest = nil
                end
                V.modtest_auto = 0.1
                log("modtest: auto run started")
                hint("MOD TEST", "Running: a part comes off every few seconds. Click again the moment the roof bar is gone.", 6)
            end
            return
        end
        if V.modscan_off then
            hint("MOD TEST", "Switched off after an error (see log).", 4)
            return
        end
        -- a run stays with its car, even when another one is closer now
        local veh = if V.modtest ~= nil and valid(V.modtest.veh) then V.modtest.veh else target_vehicle(me)
        if veh == nil then
            hint("MOD TEST", "No vehicle: sit in a car or stand within 15 m.", 4)
            return
        end
        local t = V.modtest
        if what == "restore" then
            V.modtest_auto = nil
            if t == nil or #t.removed == 0 then
                hint("MOD TEST", "Nothing was removed.", 3)
                return
            end
            for _, r in t.removed do
                local ok, err = pcall(vise.native.call, "VEHICLE::_ADD_MOD_ITEM_TO_VEHICLE", "h,u32,b->", t.veh, r[2], false)
                log(string.format("modtest: restored slot %08X item %08X: %s", r[1], r[2], tostring(ok or err)))
                if not ok then
                    V.modscan_off = true
                end
            end
            t.removed = {}
            t.idx = 1
            hint("MOD TEST", "Parts put back.", 4)
            return
        end
        if t == nil or t.veh ~= veh then
            local items = read_hashes("test items", "VEHICLE::_GET_MOD_ITEMS_ON_VEHICLE", "h,buf->", veh)
            if items == nil then
                hint("MOD TEST", "Could not read the car's parts.", 4)
                return
            end
            local skip: { [number]: boolean } = {}
            for _, h in C.MODTEST_SKIP do
                skip[h] = true
            end
            local focus: { number }? = V.modtest_focus
            local only: { [number]: boolean } = {}
            if focus ~= nil then
                for _, h in focus do
                    only[h] = true
                end
            end
            local cand: { any } = {}
            for _, item in items do
                local ok, slot = pcall(vise.native.call, "VEHICLE::_GET_VEHICLE_MOD_ITEM_SLOT", "u32->u32", item)
                local oki, inst = pcall(vise.native.call, "VEHICLE::_IS_MOD_INSTALLED_ON_VEHICLE", "h,u32->b", veh, item)
                if ok and type(slot) == "number" and not skip[slot] and (focus == nil or only[slot]) and oki and inst == true then
                    table.insert(cand, { slot, item })
                end
            end
            local chunk = if focus ~= nil then 1 else 10
            t = { veh = veh, cand = cand, idx = 1, removed = {}, chunk = chunk }
            V.modtest = t
            local okm, model = call("ENTITY::GET_ENTITY_MODEL", "h->u32", veh)
            log(string.format("modtest: model %s: %d parts to check, %d at a time", if okm then string.format("%08X", model) else "?", #cand, chunk))
        end
        -- only one part is missing at a time: put the previous one back first
        for _, r in t.removed do
            local okr = pcall(vise.native.call, "VEHICLE::_ADD_MOD_ITEM_TO_VEHICLE", "h,u32,b->", t.veh, r[2], false)
            log(string.format("modtest: put back slot %08X item %08X: %s", r[1], r[2], tostring(okr)))
        end
        t.removed = {}
        local c = t.cand[t.idx]
        if c == nil then
            hint("MOD TEST", "That was the last part; everything is back. Press restore to start again.", 5)
            return
        end
        local first = t.idx
        for _ = 1, t.chunk do
            local c2 = t.cand[t.idx]
            if c2 == nil then
                break
            end
            local ok, err = pcall(vise.native.call, "VEHICLE::_REMOVE_MOD_ITEM_FROM_VEHICLE", "h,u32->", veh, c2[2])
            if not ok then
                V.modscan_off = true
                log("modtest: remove failed: " .. tostring(err))
                hint("MOD TEST", "Remove failed, test off (see log).", 5)
                return
            end
            table.insert(t.removed, c2)
            t.idx += 1
        end
        log(string.format("modtest: removed parts %d to %d of %d (chunk %d)", first, t.idx - 1, #t.cand, t.chunk))
        for k = first, t.idx - 1 do
            local c2 = t.cand[k]
            if t.chunk == 1 then
                log(string.format("modtest: part off: slot %08X item %08X", c2[1], c2[2]))
            end
        end
        hint("MOD TEST", if t.chunk == 1 then string.format("Part %d of %d is off. Click the auto button when the roof bar is gone.", first, #t.cand)
            else string.format("Parts %d to %d of %d are off. Click the auto button when the roof bar is gone.", first, t.idx - 1, #t.cand), 6)
    end

    function V.modscan(me: string)
        if V.modscan_off then
            log("modscan: switched off for this session (an earlier call failed)")
            return
        end
        begin(me)
    end
end
