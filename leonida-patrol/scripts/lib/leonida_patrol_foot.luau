-- Leonida Patrol: calls on foot (shoplifting, public intoxication, disturbance,
-- suspicious person). The suspect is a pedestrian from the game's nearby-people
-- list near the call's place; the officer walks up, the person stops (tasks
-- cleared, kept with V.keep_driver) and the talk menu opens like at a car.
-- Part of leonida_patrol.luau; the main script calls the returned function once
-- with the helpers it needs. The stop is a normal Stop with foot = true and
-- vehicle = driver = the person.

type Record = any
type Stop = any

return function(M: any)
    local C: any, V: any = M.C, M.V
    local GameUI = M.GameUI
    local log, hint, pick, rand = M.log, M.hint, M.pick, M.rand
    local call, valid, is_dead, vehicle_of = M.call, M.valid, M.is_dead, M.vehicle_of
    local dist_between, is_cop_quiet, ctl = M.dist_between, M.is_cop_quiet, M.ctl
    local begin_stop = M.begin_stop
    local finish_with_arrest, finish_with_citation, finish_with_release =
        M.finish_with_arrest, M.finish_with_citation, M.finish_with_release

    C.FOOT_PICK_MIN_M = 8 -- a suspect this far from the officer at least...
    C.FOOT_PICK_MAX_M = 90 -- ...and at most this far
    C.FOOT_CONTACT_M = 4.5 -- walk this close and the person stops for you

    C.FOOT_STAGE_NEXT = {
        locate = "Find the person marked in red and walk up",
        stopped = "Talk to the person",
        foot_chase = "Run after them and catch them on foot",
    }

    C.FOOT_QUESTIONS = {
        "What are you doing here?",
        "Have you been drinking?",
        "Did you take anything from a store?",
        "Anything illegal on you?",
    }

    -- tickets on foot; `applies` says whether it really happened, `proof` the
    -- check that shows it (a backed ticket earns more), as C.OFFENSES
    C.FOOT_OFFENSES = {
        { text = "Public intoxication", fine = 250, proof = "breath_tested",
            applies = function(r: Record, _kind: any): boolean return r.bac >= C.LEGAL_BAC end },
        { text = "Disorderly conduct", fine = 300, proof = nil,
            applies = function(r: Record, _kind: any): boolean return r.crime == "disturbance" end },
        { text = "Petty theft", fine = 400, proof = "frisked",
            applies = function(r: Record, _kind: any): boolean return r.carry ~= nil and r.carry.theft == true end },
        { text = "Drug paraphernalia", fine = 150, proof = "frisked",
            applies = function(r: Record, _kind: any): boolean
                return r.carry ~= nil and not r.carry.arrest and not r.carry.theft
            end },
        { text = "Loitering", fine = 75, proof = nil,
            applies = function(r: Record, _kind: any): boolean return r.crime == "suspicious" end },
    }

    -- crimes on foot that justify an arrest (theft goods count through carry.arrest)
    function V.foot_arrest_ok(r: Record): boolean
        return r.crime_arrest == true or (r.crime == "drunk" and r.bac >= 0.15)
    end

    -- fill the record with what the call says happened
    function V.foot_record(r: Record, kind: any)
        r.crime = kind.crime
        r.dui = false -- nobody is driving: alcohol counts as public intoxication only
        r.stolen = false
        local item = kind.carry_item
        if type(item) == "table" and rand() < (item.chance or 1) then
            r.carry = { text = item.text, arrest = item.arrest == true, theft = item.theft == true }
        end
        if (kind.arrest_chance or 0) > 0 and rand() < kind.arrest_chance then
            r.crime_arrest = true
        end
        if r.carry ~= nil or r.crime_arrest then
            r.honest = rand() < 0.3
            r.nervous = rand() < 0.75
        end
    end

    -- a pedestrian near the officer: not a cop, not in a car, not ours already
    -- `place` (a call across the map): the suspect is the person nearest the reported
    -- place (within C.FOOT_PLACE_M), not the one nearest the arriving officer
    C.FOOT_PLACE_M = 60
    -- Animals are peds too (a seagull became a suspect, 2026-12-11): the 94 models of the VISE
    -- ped catalog's "Animals" category (vise-menu ped_catalog_data.hpp; MIT, ACDevkit/Kerosene).
    -- Keys are the hex digits without 0x (the model hash GET_ENTITY_MODEL gives, upper case).
    C.ANIMAL_MODELS = {
        ["E16499EB1B7A6734"] = true, ["E5AC21F019D0FEAB"] = true, ["238089A714D7AC04"] = true,
        ["8EBF18A914C983AF"] = true, ["1D114E22446C969D"] = true, ["368842D42E48262F"] = true,
        ["7FAA4948BF9821A5"] = true, ["134769313A7D4BB8"] = true, ["E90F78054BF7F874"] = true,
        ["7F9C9A53448B095E"] = true, ["763AEC56FEF02612"] = true, ["394D5729078711DB"] = true,
        ["31A72D634EE06CFC"] = true, ["7EFE132328B8A025"] = true, ["7EB1764F767D6DB6"] = true,
        ["7DB8AF74BA896E37"] = true, ["F2ECFE4F3DADC788"] = true, ["14DD6EE78894DBED"] = true,
        ["F91F69A1FA7E3482"] = true, ["7443A70527844EB4"] = true, ["590C4FEC573771A1"] = true,
        ["A6DA38950FE0CD06"] = true, ["3483B991545EB8C3"] = true, ["E07715A62483A78F"] = true,
        ["9C2151090FF80B2A"] = true, ["0B135E2D42816BCB"] = true, ["0D8BB09A64DBF5F9"] = true,
        ["B6E532E2CA5A44DB"] = true, ["6BF3296CA050F086"] = true, ["5BA85D8A8C5DF8FF"] = true,
        ["B6A3DAC55A48CBAF"] = true, ["20A01E0A3DFB74DF"] = true, ["D2EB9FFBE65A59E4"] = true,
        ["F9E6D0D00315F95F"] = true, ["5768F373FBEB1D09"] = true, ["6F4CD19325065B7F"] = true,
        ["43593B465A4CAEE5"] = true, ["C70D3751ADB2F360"] = true, ["55583DCC6F7F4F4D"] = true,
        ["8D8BB9C60CC63D76"] = true, ["04739EA95782A9C9"] = true, ["4B600D7CC43F914B"] = true,
        ["69013EA33CA9D767"] = true, ["04018E13211264C8"] = true, ["3C01CDE11F3550CE"] = true,
        ["849096680F879F41"] = true, ["617DEE7EADF9B4E4"] = true, ["4014084A72F4F532"] = true,
        ["CBA36F16F60127AB"] = true, ["150551C453EA7AF1"] = true, ["16F688DD327AB1AF"] = true,
        ["8B19306E7F81E808"] = true, ["C141C11066A12B8F"] = true, ["16D9C21E0562FBFB"] = true,
        ["A7CF530F0F0C474F"] = true, ["A81503572F836490"] = true, ["00A7CA802D95CF65"] = true,
        ["60484B4C8192A3B9"] = true, ["E3B9AC6FEE19E020"] = true, ["B2C77AE94D15791C"] = true,
        ["8CC3B15E89B87F37"] = true, ["9FAFF57301B2D64B"] = true, ["7B9AE43FD3812ABC"] = true,
        ["0579851101E049D1"] = true, ["F66D786383A564C6"] = true, ["75A05266990C8F4B"] = true,
        ["B232025905F80B59"] = true, ["41DB242711A2662C"] = true, ["B583B1BEC277B731"] = true,
        ["785067786233950A"] = true, ["32AB66A590F10B28"] = true, ["DD7F9E77506B9B78"] = true,
        ["CC163C23E5B4C53A"] = true, ["3B07B997653A57C7"] = true, ["16CE78044EED2B21"] = true,
        ["60B6B703517AE350"] = true, ["4F1EA219DAA1FD01"] = true, ["B6F798137791350D"] = true,
        ["886820B8B82C3E9E"] = true, ["15E27C8DD4E7B55B"] = true, ["261B04D6FAF12141"] = true,
        ["6C1530B04FACC889"] = true, ["09DF2A8FEA549FC7"] = true, ["2B85548FF876EBAC"] = true,
        ["00B008B15630F9F8"] = true, ["89123293AF13E8B0"] = true, ["F5D268E5D381D898"] = true,
        ["A2EEE55DE09E0892"] = true, ["DA416CD962204047"] = true, ["4543FAFF6B46C0C7"] = true,
        ["D9FAD6DC1C50C60C"] = true, ["397755239C9BED8E"] = true, ["2FF03F5EA4157F80"] = true,
        ["5B60C3986164BFBB"] = true,
        -- seen as a "suspect" in game, not in the catalog (found by the foot suspect log line)
        ["90672F82474E460F"] = true, -- dog (2026-12-11)
        ["ED4418E4994E2A59"] = true, -- animal marked as a suspect in the screenshot (2026-12-12, group 0x9BA3F8C6)
    }
    C.FOOT_LEVEL_M = 2.5 -- a person stands about level with the officer (not on a roof)

    -- a person, not an animal; logs model and group so unknown animals can be added
    function V.is_person(me: string, h: string): boolean
        local ok_m, model = call("ENTITY::GET_ENTITY_MODEL", "h->u64", h)
        if ok_m and type(model) == "string" and C.ANIMAL_MODELS[string.upper(string.sub(model, 3))] then
            return false
        end
        local _, _, mz = M.pos(me)
        local _, _, hz = M.pos(h)
        if mz ~= nil and hz ~= nil and math.abs((hz :: number) - (mz :: number)) > C.FOOT_LEVEL_M then
            return false
        end
        return true
    end
    function V.find_foot_suspect(me: string, kind: any, place: any?): boolean
        if V.nearby_peds_broken then
            return false
        end
        local taken: { [string]: boolean } = {}
        if V.partner ~= nil then
            taken[(V.partner :: any).ped] = true
        end
        for _, p in M.prisoners() do
            taken[p.ped] = true
        end
        local best, best_score = nil, math.huge
        local seen = 0
        for _, h in V.nearby_peds(me) do
            if h ~= me and not taken[h] and not V.calmed[h] and not is_dead(h) and vehicle_of(h) == nil
                and not is_cop_quiet(h) and V.is_person(me, h) then
                seen += 1
                local d = dist_between(me, h)
                if place ~= nil then
                    local hx, hy = M.pos(h)
                    if hx ~= nil and d >= C.FOOT_PICK_MIN_M then
                        local dp = math.sqrt(((hx :: number) - place.x) ^ 2 + ((hy :: number) - place.y) ^ 2)
                        local sc = dp + rand() * 10
                        if dp <= C.FOOT_PLACE_M and sc < best_score then
                            best, best_score = h, sc
                        end
                    end
                elseif d >= C.FOOT_PICK_MIN_M and d <= C.FOOT_PICK_MAX_M then
                    local sc = math.abs(d - 35) + rand() * 25
                    if sc < best_score then
                        best, best_score = h, sc
                    end
                end
            end
        end
        log(string.format("foot search: %d people on foot, suspect %s%s", seen, if best ~= nil then "yes" else "no",
            if place ~= nil and best ~= nil then string.format(", about %.0f m from the place", best_score) else ""))
        if best == nil then
            return false
        end
        local _, bm = call("ENTITY::GET_ENTITY_MODEL", "h->u64", best)
        local _, bg = call("PED::GET_PED_RELATIONSHIP_GROUP_HASH", "h->i32", best)
        log(string.format("foot suspect: model %s, group 0x%08X", tostring(bm),
            if type(bg) == "number" then bg % 0x100000000 else 0))
        begin_stop(kind, best, best, "locate")
        local s = M.stop() :: Stop
        s.foot = true
        V.foot_record(s.record, kind)
        -- a guilty or scared person may run (forced by the test call "Shoplifter runs")
        s.foot_flee = s.mood == "flee_early" -- forced by the test call: runs at 11 m
        if V.foot_flee_will ~= nil and V.mind_new ~= nil then
            V.mind_new(s, V.foot_flee_will(s.record)) -- otherwise stress decides (lib/leonida_patrol_mind.luau)
        end
        hint(string.upper(kind.title), "Suspect marked in red. Walk up to them on foot.", 7)
        return true
    end

    -- the person stops when the officer is close and on foot
    function V.foot_contact(s: Stop, me: string)
        call("TASK::CLEAR_PED_TASKS_IMMEDIATELY", "h,b,b->", s.driver, false, false)
        call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", s.driver, true, true)
        V.keep_driver(s.driver, true)
        s.stage = "stopped"
        s.timer = 99 -- make the TALK prompt on the next check
        s.mind = nil
        log("foot stop: contact, mood " .. tostring(s.mood))
        hint("STOP", s.record.name .. " stops. Talk to them (" .. ctl("stop") .. " or TALK).", 5)
        if V.opener ~= nil then
            hint(string.upper(s.record.name), V.opener(s.record), 5)
        end
    end

    -- every tick for a stop on foot; the main update_stop does the rest
    -- Foot chase (user-approved experiment 2026-12-11, untested): TASK_FLEE_PED "h,h,i32,u64->"
    -- (research signature). Any error switches V.ai group "footflee" off and the person just stays.
    C.FOOT_FLEE_START_M = 11 -- the person bolts when the officer gets this close
    C.FOOT_CATCH_M = 3.0 -- caught when the officer on foot is this close
    C.FOOT_ESCAPE_M = 150
    C.FOOT_CHASE_S = 80

    local function flee_task(s: Stop, me: string): boolean
        return V.ai("footflee", "TASK::TASK_FLEE_PED", "h,h,i32,u64->", s.driver, me, 0, 0)
    end

    function V.update_foot_stop(s: Stop, me: string, dt: number, d: number)
        local bolt = false
        if s.stage == "locate" then
            if s.foot_flee and d <= C.FOOT_FLEE_START_M then
                bolt = true
            elseif s.mind ~= nil and V.mind_tick ~= nil then
                bolt = V.mind_tick(s, me, dt, d, false)
            end
        end
        if bolt then
            s.foot_flee = false
            s.mind = nil
            call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", s.driver, true, true)
            V.keep_driver(s.driver, true)
            if flee_task(s, me) then
                s.stage, s.timer, s.ai_timer = "foot_chase", 0, 0
                s.record.evaded = true
                log("foot chase: " .. s.record.name .. " runs")
                hint("FOOT PURSUIT", s.record.name .. " is running! Chase them on foot.", 6)
                return
            end
            log("foot chase: flee task unavailable, the person stays")
        end
        if s.stage == "foot_chase" then
            s.timer += dt
            s.ai_timer = (s.ai_timer or 0) + dt
            if s.ai_timer >= 3 then
                s.ai_timer = 0
                flee_task(s, me)
            end
            if d <= C.FOOT_CATCH_M and vehicle_of(me) == nil then
                hint("FOOT PURSUIT", "You caught " .. s.record.name .. ".", 4)
                V.foot_contact(s, me)
            elseif d > C.FOOT_ESCAPE_M or s.timer > C.FOOT_CHASE_S then
                hint("DISPATCH", s.record.name .. " got away. Call closed.", 5)
                M.add_xp(-15, "the suspect got away")
                M.clear_stop(true)
            end
            return
        end
        if s.stage == "locate" then
            if d <= C.FOOT_CONTACT_M and vehicle_of(me) == nil then
                V.foot_contact(s, me)
            elseif s.timer > 240 then
                hint("DISPATCH", "Too slow, the person is gone. Call closed.", 5)
                M.clear_stop(true)
            end
        end
        -- "stopped": prompt upkeep is shared with car stops (main update_stop)
    end

    -- a stop on foot ends: the person goes back to their own business
    function V.release_foot(s: Stop)
        if valid(s.driver) and not is_dead(s.driver) then
            V.keep_driver(s.driver, false)
            call("ENTITY::SET_ENTITY_AS_NO_LONGER_NEEDED", "buf->", M.handle_buf(s.driver))
        end
    end

    function V.foot_answer(r: Record, q: number): string
        local tell = if r.nervous then " (avoids eye contact)" else ""
        if q == 1 then
            if r.crime == "disturbance" and r.honest then
                return "That guy started it, I'm just standing up for myself."
            elseif r.crime == "suspicious" then
                return pick({ "Just waiting for a friend.", "Looking for my car.", "Taking a walk." }) .. tell
            end
            return pick({ "Nothing, officer.", "Just walking.", "Minding my own business." }) .. tell
        elseif q == 2 then
            if r.bac >= 0.05 then
                local slur = " (slurred speech, smells of alcohol)"
                return (if r.honest then "Few drinks at the bar, so what?" else "Not a drop.") .. slur
            end
            return "No, officer."
        elseif q == 3 then
            if r.carry ~= nil and r.carry.theft then
                return (if r.honest then "...I was going to pay for it." else "No! Check the cameras.") .. tell
            end
            return "No, I didn't take anything."
        end
        if r.carry ~= nil and r.honest then
            return "...I've got " .. r.carry.text .. "."
        end
        return "No, nothing." .. tell
    end

    function V.foot_questions_menu(s: Stop)
        if M.stop() ~= s or V.talk_open then
            return
        end
        local rows: { any } = table.clone(C.FOOT_QUESTIONS)
        table.insert(rows, "Back")
        local ok, err = GameUI.menu(rows, {
            on_select = function(index: number)
                V.talk_open = false
                if M.stop() ~= s then
                    return
                end
                if index <= #C.FOOT_QUESTIONS then
                    hint(string.upper(s.record.name), V.foot_answer(s.record, index), 7)
                    V.menu_next = function()
                        V.foot_questions_menu(s)
                    end
                else
                    V.menu_next = function()
                        V.open_foot_menu(s)
                    end
                end
            end,
            on_cancel = function()
                V.talk_open = false
                V.menu_next = function()
                    V.open_foot_menu(s)
                end
            end,
        })
        if ok then
            V.talk_open = true
        else
            log("foot questions menu: " .. tostring(err))
        end
    end

    function V.foot_citation_menu(s: Stop)
        if M.stop() ~= s or V.talk_open then
            return
        end
        local rows: { any } = {}
        for _, o in C.FOOT_OFFENSES do
            table.insert(rows, string.format("%s  ($%d)", o.text, o.fine))
        end
        table.insert(rows, "Back")
        local ok, err = GameUI.menu(rows, {
            on_select = function(index: number)
                V.talk_open = false
                if M.stop() ~= s then
                    return
                end
                local o = C.FOOT_OFFENSES[index]
                if o ~= nil then
                    finish_with_citation(s, o)
                else
                    V.menu_next = function()
                        V.open_foot_menu(s)
                    end
                end
            end,
            on_cancel = function()
                V.talk_open = false
                V.menu_next = function()
                    V.open_foot_menu(s)
                end
            end,
        })
        if ok then
            V.talk_open = true
        else
            log("foot citation menu: " .. tostring(err))
        end
    end

    -- the talk menu of a stop on foot
    function V.open_foot_menu(s: Stop)
        if M.stop() ~= s or s.stage ~= "stopped" or V.talk_open then
            return
        end
        -- "stall": the first try is waved off
        if s.mood == "stall" and not s.mood_done then
            s.mood_done = true
            hint(string.upper(s.record.name), "\"I don't have to talk to you.\" Ask again, firmly.", 5)
            return
        end
        local r = s.record
        local actions = {
            { "Ask for ID", function()
                r.checked = true
                hint("ID CHECK", V.id_text(r), 12)
                V.show_license(r)
                V.radio_id(r)
            end },
            { "Ask questions", function()
                V.menu_next = function()
                    V.foot_questions_menu(s)
                end
            end },
            { "Breathalyzer test", function()
                V.breath_test(r)
            end },
            { "Frisk", function()
                V.frisk(r)
            end },
            { "Issue a citation", function()
                V.menu_next = function()
                    V.foot_citation_menu(s)
                end
            end },
            { "Arrest", function()
                finish_with_arrest(s)
            end },
            { "Let them go", function()
                finish_with_release(s)
            end },
        }
        -- Expanded: K-9 and dirty cop rows
        if V.stop_extra ~= nil then
            for _, e in V.stop_extra(s) do
                table.insert(actions, { e[1], e[2] })
            end
        end
        local rows: { any } = {}
        for _, a in actions do
            table.insert(rows, a[1])
        end
        local ok, err = GameUI.menu(rows, {
            on_select = function(index: number)
                V.talk_open = false
                if M.stop() ~= s then
                    return
                end
                local a = actions[index]
                if a ~= nil then
                    a[2]()
                end
            end,
            on_cancel = function()
                V.talk_open = false
            end,
        })
        if ok then
            V.talk_open = true
        else
            log("foot talk menu: " .. tostring(err))
        end
    end
end
