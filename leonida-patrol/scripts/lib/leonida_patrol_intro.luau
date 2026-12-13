-- Leonida Patrol: the introduction for new players (2026-12-12). Five small tasks above the map that tick off while
-- you play; nothing is blocked and nothing has to be closed. Starts by itself on a fresh save (no XP yet), F4 starts
-- or stops it. Storage "intro_step": 1-5 = the task, 0 = done or stopped.
-- Part of leonida_patrol.luau; the main script calls the returned function once with the helpers it needs.

return function(M: any)
    local C: any, V: any = M.C, M.V
    local log, hint = M.log, M.hint

    local step = tonumber(vise.storage.get("intro_step"))
    if step == nil then
        step = if M.get_xp() > 0 then 0 else 1
    end
    V.intro_step = math.clamp(math.floor(step), 0, 5)
    local intro_saved = vise.storage.get("intro_step") ~= nil
    V.intro_card = nil :: any -- what the HUD draws: { n, head, text, dist, prompt }
    V.intro_want = nil :: string? -- "toggle" from the F4 menu
    local timer = 0.0
    local talked = false -- the suspect of task 5 was stopped

    local function set_step(n: number)
        V.intro_step = n
        vise.storage.set("intro_step", n)
        log("intro: step " .. n)
    end

    local function busy(): boolean
        return M.stop() ~= nil or V.respond ~= nil or V.scene ~= nil
    end

    -- is task n finished?
    local function done(n: number, me: string): boolean
        if n == 1 then
            return M.on_duty()
        elseif n == 2 then
            return V.panel ~= nil and (V.panel.id == "locker" or V.panel.id == "store")
        elseif n == 3 then
            local veh = M.vehicle_of(me)
            return veh ~= nil and V.is_police_car(veh)
        elseif n == 4 then
            return busy()
        end
        return talked and not busy()
    end

    local function card(me: string): any
        local n = V.intro_step
        if n == 1 then
            local st, d = M.station(me)
            if st == nil or d <= C.STATION_RADIUS_M then
                return { head = "GO ON DUTY", text = "You are at a police station. Start your shift here.",
                    prompt = { key = "duty", label = "Go on duty" } }
            end
            return { head = "GO TO A POLICE STATION", dist = V.fmt_dist(d),
                text = "Look for the station on the map. A blue shield or a gold star hangs over the building." }
        elseif not M.on_duty() then
            return nil -- off duty in the middle of it: goes on with the next shift
        elseif n == 2 then
            return { head = "GEAR UP", text = "Use the locker room at the station. It has armour, weapons and your patrol car." }
        elseif n == 3 then
            return { head = "GET IN A PATROL CAR", text = "In the locker room, pick Patrol car shop. It shows you the way, the first car costs $300." }
        elseif n == 4 then
            return { head = "TAKE A CALL", text = "Dispatch calls you every minute or so. Or pull over the car in front of you.",
                prompt = { key = "stop", label = "Pull over" } }
        end
        return { head = "CLOSE THE CASE", text = "Walk up and talk. Check the ID first, then write a ticket, make an arrest or let them go." }
    end

    function V.update_intro(me: string, dt: number)
        if not intro_saved then
            intro_saved = true
            vise.storage.set("intro_step", V.intro_step)
        end
        if V.intro_want ~= nil then
            V.intro_want = nil
            talked = false
            set_step(if V.intro_step > 0 then 0 else 1)
            timer = 0
        end
        if V.intro_step == 0 then
            V.intro_card = nil
            return
        end
        timer -= dt
        if timer > 0 then
            return
        end
        timer = 0.25
        local s = M.stop()
        if (s ~= nil and s.stage == "stopped") or V.scene ~= nil then
            talked = true
        end
        -- somebody who already does a later task has no need for the earlier ones
        local last = 0
        for n = V.intro_step, 5 do
            if (n == 1 or M.on_duty()) and done(n, me) then
                last = n
            end
        end
        if last == 5 then
            set_step(0)
            V.intro_card = nil
            hint("FIRST SHIFT DONE", "You know the job now. All buttons are listed in the locker room under Controls.", 8)
            return
        elseif last > 0 then
            set_step(last + 1)
        end
        local c = card(me)
        if c ~= nil then
            local old = V.intro_card
            if old ~= nil and old.text == c.text then
                c.lines_out, c.lines_font = old.lines_out, old.lines_font -- wrapped once per text
            end
            c.n = V.intro_step
        end
        V.intro_card = c
    end

    -- part of V.kit_hud: at the place of the short notices, which go first
    function V.draw_intro()
        local c = V.intro_card
        if c == nil or V.show ~= nil or V.card ~= nil or V.toast_active() or not M.show_hud() then
            return
        end
        local Draw = V.UI.draw
        local W = 404
        local lines = V.wrap_lines(c, c.text, V.cap(13, "plain"), W - 36)
        local H = 18 + 12 + 16 + 18 + 14 + (#lines - 1) * 24 + 13 + (if c.prompt ~= nil then 16 + 26 else 0) + 18
        local x, y = 33, 812 - H
        Draw.round_rect(x, y, W, H, 8, C.UI_CARD)
        V.put("FIRST SHIFT", x + 18, y + 18, 12, "condensed", C.UI_DIM)
        V.put(string.format("%d / 5", c.n), x + W - 18, y + 18, 12, "condensed", C.UI_DIM, "right")
        local ly = y + 18 + 12 + 16
        V.put(c.head, x + 18, ly, 18, "condensed")
        if c.dist ~= nil then
            V.put(c.dist, x + W - 18, ly + 1, 16, "condensed", nil, "right")
        end
        ly += 18 + 14
        for i, ln in lines do
            V.put(ln, x + 18, ly + (i - 1) * 24, 13, "plain", C.UI_SOFT)
        end
        if c.prompt ~= nil then
            V.draw_prompt(c.prompt, x + 18, ly + (#lines - 1) * 24 + 13 + 16, 26)
        end
    end
end
