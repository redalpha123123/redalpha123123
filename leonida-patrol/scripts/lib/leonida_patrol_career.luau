-- Leonida Patrol: police work with consequences.
-- Part of leonida_patrol.luau (moved out to stay under the script size
-- limit). The main script calls the returned function once, at the place
-- the code used to stand, with the helpers it needs.
--
--  * Reputation 0-100 (storage "reputation", start 50): clean work raises it,
--    mistakes lower it. High reputation brings more serious calls, low brings
--    fewer; under C.REP_WARN Internal Affairs warns, under C.REP_SUSPEND the
--    player is suspended and starts again at C.REP_WARN.
--  * Evidence in court: an arrest becomes a case; at booking every charge needs
--    the check that proves it (breath test for DUI, ID for a warrant, ...).
--    Nothing proven = case dismissed.
--  * Shift report: everything of one shift is counted in V.shift (storage
--    "shift") and summed up when the player goes off duty.
-- Every event comes in through V.note(event, ...).

return function(M: any)
    local C: any, V: any = M.C, M.V
    local log, hint, add_xp = M.log, M.hint, M.add_xp

    C.REP_START = 50
    C.REP_WARN = 30
    C.REP_SUSPEND = 10
    C.REP_GOOD = 75
    C.REP = {
        arrest_ok = 3, arrest_bad = -8,
        ticket_ok = 2, ticket_weak = 1, ticket_bad = -4,
        release_clean = 2, release_warn = 1, release_bad = -4,
        pursuit = 3,
        case_solid = 2, case_part = 0, case_dismissed = -4,
        force_review = -5, force_bad = -25,
    }

    local saved = vise.storage.get("reputation")
    V.rep = if type(saved) == "number" then math.clamp(saved, 0, 100) else C.REP_START

    local function new_shift(): any
        return {
            secs = 0, xp = 0, pay = 0, rep0 = V.rep,
            arrests = 0, citations = 0, warnings = 0, releases = 0, pursuits = 0,
            cases_ok = 0, cases_lost = 0, mistakes = 0, force = 0,
        }
    end
    local s0 = vise.storage.get("shift")
    V.shift = if type(s0) == "table" and type(s0.xp) == "number" then s0 else new_shift()

    local function save_shift()
        vise.storage.set("shift", V.shift)
    end

    -- on duty, every tick: shift time, saved every 30 s
    V.shift_save_s = 0
    function V.shift_tick(dt: number)
        V.shift.secs = (V.shift.secs or 0) + dt
        V.shift_save_s += dt
        if V.shift_save_s >= 30 then
            V.shift_save_s = 0
            save_shift()
        end
    end

    function V.change_rep(delta: number, why: string)
        if delta == 0 then
            return
        end
        local before = V.rep
        V.rep = math.clamp(V.rep + delta, 0, 100)
        vise.storage.set("reputation", V.rep)
        log(string.format("reputation %d -> %d (%s)", before, V.rep, why))
        if V.rep < C.REP_SUSPEND and before >= C.REP_SUSPEND then
            hint("INTERNAL AFFAIRS", "Too many complaints against you. You are suspended. Your record starts over when you return.", 10)
            V.rep = C.REP_WARN
            vise.storage.set("reputation", V.rep)
            V.want_suspend = true
        elseif V.rep < C.REP_WARN and before >= C.REP_WARN then
            hint("INTERNAL AFFAIRS", "Complaints are piling up. Dispatch will keep you on minor calls until your record improves.", 9)
        elseif V.rep >= C.REP_GOOD and before < C.REP_GOOD then
            hint("COMMENDATION", "Your clean work was noticed. Dispatch trusts you with serious calls now.", 8)
        end
    end

    -- serious calls: likely to run, or wanted people
    local function serious(k: any): boolean
        return (k.flee or 0) >= 0.4 or (k.warrant or 0) >= 0.5 or k.start_pursuit == true
    end

    -- weight factor for V.pick_kind
    function V.rep_weight(k: any): number
        if not serious(k) then
            return 1
        end
        if V.rep < C.REP_WARN then
            return 0.3
        elseif V.rep >= C.REP_GOOD then
            return 1.6
        end
        return 1
    end

    -- ---------------------------------------------------------------------
    -- Evidence: each reason to arrest and the check that proves it
    -- ---------------------------------------------------------------------
    local function charges_of(r: any): { any }
        local list: { any } = {}
        local function add(text: string, proof: string?, how: string?)
            table.insert(list, { text = text, proven = proof == nil or r[proof] == true, how = how })
        end
        if r.warrant then
            add("Outstanding warrant" .. (if r.warrant_for then " (" .. string.lower(r.warrant_for) .. ")" else ""),
                "checked", "ID check")
        end
        if r.stolen then
            add("Vehicle theft", "plate_run", "plate check")
        end
        if r.dui then
            add("Driving under the influence", "breath_tested", "breath test")
        end
        if r.evaded then
            add("Fleeing a police officer", nil, nil) -- the officer saw it
        end
        if r.contraband ~= nil and r.contraband.arrest then
            add("Possession: " .. string.lower(r.contraband.text), "searched", "vehicle search")
        end
        if r.carry ~= nil and r.carry.arrest then
            add("Possession: " .. string.lower(r.carry.text), "frisked", "frisk")
        end
        if r.crime_arrest == true and r.crime ~= nil then
            add(if r.crime == "theft" then "Theft" else "Crime reported by a witness: " .. r.crime, nil, nil)
        end
        if r.crime == "drunk" and (r.bac or 0) >= 0.15 then
            add("Public intoxication", "breath_tested", "breath test")
        end
        return list
    end

    -- the case goes with the prisoner; decided at booking
    function V.make_case(r: any): any
        return { name = r.name, charges = charges_of(r) }
    end

    local function court(case: any)
        if case == nil or #case.charges == 0 then
            return
        end
        local filed, dropped, missing = {}, {}, {}
        for _, c in case.charges do
            if c.proven then
                table.insert(filed, c.text)
            else
                table.insert(dropped, c.text)
                if c.how ~= nil and not table.find(missing, c.how) then
                    table.insert(missing, c.how)
                end
            end
        end
        local sh = V.shift
        if #filed == 0 then
            sh.cases_lost += 1
            sh.mistakes += 1
            add_xp(-40, "case against " .. case.name .. " dismissed")
            hint("COURT", string.format("Case against %s dismissed: no evidence. You never did a %s.",
                case.name, table.concat(missing, " or ")), 9)
            V.change_rep(C.REP.case_dismissed, "case dismissed")
        elseif #dropped > 0 then
            sh.cases_ok += 1
            hint("COURT", string.format("%s charged with %s. Dropped for lack of evidence: %s (no %s).",
                case.name, string.lower(table.concat(filed, ", ")), string.lower(table.concat(dropped, ", ")),
                table.concat(missing, ", ")), 9)
            V.change_rep(C.REP.case_part, "case partly proven")
        else
            sh.cases_ok += 1
            add_xp(20, "solid case against " .. case.name)
            hint("COURT", string.format("%s charged with %s. Every charge is backed by evidence.",
                case.name, string.lower(table.concat(filed, ", "))), 8)
            V.change_rep(C.REP.case_solid, "solid case")
        end
        log(string.format("court: %s filed %d, dropped %d", case.name, #filed, #dropped))
    end

    -- ---------------------------------------------------------------------
    -- Shift report: the card of lib/leonida_patrol_screens.luau, a text notice without the UI kit
    -- ---------------------------------------------------------------------
    function V.shift_report()
        local sh = V.shift
        local mins = math.floor((sh.secs or 0) / 60)
        local rep_d = V.rep - (sh.rep0 or V.rep)
        local text = string.format(
            "%d min  ·  %d arrests  ·  %d tickets  ·  %d warnings  ·  %d pursuits  ·  cases %d won / %d lost  ·  %d mistakes  ·  %s%d XP  ·  %s$%d  ·  reputation %d (%s%d)",
            mins, sh.arrests, sh.citations, sh.warnings, sh.pursuits, sh.cases_ok, sh.cases_lost, sh.mistakes,
            if sh.xp >= 0 then "+" else "", sh.xp, if sh.pay >= 0 then "+" else "-", math.abs(sh.pay),
            V.rep, if rep_d >= 0 then "+" else "", rep_d)
        log("shift report: " .. text)
        if V.want_report == nil or not V.want_report(sh) then
            hint("SHIFT REPORT", text, 14)
        end
    end

    function V.note(event: string, a: any, b: any)
        local sh = V.shift
        if event == "xp" then
            sh.xp += a
            sh.pay += b or 0
        elseif event == "duty" then
            if a then
                if not V.resuming then -- a script reload keeps the shift going
                    V.shift = new_shift()
                end
            elseif sh.xp ~= 0 or sh.arrests + sh.citations + sh.releases + sh.pursuits > 0 then
                V.shift_report()
            end
        elseif event == "arrest" then
            if a then
                V.change_rep(C.REP.arrest_ok, "lawful arrest")
            else
                sh.mistakes += 1
                V.change_rep(C.REP.arrest_bad, "wrongful arrest")
            end
        elseif event == "booked" then
            sh.arrests += 1
            if a ~= nil and V.booked_names ~= nil then
                V.booked_names[a.name] = true
            end
            court(a)
        elseif event == "ticket" then
            if a then
                sh.citations += 1
                V.change_rep(if b then C.REP.ticket_ok else C.REP.ticket_weak, "ticket")
            else
                sh.mistakes += 1
                V.change_rep(C.REP.ticket_bad, "contested ticket")
            end
        elseif event == "release" then
            sh.releases += 1
            if a == "bad" then
                sh.mistakes += 1
                V.change_rep(C.REP.release_bad, "let an arrestable suspect go")
            elseif a == "warn" then
                sh.warnings += 1
                V.change_rep(C.REP.release_warn, "verbal warning")
            else
                V.change_rep(C.REP.release_clean, "polite stop")
            end
        elseif event == "pursuit" then
            sh.pursuits += 1
            V.change_rep(C.REP.pursuit, "pursuit ended")
        elseif event == "force" then
            sh.force += 1
            sh.mistakes += 1
            V.change_rep(if a == "review" then C.REP.force_review else C.REP.force_bad, "use of force")
        end
        save_shift()
    end
end
