-- Leonida Patrol: an officer in the player's own ped group. Used by the patrol partner (leonida_patrol_partner.luau)
-- and by the F4 test button. The game's group AI does the work: follow, get in, get out, fight along.
-- This module gives NO task orders after the join; it only sets the officer up and watches.
-- Same setup as the vise-menu bodyguards (VISE 0.4.0, trainer.cpp configure_bodyguard) plus two guards against
-- pulling the player out of the car. One failing native switches the experiment off for the session (V.ai_off.group).
-- Log prefix: "group:". Confirmed in game 2026-12-12 with the test button: got into the passenger side, got out with the
-- player, fought the armed attacker. Use as the partner is untested.

return function(M: any)
    local C: any, V: any = M.C, M.V
    local log, hint, call, valid = M.log, M.hint, M.call, M.valid
    local dist_between, vehicle_of, driver_of = M.dist_between, M.vehicle_of, M.driver_of
    local is_dead, is_cop_quiet, handle_buf = M.is_dead, M.is_cop_quiet, M.handle_buf

    C.GROUP_PICK_M = 25 -- the officer must be this close to be picked
    C.GROUP_RANGE_M = 150 -- separation range of the group
    C.GROUP_LOST_M = 150
    C.GROUP_CHECK_S = 0.25
    C.GROUP_REPORT_S = 5
    -- Fixed passenger seat. Its native (SET_PED_GROUP_MEMBER_PASSENGER_INDEX h,i32->, 0x139430C3F4224726) is only
    -- "corroborated" and used in no shipped code. User-approved 2026-12-12 for this case only: it switches itself on
    -- (for the session) once an officer took the player's wheel. Own V.ai group: an error only loses the fixed seat.
    C.GROUP_FIXED_SEAT = false

    -- ePedScriptConfigFlags, names hash-verified (docs/re-deep/ped-flags-anims-tasks-1.0.2.1)
    local FLAG = {
        dont_influence_wanted = 7, keep_relationship = 31, can_attack_friendly = 33, dont_enter_vehicles = 41,
        no_shuffle_to_wheel = 51, forced_seat = 58, never_leaves_group = 222,
    }
    -- eCombatAttributes
    local ATTR = {
        best_weapon = 6, always_fight = 7, always_flee = 8, commandeer_vehicles = 19, no_flee_from_combat = 43,
        infinite_clips = 107,
    }

    V.group_want = false -- set by the F4 button, handled in the tick
    V.group_ped = nil :: string? -- other code leaves this officer alone
    V.group_test = nil :: any

    -- a native that answers something; an error switches the experiment off like V.ai does
    local function ask(name: string, sig: string, ...: any): any
        if V.ai_off.group then
            return nil
        end
        local ok, value = pcall(vise.native.call, name, sig, ...)
        if not ok then
            V.ai_off.group = true
            log("group: off for this session: " .. name .. ": " .. tostring(value))
            return nil
        end
        return value
    end

    local function set_flag(ped: string, flag: number, on: boolean)
        V.ai("group", "PED::SET_PED_CONFIG_FLAG", "h,i32,b->", ped, flag, on)
    end

    local function set_attr(ped: string, attr: number, on: boolean)
        V.ai("group", "PED::SET_PED_COMBAT_ATTRIBUTES", "h,i32,b->", ped, attr, on)
    end

    -- "wait here": out of the group but still ours; back in when released from waiting
    function V.group_hold(on: boolean)
        local g = V.group_test
        if g == nil or g.held == on then
            return
        end
        g.held = on
        set_flag(g.ped, FLAG.never_leaves_group, not on)
        if on then
            V.ai("group", "PED::REMOVE_PED_FROM_GROUP", "h->", g.ped)
        else
            V.ai("group", "PED::SET_PED_AS_GROUP_MEMBER", "h,h->", g.ped, g.group)
            g.joined, g.age = false, 0.0 -- check again that the game took them
        end
        log("group: officer " .. (if on then "waits, out of the group" else "back in the group"))
    end

    -- script unload. On a reload the partner stays as they are: the new version takes them back (V.load_work).
    function V.group_unload(reason: string?)
        if reason == "reload" and V.group_test ~= nil and V.group_test.on_end ~= nil then
            V.group_test, V.group_ped = nil, nil
            return
        end
        V.group_release("unload")
    end

    function V.group_release(why: string)
        local g = V.group_test
        if g == nil then
            return
        end
        V.group_test, V.group_ped = nil, nil
        -- plain calls on purpose: this must also run after an error switched the experiment off
        if valid(g.ped) then
            call("PED::SET_PED_CONFIG_FLAG", "h,i32,b->", g.ped, FLAG.never_leaves_group, false)
            call("PED::REMOVE_PED_FROM_GROUP", "h->", g.ped)
            call("PED::SET_PED_CONFIG_FLAG", "h,i32,b->", g.ped, FLAG.forced_seat, false)
            call("PED::SET_PED_COMBAT_ATTRIBUTES", "h,i32,b->", g.ped, ATTR.commandeer_vehicles, true)
            call("PED::SET_PED_COMBAT_ATTRIBUTES", "h,i32,b->", g.ped, ATTR.infinite_clips, false)
            if g.old_rel ~= nil then
                call("PED::SET_PED_RELATIONSHIP_GROUP_DEFAULT_HASH", "h,u32->", g.ped, g.old_rel)
                call("PED::SET_PED_RELATIONSHIP_GROUP_HASH", "h,u32->", g.ped, g.old_rel)
            end
            if why ~= "dead" and vehicle_of(g.ped) ~= nil then
                call("PED::_WARP_PED_OUT_OF_VEHICLE", "h->", g.ped) -- never drive off in your car
            end
            call("ENTITY::SET_ENTITY_AS_NO_LONGER_NEEDED", "buf->", handle_buf(g.ped))
        end
        log("group: officer released (" .. why .. ")")
        if g.on_end ~= nil then
            g.on_end(why)
        end
    end

    local function nearest_officer(me: string): string?
        if V.nearby_peds_broken then
            return nil
        end
        local best: string?, best_d = nil, C.GROUP_PICK_M
        local partner = if V.partner ~= nil then (V.partner :: any).ped else nil
        local ghost = if V.ghost ~= nil then V.ghost.ped else nil
        for _, h in V.nearby_peds(me) do
            if h ~= me and h ~= partner and h ~= ghost and not is_dead(h) and vehicle_of(h) == nil and is_cop_quiet(h) then
                local d = dist_between(me, h)
                if d < best_d then
                    best, best_d = h, d
                end
            end
        end
        return best
    end

    -- the player's group: the one the game already has, else a new one led by the player
    local function player_group(me: string): string?
        local group = ask("PED::GET_PED_GROUP_INDEX", "h->h", me)
        if vise.native.handle_valid(group) and ask("PED::DOES_GROUP_EXIST", "h->b", group) == true then
            log("group: the player already has a group")
            return group
        end
        group = ask("PED::CREATE_GROUP", "->h")
        if not vise.native.handle_valid(group) then
            return nil
        end
        V.ai("group", "PED::SET_PED_AS_GROUP_LEADER", "h,h,b->", me, group, true)
        log("group: new group, the player leads it")
        return group
    end

    -- Takes `cop` into the player's group. on_end(why): called once when they are out again, whatever the reason
    -- (nil = the F4 test). Returns false when it did not work (on_end is not called then).
    function V.group_start(me: string, cop: string, on_end: ((why: string) -> ())?): boolean
        if V.ai_off.group then
            return false
        end
        if V.group_test ~= nil then
            V.group_release("another officer")
        end
        local group = player_group(me)
        if group == nil then
            log("group: no group")
            return false
        end
        local old_rel = ask("PED::GET_PED_RELATIONSHIP_GROUP_HASH", "h->u32", cop)
        local my_rel = ask("PED::GET_PED_RELATIONSHIP_GROUP_HASH", "h->u32", me)
        if old_rel == my_rel then
            old_rel = C.COP_GROUP % 0x100000000 -- taken over after a script reload: still carries the player's group
        end
        V.group_ped = cop
        V.group_test = {
            ped = cop, leader = me, group = group, old_rel = old_rel, age = 0.0, check_t = 0.0, report_t = 0.0,
            joined = false, held = false, where = "", wheel_car = nil, wheel_t = 99.0, fights = {}, shot = false,
        }
        call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", cop, true, true)
        -- V.calm_cops made the officer deaf to what happens around them; a group member has to react
        V.ai("group", "PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS", "h,b->", cop, false)

        V.ai("group", "PED::SET_GROUP_SEPARATION_RANGE", "h,f32->", group, C.GROUP_RANGE_M) -- before the join: it is checked there
        V.ai("group", "PED::SET_GROUP_FORMATION", "h,i32->", group, 0) -- loose
        V.ai("group", "PED::SET_PED_AS_GROUP_MEMBER", "h,h->", cop, group)
        if type(my_rel) == "number" and my_rel ~= 0 then
            V.ai("group", "PED::SET_PED_RELATIONSHIP_GROUP_DEFAULT_HASH", "h,u32->", cop, my_rel)
            V.ai("group", "PED::SET_PED_RELATIONSHIP_GROUP_HASH", "h,u32->", cop, my_rel)
        end
        set_flag(cop, FLAG.dont_influence_wanted, true)
        set_flag(cop, FLAG.can_attack_friendly, false)
        set_flag(cop, FLAG.dont_enter_vehicles, false)
        set_flag(cop, FLAG.never_leaves_group, true)
        set_flag(cop, FLAG.keep_relationship, true)
        set_flag(cop, FLAG.no_shuffle_to_wheel, true)
        set_attr(cop, ATTR.best_weapon, true)
        set_attr(cop, ATTR.always_fight, true)
        set_attr(cop, ATTR.always_flee, false)
        set_attr(cop, ATTR.no_flee_from_combat, true)
        set_attr(cop, ATTR.infinite_clips, true)
        set_attr(cop, ATTR.commandeer_vehicles, false) -- no carjacking, so not the player's car either
        if C.GROUP_FIXED_SEAT then
            if V.ai("group_seat", "PED::SET_PED_GROUP_MEMBER_PASSENGER_INDEX", "h,i32->", cop, 0) then
                set_flag(cop, FLAG.forced_seat, true)
                log("group: fixed seat: front passenger")
            end
        end
        -- once, so the beat the officer was walking ends and the group AI takes over (seated after a reload: leave them)
        if vehicle_of(cop) == nil then
            V.ai("group", "TASK::CLEAR_PED_TASKS_IMMEDIATELY", "h,b,b->", cop, false, false)
        end
        if V.ai_off.group then
            V.group_release("a native failed")
            return false
        end
        V.group_test.on_end = on_end
        log(string.format("group: officer %.1f m away set up (rel group 0x%08X -> 0x%08X)", dist_between(me, cop),
            tonumber(old_rel) or 0, tonumber(my_rel) or 0))
        return true
    end

    -- the F4 button
    local function start_test(me: string)
        local cop = nearest_officer(me)
        if cop == nil then
            hint("EXPERIMENT", "No officer on foot within 25 m.", 4)
            log("group: no officer on foot within " .. tostring(C.GROUP_PICK_M) .. " m")
        elseif V.group_start(me, cop, nil) then
            hint("EXPERIMENT", "Officer added to your group. Walk, drive, get into a fight. Press the button again to release.", 7)
        else
            hint("EXPERIMENT", "That did not work. See vise.log.", 6)
        end
    end

    -- the test tells what happened itself; the partner does it in on_end
    local function test_hint(g: any, text: string)
        if g.on_end == nil then
            hint("EXPERIMENT", text, 6)
        end
    end

    -- what the game makes of it, as log lines
    local function watch(g: any, me: string)
        local ped = g.ped
        local d = dist_between(me, ped)

        if not g.joined and not g.held and g.age >= 1 then
            g.joined = true
            if ask("PED::GET_PED_GROUP_INDEX", "h->h", ped) == g.group then
                log("group: the game confirms the officer is in the group")
            else
                V.group_release("the game did not take them into the group")
                test_hint(g, "The game did not take the officer into your group.")
                return
            end
        end

        -- the wheel: GET_DRIVER_OF_VEHICLE, because GET_VEHICLE_PED_IS_USING may already count a ped still getting in
        local my_car = vehicle_of(me)
        if my_car ~= nil and driver_of(my_car) == me then
            if g.wheel_car ~= my_car then
                log(string.format("group: the player is at the wheel, officer %.1f m away", d))
            end
            g.wheel_car, g.wheel_t = my_car, 0.0
        elseif g.wheel_car ~= nil then
            g.wheel_t += C.GROUP_CHECK_S
            if valid(g.wheel_car) and driver_of(g.wheel_car) == ped then
                log(string.format("group: BAD: the officer sits at the wheel %.1f s after the player did", g.wheel_t))
                C.GROUP_FIXED_SEAT = true
                V.group_release("wheel")
                test_hint(g, "The officer took the wheel. Test stopped. The next try uses a fixed passenger seat.")
                return
            elseif g.wheel_t > 10 then
                g.wheel_car = nil
            end
        end

        local car = vehicle_of(ped)
        local where = if car == nil then "on foot" elseif car == my_car then "in the player's car" else "in another car"
        if where ~= g.where then
            log(string.format("group: officer %s (%.1f m, %.0f s after the join)", where, d, g.age))
            g.where = where
        end

        -- fights: against us = stop, against the people we know are fighting = what we hope for
        if ask("PED::IS_PED_IN_COMBAT", "h,h->b", ped, me) == true then
            log("group: BAD: the officer attacks the player")
            call("TASK::CLEAR_PED_TASKS_IMMEDIATELY", "h,b,b->", ped, false, false)
            V.group_release("attack")
            test_hint(g, "The officer attacked you. Test stopped.")
            return
        end
        local foes: { string } = {}
        for _, f in V.native_fights do
            table.insert(foes, f.ped)
        end
        local s = M.stop()
        if s ~= nil and s.driver ~= nil then
            table.insert(foes, s.driver)
        end
        for _, foe in foes do
            if not g.fights[foe] and valid(foe) and ask("PED::IS_PED_IN_COMBAT", "h,h->b", ped, foe) == true then
                g.fights[foe] = true
                log("group: GOOD: the officer fights the attacker / suspect")
            end
        end
        if not g.shot and ask("PED::IS_PED_SHOOTING", "h->b", ped) == true then
            g.shot = true
            log("group: the officer shoots")
        end

        if g.on_end == nil and g.report_t >= C.GROUP_REPORT_S then
            g.report_t = 0.0
            log(string.format("group: officer %s, %.1f m away", where, d))
        end
    end

    -- every tick, on and off duty
    function V.update_group(me: string, dt: number)
        if V.group_want then
            V.group_want = false
            if V.partner ~= nil then
                hint("EXPERIMENT", "You have a partner already. Dismiss them first.", 4)
            elseif V.group_test ~= nil then
                V.group_release("button")
                hint("EXPERIMENT", "Officer released from your group.", 4)
            else
                start_test(me)
            end
        end
        local g = V.group_test
        if g == nil then
            return
        end
        g.age += dt
        g.check_t += dt
        g.report_t += dt
        if g.check_t < C.GROUP_CHECK_S then
            return
        end
        g.check_t = 0.0
        if V.ai_off.group then
            V.group_release("a native failed")
        elseif not valid(g.ped) or is_dead(g.ped) then
            V.group_release("dead")
            test_hint(g, "The officer is down or gone.")
        elseif me ~= g.leader then
            V.group_release("the player character changed")
        elseif dist_between(me, g.ped) > C.GROUP_LOST_M then
            V.group_release("lost")
            test_hint(g, "The officer did not keep up.")
        else
            watch(g, me)
        end
    end
end
