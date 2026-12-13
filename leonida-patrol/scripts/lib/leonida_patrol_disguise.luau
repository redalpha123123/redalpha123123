-- Leonida Patrol: disguises for the dirty cop (Expanded edition). Part of leonida_patrol.luau; loaded after
-- lib/leonida_patrol_underworld.luau.
--
-- Buy clothes, masks, hats and glasses in the game's own clothing stores, then F4 > Leonida Patrol: Disguises saves
-- what you wear in one of three slots (the same outfit collections the uniform uses, VISE::_LOAD_OUTFIT_COLLECTION;
-- they last until the game restarts). Wear a slot to change in a second.
--
-- Off duty, in a saved disguise:
--   * gang jobs and heists are half as risky and bring 30 % less IA heat,
--   * a covered face (mask, or hat and glasses) cuts the risk further (experimental prop checks, off on error).
-- After a heist witnesses describe what you wore: until you change into another outfit the risk doubles and IA heat
-- creeps up. The disguise shop sells a quick change ($500): any nearby person's clothes, copied onto you.

return function(M: any)
    local C: any, V: any = M.C, M.V
    local log, hint, call, valid = M.log, M.hint, M.call, M.valid
    local on_duty = M.on_duty

    C.DISGUISE_SLOTS = 3
    C.QUICK_CHANGE = 500
    V.disguises = {} :: { [number]: number } -- slot -> outfit collection (this game session)
    V.disguise_worn = nil :: number? -- slot, or 0 for a quick change
    V.described = nil :: number? -- the slot the witnesses saw (-1 = your own clothes)
    V.disguise_want = nil :: any
    local props_broken = false
    local described_t = 0.0

    -- experimental: a hat / glasses prop, a mask component (GTA conventions, not verified for this build)
    local function face_covered(me: string): boolean
        if props_broken then
            return false
        end
        local ok_h, hat = call("PED::GET_PED_PROP_INDEX", "h,i32,i32->i32", me, 0, 1)
        local ok_g, glasses = call("PED::GET_PED_PROP_INDEX", "h,i32,i32->i32", me, 1, 1)
        local ok_m, mask = call("PED::GET_PED_DRAWABLE_VARIATION", "h,i32->i32", me, 1)
        if not ok_h and not ok_g and not ok_m then
            props_broken = true
            log("disguise: prop checks off")
            return false
        end
        local has_mask = ok_m and type(mask) == "number" and mask > 0
        local has_hat = ok_h and type(hat) == "number" and hat >= 0
        local has_glasses = ok_g and type(glasses) == "number" and glasses >= 0
        return has_mask or (has_hat and has_glasses)
    end

    -- risk factor for gang work (lib/leonida_patrol_underworld.luau multiplies its risks and heat with these)
    function V.disguise_risk(): number
        if on_duty() then
            return 1
        end
        local f = 1.0
        if V.disguise_worn ~= nil then
            f *= 0.5
            local me = M.player_ped()
            if me ~= nil and face_covered(me) then
                f *= 0.6
            end
        end
        if V.described ~= nil and V.described == (V.disguise_worn or -1) then
            f *= 2
        end
        return f
    end
    function V.disguise_heat(): number
        return if V.disguise_worn ~= nil and not on_duty() then 0.7 else 1
    end
    -- the underworld calls this when a heist ends: witnesses saw what you wore
    function V.disguise_seen()
        V.described = V.disguise_worn or -1
        described_t = 0
        hint("WITNESSES", "Witnesses describe what you were wearing. Change clothes before IA puts it together.", 8)
    end

    -- the closest person on foot within 6 m (not an animal), for the quick change
    function V.nearest_person(me: string): string?
        if V.nearby_peds == nil then
            return nil
        end
        local best, bd = nil, 6.0
        for _, h in V.nearby_peds(me) do
            if h ~= me and (V.is_person == nil or V.is_person(me, h)) then
                local d = M.dist_between(me, h)
                if d < bd then
                    best, bd = h, d
                end
            end
        end
        return best
    end

    local function wear(slot: number)
        local coll = V.disguises[slot]
        if coll == nil then
            hint("DISGUISE", "Slot " .. slot .. " is empty. Dress up in a clothing store, then save it here.", 5)
            return
        end
        if on_duty() then
            hint("DISGUISE", "Not on duty: you wear the uniform.", 4)
            return
        end
        if V.dress ~= nil or not V.outfit_put_on(coll, "disguise") then
            hint("DISGUISE", "You can't change right now. Try again in a moment.", 4)
            return
        end
        V.disguise_worn = slot
        hint("DISGUISE", "Disguise " .. slot .. " on.", 4)
    end

    local function handle(me: string, w: any)
        if type(w) ~= "table" then
            if w == "own" then
                if V.own_coll ~= nil and V.dress == nil and not on_duty() then
                    V.outfit_put_on(V.own_coll, "own")
                end
                V.disguise_worn = nil
                hint("DISGUISE", "Back in your own clothes.", 4)
            elseif w == "quick" then
                if on_duty() then
                    hint("DISGUISE", "Not on duty.", 4)
                    return
                end
                local who = if V.nearest_person ~= nil then V.nearest_person(me) else nil
                if who == nil or not valid(who) then
                    hint("DISGUISE", "Stand next to someone whose clothes you want.", 5)
                    return
                end
                if (V.pay or 0) + ((V.U and V.U.dirty) or 0) < C.QUICK_CHANGE then
                    hint("DISGUISE", "A quick change costs $500.", 4)
                    return
                end
                local coll = V.outfit_copy(who)
                if coll ~= nil and V.dress == nil and V.outfit_put_on(coll, "disguise") then
                    if V.U ~= nil and (V.U.dirty or 0) >= C.QUICK_CHANGE then
                        V.add_dirty(-C.QUICK_CHANGE)
                    else
                        V.pay = math.max(0, (V.pay or 0) - C.QUICK_CHANGE)
                        vise.storage.set("duty_pay", V.pay)
                    end
                    V.disguise_worn = 0
                    hint("DISGUISE", "You slip into a look just like theirs. $500.", 5)
                else
                    hint("DISGUISE", "That didn't work. Try someone else.", 4)
                end
            end
            return
        end
        local op, slot = w[1], w[2]
        if op == "save" then
            if V.uniform_worn or on_duty() then
                hint("DISGUISE", "Take off the uniform first (go off duty).", 5)
                return
            end
            local coll = V.outfit_copy(me)
            if coll == nil then
                hint("DISGUISE", "Your outfit could not be saved.", 4)
                return
            end
            V.outfit_release(V.disguises[slot])
            V.disguises[slot] = coll
            hint("DISGUISE", "What you wear is saved as disguise " .. slot .. " (until the game restarts).", 6)
        elseif op == "wear" then
            wear(slot)
        end
    end

    V.menu_extra = V.menu_extra or {}
    table.insert(V.menu_extra, function(bridge: any)
        local p = bridge:add_menu("leonida_patrol_disguise", "Leonida Patrol: Disguises", "Outfits, masks, hats and glasses for gang work.")
        for i = 1, C.DISGUISE_SLOTS do
            local slot = i
            p:add_action("dg_save_" .. i, "Save what I wear as disguise " .. i, "Buy clothes, masks, hats, glasses in a store first.", function()
                V.disguise_want = { "save", slot }
            end)
        end
        for i = 1, C.DISGUISE_SLOTS do
            local slot = i
            p:add_action("dg_wear_" .. i, "Wear disguise " .. i, "Off duty. Gang work is half as risky in a disguise.", function()
                V.disguise_want = { "wear", slot }
            end)
        end
        p:add_action("dg_quick", "Quick change: copy the nearest person's clothes ($500)", "Lose a witness description fast.", function()
            V.disguise_want = "quick"
        end)
        p:add_action("dg_own", "Back to my own clothes", "", function()
            V.disguise_want = "own"
        end)
    end)

    function V.update_disguise(me: string, dt: number)
        if V.disguise_want ~= nil then
            local w = V.disguise_want
            V.disguise_want = nil
            handle(me, w)
        end
        if on_duty() and V.disguise_worn ~= nil then
            V.disguise_worn = nil -- the uniform went on
        end
        if V.described ~= nil then
            if V.described ~= (V.disguise_worn or -1) then
                V.described = nil
                hint("DISGUISE", "New look. The witness description no longer fits you.", 5)
                return
            end
            described_t += dt
            if described_t >= 300 then
                described_t = 0
                if V.add_heat ~= nil then
                    V.add_heat(5, "still in the clothes the witnesses described")
                end
            end
        end
    end
end
