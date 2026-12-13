-- Leonida Patrol: stress and warning signals for people on foot (roadmap phase 2.1 / 2.5).
-- A person who is stopped on foot is no longer a dice roll at the moment the officer comes
-- close: they carry a stress value (0-100) that rises as the officer approaches, when the siren
-- is on, with a second unit near, and faster for a guilty or panicky person. Before they bolt they
-- show warning signs (a look, a hand in a pocket) so a careful officer can step in: a calm
-- approach (slow, no siren) keeps the stress down. When the stress passes the person's own limit
-- they run (lib/leonida_patrol_foot.luau does the running).
-- Needs lib/leonida_patrol_talk.luau (personalities, V.persona_of) loaded first.

type Record = any
type Stop = any

return function(M: any)
    local C: any, V: any = M.C, M.V
    local pick, rand, log, hint, call, valid = M.pick, M.rand, M.log, M.hint, M.call, M.valid
    local dist_between, vehicle_of = M.dist_between, M.vehicle_of

    V.debug_mind = true -- log stress every 5 s while testing (set to nil later)
    C.MIND_NEAR_M = 28 -- the person notices the officer closer than this
    C.MIND_CLOSE_M = 14 -- and gets really tense closer than this
    C.MIND_CALM_BONUS = 0.45 -- stress growth factor when the officer comes on foot, slowly

    C.MIND_SIGNS = {
        default = { "glances at the nearest exit", "looks over their shoulder", "shifts their weight",
            "takes a step back", "checks the officer, then the street" },
        panicked = { "starts breathing fast", "looks around like a trapped animal", "wrings their hands" },
        cocky = { "squares up and stares at you", "sizes up the distance to the corner" },
        drunk = { "sways, then straightens up", "mutters and fumbles in a pocket" },
        guilty = { "hand slides into a pocket", "turns their body away from you", "grips a bag tighter" },
    }

    -- willing: the person's readiness to run, 0..0.65 (from V.foot_flee_will)
    function V.mind_new(s: Stop, willing: number)
        local r = s.record
        local persona = if V.persona_of ~= nil then V.persona_of(r) else "polite"
        local base = ({ panicked = 30, annoyed = 12, cocky = 8, tired = 5, chatty = 10, polite = 8, drunk = 15 })[persona] or 10
        s.mind = {
            stress = base,
            limit = math.clamp(92 - willing * 100, 28, 95), -- 0.02 -> 90, 0.3 -> 62, 0.65 -> 28
            signs = 0,
            persona = persona,
            log_t = 0,
        }
    end

    local function sign_text(m: any, r: Record): string
        local pool = C.MIND_SIGNS.default
        local roll = rand()
        if roll < 0.35 and C.MIND_SIGNS[m.persona] ~= nil then
            pool = C.MIND_SIGNS[m.persona]
        elseif roll < 0.7 and (r.carry ~= nil or r.warrant == true or r.crime_arrest == true) then
            pool = C.MIND_SIGNS.guilty
        end
        return pick(pool)
    end

    -- every tick while the person has not yet been reached. True = they bolt now.
    function V.mind_tick(s: Stop, me: string, dt: number, d: number, forced: boolean): boolean
        local m = s.mind
        if m == nil then
            return false
        end
        local rate = 0.0
        if d < C.MIND_NEAR_M then
            rate += 2.0
        end
        if d < C.MIND_CLOSE_M then
            rate += 4.0
        end
        if d < 7 then
            rate += 4.0
        end
        local car = vehicle_of(me)
        if car ~= nil then
            local ok, lit = call("VEHICLE::IS_VEHICLE_SIREN_ON", "h->b", car)
            if ok and lit == true then
                rate += 5.0 -- lights and siren coming at them
            end
        elseif d < C.MIND_CLOSE_M * 1.3 then
            rate *= C.MIND_CALM_BONUS + 0.55 -- officer on foot: less alarming than a car
        end
        if V.partner ~= nil and valid((V.partner :: any).ped) and dist_between((V.partner :: any).ped, s.driver) < 15 then
            rate += 2.0 -- a second officer closes in
        end
        local guilty = s.record.carry ~= nil or s.record.warrant == true or s.record.crime_arrest == true
            or (s.record.bac ~= nil and s.record.bac >= C.LEGAL_BAC)
        if guilty then
            rate *= 1.4
        else
            rate *= 0.5
        end
        if m.persona == "panicked" then
            rate *= 1.4
        elseif m.persona == "tired" then
            rate *= 0.6
        end
        if d >= C.MIND_NEAR_M * 1.6 then
            m.stress = math.max(m.stress - dt * 3, 0) -- far away: they relax
        else
            m.stress = math.min(m.stress + rate * dt, 100)
        end
        m.log_t += dt
        if m.log_t >= 5 and V.debug_mind then
            m.log_t = 0
            log(string.format("mind: %s stress %.0f / limit %.0f, %.0f m", tostring(m.persona), m.stress, m.limit, d))
        end
        -- warning signs at about 55 % and 80 % of the way to the limit
        local frac = m.stress / m.limit
        if m.signs == 0 and frac >= 0.55 then
            m.signs = 1
            hint(string.upper(s.record.name), "(" .. sign_text(m, s.record) .. ")", 4)
        elseif m.signs == 1 and frac >= 0.8 then
            m.signs = 2
            hint(string.upper(s.record.name), "(" .. sign_text(m, s.record) .. ")", 4)
        end
        if forced or m.stress >= m.limit then
            log(string.format("mind: %s bolts, stress %.0f / limit %.0f", tostring(m.persona), m.stress, m.limit))
            return true
        end
        return false
    end
end
