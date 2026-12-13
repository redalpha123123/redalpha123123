-- Leonida Patrol: the dirty cop path, getting fired and the ways back (Expanded edition).
-- Part of leonida_patrol.luau; loaded after lib/leonida_patrol_k9.luau (it adds rows through V.stop_extra_providers).
--
-- Off by default: F4 > Leonida Patrol: Dirty work > "Dirty cop actions" turns the rows on.
--   * Take a bribe / shake them down: cash, the stop ends with no report. Some "drivers" are Internal Affairs.
--   * Pocket the evidence: keep what the search or frisk found and sell it later. The charge is gone.
--   * Plant evidence: an easy arrest, but at booking the case may fall apart, and IA hears about it.
--   * Gang payroll: money every 10 minutes on duty, for looking the other way.
-- Every dirty act adds IA heat (0-100, storage "ia_heat"); clean shifts cool it down. At 40 IA warns, from 70 an
-- investigation can end in a firing, at 100 you are fired at once.
--
-- Fired (storage "fired"): no duty, no station. The ways back, on the same F4 page:
--   * Appeal hearing: a union lawyer ($1,500). The odds depend on heat, misconduct and medals.
--   * Start over at a sheriff's office: back on the job as a Cadet, XP and heat reset.
--   * Informant deal (only after gang money): give up the gang. You are back, but the gang comes after you.

return function(M: any)
    local C: any, V: any = M.C, M.V
    local log, hint, add_xp, rand = M.log, M.hint, M.add_xp, M.rand
    local on_duty = M.on_duty

    C.HEAT_WARN = 40
    C.HEAT_PROBE = 70
    C.LAWYER = 1500
    C.GANG_PAY = 400
    C.GANG_EVERY_S = 600
    C.GANG_NAME = "the Saints"

    local function num(key: string, default: number): number
        local v = vise.storage.get(key)
        return if type(v) == "number" then v else default
    end
    V.heat = num("ia_heat", 0)
    V.stash = num("stash_value", 0)
    V.fired = vise.storage.get("fired") == true
    V.dirty_on = vise.storage.get("dirty_on") == true
    V.gang_pay_on = vise.storage.get("gang_pay") == true
    V.ever_gang = vise.storage.get("ever_gang") == true
    V.revenge = num("gang_revenge", 0)
    V.planted = {} :: { [string]: boolean }
    V.dirty_want = nil :: string?

    local warned, probe_t, cool_t, gang_t, appeal_wait = false, 0.0, 0.0, 0.0, 0.0

    local function show(title: string, text: string)
        if V.stop_page ~= nil and V.result ~= nil then
            V.result(title, text)
        else
            hint(title, text, 8)
        end
    end

    local function cash(n: number)
        V.pay = math.max(0, (V.pay or 0) + n)
        vise.storage.set("duty_pay", V.pay)
    end
    -- income from dirty work: kept apart as dirty money once the underworld module is loaded
    local function dirty_cash(n: number)
        if V.add_dirty ~= nil then
            V.add_dirty(n)
        else
            cash(n)
        end
    end

    local function fire(why: string)
        if V.fired then
            return
        end
        V.fired = true
        vise.storage.set("fired", true)
        V.gang_pay_on = false
        vise.storage.set("gang_pay", false)
        log("dirty: fired, " .. why)
        hint("FIRED", why .. " Turn in your badge. F4 > Leonida Patrol: Dirty work has the ways back.", 12)
        hint("NEWS", "Channel 6: Leonida officer fired after an Internal Affairs probe.", 9)
        if V.k9_on then
            V.k9_on = false
            vise.storage.set("k9_on", false)
            hint("K-9", V.k9_name .. " has been reassigned to another handler.", 7)
        end
        if on_duty() then
            V.want_suspend = true -- the main tick takes you off duty
        end
        if V.record_note ~= nil then
            V.record_note("fired", true)
        end
    end

    function V.add_heat(n: number, why: string)
        local before = V.heat
        V.heat = math.clamp(V.heat + n, 0, 100)
        vise.storage.set("ia_heat", V.heat)
        log(string.format("dirty: heat %d -> %d (%s)", before, V.heat, why))
        if V.heat >= 100 then
            fire("Internal Affairs has everything on you.")
        elseif V.heat >= C.HEAT_PROBE and before < C.HEAT_PROBE then
            hint("INTERNAL AFFAIRS", "IA opened an investigation into you. Keep it clean, or you will lose your badge.", 9)
        elseif V.heat >= C.HEAT_WARN and not warned then
            warned = true
            hint("INTERNAL AFFAIRS", "People are talking about you. IA is starting to look.", 7)
        end
    end

    -- what the driver could pay you to forget
    local function dirt_of(r: any): number
        local n = 0
        if r.warrant then n += 300 end
        if r.dui then n += 250 end
        if r.stolen then n += 300 end
        if r.contraband ~= nil and r.contraband.arrest then n += 250 end
        if r.carry ~= nil and r.carry.arrest then n += 200 end
        if r.license ~= nil and r.license ~= "Valid" then n += 100 end
        return n
    end

    local function value_of(item: any): number
        local t = if type(item) == "table" and type(item.text) == "string" then string.lower(item.text) else ""
        if string.find(t, "kilo", 1, true) or string.find(t, "cocaine", 1, true) then return 1200 end
        if string.find(t, "cash", 1, true) then return 900 end
        if string.find(t, "gun", 1, true) or string.find(t, "rifle", 1, true) then return 500 end
        if string.find(t, "pill", 1, true) or string.find(t, "electronic", 1, true) then return 350 end
        return 150
    end

    local function end_quiet(s: any)
        if V.clear_stop ~= nil then
            V.clear_stop(true)
        end
        if V.radio_clear ~= nil then
            V.radio_clear()
        end
    end

    local function bribe(s: any)
        local r = s.record
        local sting = rand() < (0.06 + V.heat / 400) * (if V.U ~= nil and V.U.scanner then 0.5 else 1)
        if sting then
            hint(string.upper(r.name), "\"Thanks, officer.\" They flash an Internal Affairs badge. That was a sting.", 9)
            add_xp(-200, "caught taking a bribe from Internal Affairs")
            V.add_heat(45, "IA sting")
            end_quiet(s)
            return
        end
        local amount = math.floor((dirt_of(r) + 100) * (0.8 + rand() * 0.6) / 10) * 10
        dirty_cash(amount)
        V.add_heat(8 + math.floor(amount / 100), "bribe")
        hint("BRIBE", string.format("%s slips you $%d in dirty cash. You never saw them.", r.name, amount), 8)
        if V.record_note ~= nil then
            V.record_note("dirty", "bribe")
        end
        end_quiet(s)
    end

    local function pocket(s: any)
        local r = s.record
        local item = if s.foot then r.carry else r.contraband
        if item == nil then
            return
        end
        local v = value_of(item)
        V.stash += v
        vise.storage.set("stash_value", V.stash)
        if s.foot then r.carry = nil else r.contraband = nil end
        V.add_heat(6, "pocketed evidence")
        show("POCKETED", string.format("You keep %s. Street value about $%d. Sell it in F4 > Dirty work.", item.text, v))
    end

    local function plant(s: any)
        local r = s.record
        local item = { text = "a bag of pills (planted)", arrest = true }
        if s.foot then
            r.carry = item
            r.frisked = true
        else
            r.contraband = item
            r.searched = true
        end
        V.planted[r.name] = true
        V.add_heat(10, "planted evidence")
        show("PLANTED", "You drop a bag of pills and \"find\" it. Now you have a reason to arrest " .. r.name .. ".")
    end

    table.insert(V.stop_extra_providers or {}, function(s: any): { any }
        if not V.dirty_on or V.fired or s.record == nil then
            return {}
        end
        local r = s.record
        local rows = {}
        if r.bribe_ok == nil then
            r.bribe_ok = dirt_of(r) > 0 or rand() < 0.3 -- decided once, so the row does not come and go
        end
        if r.bribe_ok then
            table.insert(rows, { if s.foot then "Dirty: shake them down" else "Dirty: take a bribe", function() bribe(s) end, true })
        end
        local item = if s.foot then r.carry else r.contraband
        local seen = if s.foot then r.frisked else r.searched
        if item ~= nil and seen and not V.planted[r.name] then
            table.insert(rows, { "Dirty: pocket the evidence", function() pocket(s) end, false })
        end
        if item == nil and not V.planted[r.name] then
            table.insert(rows, { "Dirty: plant evidence", function() plant(s) end, false })
        end
        return rows
    end)

    -- at booking: a planted case may blow up (lib/leonida_patrol_record.luau calls this)
    function V.dirty_booked(case: any)
        if case == nil or not V.planted[case.name] then
            return
        end
        V.planted[case.name] = nil
        if rand() < (if V.U ~= nil and V.U.judge then 0.05 else 0.35) then
            hint("COURT", "The defense lawyer shows the bag was never logged. The case collapses and IA wants a word.", 9)
            add_xp(-120, "planted evidence exposed")
            V.add_heat(30, "planted evidence exposed")
        end
    end

    -- the informant deal: the gang's shooters come for you on the next calls
    function V.forced_kind(): any
        if V.revenge <= 0 or V.kind_by_id == nil then
            return nil
        end
        V.revenge -= 1
        vise.storage.set("gang_revenge", V.revenge)
        hint("DISPATCH", "Word on the street: " .. C.GANG_NAME .. " know you talked. Watch your back.", 7)
        return V.kind_by_id("shooter")
    end

    -- ---------------------------------------------------------------------
    -- F4 page
    -- ---------------------------------------------------------------------
    V.menu_extra = V.menu_extra or {}
    table.insert(V.menu_extra, function(bridge: any)
        local page = bridge:add_menu("leonida_patrol_dirty", "Leonida Patrol: Dirty work", "Bribes, stash, gang money, IA, getting your badge back.")
        for _, t in {
            { "d_toggle", "Dirty cop actions: on / off", "Adds bribes, pocketing and planting evidence to stops.", "toggle" },
            { "d_status", "IA heat and stash", "How hot you are and what your stash is worth.", "status" },
            { "d_sell", "Sell the stash", "Cash for what you pocketed. Adds IA heat.", "sell" },
            { "d_gang", "Gang payroll: take " .. C.GANG_NAME .. "' money / stop", "$400 every 10 minutes on duty. Adds heat.", "gang" },
            { "d_appeal", "Fired: appeal with a union lawyer ($1,500)", "Your odds depend on heat, misconduct and medals.", "appeal" },
            { "d_restart", "Fired: start over at a sheriff's office", "Back on the job as a Cadet. XP and heat reset.", "restart" },
            { "d_inform", "Fired: informant deal", "Give up the gang you worked for. They will come for you.", "inform" },
        } do
            local what = t[4]
            page:add_action(t[1], t[2], t[3], function()
                V.dirty_want = what
            end)
        end
    end)

    local function medals(): number
        local n = 0
        for _, a in C.AWARDS or {} do
            if V.awards ~= nil and V.awards[a.id] and a.kind ~= "Achievement" then
                n += 1
            end
        end
        return n
    end

    local function rehire(why: string, heat: number)
        V.fired = false
        vise.storage.set("fired", false)
        V.heat = heat
        vise.storage.set("ia_heat", heat)
        warned = heat >= C.HEAT_WARN
        hint("REINSTATED", why, 10)
        if V.record_note ~= nil then
            V.record_note("rehired", true)
        end
    end

    local function handle(what: string)
        if what == "toggle" then
            V.dirty_on = not V.dirty_on
            vise.storage.set("dirty_on", V.dirty_on)
            hint("DIRTY WORK", if V.dirty_on then "Dirty cop actions are on. Every one of them adds IA heat." else "Dirty cop actions are off.", 6)
        elseif what == "status" then
            local word = if V.heat >= C.HEAT_PROBE then "under investigation" elseif V.heat >= C.HEAT_WARN then "being watched" else "quiet"
            hint("IA HEAT", string.format("Heat %d/100 (%s). Stash worth $%d. Gang payroll %s.%s", V.heat, word, V.stash,
                if V.gang_pay_on then "on" else "off", if V.fired then " You are FIRED." else ""), 9)
        elseif what == "sell" then
            if V.stash <= 0 then
                hint("STASH", "You have nothing to sell.", 4)
                return
            end
            dirty_cash(V.stash)
            hint("STASH", string.format("A fence pays $%d dirty cash for your stash.", V.stash), 7)
            V.add_heat(5, "sold the stash")
            V.stash = 0
            vise.storage.set("stash_value", 0)
        elseif what == "gang" then
            if V.fired then
                hint("GANG", C.GANG_NAME .. " have no use for an ex-cop.", 5)
                return
            end
            V.gang_pay_on = not V.gang_pay_on
            vise.storage.set("gang_pay", V.gang_pay_on)
            if V.gang_pay_on then
                V.ever_gang = true
                vise.storage.set("ever_gang", true)
            end
            hint("GANG", if V.gang_pay_on then "You are on " .. C.GANG_NAME .. "' payroll. Look the other way." else "You stop taking their money. They won't like it.", 7)
        elseif not V.fired then
            hint("CAREER", "That is only for officers who were fired.", 4)
        elseif what == "appeal" then
            if appeal_wait > 0 then
                hint("APPEAL", string.format("Your lawyer needs %d more minutes for a new hearing.", math.ceil(appeal_wait / 60)), 5)
                return
            end
            if (V.pay or 0) < C.LAWYER then
                hint("APPEAL", string.format("A union lawyer costs $%d. You have $%d.", C.LAWYER, V.pay or 0), 6)
                return
            end
            cash(-C.LAWYER)
            local judge = if V.U ~= nil and V.U.judge then 0.25 else 0
            local chance = math.clamp(0.8 - V.heat / 150 - (V.misconduct or 0) * 0.05 + medals() * 0.03 + judge, 0.1, 0.95)
            if rand() < chance then
                rehire("The board overturns your firing. You are back on probation; IA keeps an eye on you.", 35)
                add_xp(-math.floor(M.xp() * 0.15), "probation after the appeal")
            else
                appeal_wait = 600
                hint("APPEAL", string.format("The board upholds your firing (your odds were %d %%). Try again in 10 minutes.", math.floor(chance * 100)), 9)
            end
        elseif what == "restart" then
            if V.cheat_xp ~= nil then
                V.cheat_xp(-M.xp())
            end
            V.unit_id = "patrol"
            vise.storage.set("unit", "patrol")
            rehire("The sheriff's office takes a chance on you. You start over as a Cadet. Clean record.", 0)
        elseif what == "inform" then
            if not V.ever_gang then
                hint("IA", "You have nobody to give up.", 5)
                return
            end
            V.ever_gang = false
            vise.storage.set("ever_gang", false)
            V.revenge = 3
            vise.storage.set("gang_revenge", 3)
            rehire("You wear a wire and " .. C.GANG_NAME .. " go down. IA gives you your badge back. The gang wants you dead.", 20)
        end
    end

    -- every tick from the main script
    function V.update_dirty(_me: string, dt: number)
        if V.dirty_want ~= nil then
            local w = V.dirty_want
            V.dirty_want = nil
            handle(w :: string)
        end
        if appeal_wait > 0 then
            appeal_wait -= dt
        end
        if not on_duty() then
            return
        end
        cool_t += dt
        if cool_t >= 180 then
            cool_t = 0
            if V.heat > 0 and not V.gang_pay_on then
                V.heat -= 1
                vise.storage.set("ia_heat", V.heat)
            end
        end
        if V.gang_pay_on then
            gang_t += dt
            if gang_t >= C.GANG_EVERY_S then
                gang_t = 0
                dirty_cash(C.GANG_PAY)
                hint("GANG", string.format("An envelope from %s: $%d.", C.GANG_NAME, C.GANG_PAY), 6)
                V.add_heat(4, "gang money")
            end
        end
        if V.heat >= C.HEAT_PROBE then
            probe_t += dt
            if probe_t >= 300 then
                probe_t = 0
                if rand() < (V.heat - 60) / 100 then
                    fire("Internal Affairs closed its investigation. You are fired.")
                end
            end
        end
    end
end
