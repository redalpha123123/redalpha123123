-- Leonida Patrol: the K-9 partner (Expanded edition). Part of leonida_patrol.luau; loaded after
-- lib/leonida_patrol_units.luau.
--
-- Once you have 400 XP you can take a police dog along (F4 > Leonida Patrol: Career > "K-9: ..."). You name it:
-- the Career page cycles through C.K9_NAMES, or put any name into the save file (storage key "k9_name").
-- The dog rides in your car; there is no dog in the world yet (VISE cannot spawn peds from Luau).
--
-- At a stop the dog sniffs the car (or the person, on foot). It alerts on drugs and guns: what the search or frisk
-- would find. An alert is probable cause: the search that follows is backed (+XP), and dispatch notes it.
--
-- This module also owns V.stop_extra: every module that adds rows to the stop menus registers a provider in
-- V.stop_extra_providers; a provider returns rows { label, fn, ends_stop }.

return function(M: any)
    local C: any, V: any = M.C, M.V
    local log, hint, add_xp = M.log, M.hint, M.add_xp

    C.K9_XP = 400
    C.K9_NAMES = { "Gator", "Sarge", "Biscuit", "Ranger", "Diesel", "Rex", "Bandit", "Bruno", "Koda", "Max",
        "Blue", "Duke", "Zeus", "Nala", "Ghost", "Tank", "Rocco", "Shadow", "Bolt", "Chico" }

    local saved = vise.storage.get("k9_name")
    V.k9_name = if type(saved) == "string" and #saved > 0 and #saved <= 20 then saved else "Gator"
    V.k9_on = vise.storage.get("k9_on") == true

    local function show(title: string, text: string)
        if V.stop_page ~= nil and V.result ~= nil then
            V.result(title, text)
        else
            hint(title, text, 8)
        end
    end

    local function lower(item: any): string
        return if type(item) == "table" and type(item.text) == "string" then string.lower(item.text) else ""
    end
    local function smells(item: any): string?
        local t = lower(item)
        if t == "" then
            return nil
        end
        for _, w in { "gun", "pistol", "rifle", "handgun", "shotgun" } do
            if string.find(t, w, 1, true) then
                return "a gun"
            end
        end
        for _, w in { "pill", "cocaine", "drug", "kilo", "weed", "meth", "bag" } do
            if string.find(t, w, 1, true) then
                return "drugs"
            end
        end
        return nil
    end

    local function sniff(s: any)
        local r = s.record
        if r.k9_sniffed then
            return
        end
        r.k9_sniffed = true
        local what = if s.foot then smells(r.carry) else (smells(r.contraband) or smells(r.carry))
        if what ~= nil then
            r.k9_alert = true
            V.k9_last_alert_name = r.name
            show("K-9 " .. string.upper(V.k9_name), string.format("%s sits down and stares%s. That's an alert for %s. You have probable cause.",
                V.k9_name, if s.foot then " at " .. r.name .. "'s pockets" else " at the trunk", what))
            add_xp(10, "K-9 alert")
            if V.record_note ~= nil then
                V.record_note("k9", true)
            end
        else
            show("K-9 " .. string.upper(V.k9_name), V.k9_name .. " sniffs around and loses interest. Nothing.")
        end
    end

    -- rows for the stop menus from every provider
    V.stop_extra_providers = V.stop_extra_providers or {}
    function V.stop_extra(s: any): { any }
        local rows = {}
        for _, p in V.stop_extra_providers do
            local ok, got = pcall(p, s)
            if ok and type(got) == "table" then
                for _, row in got do
                    table.insert(rows, row)
                end
            elseif not ok then
                log("stop menu rows: " .. tostring(got))
            end
        end
        return rows
    end

    table.insert(V.stop_extra_providers, function(s: any): { any }
        if not V.k9_on or s.record == nil or s.record.k9_sniffed then
            return {}
        end
        return { { "K-9 " .. V.k9_name .. ": sniff " .. (if s.foot then "the person" else "the car"), function()
            sniff(s)
        end, false } }
    end)

    -- a backed search after an alert pays (asked by lib/leonida_patrol_record.luau on "booked")
    function V.k9_case_bonus(case: any)
        if case ~= nil and V.k9_on and V.k9_last_alert_name == case.name then
            add_xp(15, V.k9_name .. "'s alert held up in court")
        end
    end

    -- Career page rows
    V.menu_extra = V.menu_extra or {}
    table.insert(V.menu_extra, function(bridge: any)
        local page = bridge:add_menu("leonida_patrol_k9", "Leonida Patrol: K-9", "Your police dog.")
        page:add_action("k9_toggle", "K-9: take your dog along / leave it home",
            string.format("Opens at %d XP. Sniffs cars and people for drugs and guns.", C.K9_XP), function()
                V.k9_want = "toggle"
            end)
        page:add_action("k9_name", "K-9: next name", "Cycles through 20 names. Any name: storage key k9_name in the save file.", function()
            V.k9_want = "name"
        end)
    end)

    function V.update_k9(_me: string, _dt: number)
        local w = V.k9_want
        if w == nil then
            return
        end
        V.k9_want = nil
        if w == "toggle" then
            if not V.k9_on and M.xp() < C.K9_XP then
                hint("K-9", string.format("The K-9 unit takes handlers from %d XP. You have %d.", C.K9_XP, M.xp()), 6)
                return
            end
            V.k9_on = not V.k9_on
            vise.storage.set("k9_on", V.k9_on)
            hint("K-9", if V.k9_on then V.k9_name .. " jumps in the back of your car." else V.k9_name .. " stays at the kennel.", 5)
        elseif w == "name" then
            local i = table.find(C.K9_NAMES, V.k9_name) or 0
            V.k9_name = C.K9_NAMES[i % #C.K9_NAMES + 1]
            vise.storage.set("k9_name", V.k9_name)
            hint("K-9", "Your dog's name is now " .. V.k9_name .. ".", 4)
        end
    end
end
