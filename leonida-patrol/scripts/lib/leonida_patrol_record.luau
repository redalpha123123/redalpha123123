-- Leonida Patrol: service record, medals and achievements, shift goals, crime in the neighborhoods and the news
-- (Expanded edition). Part of leonida_patrol.luau; the main script calls the returned function once, after
-- lib/leonida_patrol_units.luau.
--
-- It listens to the events the mod already sends to V.note ("arrest", "booked", "ticket", "release", "pursuit",
-- "force", "duty", "xp") by wrapping V.note, plus its own V.record_note("unit" | "sniper", ...). No natives.
--
-- Storage: "badge" (number), "service" (lifetime counts), "awards" (id -> true), "goals" (this shift),
-- "crime" (area id -> 0..100).

return function(M: any)
    local C: any, V: any = M.C, M.V
    local log, hint, add_xp = M.log, M.hint, M.add_xp
    local rand_int = M.rand_int

    -- badge number: once, kept for good
    local b = vise.storage.get("badge")
    if type(b) ~= "number" then
        b = rand_int(1000, 9899)
        vise.storage.set("badge", b)
    end
    V.badge = b

    local sv = vise.storage.get("service")
    V.service = if type(sv) == "table" then sv else {}
    local aw = vise.storage.get("awards")
    V.awards = if type(aw) == "table" then aw else {}
    local cr = vise.storage.get("crime")
    V.crime = if type(cr) == "table" then cr else {}

    local function count(key: string, n: number?)
        V.service[key] = (V.service[key] or 0) + (n or 1)
    end
    local function save()
        vise.storage.set("service", V.service)
        vise.storage.set("awards", V.awards)
    end

    -- -----------------------------------------------------------------
    -- Medals and achievements: { id, name, kind, test(service) }
    -- -----------------------------------------------------------------
    C.AWARDS = {
        { id = "first_arrest", name = "First Collar", kind = "Achievement", key = "booked", need = 1, xp = 25 },
        { id = "arrests_25", name = "Twenty-Five Behind Bars", kind = "Achievement", key = "booked", need = 25, xp = 100 },
        { id = "arrests_100", name = "Hundred Club", kind = "Achievement", key = "booked", need = 100, xp = 300 },
        { id = "tickets_50", name = "Ticket Book Empty", kind = "Achievement", key = "tickets", need = 50, xp = 100 },
        { id = "dui_10", name = "MADD Award", kind = "Medal", key = "dui_booked", need = 10, xp = 150 },
        { id = "dui_100", name = "100 DUI Arrests", kind = "Achievement", key = "dui_booked", need = 100, xp = 400 },
        { id = "pursuits_10", name = "Wheelman", kind = "Achievement", key = "pursuits", need = 10, xp = 120 },
        { id = "pursuits_50", name = "Pursuit Specialist", kind = "Medal", key = "pursuits", need = 50, xp = 300 },
        { id = "clean_100", name = "Community Service", kind = "Medal", key = "clean_releases", need = 100, xp = 200 },
        { id = "cases_25", name = "Solid Cases", kind = "Commendation", key = "cases_solid", need = 25, xp = 200 },
        { id = "first_sniper", name = "First Sniper Shot", kind = "Achievement", key = "sniper_clean", need = 1, xp = 100 },
        { id = "sniper_10", name = "Marksman", kind = "Medal", key = "sniper_clean", need = 10, xp = 300 },
        { id = "armed_5", name = "Medal of Valor", kind = "Medal", key = "armed_booked", need = 5, xp = 400 },
        { id = "crime_down", name = "Cleaned Up the Streets", kind = "Commendation", key = "crime_cleaned", need = 1, xp = 250 },
        { id = "shifts_10", name = "Ten Shifts", kind = "Achievement", key = "shifts", need = 10, xp = 100 },
        { id = "goals_30", name = "Goal Getter", kind = "Achievement", key = "goals_done", need = 30, xp = 200 },
        { id = "unit_highway", name = "Joined Traffic & Highway", kind = "Achievement", key = "unit_highway", need = 1, xp = 0 },
        { id = "unit_air", name = "Wings", kind = "Achievement", key = "unit_air", need = 1, xp = 0 },
        { id = "unit_detective", name = "Gold Shield", kind = "Achievement", key = "unit_detective", need = 1, xp = 0 },
        { id = "unit_swat", name = "Selected for SWAT", kind = "Achievement", key = "unit_swat", need = 1, xp = 0 },
        { id = "unit_guard", name = "Called Up", kind = "Achievement", key = "unit_guard", need = 1, xp = 0 },
    }

    local function check_awards()
        for _, a in C.AWARDS do
            if not V.awards[a.id] and (V.service[a.key] or 0) >= a.need then
                V.awards[a.id] = true
                log("award: " .. a.id)
                hint(string.upper(a.kind), a.name .. (if a.xp > 0 then string.format(" (+%d XP)", a.xp) else ""), 8)
                if V.say ~= nil then
                    pcall(V.say, { if a.kind == "Achievement" then "award_1" else "award_medal" }, true)
                end
                if a.xp > 0 then
                    add_xp(a.xp, a.name)
                end
            end
        end
        save()
    end

    -- -----------------------------------------------------------------
    -- Shift goals: three per shift, bonus XP each
    -- -----------------------------------------------------------------
    C.GOALS = {
        { id = "g_arrest2", text = "Make 2 arrests that hold up in court", key = "booked", need = 2, xp = 60 },
        { id = "g_ticket3", text = "Write 3 backed tickets", key = "tickets_ok", need = 3, xp = 50 },
        { id = "g_pursuit1", text = "End a pursuit", key = "pursuits", need = 1, xp = 50 },
        { id = "g_release3", text = "Let 3 clean drivers go with no mistakes", key = "clean_releases", need = 3, xp = 40 },
        { id = "g_dui1", text = "Get a drunk driver off the road", key = "dui_booked", need = 1, xp = 60 },
        { id = "g_hot1", text = "Book a suspect in a high-crime area", key = "hot_booked", need = 1, xp = 70 },
        { id = "g_xp150", text = "Earn 150 XP this shift", key = "xp_earned", need = 150, xp = 50 },
    }
    local gs = vise.storage.get("goals")
    V.goals = if type(gs) == "table" then gs else {}

    local function new_goals()
        local pool = table.clone(C.GOALS)
        V.goals = {}
        for _ = 1, 3 do
            if #pool == 0 then
                break
            end
            local i = rand_int(1, #pool)
            local g = table.remove(pool, i)
            table.insert(V.goals, { id = g.id, have = 0, done = false })
        end
        vise.storage.set("goals", V.goals)
    end
    local function goal_def(id: string): any
        for _, g in C.GOALS do
            if g.id == id then
                return g
            end
        end
        return nil
    end
    local function goal_count(key: string, n: number)
        local changed = false
        for _, g in V.goals do
            local def = goal_def(g.id)
            if def ~= nil and not g.done and def.key == key then
                g.have += n
                changed = true
                if g.have >= def.need then
                    g.done = true
                    count("goals_done")
                    hint("SHIFT GOAL", def.text .. string.format(": done (+%d XP)", def.xp), 7)
                    add_xp(def.xp, "shift goal")
                end
            end
        end
        if changed then
            vise.storage.set("goals", V.goals)
        end
    end
    local function bump(key: string, n: number?)
        count(key, n)
        goal_count(key, n or 1)
    end

    -- -----------------------------------------------------------------
    -- Crime per neighborhood: 0..100, starts at 55. Arrests push it down, time pushes it back up.
    -- -----------------------------------------------------------------
    C.CRIME_START = 55
    C.CRIME_HOT = 70
    C.CRIME_CLEAN = 25
    C.CRIME_RISE_S = 600 -- +1 everywhere every 10 minutes on duty
    local rise_t = 0.0
    local function crime_of(area: string): number
        return V.crime[area] or C.CRIME_START
    end
    local function set_crime(area: string, v: number)
        local before = crime_of(area)
        V.crime[area] = math.clamp(v, 0, 100)
        vise.storage.set("crime", V.crime)
        if before > C.CRIME_CLEAN and V.crime[area] <= C.CRIME_CLEAN then
            bump("crime_cleaned")
            local name = (C.PLACE_NAMES or {})[area] or area
            hint("NEWS", string.format("Channel 6: crime in %s at a ten-year low. Residents thank local police.", name), 9)
        end
    end
    function V.crime_here(me: string?): (string, number)
        local area = if V.area_of ~= nil then V.area_of(me) else "none"
        return area, crime_of(area)
    end

    -- -----------------------------------------------------------------
    -- Events
    -- -----------------------------------------------------------------
    local function case_has(case: any, word: string): boolean
        if type(case) ~= "table" or type(case.charges) ~= "table" then
            return false
        end
        for _, c in case.charges do
            if type(c.text) == "string" and string.find(string.lower(c.text), word, 1, true) ~= nil then
                return true
            end
        end
        return false
    end
    local function case_solid(case: any): boolean
        if type(case) ~= "table" or type(case.charges) ~= "table" or #case.charges == 0 then
            return false
        end
        for _, c in case.charges do
            if not c.proven then
                return false
            end
        end
        return true
    end

    function V.record_note(event: string, a: any, b: any)
        if event == "booked" then
            bump("booked")
            if V.k9_case_bonus ~= nil then
                V.k9_case_bonus(a)
            end
            if V.dirty_booked ~= nil then
                V.dirty_booked(a)
            end
            if case_has(a, "dui") or case_has(a, "driving under") or case_has(a, "alcohol") then
                bump("dui_booked")
            end
            if case_has(a, "weapon") or case_has(a, "gun") or case_has(a, "armed") or case_has(a, "assault") then
                bump("armed_booked")
            end
            if case_solid(a) then
                bump("cases_solid")
                if V.unit_id == "detective" then
                    add_xp(30, "airtight case")
                end
            end
            local me = M.player_ped()
            local area, level = V.crime_here(me)
            if level >= C.CRIME_HOT then
                bump("hot_booked")
                add_xp(25, "arrest in a high-crime area")
                if rand_int(1, 3) == 1 then
                    local name = (C.PLACE_NAMES or {})[area] or "the area"
                    hint("NEWS", string.format("Channel 6: police make another arrest in %s.", name), 7)
                end
            end
            set_crime(area, level - 6)
        elseif event == "ticket" then
            bump("tickets")
            if a and b then
                bump("tickets_ok")
            end
            local area, level = V.crime_here(M.player_ped())
            set_crime(area, level - 2)
        elseif event == "release" then
            if a ~= "bad" then
                bump("clean_releases")
            end
        elseif event == "pursuit" then
            bump("pursuits")
        elseif event == "force" then
            count(if a == "bad" then "force_bad" else "force_review")
            if a == "bad" then
                hint("NEWS", "Channel 6: officer suspended after a shooting. Bodycam footage is under review.", 9)
            end
        elseif event == "duty" then
            if a == true and not V.resuming then
                V.tired_said = false
                bump("shifts")
                new_goals()
                local lines = {}
                for _, g in V.goals do
                    local def = goal_def(g.id)
                    if def ~= nil then
                        table.insert(lines, def.text)
                    end
                end
                hint("SHIFT GOALS", table.concat(lines, ". ") .. ".", 10)
            end
        elseif event == "xp" then
            if type(a) == "number" and a > 0 then
                goal_count("xp_earned", a)
            end
        elseif event == "unit" then
            bump("unit_" .. tostring(a))
        elseif event == "sniper" then
            bump(if a then "sniper_clean" else "sniper_early")
        end
        if event ~= "xp" then
            check_awards()
        end
        if V.unit_event ~= nil then
            pcall(V.unit_event, event, a)
        end
    end

    -- listen to the events the mod already sends
    local base_note = V.note
    if base_note ~= nil then
        V.note = function(event: string, a: any, b: any)
            base_note(event, a, b)
            local ok, err = pcall(V.record_note, event, a, b)
            if not ok then
                log("record: " .. tostring(err))
            end
        end
    end

    -- -----------------------------------------------------------------
    -- Screens (a plain list menu; every row is read-only)
    -- -----------------------------------------------------------------
    local function show(title: string, rows: { string })
        local GameUI = M.GameUI
        if V.talk_open or GameUI == nil or GameUI.is_menu_open() then
            hint(title, table.concat(rows, "  ·  "), 12)
            return
        end
        local list = {}
        for _, r in rows do
            table.insert(list, { text = r, enabled = false })
        end
        table.insert(list, "Close")
        local ok = GameUI.menu(list, {
            on_select = function()
                V.talk_open = false
            end,
            on_cancel = function()
                V.talk_open = false
            end,
        })
        if ok then
            V.talk_open = true
            hint(title, "Close the list with B / Esc.", 4)
        else
            hint(title, table.concat(rows, "  ·  "), 12)
        end
    end

    function V.show_career(what: string)
        if what == "record" then
            local u = V.unit()
            local n = 0
            local medals = {}
            for _, a in C.AWARDS do
                if V.awards[a.id] then
                    n += 1
                    if a.kind ~= "Achievement" then
                        table.insert(medals, a.name)
                    end
                end
            end
            local s = V.service
            show("SERVICE RECORD", {
                string.format("Badge #%d, callsign %s", V.badge, V.unit_callsign()),
                string.format("Unit: %s (level %d), %s", u.name, u.level, u.title),
                string.format("XP %d, reputation %d", M.xp(), V.rep or 50),
                string.format("Shifts %d, arrests %d, DUI arrests %d", s.shifts or 0, s.booked or 0, s.dui_booked or 0),
                string.format("Tickets %d, pursuits %d, clean sniper shots %d", s.tickets or 0, s.pursuits or 0, s.sniper_clean or 0),
                string.format("Awards %d of %d", n, #C.AWARDS),
                "Medals: " .. (if #medals > 0 then table.concat(medals, ", ") else "none yet"),
            })
        elseif what == "goals" then
            local rows = {}
            for _, g in V.goals do
                local def = goal_def(g.id)
                if def ~= nil then
                    table.insert(rows, string.format("%s %s (%d/%d, +%d XP)", if g.done then "[done]" else "[ ]",
                        def.text, math.min(g.have, def.need), def.need, def.xp))
                end
            end
            if #rows == 0 then
                rows = { "Go on duty to get this shift's goals." }
            end
            show("SHIFT GOALS", rows)
        elseif what == "crime" then
            local list = {}
            for id, name in (C.PLACE_NAMES or {}) do
                table.insert(list, { id = id, name = name, v = crime_of(id) })
            end
            table.sort(list, function(x, y)
                return x.v > y.v
            end)
            local rows = {}
            for i = 1, math.min(8, #list) do
                local e = list[i]
                local word = if e.v >= C.CRIME_HOT then "HIGH" elseif e.v <= C.CRIME_CLEAN then "low" else "medium"
                table.insert(rows, string.format("%s: %s (%d)", e.name, word, e.v))
            end
            show("CRIME", rows)
        end
    end

    -- every tick from the main script, on duty
    function V.update_record(me: string, dt: number)
        rise_t += dt
        if rise_t >= C.CRIME_RISE_S then
            rise_t = 0
            for id in (C.PLACE_NAMES or {}) do
                V.crime[id] = math.min(90, crime_of(id) + 1)
            end
            vise.storage.set("crime", V.crime)
        end
        -- tired after a long shift (the XP bonus is cut in lib/leonida_patrol_units.luau)
        if V.shift ~= nil and (V.shift.secs or 0) > C.TIRED_S and not V.tired_said then
            V.tired_said = true
            hint("FATIGUE", "You have been on duty a long time. XP is cut by 20 % until you go off duty and rest.", 9)
        end
    end
    V.tired_said = false
end
