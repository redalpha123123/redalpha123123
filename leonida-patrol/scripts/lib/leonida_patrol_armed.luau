-- Leonida Patrol: armed drivers who do not simply sit there after a traffic stop
-- (user wish 2026-12-11, untested). A driver who carries a gun (robbery suspect, a handgun found
-- by the record) may, a few seconds after the car stopped, show a warning sign and then
--   * get out and come at the officer with their fists (TASK_COMBAT_PED, research signature, the same
--     experiment as the partner combat test; error switches group "combat" off), or
--   * get out and run on foot (TASK_FLEE_PED, group "footflee").
-- With our own plugin (plugins/leonida_native.asi, see lib/leonida_patrol_native.luau) the suspect really gets a
-- pistol before the fight and shoots (C.ARMED_SHOOT). Without the plugin the fight is the old fist fight.
-- A subdued suspect (health under 55 % of the start, or after 60 s) gives up and the stop goes on
-- as a normal stop with the driver out. Stages: "armed_fight", "armed_run".

type Stop = any

return function(M: any)
    local C: any, V: any = M.C, M.V
    local log, hint, call, valid, is_dead = M.log, M.hint, M.call, M.valid, M.is_dead
    local dist_between, vehicle_of, rand = M.dist_between, M.vehicle_of, M.rand
    local pick = M.pick

    C.ARMED_ACT_M = 30 -- only reacts while the officer is this close
    C.ARMED_CATCH_M = 3.0
    C.ARMED_ESCAPE_M = 150
    C.ARMED_FIGHT_MAX_S = 60
    C.ARMED_SHOOT = true -- fighters get a real pistol from the native plugin (set false for fists only)
    C.ARMED_GUN_WAIT_S = 4 -- how long the fight waits for the plugin's give
    C.ARMED_GIVE_UP = 0.55 -- gives up at this share of the starting health

    C.STAGE_NEXT.armed_exit = "The driver is getting out"
    C.STAGE_TEXT.armed_exit = "The driver is getting out"
    C.STAGE_NEXT.armed_fight = "Subdue the suspect"
    C.STAGE_NEXT.armed_run = "Run after them and catch them on foot"
    C.STAGE_TEXT.armed_fight = "Suspect attacks"
    C.STAGE_TEXT.armed_run = "Suspect on the run"

    C.ARMED_SIGNS = {
        "the driver's hand drops below the seat",
        "the driver is reaching for something in the console",
        "the driver keeps looking at you in the mirror",
        "the driver's shoulders tense up",
    }

    local function text_has_gun(item: any): boolean
        return type(item) == "table" and type(item.text) == "string" and string.find(string.lower(item.text), "gun", 1, true) ~= nil
    end

    function V.is_armed(r: any): boolean
        return r.armed == true or text_has_gun(r.carry) or text_has_gun(r.contraband)
    end

    local function fight_chance(r: any): number
        local persona = if V.persona_of ~= nil then V.persona_of(r) else "polite"
        local p = ({ cocky = 0.7, annoyed = 0.55, drunk = 0.45, panicked = 0.25, polite = 0.3, chatty = 0.3, tired = 0.2 })[persona] or 0.35
        if r.warrant == true then
            p += 0.15
        end
        return math.min(p, 0.85)
    end

    local function combat(s: Stop, me: string): boolean
        return V.ai("combat", "TASK::TASK_COMBAT_PED", "h,h,u32,i32,i32,i32->", s.driver, me, 0, 16, 6000, 0)
    end

    local function health(h: string): number
        local ok, hp = call("ENTITY::GET_ENTITY_HEALTH", "h->i32", h)
        return if ok and type(hp) == "number" then hp else 0
    end

    local function give_up(s: Stop, why: string)
        call("TASK::CLEAR_PED_TASKS_IMMEDIATELY", "h,b,b->", s.driver, false, false)
        V.keep_driver(s.driver, true)
        s.stage, s.timer = "stopped", 99
        s.armed = nil
        s.armed_done = true
        log("armed: " .. why)
        hint("TRAFFIC STOP", s.record.name .. " gives up. Cuff them or search the car.", 6)
    end

    local function act(s: Stop, me: string)
        local a = s.armed
        if not a.exited then
            a.exited = true
            V.order_out(s) -- out through the door (see V.order_out)
            s.stage, s.timer = "armed_exit", 0
            return
        end
        if a.fight and C.ARMED_SHOOT and V.native_give ~= nil and not a.gave then
            -- hand the suspect a pistol first; the fight starts when it is in hand (or after the wait)
            a.gave = true
            a.gave_at = s.timer
            V.native_give(s.driver, "pistol", { on_done = function() a.gun_ready = true end })
            log("armed: " .. s.record.name .. " is getting a pistol")
            return
        end
        if a.fight and a.gave and not a.gun_ready and s.timer - a.gave_at < C.ARMED_GUN_WAIT_S then
            return
        end
        if a.fight then
            if combat(s, me) then
                s.stage, s.timer, s.ai_timer = "armed_fight", 0, 0
                a.hp0 = math.max(health(s.driver), 1)
                log(string.format("armed: %s attacks, health %d", s.record.name, a.hp0))
                hint("ARMED SUSPECT", s.record.name .. " gets out and attacks you!", 6)
                -- the patrol partner (an armed officer) engages the attacker too
                -- (his own pistol may have no ammo: the plugin gives one and arm() fills it, then the fight starts)
                local pt = V.partner
                if pt ~= nil and valid((pt :: any).ped) and not is_dead((pt :: any).ped) and V.native_give ~= nil then
                    V.native_give((pt :: any).ped, "pistol", { fight = true, target = s.driver, seconds = 12 })
                    log("armed: partner gets a loaded pistol and engages")
                end
                return
            end
            a.fight = false -- the combat task is not available: run instead
        end
        if V.ai("footflee", "TASK::TASK_FLEE_PED", "h,h,i32,u64->", s.driver, me, 0, 0) then
            s.stage, s.timer, s.ai_timer = "armed_run", 0, 0
            s.record.evaded = true
            log("armed: " .. s.record.name .. " runs on foot")
            hint("ARMED SUSPECT", s.record.name .. " bails out and runs! Chase them on foot.", 6)
        else
            s.armed_done = true
            log("armed: no combat and no flee task, the driver just stands there")
        end
    end

    -- every tick of a stop; true = this stage is handled here (the caller stops)
    function V.update_armed(s: Stop, me: string, dt: number, d: number): boolean
        if s.foot then
            return false
        end
        if s.stage == "armed_exit" then
            s.timer += dt
            if s.leaving == nil or s.timer > 6 then
                act(s, me) -- now out of the car: fight or run (a.exited is set)
            end
            return true
        end
        if s.stage == "armed_fight" or s.stage == "armed_run" then
            if s.armed == nil then
                s.stage = "stopped" -- restored after a reload: just a stop again
                return false
            end
            s.timer += dt
            s.ai_timer += dt
            if s.stage == "armed_fight" then
                if s.ai_timer >= 4 then
                    s.ai_timer = 0
                    combat(s, me)
                end
                local hp = health(s.driver)
                -- a suspect with a real pistol never "gives up" from damage alone (he can still shoot; shooting him is
                -- justified): only the fight timeout ends it. Fist fights still end at C.ARMED_GIVE_UP.
                if hp <= s.armed.hp0 * C.ARMED_GIVE_UP and hp > 0 and not s.armed.gave then
                    give_up(s, string.format("subdued at health %d of %d", hp, s.armed.hp0))
                elseif s.timer > C.ARMED_FIGHT_MAX_S then
                    give_up(s, "fight timed out")
                end
            else
                if s.ai_timer >= 3 then
                    s.ai_timer = 0
                    V.ai("footflee", "TASK::TASK_FLEE_PED", "h,h,i32,u64->", s.driver, me, 0, 0)
                end
                if dist_between(me, s.driver) <= C.ARMED_CATCH_M and vehicle_of(me) == nil then
                    hint("FOOT PURSUIT", "You caught " .. s.record.name .. ".", 4)
                    give_up(s, "caught after the run")
                elseif dist_between(me, s.driver) > C.ARMED_ESCAPE_M or s.timer > 80 then
                    hint("DISPATCH", s.record.name .. " got away. Call closed.", 5)
                    M.add_xp(-15, "the suspect got away")
                    M.clear_stop(true)
                end
            end
            return true
        end
        if s.stage ~= "stopped" or s.driver_out or s.armed_done or s.compliant or V.talk_open then
            return false
        end
        if not V.is_armed(s.record) then
            s.armed_done = true
            return false
        end
        if d > C.ARMED_ACT_M or not valid(s.driver) or is_dead(s.driver) then
            return false
        end
        local a = s.armed
        if a == nil then
            -- 60 % of armed drivers do something at all; the rest sit still and give up the gun later
            local shoots = s.record.shoots == true -- the "Gunman" call: always acts, always shoots
            if V.force_armed or shoots or rand() < 0.6 then
                a = { wait = if shoots then 2 + rand() * 2 else 4 + rand() * 6, fight = shoots or rand() < fight_chance(s.record), warned = false, t = 0 }
                s.armed = a
                log(string.format("armed: %s will act in %.0f s (fight %s)", s.record.name, a.wait, tostring(a.fight)))
            else
                s.armed_done = true
                return false
            end
        end
        a.t += dt
        if not a.warned and a.t >= a.wait then
            a.warned = true
            a.t = 0
            a.wait = 2.5
            hint("TRAFFIC STOP", "(" .. pick(C.ARMED_SIGNS) .. ")", 4)
        elseif a.warned and a.t >= a.wait then
            act(s, me)
        end
        return false
    end
end
