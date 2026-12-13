-- Leonida Patrol: bridge to our own native plugin (plugins/leonida_native.asi, source in Modding/LeonidaNative).
-- Luau cannot give weapons itself (the async give native needs a script task token). The plugin does it:
-- we write a command into our own storage (key "native_cmd", file scripts/.data/leonida_patrol.json) and the
-- plugin picks it up within ~100 ms. The result is read from game state (HAS_PED_GOT_WEAPON), so the mod
-- works the same when the plugin is missing: the job just times out with a log line.
-- Untested in game (2026-12-11). Log prefix: "native:".

return function(M: any)
    local C: any, V: any = M.C, M.V
    local log, call, valid, pos, dist_between = M.log, M.call, M.valid, M.pos, M.dist_between
    local is_cop_quiet = M.is_cop_quiet

    -- Verified weapon keys (vise-menu kCuratedWeaponKits, 1.0.2.1).
    C.NATIVE_WEAPONS = {
        pistol = { key = 0x5875B5DC, name = "Klose K17", ammo = 120 },
        smg = { key = 0x9B877501, name = "Vom Feuer VF5", ammo = 250 },
        shotgun = { key = 0x2E40179C, name = "Girardi AZ1200", ammo = 80 },
        knife = { key = 0x4969611C, name = "Combat Knife", ammo = 1 },
    }
    C.NATIVE_GIVE_TIMEOUT_S = 8

    V.native_seq = tonumber(vise.storage.get("native_seq")) or 0
    V.native_jobs = {} :: { any }
    V.native_test_want = false
    V.native_ping_want = false
    V.native_fight_want = false
    V.native_fights = {} :: { any }
    C.NATIVE_FIGHT_S = 5.0

    -- HAS_PED_GOT_WEAPON alone misses some weapons (seen with the taser). vise-menu accepts either one,
    -- so do we (2026-12-12).
    local function owns_weapon(ped: string, key: number): boolean
        local ok, has = call("WEAPON::HAS_PED_GOT_WEAPON", "h,u32,i32,b->b", ped, key, 0, false)
        if ok and has == true then
            return true
        end
        local okc, carry = call("WEAPON::IS_PED_CARRYING_WEAPON", "h,u32->b", ped, key)
        return okc and carry == true
    end

    local function send(cmd: any)
        V.native_seq += 1
        cmd.seq = V.native_seq
        vise.storage.set("native_seq", V.native_seq)
        vise.storage.set("native_cmd", cmd)
    end

    -- Ask the plugin to put a weapon into a ped's inventory. Returns false if there is nothing to do.
    -- opts (all optional): fight = true -> the ped attacks `target` (default: the officer) for C.NATIVE_FIGHT_S seconds
    -- fit: "swap" (default) throws out what is in the weapon's carry class, "keep" only takes a free place.
    -- once armed; target = ped handle; on_done = function(has) called once the weapon is there (or the wait ran out).
    -- timeout = seconds to wait (default C.NATIVE_GIVE_TIMEOUT_S); with it the weapon is not taken in hand blindly.
    function V.native_give(ped: string, id: string, opts: any?): boolean
        opts = opts or {}
        local w = C.NATIVE_WEAPONS[id]
        if w == nil or not valid(ped) then
            return false
        end
        if owns_weapon(ped, w.key) then
            log("native: ped already has " .. w.name)
            table.insert(V.native_jobs, { ped = ped, id = id, t = 0.0, fight = opts.fight == true, target = opts.target, on_done = opts.on_done, seconds = opts.seconds, timeout = opts.timeout })
            return true
        end
        send({ op = if opts.acquire then "acquire" else "give", ped = M.hex(ped), item = string.format("%08X", w.key), fit = opts.fit or "swap", slot = opts.slot })
        table.insert(V.native_jobs, { ped = ped, id = id, t = 0.0, fight = opts.fight == true, target = opts.target, on_done = opts.on_done, seconds = opts.seconds, timeout = opts.timeout })
        log("native: give " .. w.name .. " requested (seq " .. tostring(V.native_seq) .. ")")
        return true
    end

    -- Any native by hash through the plugin (op "call", plugin 0.3.0). args = "h:<32 hex> i:-1 u:7 f:1.5 b:1 q:<hex>",
    -- no pointer arguments. The return value only appears in the log ("leonida_native: call seq N ... ret 0x...").
    function V.native_call(hash: string, args: string)
        send({ op = "call", hash = hash, args = args })
        log("native: call " .. hash .. " " .. args .. " (seq " .. tostring(V.native_seq) .. ")")
    end

    -- Uniform with the player's own head (plugin 0.4.2, op "uniform"). own = the player's clothes, dst = the collection to
    -- finish: a copy of an officer, or (saved = true) a copy of the player that gets the saved uniform. Item lists for
    -- analysis: .data/leonida_native_uniform_list.txt; saved clothes: .data/leonida_native_uniform_<sex>.txt.
    function V.native_uniform(own: number, dst: number, sex: string, saved: boolean)
        send({ op = "uniform", own = own, dst = dst, sex = sex, saved = if saved then 1 else 0 })
        log(string.format("native: uniform own %d -> %d, %s (seq %d)", own, dst, if saved then "saved clothes" else "officer", V.native_seq))
    end

    function V.native_ping()
        send({ op = "ping" })
        V.native_call_test_t = 0.6 -- then one harmless call: GET_ENTITY_HEALTH of the player (the log shows 'call ... ret')
        log("native: ping sent (seq " .. tostring(V.native_seq) .. "), look for 'leonida_native: ping' in the log")
    end

    local function arm(ped: string, w: any)
        -- ammo to the maximum, then take the weapon in hand (same steps vise-menu does after a give)
        local okt, ammo_type = call("WEAPON::GET_PED_AMMO_TYPE_FROM_WEAPON", "h,u32->u32", ped, w.key)
        if okt and type(ammo_type) == "number" and ammo_type ~= 0 then
            call("WEAPON::SET_PED_AMMO_BY_TYPE", "h,u32,i32,u32->", ped, ammo_type, w.ammo, 0)
        end
        call("WEAPON::SET_CURRENT_PED_WEAPON", "h,u32,b,i32,b,b,i32->", ped, w.key, true, 0, false, false, 4)
    end

    V.native_arm = function(ped: string, id: string)
        arm(ped, C.NATIVE_WEAPONS[id])
    end
    function V.native_has(ped: string, id: string): boolean
        return owns_weapon(ped, C.NATIVE_WEAPONS[id].key)
    end

    -- Experiment (user approved 2026-12-12): the armed ped attacks the officer for a few seconds.
    -- TASK_COMBAT_PED signature is unverified; V.ai switches group "combat" off on an error.
    -- true while this ped has a fight task from us (other code must not give it new orders: the partner's follow/cover
    -- tasks overwrote the combat task, 2026-12-12: in_combat=false after 2 s, the partner only drew the gun)
    function V.native_fighting(ped: string): boolean
        for _, f in V.native_fights do
            if f.ped == ped then
                return true
            end
        end
        return false
    end

    local function start_fight(j: any, me: string, has: boolean)
        if j.on_done ~= nil then
            pcall(j.on_done, has)
        end
        if not j.fight then
            return
        end
        -- one fight task per ped: a second click only restarts the timer
        for _, f in V.native_fights do
            if f.ped == j.ped then
                f.t = 0.0
                log("native: fight already running for this ped")
                return
            end
        end
        local target = j.target or me
        if not valid(target) then
            log("native: fight target is gone")
            return
        end
        local ok = V.ai("combat", "TASK::TASK_COMBAT_PED", "h,h,u32,i32,i32,i32->", j.ped, target, 0, 16, 6000, 0)
        log("native: fight task " .. (ok and "started" or "FAILED (group combat now off)"))
        if ok then
            table.insert(V.native_fights, { ped = j.ped, target = target, t = 0.0, logged = false, dur = j.seconds })
        end
    end

    function V.update_native(me: string, dt: number)
        if V.native_call_test_t ~= nil then
            V.native_call_test_t -= dt
            if V.native_call_test_t <= 0 then
                V.native_call_test_t = nil
                V.native_call("0x158C3F087DC97878", "h:" .. M.hex(me))
            end
        end
        if V.modscan_want then
            V.modscan_want = false
            pcall(V.modscan, me)
        end
        if V.modtest_want ~= nil then
            local w = V.modtest_want
            V.modtest_want = nil
            local ok, err = pcall(V.modtest_run, me, w)
            if not ok then
                log("modtest: ERROR: " .. tostring(err))
            end
        end
        if V.part_want ~= nil then
            local at = V.part_want
            V.part_want = nil
            local ok, err = pcall(V.part_toggle, me, at)
            if not ok then
                log("part: ERROR: " .. tostring(err))
            end
        end
        if V.modcmp ~= nil then
            local ok, err = pcall(V.modcmp_tick, me, dt)
            if not ok then
                V.modcmp = nil
                log("modcmp: ERROR: " .. tostring(err))
            end
        end
        if V.modtest_auto ~= nil then
            local ok, err = pcall(V.modtest_auto_tick, me, dt)
            if not ok then
                V.modtest_auto = nil
                log("modtest: ERROR, run ended: " .. tostring(err))
            end
        end
        if V.modscan_job ~= nil then
            pcall(V.modscan_tick)
        end
        if V.native_ping_want then
            V.native_ping_want = false
            V.native_ping()
        end
        if V.native_test_want or V.native_fight_want then
            local mode = V.native_fight_want -- true: attacks the officer, "ped": attacks another person nearby
            V.native_test_want = false
            V.native_fight_want = false
            -- the nearest persons within 25 m (never the player, never a cop)
            local mx, my, mz = pos(me)
            local first: string? = nil
            local second: string? = nil
            local d1, d2 = 25.0, 25.0
            if mx ~= nil then
                for _, h in V.nearby_peds(me) do
                    if h ~= V.group_ped and V.is_person(me, h) and not is_cop_quiet(h) then
                        local d = dist_between(me, h)
                        if d ~= nil and d < d1 then
                            second, d2 = first, d1
                            first, d1 = h, d
                        elseif d ~= nil and d < d2 then
                            second, d2 = h, d
                        end
                    end
                end
            end
            if first == nil then
                log("native: test, no ped within 25 m")
            elseif mode == "ped" and second == nil then
                log("native: test, need two people within 25 m")
            else
                log("native: test, giving a pistol to a ped " .. string.format("%.1f", d1) .. " m away" ..
                    (if mode == "ped" then ", it attacks another person" else ", it attacks you"))
                V.native_give(first, "pistol", { fight = mode ~= false, target = if mode == "ped" then second else nil })
            end
        end

        local fights = V.native_fights
        for i = #fights, 1, -1 do
            local f = fights[i]
            f.t += dt
            local stop = not valid(f.ped) or f.t >= (f.dur or C.NATIVE_FIGHT_S)
            if valid(f.ped) and not f.logged and f.t >= 2.0 then
                f.logged = true
                local ok, inc = call("PED::IS_PED_IN_COMBAT", "h,h->b", f.ped, f.target or me)
                log("native: fight check at 2 s: in_combat=" .. tostring(ok and inc))
            end
            if stop then
                if valid(f.ped) then
                    call("TASK::CLEAR_PED_TASKS_IMMEDIATELY", "h,b,b->", f.ped, false, false)
                end
                log("native: fight over")
                table.remove(fights, i)
            end
        end

        local jobs = V.native_jobs
        for i = #jobs, 1, -1 do
            local j = jobs[i]
            j.t += dt
            local w = C.NATIVE_WEAPONS[j.id]
            local done = false
            if not valid(j.ped) then
                done = true
                log("native: " .. w.name .. " job dropped (ped gone)")
            else
                if owns_weapon(j.ped, w.key) then
                    arm(j.ped, w)
                    log("native: " .. w.name .. " given and armed after " .. string.format("%.1f", j.t) .. " s")
                    start_fight(j, me, true)
                    done = true
                elseif j.timeout ~= nil and j.t >= j.timeout then
                    log("native: " .. w.name .. " did not arrive within " .. tostring(j.timeout) .. " s")
                    start_fight(j, me, false)
                    done = true
                elseif j.t >= C.NATIVE_GIVE_TIMEOUT_S then
                    -- The check was unreliable once (2026-12-12: ped held the pistol, check said no): arm anyway.
                    arm(j.ped, w)
                    log("native: " .. w.name .. " not confirmed by HAS_PED_GOT_WEAPON after " ..
                        tostring(C.NATIVE_GIVE_TIMEOUT_S) .. " s, armed anyway (see 'leonida_native:' lines)")
                    start_fight(j, me, false)
                    done = true
                end
            end
            if done then
                table.remove(jobs, i)
            end
        end
    end
end
