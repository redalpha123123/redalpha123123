-- Leonida Patrol: the F4 menu (Extensions & Custom Menus), rebuilt 2026-12-12.
-- Four pages: duty, settings, places (stations, car shop, my positions, teleport), XP and money. The test pages only
-- exist while "Show test menus" is on. The bridge knows no sub-pages: every page is one line in vise-menu's list.
-- Nothing is built at load: one stage per tick, because every entry costs VM steps (20000 per handler and tick).
-- Callbacks only set flags (menu_bridge swallows their errors); the work happens in the main tick.
-- Part of leonida_patrol.luau; the main script calls the returned function once.

return function(M: any)
    local C: any, V: any = M.C, M.V
    local log, want = M.log, M.want
    local MenuBridge = M.MenuBridge

    local bridge: any = nil
    local raw_seen: any = nil
    local duty: any, settings: any, places: any = nil, nil, nil
    local tests: any, tools: any = nil, nil
    local stages: { () -> () } = {}
    local sync_t = 0.0
    V.menu_ready = false
    V.dev_menus = vise.storage.get("dev_menus") == true

    -- vise-menu keeps the state of a toggle by its id and ignores what the script says afterwards ("On duty" read OFF
    -- on duty, 2026-12-12). So a toggle gets a new id whenever the script changes it, and once per script start.
    local gen = (tonumber(vise.storage.get("menu_gen")) or 0) % 100000
    local function fresh_id(page: any, item: any, key: string)
        gen += 1
        item.id = key .. ".g" .. tostring(gen)
        page._items_by_id[item.id] = item
    end
    local function switch(page: any, key: string, label: string, about: string, value: boolean, fn: (boolean) -> ())
        page:add_toggle(key, label, about, value, fn)
        fresh_id(page, page._items_by_id[key], key)
    end
    local function set_switch(page: any, key: string, value: boolean)
        local item = page ~= nil and page._items_by_id[key] or nil
        if item ~= nil and item.value ~= value then
            item.value = value
            fresh_id(page, item, key)
            bridge._dirty = true
        end
    end

    local function build_duty()
        duty = bridge:add_menu("leonida_patrol", "Leonida Patrol", "Your shift: duty, calls, backup, radio.")
        duty:add_action("duty", "Go on duty", "Alt+P or LB + D-pad Down, at a police station.", function()
            want("duty")
        end)
        duty:add_action("callout_now", "Ask dispatch for a call", "The next call comes right away.", function()
            want("callout")
        end)
        duty:add_action("accept", "Accept the waiting call", "Alt+Y, or D-pad Right while a call is waiting.", function()
            want("accept")
        end)
        duty:add_action("traffic_stop", "Pull over the car ahead", "Alt+E, or D-pad Left.", function()
            want("stop")
        end)
        duty:add_action("end_callout", "End the call or stop", "Alt+X or LB + D-pad Left.", function()
            want("end")
        end)
        duty:add_action("backup", "Request backup", "Alt+B. A patrol unit comes to you; in a pursuit it joins the chase.", function()
            V.want_backup = true
        end)
        duty:add_action("transport", "Call prisoner transport", "Alt+T or RB + D-pad Right.", function()
            want("transport")
        end)
        duty:add_action("dismiss_partner", "Send my partner away", "To get a partner, talk to an officer on foot.", function()
            V.want_dismiss = true
        end)
        duty:add_action("restock", "Open the locker room", "Armour, ammo, repairs and your patrol car. On duty, at a station.", function()
            V.want_restock = true
        end)
    end

    local function build_radio()
        for _, t in {
            { "r_code4", "Radio: scene is safe", "Code 4. Backup can clear.", "code4" },
            { "r_status", "Radio: ask for my status", "Dispatch tells you what you are working on.", "status" },
            { "r_inservice", "Radio: back in service", "10-8. You are free for the next call.", "inservice" },
            { "r_copy", "Radio: understood", "10-4.", "copy" },
        } do
            local code = t[4]
            duty:add_action(t[1], t[2], t[3], function()
                V.radio_want = code
            end)
        end
    end

    local function build_help()
        duty:add_action("controls", "Show all controls", "Close this menu to read them.", function()
            V.controls_want = true
        end)
        duty:add_action("intro", "Introduction: start or stop", "Five small tasks that show you the job.", function()
            V.intro_want = "toggle"
        end)
    end

    local function build_settings()
        settings = bridge:add_menu("leonida_patrol_settings", "Leonida Patrol: Settings", "Calls, voice, HUD, uniform.")
        local function keep(key: string, flag: string): (boolean) -> ()
            return function(on: boolean)
                V[flag] = on
                vise.storage.set(key, on)
            end
        end
        switch(settings, "callouts", "Calls from dispatch", "Random calls come in while you are on duty.", M.get("callouts"), function(on: boolean)
            want("set_callouts", on)
        end)
        switch(settings, "voice", "Dispatch voice", "Dispatch speaks over the radio.", V.voice_enabled, function(on: boolean)
            V.voice_enabled = on
            vise.storage.set("dispatch_voice", on)
            if not on then
                V.voice_queue = {}
            end
        end)
        switch(settings, "r_chatter", "Radio traffic of other units", "Short texts from other units now and then.", V.radio_chatter,
            keep("radio_chatter", "radio_chatter"))
        switch(settings, "hud", "Patrol HUD", "Alt+H.", M.get("hud"), function(on: boolean)
            want("set_hud", on)
        end)
        switch(settings, "icons", "Station icons", "Shield or star over each station.", M.get("icons"), function(on: boolean)
            want("set_icons", on)
        end)
        settings:add_action("screen", "Icon screen size: " .. M.screen_name(), "Change it if the station icons sit in the wrong place.", function()
            V.screen_preset = V.screen_preset % #C.SCREEN_PRESETS + 1
            vise.storage.set("icon_screen_preset", V.screen_preset)
            settings:set_label("screen", "Icon screen size: " .. M.screen_name())
            V.want_screen_read = true
        end)
    end

    local function build_uniform()
        switch(settings, "uniform", "Uniform on duty", "On duty you wear a police uniform and keep your own head. Off duty your own clothes.", V.uniform_enabled, function(on: boolean)
            V.uniform_enabled = on
            vise.storage.set("uniform_on_duty", on)
            if on and V.morph_enabled then
                V.morph_enabled = false
                vise.storage.set("morph_on_duty", false)
            end
        end)
        settings:add_action("save_look", "Uniform: use what I wear now", "You get exactly this look on duty, until the game restarts.", function()
            V.save_look_want = true
        end)
        settings:add_action("forget_look", "Uniform: back to the standard one", "Forgets the look you saved.", function()
            V.forget_look_want = true
        end)
        switch(settings, "morph", "Play as an officer (experimental)", "You take over a nearby officer on duty. Can crash the game; do not save while you are the officer.", V.morph_enabled, function(on: boolean)
            V.morph_enabled = on
            vise.storage.set("morph_on_duty", on)
            if on and V.uniform_enabled then
                V.uniform_enabled = false
                vise.storage.set("uniform_on_duty", false)
            end
        end)
        switch(settings, "dev", "Show test menus", "Adds two pages for testing the mod.", V.dev_menus, function(on: boolean)
            V.dev_menus = on
            vise.storage.set("dev_menus", on)
        end)
    end

    local function build_places()
        places = bridge:add_menu("leonida_patrol_places", "Leonida Patrol: Places", "Your positions, car shop, stations, teleport.")
        places:add_action("save_pos", "Save my position", "Writes down where you stand and which way you look.", function()
            V.place_want = "save"
        end)
        places:add_action("drop_pos", "Delete the last saved position", "", function()
            V.place_want = "drop"
        end)
        places:add_action("shop_spot", "Put the patrol car shop here", "Cars appear where you stand, looking the way you look.", function()
            V.shop_set_want = true
        end)
        places:add_action("add_police", "Add police station here", "Press twice to confirm.", function()
            want("station", "police")
        end)
        places:add_action("add_sheriff", "Add sheriff's department here", "Press twice to confirm.", function()
            want("station", "sheriff")
        end)
        places:add_action("remove_station", "Remove nearest station", "Within 60 m. Press twice to confirm.", function()
            want("remove_station")
        end)
        V.places_page = places -- the teleport module adds one entry per station
    end

    local function build_cheats()
        local cheats = bridge:add_menu("leonida_patrol_cheats", "Leonida Patrol: XP and money", "Give or take XP and duty pay.")
        for _, t in {
            { "c_xp_p100", "Give 100 XP", "xp", 100 }, { "c_xp_p1000", "Give 1000 XP", "xp", 1000 },
            { "c_xp_m100", "Take 100 XP", "xp", -100 }, { "c_xp_m1000", "Take 1000 XP", "xp", -1000 },
            { "c_xp_reset", "Reset XP to 0", "xp", nil },
            { "c_pay_p100", "Give $100", "pay", 100 }, { "c_pay_p1000", "Give $1000", "pay", 1000 },
            { "c_pay_m100", "Take $100", "pay", -100 }, { "c_pay_m1000", "Take $1000", "pay", -1000 },
            { "c_pay_reset", "Reset duty pay to $0", "pay", nil },
        } do
            local e = t
            cheats:add_action(e[1], e[2], "", function()
                V.cheat_want = e
            end)
        end
    end

    -- ---------------------------------------------------------------------
    -- Test pages (Settings -> "Show test menus")
    -- ---------------------------------------------------------------------
    local function build_tests()
        tests = bridge:add_menu("leonida_patrol_test", "Leonida Patrol: Test calls", "Start a call right away (on duty).")
        for _, t in {
            { "t_flee", "Driver: runs at once", "Flees at the pull-over or when it sees your lights.", "traffic", "flee_early" },
            { "t_late", "Driver: stops, then runs", "Drives off when you walk up.", "traffic", "flee_late" },
            { "t_stall", "Driver: ignores you", "Keeps driving until the siren is on.", "traffic", "stall" },
            { "t_comply", "Driver: cooperative", "Pulls over and waits.", "traffic", "comply" },
            { "t_armed", "Driver: armed", "Pulls over, then attacks or runs.", "robbery", "comply", true },
            { "t_shoplift", "On foot: cooperative", "Walk up and talk.", "shoplift", "comply" },
            { "t_foot_flee", "On foot: runs away", "Bolts when you get within 11 m.", "shoplift", "flee_early" },
            { "t_drunk", "On foot: refuses the first talk", "", "drunk", "stall" },
            { "t_far", "Far away: stolen car", "300 m to 1.5 km away.", "stolen", "far" },
            { "t_foot_far", "Far away: disturbance on foot", "At a bar, shop or gas station.", "disturbance", "far" },
        } do
            local e = t
            tests:add_action(e[1], e[2], e[3], function()
                V.test = { kind = e[4], mood = e[5], label = e[2], armed = e[6] }
                log("test menu: clicked '" .. e[2] .. "'")
            end)
        end
    end
    -- one entry per call type, with the call's own behaviour
    local function build_calls(from: number, to: number)
        for i = from, math.min(to, #C.CALLOUTS) do
            local k = C.CALLOUTS[i]
            local kind_id, title = k.id, k.title
            tests:add_action("ta_" .. kind_id, "Call: " .. title, "", function()
                V.test = { kind = kind_id, mood = nil, label = title }
            end)
        end
    end

    local function build_tools()
        tools = bridge:add_menu("leonida_patrol_tools", "Leonida Patrol: Test tools", "Car parts and experiments. Can misbehave.")
        for i, part in C.POLICE_PARTS do
            local at = i
            tools:add_action("ppart_" .. tostring(at), "Car part off / on: " .. part.name, "", function()
                V.part_want = at
            end)
        end
        for _, t in {
            { "modcmp", "Car parts: compare with a normal car", "Stand next to a patrol car. Press again to stop.", "compare" },
            { "modtest_next", "Car parts: take off one by one", "6 s each. Press again to stop.", "auto" },
            { "modtest_restore", "Car parts: put all back", "", "restore" },
        } do
            local what = t[4]
            tools:add_action(t[1], t[2], t[3], function()
                V.modtest_want = what
            end)
        end
        tools:add_action("modscan", "Car parts: write list to the log", "", function()
            V.modscan_want = true
        end)
    end
    local function build_experiments()
        tools:add_action("native_ping", "Native plugin: ping", "Answer in the log.", function()
            V.native_ping_want = true
        end)
        tools:add_action("native_give_test", "Armed person attacks me (5 s)", "Nearest person within 25 m, real shots.", function()
            V.native_fight_want = true
        end)
        tools:add_action("native_ped_fight", "Armed person attacks another (5 s)", "Both within 25 m, no officers.", function()
            V.native_fight_want = "ped"
        end)
        tools:add_action("group_test", "Officer joins my group / leaves", "Nearest officer on foot within 25 m.", function()
            V.group_want = true
        end)
        tools:add_action("combat_test", "Partner attacks the suspect (5 s)", "Needs a partner and a call. Can crash the game.", function()
            V.want_combat_test = true
        end)
    end

    -- the test pages come and go with the switch
    local dev_built, dev_listed = false, false
    local function update_dev()
        if V.dev_menus and not dev_built then
            dev_built, dev_listed = true, true
            table.insert(stages, build_tests)
            for from = 1, #C.CALLOUTS, 10 do
                local at = from
                table.insert(stages, function()
                    build_calls(at, at + 9)
                end)
            end
            table.insert(stages, build_tools)
            table.insert(stages, build_experiments)
        elseif dev_built and #stages == 0 and V.dev_menus ~= dev_listed then
            dev_listed = V.dev_menus
            for _, p in { tests, tools } do
                if p ~= nil then
                    local at = table.find(bridge._shared, p)
                    if dev_listed and at == nil then
                        table.insert(bridge._shared, p)
                    elseif not dev_listed and at ~= nil then
                        table.remove(bridge._shared, at)
                    end
                end
            end
            bridge._dirty = true
        end
    end

    -- Every tick. True while a stage was built: the main tick does nothing else then (step budget).
    function V.menu_build(): boolean
        if bridge == nil then
            bridge = MenuBridge.new()
            -- The last click stays in the command file: without this a new script version would run it again. Compare the
            -- text, not the number: vise-menu counts from 1 again every game start (2026-12-12).
            pcall(function()
                raw_seen = vise.menu.poll_cmd()
            end)
            for _, f in { build_duty, build_radio, build_help, build_settings, build_uniform, build_places, build_cheats } do
                table.insert(stages, f)
            end
            -- Expanded: pages other modules add (V.menu_extra, functions of the bridge), e.g. the Career page
            for _, extra in V.menu_extra or {} do
                local f = extra
                table.insert(stages, function()
                    f(bridge)
                end)
            end
        end
        if #stages == 0 then
            if not V.menu_ready then
                V.menu_ready = true
                vise.storage.set("menu_gen", gen + 50) -- room for the switches changed while playing
            end
            update_dev()
        end
        local f = table.remove(stages, 1)
        if f == nil then
            return false
        end
        local ok, err = pcall(f)
        if not ok then
            log("menu: a page could not be built: " .. tostring(err))
        end
        return true
    end

    -- every tick once the pages exist: clicks in, changes out
    function V.menu_tick(dt: number)
        local ok, raw = pcall(vise.menu.poll_cmd)
        if ok and type(raw) == "string" and #raw > 0 and raw ~= raw_seen then
            raw_seen = raw
            bridge._last_seq = 0 -- accept the click whatever its number is
            bridge:dispatch_command_json(raw)
        end
        sync_t += dt
        if sync_t < 0.25 then
            return
        end
        sync_t = 0.0
        if duty ~= nil then
            duty:set_label("duty", if M.get("duty") then "Go off duty" else "Go on duty")
        end
        set_switch(settings, "hud", M.get("hud"))
        set_switch(settings, "uniform", V.uniform_enabled == true)
        set_switch(settings, "morph", V.morph_enabled == true)
        if bridge:is_dirty() then
            bridge:sync(false)
        end
    end
end
