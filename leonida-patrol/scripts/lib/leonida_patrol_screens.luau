-- Leonida Patrol: full panels in the style of the patrol computer (design C, 2026-12-12): locker room, weapon store,
-- shift report. They take the UI kit's focus, so the game ignores the buttons while one is open (the character does
-- not walk or shoot). The panels only show and pick: a pick goes to the same code as the old list menus
-- (V.locker_pick / V.store_pick). Without the kit, or after an error here, the old list menus and the text notice
-- come back.
-- Part of leonida_patrol.luau; the main script calls the returned function once with the helpers it needs.

return function(M: any)
    local C: any, V: any = M.C, M.V
    local log = M.log
    local toasts = M.toasts

    C.REPORT_OPEN_S = 30 -- the shift report closes by itself after this long
    C.REPORT_DRIVE_S = 12 -- at the wheel it is only shown, the controls stay with the player

    V.panel = nil -- the open panel (has the controls)
    V.panel_off = false -- true after an error: old menus from now on
    local WHITE = { 255, 255, 255, 1 }

    local function ready(): boolean
        return V.UI ~= nil and V.ui_ready == true and not V.panel_off and not V.hud_failed
    end

    local function input(): any
        return V.UI.input
    end

    -- Wraps a panel's update and draw: an error closes it and switches the panels off (never leave the player locked).
    local function open(p: any): boolean
        local function guard(name: string, fn: any): any
            return function(self: any, a: any)
                if self.dead then
                    return false
                end
                local ok, res = pcall(fn, self, a)
                if not ok then
                    self.dead = true
                    V.panel_off = true
                    pcall(function()
                        V.UI.draw.set_alpha(1)
                        V.UI.draw.clip(nil)
                    end)
                    log("panel " .. p.id .. " failed (" .. name .. "), old menus from now on: " .. tostring(res))
                    return false
                end
                return res
            end
        end
        p.update, p.draw = guard("update", p.step), guard("draw", p.paint)
        p._closed = function(self: any)
            for _, t in toasts do
                if t.panel == self then
                    t.expires = 0 -- read in the panel already
                end
            end
            if V.panel == self then
                V.panel = nil
            end
        end
        p.t = 0.0
        p.born = M.clock_s()
        local old = V.panel
        local ok, err = pcall(V.UI.focus, p)
        if not ok then
            V.panel_off = true
            log("panel " .. p.id .. " did not open: " .. tostring(err))
            return false
        end
        V.panel = p
        if old ~= nil then
            pcall(V.UI.unfocus, old)
        end
        log("panel: " .. p.id .. " open")
        return true
    end

    -- ---------------------------------------------------------------------
    -- Locker room and weapon store: a full-height panel on the left
    -- ---------------------------------------------------------------------
    local function store_item(p: any): (any, boolean)
        local item = p.rows[p.sel]
        return item, p.id == "store" and p.rank < item.rank
    end

    local function list_step(p: any, dt: number): boolean
        p.t += dt
        if p.leave or not M.on_duty() then
            return false
        end
        local I = input()
        local n = #p.rows
        if I.pressed("up") then
            p.sel = if p.sel > 1 then p.sel - 1 else n
            p.said = nil
        elseif I.pressed("down") then
            p.sel = if p.sel < n then p.sel + 1 else 1
            p.said = nil
        elseif I.pressed("back") then
            if p.id == "store" then
                V.open_panel("locker", 0)
                return true -- the locker took this one's place
            end
            return false
        elseif I.pressed("accept") then
            local item, locked = store_item(p)
            if locked or (item.price ~= nil and V.pay < item.price) then
                p.shake = M.clock_s()
            end
            if p.id == "store" then
                V.store_pick = p.sel
                -- close, so the player sees the weapons arrive
                return locked or V.pay < item.price or V.store_busy ~= nil
            end
            V.locker_pick = p.sel
            -- the store opens on top of this panel; everything else that leads away closes it
            return item.id == "weapons" or item.id == "controls" or not item.closes
        end
        -- what the shop code answered (it uses the normal messages)
        local t = toasts[1]
        if t ~= nil and (t.born or 0) >= p.born and t ~= p.said_t
            and (t.title == "LOCKER ROOM" or t.title == "WEAPON STORE" or t.title == "GARAGE") then
            t.panel = p
            p.said_t, p.said = t, table.concat(t.lines, " ")
        end
        return true
    end

    local function list_paint(p: any, is_top: boolean)
        if not is_top then
            return
        end
        local Draw = V.UI.draw
        local W, H = 560, Draw.height()
        local a = math.clamp(p.t / 0.14, 0, 1)
        Draw.set_alpha(a)
        local x = (a - 1) * 24
        Draw.rect(x, 0, W, H, C.UI_PANEL)
        Draw.rect(x, 0, W, 8, C.UI_BLUE)
        local ix = x + 56
        V.put(p.title, ix + V.put_star(ix, 72, 34), 76, 26, "condensed")
        V.put(p.sub, ix, 130, 15, "plain", C.UI_SOFT, nil, 448)
        local ry = 184
        for i, item in p.rows do
            local on = i == p.sel
            local locked = p.id == "store" and p.rank < item.rank
            local y = ry + (i - 1) * 60
            local ink = if on then C.UI_INK elseif locked then C.UI_DIM else WHITE
            if on then
                Draw.round_rect(x + 36, y, 488, 54, 6, WHITE)
            else
                Draw.rect(x + 36, y, 488, 54, { 38, 42, 59, 1 })
            end
            local right: string? = nil
            local rcol = if on then C.UI_INK else C.UI_SOFT
            if locked then
                right = string.upper(C.RANKS[item.rank].name)
                rcol = if on then C.UI_INK else C.UI_DIM
            elseif item.price ~= nil then
                right = V.money(item.price)
                if V.pay < item.price then
                    rcol = if on then C.UI_RED else C.UI_HOT
                end
            end
            V.put(item.text, x + 56, y + 18, 18, "condensed", ink)
            if right ~= nil then
                V.put(right, x + 504, y + 18, 18, "condensed", rcol, "right")
            elseif item.closes then
                Draw.shape("chevron_right", x + 486, y + 17, 20, 20, ink)
            end
        end
        local y = ry + #p.rows * 60 + 22
        local item, locked = store_item(p)
        local text = p.said
        if text == nil then
            text = item.info
            if locked then
                text = item.info .. " You need the rank " .. C.RANKS[item.rank].name .. "."
            elseif V.store_busy ~= nil and p.id == "store" then
                text = "Your last kit is still being handed out."
            end
        end
        Draw.text(text, ix, y, { size = V.cap(15, "plain"), capline = true, wrap = 448, line_gap = 4,
            color = if p.said ~= nil then WHITE else C.UI_SOFT })
        Draw.rect(ix, 866, 448, 2, C.UI_LINE)
        V.put("DUTY PAY", ix, 892, 14, "condensed", C.UI_DIM)
        local short = p.shake ~= nil and M.clock_s() - p.shake < 0.8
        V.put(V.money(V.pay), ix, 920, 32, "condensed", if short then C.UI_HOT else WHITE)
        local pw = V.draw_prompt({ key = "ui_ok", label = if item.price ~= nil then "Buy" else "Select" }, ix, 992, 30)
        V.draw_prompt({ key = "ui_back", label = if p.id == "store" then "Back" else "Leave" }, ix + pw + 34, 992, 30)
        Draw.set_alpha(1)
    end

    -- which = "locker" or "store"; false when the old list menu has to do it
    function V.open_panel(which: string, rank: number): boolean
        if not ready() or (V.panel == nil and V.UI.busy()) then
            return false
        end
        local rows = if which == "store" then C.LOADOUTS else C.LOCKER
        local sel = 1
        if which == "locker" and V.panel ~= nil then -- back from the store or the controls
            local from = if V.panel.id == "controls" then "controls" else "weapons"
            for i, item in rows do
                if item.id == from then
                    sel = i
                end
            end
        end
        return open({
            id = which, rows = rows, sel = sel, rank = rank, step = list_step, paint = list_paint,
            title = if which == "store" then "WEAPON STORE" else "LOCKER ROOM",
            sub = if which == "store" then "Your rank: " .. C.RANKS[rank].name else "Gear up before you head out.",
        })
    end

    -- ---------------------------------------------------------------------
    -- Controls: every button of the mod, for the device in use
    -- ---------------------------------------------------------------------
    C.CONTROL_ROWS = {
        { "ON DUTY" },
        { "Go on / off duty", "duty" }, { "Accept a call", "accept" }, { "Pull over, talk", "stop" },
        { "End the call or stop", "finish" }, { "Hands up (aim first)", "command" },
        { "Prisoner transport", "transport" }, { "Call backup", "backup" },
        { "IN THE CAR" },
        { "Lights", "lights" }, { "Lights and siren", "siren" },
        { "DISPLAY" },
        { "Show or hide the HUD", "hud" },
    }

    function V.open_controls(): boolean
        if not ready() or (V.panel == nil and V.UI.busy()) then
            return false
        end
        local from = V.panel ~= nil and V.panel.id == "locker"
        return open({
            id = "controls",
            step = function(p: any, dt: number): boolean
                p.t += dt
                if input().pressed("back") then
                    if from and M.on_duty() then
                        V.open_panel("locker", 0)
                        return true -- the locker took this one's place
                    end
                    return false
                end
                return true
            end,
            paint = function(p: any, is_top: boolean)
                if not is_top then
                    return
                end
                local Draw = V.UI.draw
                local a = math.clamp(p.t / 0.14, 0, 1)
                Draw.set_alpha(a)
                local x = (a - 1) * 24
                Draw.rect(x, 0, 560, Draw.height(), C.UI_PANEL)
                Draw.rect(x, 0, 560, 8, C.UI_BLUE)
                local ix = x + 56
                V.put("CONTROLS", ix + V.put_star(ix, 72, 34), 76, 26, "condensed")
                local y = 136
                for _, row in C.CONTROL_ROWS do
                    if row[2] == nil then
                        y += 22
                        V.put(row[1], ix, y, 13, "condensed", C.UI_DIM)
                        y += 30
                    else
                        Draw.rect(x + 36, y, 488, 50, { 38, 42, 59, 1 })
                        V.put(row[1], ix, y + 18, 14, "plain")
                        local w = V.draw_prompt({ key = row[2], label = "" }, 0, 0, 28, true) - 28 * 0.4
                        V.draw_prompt({ key = row[2], label = "" }, x + 504 - w, y + 11, 28)
                        y += 55
                    end
                end
                V.draw_prompt({ key = "ui_back", label = "Back" }, ix, 992, 30)
                Draw.set_alpha(1)
            end,
        })
    end

    -- ---------------------------------------------------------------------
    -- Shift report: a card in the middle. On foot it waits for the button, at the wheel it only shows for a while.
    -- ---------------------------------------------------------------------
    V.report = nil :: any

    -- called when the shift ends; false when the text notice has to do it
    function V.want_report(sh: any): boolean
        if not ready() then
            return false
        end
        local xp = M.get_xp()
        local idx = 1
        for i, r in C.RANKS do
            if xp >= r.xp then
                idx = i
            end
        end
        local nxt = C.RANKS[idx + 1]
        local mins = math.floor((sh.secs or 0) / 60)
        local rows: { any } = {}
        table.insert(rows, { "Duty pay", (if sh.pay >= 0 then "+" else "") .. V.money(sh.pay), sh.pay < 0 })
        local rep0 = sh.rep0 or V.rep
        table.insert(rows, { "Reputation", if rep0 == V.rep then tostring(V.rep) else string.format("%d, was %d", V.rep, rep0), V.rep < rep0 })
        if sh.cases_ok + sh.cases_lost > 0 then
            table.insert(rows, { "Court cases", string.format("%d won, %d lost", sh.cases_ok, sh.cases_lost), sh.cases_lost > 0 })
        end
        if sh.mistakes > 0 then
            table.insert(rows, { "Mistakes", tostring(sh.mistakes), true })
        end
        V.report = {
            state = "new", t = 0.0, rows = rows,
            time = if mins >= 60 then string.format("%d H %d MIN", mins // 60, mins % 60) else string.format("%d MIN", mins),
            big = { { sh.arrests, "ARRESTS" }, { sh.citations, "CITATIONS" }, { sh.pursuits, "PURSUITS" } },
            rank = string.upper(C.RANKS[idx].name), next = if nxt ~= nil then string.upper(nxt.name) else nil,
            frac = if nxt ~= nil then math.clamp(xp / nxt.xp, 0, 1) else 1,
            gain = if nxt ~= nil then math.clamp(sh.xp / nxt.xp, 0, math.clamp(xp / nxt.xp, 0, 1)) else 0,
            line = (if nxt ~= nil then string.format("%d of %d XP", xp, nxt.xp) else string.format("%d XP, highest rank", xp))
                .. string.format(", %s%d this shift", if sh.xp >= 0 then "+" else "", sh.xp),
        }
        return true
    end

    local function paint_report(r: any, with_button: boolean)
        local Draw = V.UI.draw
        local a = math.clamp(r.t / 0.18, 0, 1)
        if r.life ~= nil then
            a = math.min(a, math.clamp((r.life - r.t) / 0.2, 0, 1))
        end
        Draw.set_alpha(a)
        local W = 860
        local H = 84 + 176 + 2 + 20 + #r.rows * 42 + 12 + 2 + 130 + (if with_button then 62 else 0)
        local x = (Draw.width() - W) / 2
        local y = if with_button then (Draw.height() - H) / 2 else 120
        if with_button then
            Draw.rect(0, 0, Draw.width(), Draw.height(), { 11, 13, 21, 0.6 })
        end
        V.card_box(x, y, W, H, 84, C.UI_BLUE, C.UI_PANEL)
        local ix, rx = x + 32, x + W - 32
        V.put("SHIFT REPORT", ix + V.put_star(ix, y + 24, 36), y + 29, 27, "condensed")
        V.put(r.time, rx, y + 32, 20, "condensed", nil, "right")
        local cy = y + 84 + 36
        for i, b in r.big do
            local cx = x + W / 3 * (i - 0.5)
            V.put(tostring(b[1]), cx, cy, 64, "condensed", if b[1] == 0 then C.UI_DIM else WHITE, "center")
            V.put(b[2], cx, cy + 64 + 22, 15, "condensed", C.UI_DIM, "center")
        end
        cy = y + 84 + 176
        Draw.rect(ix, cy, W - 64, 2, C.UI_LINE)
        cy += 2 + 20
        for _, row in r.rows do
            V.put(row[1], ix, cy + 6, 17, "plain", C.UI_SOFT)
            V.put(row[2], rx, cy + 4, 20, "condensed", if row[3] then C.UI_HOT else WHITE, "right")
            cy += 42
        end
        cy += 12
        Draw.rect(ix, cy, W - 64, 2, C.UI_LINE)
        cy += 2 + 24
        V.put(r.rank, ix, cy, 20, "condensed")
        if r.next ~= nil then
            V.put(r.next, rx, cy, 20, "condensed", C.UI_DIM, "right")
        end
        cy += 20 + 18
        local bw = W - 64
        Draw.round_rect(ix, cy, bw, 14, 7, C.UI_LINE)
        local fw = math.max(14, bw * r.frac * math.clamp((r.t - 0.2) / 0.5, 0, 1))
        Draw.round_rect(ix, cy, fw, 14, 7, WHITE)
        if r.gain > 0.01 and fw > 20 then
            local gw = math.min(fw, bw * r.gain)
            Draw.rect(ix + fw - gw, cy, math.max(0, gw - 7), 14, { 127, 164, 255, 1 })
        end
        V.put(r.line, ix, cy + 14 + 18, 15, "plain", C.UI_SOFT)
        if with_button then
            V.draw_prompt({ key = "ui_ok", label = "Close" }, ix, y + H - 54, 30)
        end
        Draw.set_alpha(1)
    end

    -- shown at the wheel (part of V.kit_hud)
    function V.draw_report_card()
        local r = V.report
        if r ~= nil and r.state == "show" then
            paint_report(r, false)
        end
    end

    -- every tick, after V.ui_busy is known
    function V.update_screens(me: string, dt: number)
        if V.panel ~= nil and (V.UI == nil or not V.UI.busy()) then
            V.panel = nil -- closed by somebody else, or the kit stopped
        end
        if V.controls_want then
            V.controls_want = nil
            if not V.open_controls() then
                log("controls: the panel is not available")
            end
        end
        local r = V.report
        if r == nil then
            return
        end
        if not ready() then
            V.report = nil
            return
        end
        if r.state == "new" then
            if V.panel ~= nil or V.UI.busy() then
                return -- the locker closes first
            end
            if M.vehicle_of(me) ~= nil then
                r.state, r.life = "show", C.REPORT_DRIVE_S
            else
                r.state = "open"
                local opened = open({
                    id = "report",
                    step = function(_p: any, d: number): boolean
                        r.t += d
                        local I = input()
                        if r.t > C.REPORT_OPEN_S or (r.t > 0.3 and (I.pressed("accept") or I.pressed("back"))) then
                            V.report = nil
                            return false
                        end
                        return true
                    end,
                    paint = function(_p: any, _top: boolean)
                        paint_report(r, true)
                    end,
                })
                if not opened then
                    V.report = nil
                end
            end
        elseif r.state == "show" then
            r.t += dt
            if r.t >= r.life then
                V.report = nil
            end
        elseif V.panel == nil then
            V.report = nil
        end
    end
end
