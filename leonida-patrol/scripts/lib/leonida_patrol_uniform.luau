-- Leonida Patrol: uniform on duty and the police relationship group.
-- Part of leonida_patrol.luau (moved out to stay under the script size
-- limit). The main script calls the returned function once, at the place
-- the code used to stand, with the helpers it needs.

return function(M: any)
    local C: any, V: any = M.C, M.V
    local log = M.log
    local call = M.call
    local dist_between = M.dist_between
    local vehicle_of = M.vehicle_of
    local is_dead = M.is_dead
    local is_cop_quiet = M.is_cop_quiet
    local hint = M.hint
    local find_officer = M.find_officer

    -- ---------------------------------------------------------------------------
    -- Uniform (VISE 0.4.0: VISE::_LOAD_OUTFIT_COLLECTION, luau-cookbook
    -- "Dressing a Ped From an Outfit Collection", tested in game by VISE)
    -- ---------------------------------------------------------------------------
    -- On duty: keep a copy of the player's own clothes, copy the outfit of the
    -- nearest officer on foot (same sex as the player) and put it on the player.
    -- Off duty: put the own copy back on. The officer copy is kept for the session.
    -- Collection ids survive a script reload (storage), so a hot reload in uniform
    -- can still give the own clothes back later.
    V.uniform_enabled = vise.storage.get("uniform_on_duty") ~= false
    V.uniform_off = false -- an outfit native failed: off until the game restarts
    V.own_coll = vise.storage.get("uniform_own_coll") -- number?: the player's own clothes
    V.cop_coll = vise.storage.get("uniform_head_coll") -- number?: an officer's outfit with the player's own head
    V.uniform_worn = vise.storage.get("uniform_worn") == true
    -- the player's own saved uniform look (F4 "Save my current look as uniform"):
    -- a copy of what he wears with the vest on, so his own head stays
    V.custom_coll = vise.storage.get("uniform_custom_coll") -- number?
    V.save_look_want = false
    V.forget_look_want = false

    -- called on the first tick of a new game (or after a crash): the save loaded
    -- the player's own clothes and old collection ids mean nothing any more
    function V.forget_uniform()
        V.own_coll, V.cop_coll, V.uniform_worn, V.custom_coll = nil, nil, false, nil
        vise.storage.remove("uniform_custom_coll")
        vise.storage.remove("uniform_own_coll")
        vise.storage.remove("uniform_head_coll")
        vise.storage.set("uniform_worn", false)
    end
    -- the two are exclusive; when both are on (older save) the uniform wins
    if V.uniform_enabled and V.morph_enabled then
        V.morph_enabled = false
        vise.storage.set("morph_on_duty", false)
        log("uniform on duty is on: 'become a station officer' switched off")
    end
    V.dress = nil -- the outfit being loaded: { coll, req, waited, what }
    V.uniform_retry = -1.0 -- seconds until the next look for an officer (-1: not looking)
    V.uniform_tries = 0
    C.UNIFORM_RETRY_S = 15
    C.UNIFORM_MAX_TRIES = 8
    C.OUTFIT_LOAD_GIVE_UP_S = 6

    function V.store_outfit_state()
        -- (a table literal drops nil values, so each key is handled on its own)
        if V.own_coll ~= nil then
            vise.storage.set("uniform_own_coll", V.own_coll)
        else
            vise.storage.remove("uniform_own_coll")
        end
        if V.cop_coll ~= nil then
            vise.storage.set("uniform_head_coll", V.cop_coll)
        else
            vise.storage.remove("uniform_head_coll")
        end
        if V.custom_coll ~= nil then
            vise.storage.set("uniform_custom_coll", V.custom_coll)
        else
            vise.storage.remove("uniform_custom_coll")
        end
        vise.storage.set("uniform_worn", V.uniform_worn)
    end

    function V.outfit_release(coll: number?)
        if coll ~= nil then
            pcall(vise.native.call, "MISC::_RELEASE_OUTFIT_COLLECTION", "i32->", coll)
        end
    end

    -- a new collection holding what `ped` wears, or nil
    function V.outfit_copy(ped: string): number?
        local ok, coll = pcall(vise.native.call, "MISC::_REQUEST_OUTFIT_COLLECTION", "->i32")
        if not ok or type(coll) ~= "number" then
            V.uniform_off = true
            log("uniform: no outfit collection, uniform off: " .. tostring(coll))
            return nil
        end
        local ok_c, copied = pcall(vise.native.call, "MISC::_COPY_PED_OUTFIT_TO_COLLECTION", "h,i32->b", ped, coll)
        if ok_c and copied == true then
            return coll
        end
        log("uniform: outfit copy failed: " .. tostring(copied))
        V.outfit_release(coll)
        if not ok_c then
            V.uniform_off = true
        end
        return nil
    end

    -- starts loading a collection onto the player; what = "uniform" | "own"
    function V.outfit_put_on(coll: number, what: string): boolean
        local ok, taken = pcall(vise.native.call, "VISE::_LOAD_OUTFIT_COLLECTION", "i32->b", coll)
        if ok and taken == true then
            V.dress = { coll = coll, req = nil, waited = 0, what = what }
            return true
        end
        log("uniform: loading the " .. what .. " outfit refused: " .. (if ok then "not a live collection" else tostring(taken)))
        if not ok then
            V.uniform_off = true -- no loader on this VISE (0.3.2) or it faulted
        end
        return false
    end

    -- Keeping the player's own head: never with MISC::_GET_ELEMENTS_OF_OUTFIT (vise-luau faulted right after it on
    -- 2026-12-11). Our plugin does it (V.make_look below, confirmed in game 2026-12-12).

    function V.same_sex(a: string, b: string): boolean
        local ok_a, ma = call("PED::IS_PED_MALE", "h->b", a)
        local ok_b, mb = call("PED::IS_PED_MALE", "h->b", b)
        local same = not (ok_a and ok_b) or ma == mb
        log(string.format("uniform: officer male %s, player male %s -> %s",
            if ok_b then tostring(mb) else "?", if ok_a then tostring(ma) else "?", if same then "take" else "skip"))
        return same
    end

    local function find_cop(me: string): string?
        -- the nearest officer on foot of the player's sex: first from the game's
        -- list of people nearby, else from the circle scan the morph uses
        local cop: string? = nil
        local best_d = 60.0
        local peds = V.nearby_peds(me)
        local officers = 0
        for _, p in peds do
            if not is_dead(p) and vehicle_of(p) == nil and is_cop_quiet(p) then
                officers += 1
                local d = dist_between(me, p)
                if d < best_d and V.same_sex(me, p) then
                    cop, best_d = p, d
                end
            end
        end
        log(string.format("uniform: nearby list %d people, %d officers on foot, picked %s", #peds, officers,
            if cop ~= nil then string.format("one %.1f m away", best_d) else "none"))
        if cop == nil then
            V.officer_filter = function(ped: string): boolean
                return V.same_sex(me, ped)
            end
            cop = find_officer(me)
            V.officer_filter = nil
        end
        return cop
    end

    -- The officer's clothes with the player's own head. Our plugin (LeonidaNative, op "uniform") works on `dst`:
    --   with an officer nearby: dst = copy of the officer; his body parts go out, the player's go in, his clothes are
    --   written to a file. Without the plugin dst simply stays the plain officer look.
    --   without one: dst = copy of the player; his clothes go out, the saved uniform goes in (untested in game).
    -- After C.HEAD_WAIT_S the look is put on.
    C.HEAD_WAIT_S = 1.2 -- the plugin looks at its command file every 0.1 s
    V.head_job = nil :: any -- { t, sex, saved }
    local function make_look(me: string, cop: string?): boolean
        local ok, male = call("PED::IS_PED_MALE", "h->b", me)
        local sex = if ok and male == false then "f" else "m"
        if cop == nil and (V.own_coll == nil or vise.storage.get("uniform_saved_" .. sex) ~= true) then
            return false
        end
        V.cop_coll = V.outfit_copy(cop or me)
        V.store_outfit_state()
        if V.cop_coll == nil then
            return false
        end
        if V.own_coll ~= nil and V.native_uniform ~= nil then
            V.native_uniform(V.own_coll, V.cop_coll, sex, cop == nil)
        end
        V.head_job = { t = 0.0, sex = sex, saved = cop == nil }
        return true
    end
    local function update_head(dt: number)
        local j = V.head_job
        if j == nil then
            return
        end
        j.t += dt
        if j.t < C.HEAD_WAIT_S then
            return
        end
        V.head_job = nil
        if V.cop_coll == nil or not M.on_duty() or V.dress ~= nil or V.uniform_worn then
            return
        end
        if V.outfit_put_on(V.cop_coll, "uniform") then
            V.dress.look = j
            return
        end
        V.cop_coll = nil
        V.store_outfit_state()
        V.uniform_retry = if V.uniform_off then -1 else C.UNIFORM_RETRY_S
    end

    function V.wear_uniform(me: string)
        if not V.uniform_enabled or V.uniform_off or V.uniform_worn or V.story_ped ~= nil or V.dress ~= nil or V.head_job ~= nil then
            return
        end
        if V.own_coll == nil then
            V.own_coll = V.outfit_copy(me)
            V.store_outfit_state()
        end
        if V.custom_coll ~= nil and V.outfit_put_on(V.custom_coll :: number, "uniform") then
            V.dress.custom = true
            V.uniform_retry = -1
            return
        end
        if V.cop_coll ~= nil and V.outfit_put_on(V.cop_coll :: number, "uniform") then
            V.uniform_retry = -1
            return
        end
        V.cop_coll = nil
        V.store_outfit_state()
        if V.uniform_off or V.morph_broken then
            return
        end
        if make_look(me, find_cop(me)) then
            V.uniform_retry = -1
            return
        end
        V.uniform_tries += 1
        if not V.uniform_off then -- keeps looking every 15 s while on duty (no try cap since 2026-12-11)
            V.uniform_retry = C.UNIFORM_RETRY_S
            if V.uniform_tries == 1 then
                hint("UNIFORM", "No officer on foot nearby to take the uniform from. It goes on as soon as one is within 50 m.", 6)
            end
        else
            V.uniform_retry = -1
        end
    end

    function V.take_off_uniform()
        V.uniform_retry = -1
        V.uniform_tries = 0
        if V.dress ~= nil and V.dress.what == "uniform" then
            V.dress = nil -- still loading: never mind
        end
        if V.head_job ~= nil then -- stopped while the plugin was at work: the look may be half done
            V.head_job = nil
            V.outfit_release(V.cop_coll)
            V.cop_coll = nil
        end
        if not V.uniform_worn then
            V.outfit_release(V.own_coll) -- never needed
            V.own_coll = nil
            V.store_outfit_state()
            return
        end
        if V.own_coll ~= nil and not V.uniform_off and V.outfit_put_on(V.own_coll :: number, "own") then
            return
        end
        V.uniform_worn = false
        V.own_coll = nil
        V.store_outfit_state()
        hint("UNIFORM", "Could not put your own clothes back on. Change at a wardrobe or clothes store.", 6)
    end

    -- every tick: finishes a load, retries finding an officer while on duty
    function V.update_uniform(me: string, dt: number)
        if V.uniform_retry >= 0 then
            V.uniform_retry -= dt
            if V.uniform_retry < 0 then
                if M.on_duty() then
                    V.wear_uniform(me)
                end
            end
        end
        update_head(dt)
        if V.forget_look_want then
            V.forget_look_want = false
            V.outfit_release(V.custom_coll)
            V.custom_coll = nil
            V.store_outfit_state()
            hint("UNIFORM", "Saved uniform look removed. The next uniform is copied from an officer again.", 5)
        end
        if V.save_look_want and V.dress == nil then
            V.save_look_want = false
            local coll = V.outfit_copy(me)
            if coll ~= nil then
                V.outfit_release(V.custom_coll)
                V.custom_coll = coll
                V.store_outfit_state()
                log("uniform: own look saved as the uniform (collection " .. tostring(coll) .. ")")
                hint("UNIFORM", "Look saved. On duty you now get exactly this look (until the game restarts).", 5)
            end
        end
        local d = V.dress
        if d == nil then
            return
        end
        d.waited += dt
        -- polled under pcall: an error in on_tick would turn the whole mod off
        local ok, done = pcall(function(): boolean
            local req = d.req or vise.native.call("MISC::_GET_APPEARANCE_OF_OUTFIT_COLLECTION", "i32->h", d.coll)
            d.req = req
            if not vise.native.call("MISC::_HAS_OUTFIT_REQUEST_LOADED", "h->b", req) then
                return false
            end
            vise.native.call("INVENTORY::_APPLY_INVENTORY_ITEM_TO_PED", "h,h,b->b", me, req, false)
            return true
        end)
        if ok and not done and d.waited <= C.OUTFIT_LOAD_GIVE_UP_S then
            return
        end
        V.dress = nil
        if ok and done then
            log(string.format("uniform: %s outfit on after %.1f s", d.what, d.waited))
            if d.what == "uniform" then
                V.uniform_worn = true
                if d.look ~= nil then
                    log("uniform: own head, " .. (if d.look.saved then "clothes from the saved file" else "clothes from an officer"))
                    if not d.look.saved then
                        vise.storage.set("uniform_saved_" .. d.look.sex, true)
                    end
                end
                hint("UNIFORM", "Uniform on.", 3)
            else
                V.uniform_worn = false
                V.outfit_release(V.own_coll) -- only after the ped is dressed
                V.own_coll = nil
            end
            V.store_outfit_state()
            return
        end
        log("uniform: the " .. d.what .. " outfit did not go on: " .. (if ok then "load timed out" else tostring(done)))
        if not ok then
            V.uniform_off = true
        end
        if d.what == "uniform" and d.custom then
            V.custom_coll = nil -- the saved look did not load: fall back to an officer
            V.uniform_retry = if V.uniform_off then -1 else 2
        elseif d.what == "uniform" then
            V.cop_coll = nil -- copy again from the next officer
            V.uniform_retry = if V.uniform_off then -1 else C.UNIFORM_RETRY_S
        else
            V.uniform_worn = false
            V.own_coll = nil
            hint("UNIFORM", "Could not put your own clothes back on. Change at a wardrobe or clothes store.", 6)
        end
        V.store_outfit_state()
    end

    -- On duty the player joins the police relationship group (COP): officers
    -- aimed at the player for a drawn gun even with SET_POLICE_IGNORE_PLAYER, which
    -- only covers the wanted system (seen 2026-12-11). Off duty the old group comes
    -- back (PLAYER if unknown, e.g. after a script reload). Natives as VISE's
    -- vise_helpers.luau calls them.
    C.PLAYER_GROUP = 0x6F0783F5
    V.saved_rel_group = nil :: number?
    -- The group alone was not enough (2026-12-11: officers still aimed at the
    -- player for a moment). PLAYER::SET_EVERYONE_IGNORE_PLAYER ("h,b->", verified,
    -- twin of SET_POLICE_IGNORE_PLAYER) keeps every ped from reacting to the
    -- player's gun while on duty. Suspects run on driving tasks, so they still flee.
    -- OFF since 2026-12-11 (C.USE_IGNORE_ALL nil): with it on, every ped still showed
    -- the game's "can't target" reticle after the COP group was gone; V.calm_cops
    -- keeps the officers calm instead. Always switched off here, so a session
    -- that had it on gets it back to normal.
    function V.join_police(me: string, on: boolean)
        -- On duty the police ignore the player (2026-12-12): PLAYER::SET_POLICE_IGNORE_PLAYER "h,b->" (verified, toggles a
        -- bit in the player's wanted data, only police react to it). Unlike SET_EVERYONE_IGNORE_PLAYER it leaves
        -- suspects and civilians alone, so no "can't target" reticle. Switched off again when off duty / on unload.
        if C.USE_POLICE_IGNORE ~= false and (V.police_ignore_on ~= on or V.police_ignore_ped ~= me) then
            if call("PLAYER::SET_POLICE_IGNORE_PLAYER", "h,b->", me, on) then
                V.police_ignore_on, V.police_ignore_ped = on, me
                log("police ignore player: " .. tostring(on))
            end
        end
        local ignore = on and C.USE_IGNORE_ALL == true
        if V.ignore_on ~= ignore or V.ignore_ped ~= me then
            if call("PLAYER::SET_EVERYONE_IGNORE_PLAYER", "h,b->", me, ignore) then
                V.ignore_on, V.ignore_ped = ignore, me
                log("everyone ignores player: " .. tostring(ignore))
            end
        end
        local ok, g = call("PED::GET_PED_RELATIONSHIP_GROUP_HASH", "h->u32", me)
        if not ok or type(g) ~= "number" then
            return
        end
        local cop = C.COP_GROUP % 0x100000000
        -- The COP group is off since 2026-12-11: suspects showed the "can't target"
        -- reticle (likely because the player was on the police side), and the group
        -- did not stop officers aiming anyway (V.calm_cops does that now).
        -- A player still in COP (older version) is put back.
        on = on and C.USE_COP_GROUP == true
        if on and g ~= cop then
            V.saved_rel_group = g
            call("PED::SET_PED_RELATIONSHIP_GROUP_HASH", "h,u32->", me, cop)
            log(string.format("police group: player 0x%08X -> COP", g))
        elseif not on and g == cop then
            local back = V.saved_rel_group or C.PLAYER_GROUP
            call("PED::SET_PED_RELATIONSHIP_GROUP_HASH", "h,u32->", me, back)
            log(string.format("police group: player back to 0x%08X", back))
            V.saved_rel_group = nil
        end
    end
end
