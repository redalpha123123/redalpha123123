-- Leonida Patrol: checks at a traffic stop (plate, ID, questions, breath test, frisk) and the document cards.
-- Part of leonida_patrol.luau (moved out to stay under the script size
-- limit). The main script calls the returned function once, at the place
-- the code used to stand, with the helpers it needs.

type Record = any

return function(M: any)
    local C: any, V: any = M.C, M.V
    local rand_int = M.rand_int
    local pick = M.pick
    local hint = M.hint

    -- ---------------------------------------------------------------------------
    -- Checks at a stop: plate, ID, questions, breath test, frisk
    -- ---------------------------------------------------------------------------

    function V.plate_text(r: Record): string
        local t = string.format("Tag %s registered to %s. Registration: %s. Insurance: %s.", r.plate, r.owner,
            if r.registration == "Valid" then "valid" else "EXPIRED",
            if r.insurance == "Valid" then "valid" else "NONE ON FILE")
        if r.stolen then
            t ..= " VEHICLE REPORTED STOLEN."
        end
        return t
    end

    function V.run_plate(r: Record)
        r.plate_run = true
        hint("PLATE CHECK", V.plate_text(r), 9)
        V.show_registration(r)
    end

    -- ---------------------------------------------------------------------------
    -- Document cards (top right): the driver's license after "Ask for license and
    -- ID", the registration after a plate check. Built on the tick as plain text,
    -- drawn by the HUD; cleared when the stop ends.
    -- ---------------------------------------------------------------------------
    V.card = nil
    V.doc_extra = {} -- record -> { dob, dl, exp, reg_exp } (made once per driver)
    C.GAME_YEAR = 2026

    function V.doc_data(r: Record): { [string]: string }
        local d = V.doc_extra[r]
        if d ~= nil then
            return d
        end
        local m, day = rand_int(1, 12), rand_int(1, 28)
        local born = C.GAME_YEAR - r.age
        local last = string.match(r.name, "(%S+)$") or "X"
        local exp_year = if r.license == "Expired" then C.GAME_YEAR - rand_int(1, 2) else C.GAME_YEAR + rand_int(1, 6)
        local reg_year = if r.registration == "Expired" then C.GAME_YEAR - 1 else C.GAME_YEAR + 1
        d = {
            dob = string.format("%02d/%02d/%d", m, day, born),
            dl = string.format("%s%03d-%03d-%02d-%03d-%d", string.upper(string.sub(last, 1, 1)), rand_int(100, 999),
                rand_int(100, 999), born % 100, rand_int(0, 999), rand_int(0, 9)),
            exp = string.format("%02d/%02d/%d", m, day, exp_year),
            reg_exp = string.format("%02d/%02d/%d", rand_int(1, 12), rand_int(1, 28), reg_year),
        }
        V.doc_extra[r] = d
        return d
    end

    function V.show_license(r: Record)
        local d = V.doc_data(r)
        local first, last = string.match(r.name, "^(%S+)%s+(.+)$")
        local none = r.license == "None"
        local stamp, bad = "VALID", false
        if none then
            stamp, bad = "NO LICENSE", true
        elseif r.license ~= "Valid" then
            stamp, bad = string.upper(r.license), true
        end
        V.card = {
            rec = r,
            photo = true,
            band = if none then "IDENTIFICATION CARD" else "DRIVER LICENSE",
            name = string.upper((last or r.name) .. ", " .. (first or "")),
            lines = {
                r.address,
                "DOB " .. d.dob .. "   Age " .. tostring(r.age),
                (if none then "ID " else "DL ") .. d.dl,
                "EXP " .. d.exp,
            },
            stamp = stamp,
            stamp_bad = bad,
            foot_l = "Leonida DMV",
            foot_l_bad = false,
            foot_r = "Priors: " .. tostring(#r.priors),
        }
    end

    function V.show_registration(r: Record)
        local d = V.doc_data(r)
        local stamp, bad = "VALID", false
        if r.stolen then
            stamp, bad = "STOLEN", true
        elseif r.registration ~= "Valid" then
            stamp, bad = "EXPIRED", true
        elseif r.insurance ~= "Valid" then
            stamp, bad = "NO INSURANCE", true
        end
        V.card = {
            rec = r,
            photo = false,
            band = "VEHICLE REGISTRATION",
            name = "TAG " .. r.plate,
            lines = {
                "Owner: " .. r.owner,
                "Registration: " .. (if r.registration == "Valid" then "valid until " else "EXPIRED ") .. d.reg_exp,
                "Insurance: " .. (if r.insurance == "Valid" then "valid" else "NONE ON FILE"),
            },
            stamp = stamp,
            stamp_bad = bad,
            foot_l = if r.stolen then "REPORTED STOLEN" else "Leonida DMV",
            foot_l_bad = r.stolen,
            foot_r = "",
        }
    end

    -- draws V.card top right with the UI kit (game font; called from V.kit_hud)
    function V.draw_doc()
        local c = V.card
        if c == nil then
            return
        end
        local UI = V.UI
        local Draw = UI.draw
        local ink = { 28, 40, 60, 1 }
        local W = 480
        local band_h, foot_h = 40, 38
        local body_h = if c.photo then 174 else 56 + #c.lines * 28
        local H = band_h + body_h + foot_h
        local x, y = Draw.width() - W - 52, (V.unit_bottom or 28) + 12 -- under the patrol computer
        Draw.rect(x, y, W, H, { 245, 240, 226, 0.97 })
        Draw.rect(x, y, W, band_h, { 31, 79, 140, 1 })
        Draw.rect(x, y + H - foot_h, W, foot_h, { 227, 220, 202, 0.97 })
        local cond = function(cap: number): number
            return Draw.cap_size(cap, "condensed")
        end
        UI.text("LEONIDA", x + 18, y + 13, { size = cond(15), face = "condensed", capline = true, tracking = 1.5 })
        UI.text(c.band, x + W - 18, y + 13, { size = cond(15), face = "condensed", capline = true, tracking = 1.5, align = "right" })
        local tx = x + 20
        local ty = y + band_h + 16
        if c.photo then
            local px, py = x + 18, ty
            Draw.rect(px, py, 100, 124, { 201, 194, 178, 1 })
            Draw.shape("circle", px + 30, py + 18, 40, 44, { 143, 135, 120, 1 })
            Draw.round_rect(px + 14, py + 68, 72, 56, 22, { 143, 135, 120, 1 })
            tx = x + 134
        end
        local ncap = if Draw.measure(c.name, cond(22), "condensed") > x + W - tx - 16 then 17 else 22
        UI.text(c.name, tx, ty + (22 - ncap), { size = cond(ncap), face = "condensed", capline = true, color = ink, max_width = x + W - tx - 16 })
        local ly = ty + 36
        local small = Draw.cap_size(14, "plain")
        for _, line in c.lines do
            UI.text(line, tx, ly, { size = small, capline = true, color = ink, max_width = x + W - tx - 16 })
            ly += 25
        end
        local scap = cond(14)
        -- stamp and footer say good / bad with a sign too (tick, "!"), not only green / red
        local mark = 18
        local sw = Draw.measure(c.stamp, scap, "condensed", 1.2) + 24 + mark + 6
        local sx, sy = x + W - sw - 16, y + band_h + body_h - 38
        Draw.round_rect(sx, sy, sw, 28, 4, if c.stamp_bad then { 166, 45, 45, 1 } else { 47, 107, 43, 1 })
        if c.stamp_bad then
            UI.text("!", sx + 12 + mark / 2, sy + 7, { size = scap, face = "condensed", capline = true, align = "center" })
        else
            Draw.shape("check", sx + 10, sy + 5, mark, mark, { 255, 255, 255, 1 })
        end
        UI.text(c.stamp, sx + 12 + mark + 6, sy + 7, { size = scap, face = "condensed", capline = true, tracking = 1.2 })
        local fy = y + H - foot_h + 12
        local fx = x + 18
        if c.foot_l_bad then
            Draw.shape("circle", fx, fy - 4, 22, 22, { 168, 30, 30, 1 })
            UI.text("!", fx + 11, fy, { size = small, face = "bold", capline = true, align = "center" })
            fx += 30
        end
        UI.text(c.foot_l, fx, fy, { size = small, capline = true,
            color = if c.foot_l_bad then { 168, 30, 30, 1 } else ink, face = if c.foot_l_bad then "bold" else "plain" })
        if c.foot_r ~= "" then
            UI.text(c.foot_r, x + W - 18, fy, { size = small, capline = true, color = ink, align = "right" })
        end
    end

    function V.id_text(r: Record): string
        local lic = if r.license == "None" then "NO LICENSE ON FILE" elseif r.license == "Valid" then "valid"
            else string.upper(r.license)
        -- short on purpose: the card shows age and address, and the kit draws only ~360 pieces a
        -- frame (a long text lost its letters during a stop, 2026-12-11)
        local t = string.format("%s. License: %s.", r.name, lic)
        if #r.priors > 0 then
            t ..= " Priors: " .. tostring(#r.priors) .. "."
        else
            t ..= " No priors."
        end
        return t -- a warrant is not on the card: dispatch tells it (V.radio_id)
    end

    C.QUESTIONS = {
        "Do you know why I stopped you?",
        "Where are you headed?",
        "Have you been drinking tonight?",
        "Anything illegal in the car?",
        "Is this your car?",
    }

    -- the driver's answer to question `q`
    function V.answer(r: Record, kind: any, q: number): string
        local tell = if r.nervous then " (avoids eye contact)" else ""
        if q == 1 then
            if kind.violation and r.honest then
                return "Yeah... the light was already red, sorry officer."
            end
            return pick({ "No idea, officer.", "Was I speeding?", "I didn't do anything wrong." }) .. tell
        elseif q == 2 then
            return pick({ "Just heading home.", "Going to work.", "Picking up a friend.", "Grabbing some food." }) .. tell
        elseif q == 3 then
            if r.bac >= 0.05 then
                local slur = " (slurred speech, smells of alcohol)"
                return (if r.honest then "Just a couple of beers." else "No, nothing, I swear.") .. slur
            elseif r.bac > 0 then
                return "One beer with dinner, hours ago."
            end
            return "No, officer."
        elseif q == 4 then
            local item = r.contraband or r.carry
            if item ~= nil and r.honest then
                return "...there's " .. item.text .. "."
            end
            return "No, nothing." .. tell
        end
        if r.stolen then
            return (if r.honest then "It's... a friend's car." else "Yeah, it's mine.") .. " (cannot name the owner)"
        end
        return "Yes, it's mine."
    end

    function V.breath_test(r: Record)
        r.breath_tested = true
        local verdict = if r.bac >= C.LEGAL_BAC then "OVER the legal limit" else "under the legal limit"
        V.result("BREATHALYZER", string.format("%.2f %% BAC: %s (%.2f).", r.bac, verdict, C.LEGAL_BAC))
    end

    function V.frisk(r: Record)
        r.frisked = true
        if r.carry ~= nil then
            V.result("FRISK", "You found " .. r.carry.text .. ".")
        else
            V.result("FRISK", "Nothing on them.")
        end
    end
end
