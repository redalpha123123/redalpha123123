-- Leonida Patrol: patrol HUD, messages and screen markers (drawn by the UI kit).
-- Part of leonida_patrol.luau (moved out to stay under the script size
-- limit). The main script calls the returned function once, at the place
-- the code used to stand, with the helpers it needs.

type Toast = any
type Station = any

return function(M: any)
    local C: any, V: any = M.C, M.V
    local log = M.log
    local toasts = M.toasts

    -- ---------------------------------------------------------------------------
    -- Patrol HUD: the patrol computer top right, messages bottom
    -- centre: the newest message. Drawn by the UI kit on the tick (V.kit_hud),
    -- in the game's font. Our own overlay fonts (vise.ui.load_font) are NOT used:
    -- in game they drew as blue/white blocks (2026-12-11).
    -- ---------------------------------------------------------------------------
    C.HUD_BLUE = { 84, 136, 255, 1 }
    C.HUD_RED = { 255, 110, 110, 1 }
    C.HUD_GREY = { 200, 206, 218, 1 }
    V.hud_failed = false
    V.kit_hud_on = false

    C.HUD_SOFT = { 230, 234, 242, 1 } -- second-level text: near white, readable over bright sky
    C.HUD_CHIP_BLUE = { 47, 95, 208, 1 }
    C.HUD_CHIP_RED = { 198, 40, 40, 1 }
    C.PAD_ICON = {
        LB = "btn_lb", RB = "btn_rb", L3 = "btn_l3", X = "btn_x", A = "btn_a", B = "btn_b",
        ["D-pad Left"] = "btn_dpad_left", ["D-pad Right"] = "btn_dpad_right",
        ["D-pad Up"] = "btn_dpad_up", ["D-pad Down"] = "btn_dpad_down",
    }

    -- A filled label ("ON DUTY", "PURSUIT", "DISPATCH"): the state is in the word,
    -- not only in the colour. Returns its width; dry = only measure.
    function V.draw_chip(text: string, x: number, y: number, cap: number, bg: any, dot: boolean, dry: boolean?): number
        local UI = V.UI
        local Draw = UI.draw
        local size = Draw.cap_size(cap, "condensed")
        local padx = cap * 0.75
        local dw = if dot then cap else 0
        local w = padx * 2 + dw + Draw.measure(text, size, "condensed", 1.4)
        if not dry then
            local h = cap * 2
            Draw.round_rect(x, y, w, h, cap * 0.25, bg)
            if dot then
                local d = cap * 0.55
                Draw.shape("circle", x + padx, y + (h - d) / 2, d, d, { 255, 255, 255, 1 })
            end
            UI.text(text, x + padx + dw, y + cap * 0.5, { size = size, face = "condensed", capline = true, tracking = 1.4 })
        end
        return w
    end

    -- A control hint: the game's own controller buttons (or the key on a white
    -- cap), then what it does. hb = button height. Returns its width; dry = only measure.
    function V.draw_prompt(p: any, x: number, y: number, hb: number, dry: boolean?): number
        local UI = V.UI
        local Draw = UI.draw
        local c = C.CONTROLS[p.key]
        if c == nil then
            return 0
        end
        local cap = hb * 0.5
        local ty = y + (hb - cap) / 2
        local cx = x
        local icons: { string }? = nil
        if V.pad then
            local list: { string } = {}
            for part in string.gmatch(c[2], "[^+]+") do
                local name = C.PAD_ICON[(string.gsub(part, "^%s*(.-)%s*$", "%1"))]
                if name == nil or not Draw.has_icon(name) then
                    list = {}
                    break
                end
                table.insert(list, name)
            end
            if #list > 0 then
                icons = list
            end
        end
        if icons ~= nil then
            local psize = Draw.cap_size(cap, "bold")
            for i, name in icons do
                if i > 1 then
                    if not dry then
                        UI.text("+", cx + cap * 0.3, ty, { size = psize, face = "bold", capline = true })
                    end
                    cx += cap * 0.6 + Draw.measure("+", psize, "bold")
                end
                local w, h = Draw.button_size(name, hb)
                if not dry then
                    Draw.icon(name, cx, y + (hb - h) / 2, w, h)
                end
                cx += w
            end
        else
            local key = if V.pad then c[2] else c[1]
            local ks = Draw.cap_size(cap * 0.9, "bold")
            local kw = Draw.measure(key, ks, "bold") + cap * 1.4
            if not dry then
                Draw.round_rect(cx, y, kw, hb, hb * 0.2, { 245, 245, 245, 1 })
                UI.text(key, cx + kw / 2, y + (hb - cap * 0.9) / 2, { size = ks, face = "bold", capline = true,
                    align = "center", color = { 20, 22, 28, 1 } })
            end
            cx += kw
        end
        cx += cap * 0.8
        local ls = Draw.cap_size(cap, "bold")
        if not dry then
            UI.text(p.label, cx, ty, { size = ls, face = "bold", capline = true })
        end
        return cx + Draw.measure(p.label, ls, "bold") - x
    end

    -- A dark band behind HUD text, so it reads over a bright sky. "right": solid
    -- from x, fading out to the right; "mid": fading out to both sides. Top and
    -- bottom fade out in steps (the kit has no 2-D soft edge that keeps its shape:
    -- the round "soft" shape left a dark blot beside the text, 2026-12-11).
    function V.draw_shade(mode: string, x: number, w: number, top: number, bottom: number, a: number)
        local Draw = V.UI.draw
        local function band(y: number, h: number, al: number)
            local c = { 6, 8, 12, al }
            if mode == "right" then
                local solid = w * 0.4
                Draw.rect(x, y, solid, h, c)
                Draw.shape("fade_right", x + solid, y, w - solid, h, c)
            else
                Draw.shape("fade_mid", x, y, w, h, c)
            end
        end
        local steps = 3 -- every band is up to 2 pieces of the ~360 a frame
        local sh = 66 / steps
        band(top, bottom - top, a)
        for i = 1, steps do
            local al = a * (1 - i / (steps + 1))
            band(top - i * sh, sh, al)
            band(bottom + (i - 1) * sh, sh, al)
        end
    end

    -- a message is up (the toast uses up to ~60 of the ~360 sprites a frame the game allows)
    function V.toast_active(): boolean
        if V.show ~= nil then
            return false
        end
        for _, c in toasts do
            if c.expires > M.clock_s() then
                return true
            end
        end
        return false
    end

    -- ---------------------------------------------------------------------------
    -- The patrol computer (design C, user pick 2026-12-12): one card top right with the duty header, the call, the
    -- buttons, and the radar while driving. Same shape as the game's own cards: flat, dark, no blur.
    -- ---------------------------------------------------------------------------
    C.UI_PANEL = { 27, 30, 43, 1 }
    C.UI_CARD = { 31, 33, 45, 1 }
    C.UI_STRIP = { 42, 46, 64, 1 }
    C.UI_LINE = { 51, 56, 76, 1 }
    C.UI_BLUE = { 47, 95, 208, 1 }
    C.UI_RED = { 179, 38, 30, 1 }
    C.UI_HOT = { 255, 138, 128, 1 } -- red text on the dark card
    C.UI_SOFT = { 213, 218, 230, 1 }
    C.UI_DIM = { 174, 182, 200, 1 }
    C.UI_INK = { 20, 22, 31, 1 }
    C.UNIT_W = 404
    C.UNIT_PIECES = 350 -- the game draws ~360 pieces a frame, the rest is dropped
    C.UNIT_STATUS_S = 6 -- the next step is shown this long after it changed, then the place / the tag
    C.UNIT_XP_S = 6 -- XP, pay and reputation show this long after a change

    -- text size for a capital height; asking the kit costs ~100 steps, the answer only changes with font or screen
    local caps: { [string]: number } = {}
    local caps_for = ""
    function V.cap(n: number, face: string): number
        local Draw = V.UI.draw
        local now = Draw.font_source() .. tostring(Draw.state.screen_h)
        if now ~= caps_for then
            caps, caps_for = {}, now
        end
        local key = face .. n
        local s = caps[key]
        if s == nil then
            s = Draw.cap_size(n, face)
            caps[key] = s
        end
        return s
    end

    -- one line of text: face "condensed" (labels, headlines), "plain" or "bold"; y = top of the capitals
    function V.put(text: string, x: number, y: number, n: number, face: string, color: any?, align: string?, max_w: number?)
        V.UI.draw.text(text, x, y, { size = V.cap(n, face), face = face, capline = true, align = align, max_width = max_w,
            color = color or { 255, 255, 255, 1 }, tracking = if face == "condensed" then 0.5 else nil })
    end

    function V.money(n: number): string
        local s = string.format("%d", math.abs(math.floor(n + 0.5)))
        local out = ""
        while #s > 3 do
            out = "," .. string.sub(s, -3) .. out
            s = string.sub(s, 1, -4)
        end
        return (if n < 0 then "-$" else "$") .. s .. out
    end

    -- a card with round corners and a coloured head (clipped, so the two colours never mix at the corners)
    function V.card_box(x: number, y: number, w: number, h: number, top_h: number, top: any, body: any)
        local Draw = V.UI.draw
        local r = 8
        Draw.clip({ x, y, w, top_h })
        Draw.round_rect(x, y, w, top_h + r * 2, r, top)
        Draw.clip({ x, y + top_h, w, h - top_h })
        Draw.round_rect(x, y + top_h - r * 2, w, h - top_h + r * 2, r, body)
        Draw.clip(nil)
    end

    -- the police star in front of a title; returns the room it takes (0 while the game has not loaded the picture)
    function V.put_star(x: number, y: number, size: number): number
        local Draw = V.UI.draw
        return if Draw.icon("star", x, y, size, size, { 255, 255, 255, 1 }) then size + 10 else 0
    end

    local unit = { status = "", status_t = -math.huge, sum = "", sum_t = -math.huge }

    function V.draw_unit()
        local h = V.hud
        V.unit_bottom = nil
        if h == nil or V.show ~= nil then
            return
        end
        local Draw = V.UI.draw
        local now = M.clock_s()
        local R = V.radar
        local radar = R ~= nil and R.show == true and V.card == nil -- the ID card needs the room and the pieces
        local show = M.show_hud()
        if not show and not radar then
            return
        end
        -- the ID card and a message need sprites (the game draws ~360 a frame): only the call itself while one is up
        local compact = V.card ~= nil or V.toast_active()
        if h.status ~= unit.status then
            unit.status, unit.status_t = h.status, now
        end
        local sum = h.xp .. "/" .. tostring(h.pay) .. "/" .. tostring(h.rep)
        if sum ~= unit.sum then
            unit.sum, unit.sum_t = sum, now
        end
        -- Card and message together come close to the limit: the second line or the button then stays out for these
        -- seconds. The rows keep their place, so nothing jumps. ~28 / ~22 pieces each, 50 for head and headline.
        local left = C.UNIT_PIECES - Draw.count() - 50
        local with_line = left >= 30
        local with_prompt = left >= (if with_line then 52 else 22)
        local W = C.UNIT_W
        local x, y0 = Draw.width() - W - 52, 40
        local ix, rx = x + 18, x + W - 18
        local info: string? = nil
        if show and not compact then
            local parts = {}
            if h.partner ~= nil then
                table.insert(parts, "PARTNER " .. h.partner)
            end
            if h.prisoners > 0 then
                table.insert(parts, h.prisoners .. " IN CUSTODY")
            end
            if #parts > 0 then
                info = table.concat(parts, "  ·  ")
            end
        end
        local prompt2 = if compact then nil else h.prompt2
        local xp_row = show and not compact and now - unit.sum_t < C.UNIT_XP_S

        -- height first, the card is drawn behind its text
        local H = 44
        if show then
            H += 20 + 25 + 15 + 14 + 18
            if h.prompt ~= nil then
                H += 26 + 14
            end
            if prompt2 ~= nil then
                H += 26 + 14
            end
            if info ~= nil then
                H += 12 + 16
            end
        end
        if radar then
            H += (if show then 2 else 0) + 18 + 33 + 13 + 11 + 16 + 38
        end
        if xp_row then
            H += 40
        end
        V.unit_bottom = y0 + H
        V.card_box(x, y0, W, H, 44, if h.alert_text ~= nil then C.UI_RED else C.UI_BLUE, C.UI_PANEL)

        -- head: rank and area, or the alert
        local sx = ix - 4
        sx += V.put_star(sx, y0 + 10, 24)
        local area = h.area or "LEONIDA"
        V.put(h.alert_text or string.upper(h.rank), if sx < ix then ix else sx, y0 + 14, 16, "condensed", nil, nil, 220)
        V.put(area, rx, y0 + 14, 16, "condensed", nil, "right", 160)
        local y = y0 + 44

        if show then
            y += 20
            -- the distance stands beside the headline; a long headline gets the whole line, the distance goes below it
            local room, line_room = W - 36, W - 36
            local head = h.head or "ON PATROL"
            local dw = if h.dist ~= nil then Draw.measure(h.dist, V.cap(20, "condensed"), "condensed", 0.5) + 16 else 0
            local hw = Draw.measure(head, V.cap(25, "condensed"), "condensed", 0.5)
            local n = if hw <= room - dw then 25 elseif hw * 0.84 <= room - dw then 21 else 20
            V.put(head, ix, y + (25 - n), n, "condensed", nil, nil, if n == 20 then room else room - dw + 4)
            if h.dist ~= nil then
                if n == 20 then
                    V.put(h.dist, rx, y + 25 + 14, 15, "condensed", nil, "right")
                    line_room -= dw
                else
                    V.put(h.dist, rx, y + 5, 20, "condensed", nil, "right")
                end
            end
            y += 25 + 15
            local line = if h.sub == nil or now - unit.status_t < C.UNIT_STATUS_S then h.status else h.sub
            if with_line then
                V.put(line, ix, y, 14, "plain", C.UI_SOFT, nil, line_room)
            end
            y += 14 + 18
            if h.prompt ~= nil then
                if with_prompt then
                    V.draw_prompt(h.prompt, ix, y, 26)
                end
                y += 26 + 14
            end
            if prompt2 ~= nil then
                V.draw_prompt(prompt2, ix, y, 26)
                y += 26 + 14
            end
            if info ~= nil then
                V.put(info, ix, y, 12, "condensed", C.UI_DIM, nil, W - 36)
                y += 12 + 16
            end
        end

        if radar then
            if show then
                Draw.rect(x, y, W, 2, C.UI_LINE)
                y += 2
            end
            y += 18
            local tg = R.tgt
            local third = W / 3
            local function cell(i: number, value: number?, label: string, col: any)
                local cx = x + third * (i - 0.5)
                V.put(if value ~= nil then string.format("%d", math.floor(value + 0.5)) else "--", cx, y, 33, "condensed",
                    if value ~= nil then col else C.UI_DIM, "center")
                V.put(label, cx, y + 33 + 13, 11, "condensed", C.UI_DIM, "center")
            end
            cell(1, if tg ~= nil then tg.kmh else nil, "AHEAD", { 255, 255, 255, 1 })
            cell(2, if R.fast > 0 then R.fast else nil, "FASTEST", if R.fast > C.RADAR_FAST_KMH then C.UI_HOT else { 255, 255, 255, 1 })
            cell(3, R.own, "YOU", C.UI_DIM)
            y += 33 + 13 + 11 + 16
            local foot_r = if xp_row then 0 else 8
            Draw.rect(x, y, W, 38 - foot_r, C.UI_STRIP)
            if foot_r > 0 then
                Draw.round_rect(x, y + 14, W, 24, 8, C.UI_STRIP)
            end
            V.put(if tg ~= nil then "TAG " .. tg.plate else "NO CAR AHEAD", ix, y + 12, 14, "condensed", if tg ~= nil then nil else C.UI_DIM)
            V.put(if tg ~= nil then V.fmt_dist(tg.d) .. "  ·  MPH" else "MPH", rx, y + 12, 14, "condensed", C.UI_SOFT, "right")
            y += 38
        end

        if xp_row then
            local frac = if h.next_xp ~= nil and h.next_xp > 0 then math.clamp(h.xp / h.next_xp, 0, 1) else 1
            Draw.rect(x, y, W, 3, C.UI_LINE)
            Draw.rect(x, y, W * frac, 3, { 255, 255, 255, 1 })
            V.put(if h.next_xp ~= nil then string.format("%d / %d XP", h.xp, h.next_xp) else string.format("%d XP", h.xp),
                ix, y + 14, 14, "condensed")
            V.put(V.money(h.pay or 0) .. "  ·  REP " .. tostring(h.rep or 50), rx, y + 14, 14, "condensed", C.UI_SOFT, "right")
        end
    end

    -- A message's text in lines. Wrapped once per message, word by word: measuring the growing line again for every
    -- word on every frame cost ~7300 of the 20000 steps a handler may use and stopped the whole mod (2026-12-12).
    function V.wrap_lines(t: any, text: string, size: number, room: number): { string }
        local Draw = V.UI.draw
        local font = Draw.font_source()
        if t.lines_out == nil or t.lines_font ~= font then
            local out: { string } = {}
            local line, width = "", 0
            local space = Draw.measure(" ", size, "plain")
            for word in string.gmatch(text, "%S+") do
                local w = Draw.measure(word, size, "plain")
                if line == "" then
                    line, width = word, w
                elseif width + space + w > room then
                    table.insert(out, line)
                    line, width = word, w
                else
                    line, width = line .. " " .. word, width + space + w
                end
            end
            if line ~= "" then
                table.insert(out, line)
            end
            t.lines_out, t.lines_font = out, font
        end
        return t.lines_out
    end
    local function toast_lines(t: any, size: number, room: number): { string }
        return V.wrap_lines(t, table.concat(t.lines, " "), size, room)
    end

    -- Two kinds of messages: short notices sit small above the map, everything with weight (dispatch, pursuit, a
    -- question with a button, longer texts) is a card at the bottom centre.
    local function is_note(t: any): boolean
        if t.note == nil then
            t.note = t.prompt == nil and t.expires - (t.born or 0) <= 5.1 and string.find(t.title, ":") == nil
                and t.title ~= "DISPATCH" and t.title ~= "PURSUIT" and string.find(t.title, "WARRANT") == nil
        end
        return t.note
    end

    local function toast_alpha(t: any): number
        return math.min(math.clamp((M.clock_s() - (t.born or 0)) / 0.18, 0, 1), math.clamp((t.expires - M.clock_s()) / 0.15, 0, 1))
    end

    local function draw_note(t: any)
        local Draw = V.UI.draw
        local W = 404
        local lines = toast_lines(t, V.cap(13, "plain"), W - 36)
        local H = 16 + 13 + (if #lines > 0 then 12 + (#lines - 1) * 24 + 13 else 0) + 17
        local x, y = 33, 812 - H -- ends above the game's turn hint and the map
        Draw.set_alpha(toast_alpha(t))
        Draw.round_rect(x, y, W, H, 8, C.UI_CARD)
        V.put(t.title, x + 18, y + 18, 13, "condensed", nil, nil, W - 36)
        for i, ln in lines do
            V.put(ln, x + 18, y + 18 + 13 + 12 + (i - 1) * 24, 13, "plain", C.UI_SOFT)
        end
        Draw.set_alpha(1)
    end

    local function draw_message(t: any)
        local Draw = V.UI.draw
        local kicker, head = string.match(t.title, "^(%u[%u ]*):%s*(.+)$")
        if kicker == nil or head == nil then
            kicker, head = "LEONIDA PATROL", t.title
            if t.title == "DISPATCH" or t.title == "RADIO" then
                kicker, head = t.title, nil
            end
        end
        local red = kicker == "DISPATCH" or kicker == "PURSUIT"
            or (head ~= nil and (string.find(head, "PURSUIT") ~= nil or string.find(head, "WARRANT") ~= nil))
        local W = 700
        local lines = toast_lines(t, V.cap(14, "plain"), W - 40)
        local H = 34 + 20 + (if head ~= nil then 22 else 0) + (if #lines > 0 then (if head ~= nil then 16 else 0)
            + (#lines - 1) * 27 + 14 else 0) + 20
        local pw = if t.prompt ~= nil then V.draw_prompt(t.prompt, 0, 0, 28, true) else 0
        local a = toast_alpha(t)
        local x = (Draw.width() - W) / 2
        local y = Draw.height() - 62 - H + (1 - a) * 8
        Draw.set_alpha(a)
        V.card_box(x, y, W, H, 34, if red then C.UI_RED else C.UI_BLUE, C.UI_CARD)
        V.put(kicker, x + 20, y + 10, 14, "condensed")
        if t.prompt ~= nil then
            V.draw_prompt(t.prompt, x + W - 20 - pw, y + 34 + 16, 28)
        end
        local ly = y + 34 + 20
        if head ~= nil then
            V.put(string.upper(head), x + 20, ly, 22, "condensed", nil, nil, W - 40 - (if pw > 0 then pw + 20 else 0))
            ly += 22 + 16
        end
        for i, ln in lines do
            V.put(ln, x + 20, ly + (i - 1) * 27, 14, "plain", C.UI_SOFT)
        end
        Draw.set_alpha(1)
    end

    function V.draw_toast()
        if V.show ~= nil then
            return -- the showroom owns the lower screen
        end
        local note, msg = nil, nil
        for _, c in toasts do -- newest first
            if c.expires > M.clock_s() then
                if is_note(c) then
                    note = note or c
                else
                    msg = msg or c
                end
            end
        end
        if msg ~= nil then
            draw_message(msg)
        end
        -- both at once only when the long one leaves room, else the newer one waits
        if note ~= nil and V.UI.draw.count() < 130 then
            draw_note(note)
        end
    end

    -- Station and suspect labels in the game's font (the station picture itself
    -- stays on the overlay). The suspect gets a shape (down triangle), not only red.
    function V.draw_marker_label(text: string, x: number, y: number)
        local UI = V.UI
        local Draw = UI.draw
        local size = Draw.cap_size(12, "condensed")
        local w = Draw.measure(text, size, "condensed", 1.2) + 18
        Draw.round_rect(x - w / 2, y, w, 26, 4, { 8, 10, 14, 0.82 })
        UI.text(text, x, y + 7, { size = size, face = "condensed", capline = true, tracking = 1.2, align = "center" })
    end

    function V.draw_markers()
        local Draw = V.UI.draw
        local W, H = Draw.width(), Draw.height()
        for _, icon in M.icon_draws() do
            if icon.fx ~= nil and icon.fy ~= nil and icon.klabel ~= nil then
                V.draw_marker_label(icon.klabel, icon.fx * W, icon.fy * H + 4)
            end
        end
        local sd = V.suspect_draw
        if sd ~= nil and sd.fx ~= nil then
            local x, y = sd.fx * W, sd.fy * H
            Draw.shape("tri_down", x - 17, y - 36, 34, 32, { 255, 255, 255, 1 })
            -- red for the suspect, yellow for a call location to drive to
            Draw.shape("tri_down", x - 12, y - 33, 24, 23, if sd.call then { 240, 190, 40, 1 } else { 227, 52, 47, 1 })
            V.draw_marker_label(sd.klabel, x, y + 2)
        end
    end

    -- runs inside V.UI.tick (registered once); nothing on loading screens / fades
    V.hud_counts = {} :: { [string]: number }
    V.hud_count_frames = 0
    function V.kit_hud(_dt: number)
        if V.UI == nil or V.hud_failed or V.UI.busy() or V.screen_shown == false then
            return -- loading screen or stop page
        end
        local ok, err = pcall(function()
            -- the message comes first: the game draws at most ~360 sprites a frame (ui_kit max_per_frame), the rest of
            -- the frame is dropped, and a cut-off "DISPATC" chip with no text was what the player saw
            local Draw = V.UI.draw
            local counts = V.hud_counts
            -- max_before: a part that would only be drawn half (the game drops what is over ~360 sprites a frame,
            -- 2026-12-12: a grey shade with no text on it) is skipped whole when this many sprites are already used
            local function part(name: string, fn: any?, max_before: number?)
                if fn == nil then
                    return
                end
                local before = Draw.count()
                if max_before ~= nil and before > max_before then
                    return
                end
                fn()
                counts[name] = (counts[name] or 0) + (Draw.count() - before)
            end
            part("toast", V.draw_toast)
            part("markers", V.draw_markers)
            part("doc", V.draw_doc)
            part("report", V.draw_report_card, 160)
            part("unit", V.draw_unit, if V.card ~= nil then 300 else 200)
            part("intro", V.draw_intro, 220)
            part("showroom", V.draw_showroom_kit)
            V.hud_count_frames += 1
            if V.hud_count_frames >= 1200 then -- about every 30 s: where do the ~500 sprites a frame come from?
                local parts = {}
                for name, n in counts do
                    table.insert(parts, string.format("%s=%d", name, math.floor(n / V.hud_count_frames + 0.5)))
                end
                table.sort(parts)
                log("hud sprites per frame (avg): " .. table.concat(parts, " ") .. " (limit 360)")
                V.hud_counts, V.hud_count_frames = {}, 0
            end
        end)
        if not ok then
            V.UI.draw.set_alpha(1)
            V.hud_failed = true
            log("game-look HUD failed, old boxes from now on: " .. tostring(err))
        end
    end
end
