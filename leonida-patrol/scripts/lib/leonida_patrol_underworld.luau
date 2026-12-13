-- Leonida Patrol: the underworld of a dirty cop (Expanded edition). Part of leonida_patrol.luau; loaded after
-- lib/leonida_patrol_dirty.luau. Everything here needs "Dirty cop actions" on (F4 > Leonida Patrol: Dirty work).
--
--   * Two gangs, the Saints and the Lobos. Pick who you work for; loyalty raises the pay, and the rival gang hates you
--     for it (now and then its shooters come for you as a dispatch call).
--   * Gang jobs on a secret radio channel: drug runs (pick up here, drop there), escorts, tip-offs about raids,
--     making evidence disappear at the station.
--   * Drugs: buy from your gang, carry them, hide them in stash spots you mark on the map. High IA heat brings raids.
--   * Your own crew of dealers sells from your stashes every 10 minutes.
--   * Dirty money (bribes, gang pay, sales) is kept apart from clean duty pay. Spend it directly (adds heat) or
--     launder it through business fronts.
--   * Gear: a police scanner (warns before raids, halves IA stings) and a judge on the payroll.
--   * Garage: buy the car, helicopter or boat you sit in; later have it delivered wherever you are
--     (VISE::_CREATE_VEHICLE, the same call as the patrol car shop).
-- No houses: the game has no buildings a script can add.

return function(M: any)
    local C: any, V: any = M.C, M.V
    local log, hint, call, pos, rand, pick = M.log, M.hint, M.call, M.pos, M.rand, M.pick
    local GameUI, vehicle_of, on_duty = M.GameUI, M.vehicle_of, M.on_duty

    C.GANGS = {
        saints = { name = "the Saints", short = "Saints", turf = "Vice Beach and Ocean Beach" },
        lobos = { name = "Los Lobos", short = "Lobos", turf = "Little Havana and the port" },
    }
    C.JOB_EVERY_MIN, C.JOB_EVERY_MAX = 360, 600 -- seconds between offers on the secret channel
    C.JOB_ACCEPT_S = 90
    C.ARRIVE_M = 25
    C.UNIT_BUY = 150 -- per unit of drugs, from your gang
    C.UNIT_SELL = 300 -- what a crew dealer gets per unit
    C.DEALER_COST = 2000
    C.MAX_DEALERS = 5
    C.MAX_STASHES = 5
    C.CREW_EVERY_S = 600
    C.FRONTS = {
        { id = "carwash", name = "Car wash", price = 15000, launder = 1000 },
        { id = "bar", name = "Beach bar", price = 30000, launder = 2500 },
        { id = "club", name = "Nightclub", price = 60000, launder = 5000 },
    }
    C.SCANNER_PRICE = 5000
    C.JUDGE_PRICE = 15000
    C.GARAGE_MAX = 8

    local function load(key: string, default: any): any
        local v = vise.storage.get(key)
        return if type(v) == type(default) then v else default
    end
    local U: any = load("underworld", {})
    U.gang = U.gang or "saints"
    U.loyalty = U.loyalty or { saints = 0, lobos = 0 }
    U.dirty = U.dirty or 0 -- dirty money
    U.carried = U.carried or 0 -- units of drugs on you
    U.stashes = U.stashes or {} -- { x, y, z, units }
    U.dealers = U.dealers or 0
    U.fronts = U.fronts or {} -- id -> true
    U.scanner = U.scanner == true
    U.judge = U.judge == true
    U.garage = U.garage or {} -- { model, label, price }
    V.U = U
    C.GANG_NAME = C.GANGS[U.gang].name -- the payroll and revenge texts of lib/leonida_patrol_dirty.luau
    local function save()
        vise.storage.set("underworld", U)
    end

    local offer: any = nil -- { job, t }
    local job: any = nil -- the running job
    local next_offer = C.JOB_EVERY_MIN
    local crew_t, launder_t, raid_t, rival_t = 0.0, 0.0, 0.0, 0.0
    local stash_blips: { number } = {}
    local job_blip: number? = nil
    local delivery: any = nil
    V.uw_want = nil :: any

    local function gang(): any
        return C.GANGS[U.gang]
    end
    local function rival(): string
        return if U.gang == "saints" then "lobos" else "saints"
    end
    local function active(): boolean
        return V.dirty_on == true and not V.fired
    end

    -- dirty money: bribes, gang pay, stash and crew sales go here (lib/leonida_patrol_dirty.luau calls this too)
    function V.add_dirty(n: number)
        U.dirty = math.max(0, U.dirty + n)
        save()
    end
    local function clean(n: number)
        V.pay = math.max(0, (V.pay or 0) + n)
        vise.storage.set("duty_pay", V.pay)
    end
    -- pay a price: clean money first, the rest dirty (dirty spending adds heat)
    local function pay(price: number, what: string): boolean
        local have_clean = V.pay or 0
        if have_clean + U.dirty < price then
            hint("MONEY", string.format("%s costs $%d. You have $%d clean and $%d dirty.", what, price, have_clean, U.dirty), 6)
            return false
        end
        local from_clean = math.min(have_clean, price)
        clean(-from_clean)
        local from_dirty = price - from_clean
        if from_dirty > 0 then
            V.add_dirty(-from_dirty)
            if V.add_heat ~= nil then
                V.add_heat(math.max(1, math.floor(from_dirty / 2500)), "spent dirty money")
            end
        end
        return true
    end

    local function loyalty_bonus(): number
        return 1 + math.min(U.loyalty[U.gang] or 0, 50) / 50
    end
    local function reward(base: number, why: string)
        local n = math.floor(base * loyalty_bonus() / 10) * 10
        V.add_dirty(n)
        U.loyalty[U.gang] = (U.loyalty[U.gang] or 0) + 2
        U.loyalty[rival()] = math.max(-50, (U.loyalty[rival()] or 0) - 1)
        save()
        hint(string.upper(gang().short), string.format("%s: $%d dirty money. Loyalty %d.", why, n, U.loyalty[U.gang]), 8)
        if V.record_note ~= nil then
            V.record_note("dirty", "job")
        end
    end

    -- -----------------------------------------------------------------
    -- Map marks
    -- -----------------------------------------------------------------
    local function mark(x: number, y: number, z: number, color: number?): number?
        local ok, id = pcall(GameUI.blip, { coords = { x = x, y = y, z = z }, style = C.BLIP_STYLE_WAYPOINT, color = color or C.COLOR_RED })
        return if ok and type(id) == "number" then id else nil
    end
    local function unmark(id: number?)
        if id ~= nil then
            pcall(GameUI.remove_blip, id)
        end
    end
    local function refresh_stash_blips()
        for _, id in stash_blips do
            unmark(id)
        end
        stash_blips = {}
        for _, s in U.stashes do
            local id = mark(s.x, s.y, s.z, C.COLOR_WHITE)
            if id ~= nil then
                table.insert(stash_blips, id)
            end
        end
    end
    local function dist_to(me: string, x: number, y: number): number
        local px, py = pos(me)
        if px == nil then
            return 1e9
        end
        return math.sqrt(((px :: number) - x) ^ 2 + ((py :: number) - y) ^ 2)
    end
    local function nearest_stash(me: string): (any, number)
        local best, bd = nil, 1e9
        for _, s in U.stashes do
            local d = dist_to(me, s.x, s.y)
            if d < bd then
                best, bd = s, d
            end
        end
        return best, bd
    end
    local function stash_units(): number
        local n = 0
        for _, s in U.stashes do
            n += s.units
        end
        return n
    end

    -- -----------------------------------------------------------------
    -- Gang ranks: street rep from jobs, separate from police XP
    -- -----------------------------------------------------------------
    C.GANG_RANKS = {
        { name = "Informant", rep = 0, dealers = 1, pay = 1.0 },
        { name = "Lookout", rep = 30, dealers = 2, pay = 1.2 },
        { name = "Runner", rep = 80, dealers = 3, pay = 1.4 },
        { name = "Enforcer", rep = 160, dealers = 5, pay = 1.7 },
        { name = "Lieutenant", rep = 300, dealers = 8, pay = 2.0 },
        { name = "Kingpin", rep = 500, dealers = 12, pay = 2.5 },
    }
    U.rep = U.rep or 0
    function V.gang_rank(): (number, any)
        local idx = 1
        for i, r in C.GANG_RANKS do
            if U.rep >= r.rep then
                idx = i
            end
        end
        return idx, C.GANG_RANKS[idx]
    end
    C.MAX_DEALERS = C.GANG_RANKS[#C.GANG_RANKS].dealers
    local function max_dealers(): number
        local _, r = V.gang_rank()
        return r.dealers
    end
    local function add_rep(n: number)
        local before = V.gang_rank()
        U.rep = math.max(0, U.rep + n)
        save()
        local after, r = V.gang_rank()
        if after > before then
            hint(string.upper(gang().short), string.format("You are a %s now. Better jobs, bigger cuts, room for %d dealers.", r.name, r.dealers), 9)
        elseif after < before then
            hint(string.upper(gang().short), "You lost standing. You are a " .. r.name .. " again.", 7)
        end
    end

    -- -----------------------------------------------------------------
    -- Gang jobs: a list of steps. goto = reach a place; hold = stay near it; choice = wait for F4 "badge or gang".
    -- -----------------------------------------------------------------
    -- min = lowest gang rank that gets the job
    C.GANG_JOBS = {
        { id = "tipoff", min = 1, pay = 800, rep = 4, heat = 6, text = "SWAT is planning a raid. Tell us where and when." },
        { id = "evidence", min = 1, pay = 1200, rep = 6, heat = 10, text = "One of ours got booked. Make the evidence disappear at the station.", station = true },
        { id = "escort", min = 2, pay = 1000, rep = 6, heat = 4, text = "Our car makes a drop at %s. Be there and keep the cops away for a minute.", steps = { { "goto", 1 }, { "hold", 1, 60 } } },
        { id = "lookout", min = 2, pay = 900, rep = 5, heat = 3, text = "Watch the corner at %s for 90 seconds. Radio us if police show.", steps = { { "goto", 1 }, { "hold", 1, 90 } } },
        { id = "run", min = 2, pay = 1500, rep = 8, heat = 0, units = 5, text = "Pick up a package at %s and drop it at %s.", steps = { { "goto", 1, "pickup" }, { "goto", 2, "drop" } } },
        { id = "deal", min = 3, pay = 2000, rep = 10, heat = 5, text = "Ride along to a sale at %s. Make sure nobody bothers the buyer.", steps = { { "goto", 1 }, { "hold", 1, 30 }, { "setup" } } },
        { id = "bigrun", min = 3, pay = 3500, rep = 14, heat = 0, units = 15, text = "Big package. Pick up at %s, drop at %s.", steps = { { "goto", 1, "pickup" }, { "goto", 2, "drop" } } },
        { id = "collect", min = 4, pay = 2500, rep = 12, heat = 6, text = "Someone at %s owes us. Go collect.", steps = { { "goto", 1 }, { "hold", 1, 20 } } },
        { id = "witness", min = 4, pay = 2500, rep = 12, heat = 10, text = "A witness at %s is talking to the DA. Make them forget.", steps = { { "goto", 1 }, { "hold", 1, 25 } } },
        { id = "hit", min = 4, pay = 3000, rep = 15, heat = 12, rival = 5, text = "A rival dealer works the corner at %s. Shut him down.", steps = { { "goto", 1 }, { "hold", 1, 30 } } },
        { id = "turf", min = 4, pay = 4000, rep = 20, heat = 10, rival = 8, text = "Push the other gang off the corner at %s. Hold it for two minutes.", steps = { { "goto", 1 }, { "hold", 1, 120 } } },
        { id = "h_store", min = 4, pay = 5000, rep = 20, heat = 12, heist = "Store robbery", kinds = { "shop", "gas" }, text = "Heist: our crew hits %s. Be on scene, then get them out to %s.", steps = { { "goto", 1 }, { "hold", 1, 45, "heist" }, { "goto", 2, "getaway" } } },
        { id = "h_armored", min = 4, pay = 9000, rep = 28, heat = 15, heist = "Armored truck heist", text = "Heist: an armored truck stops at %s. Cover the crew, then escort them to %s.", steps = { { "goto", 1 }, { "hold", 1, 45, "heist" }, { "goto", 2, "getaway" } } },
        { id = "h_jewel", min = 5, pay = 14000, rep = 35, heat = 18, heist = "Jewelry store heist", kinds = { "shop" }, text = "Heist: the crew cleans out a jeweler near %s. Steer the cops, then drive them to %s.", steps = { { "goto", 1 }, { "hold", 1, 60, "heist" }, { "goto", 2, "getaway" } } },
        { id = "h_bank", min = 5, pay = 25000, rep = 50, heat = 25, heist = "Bank heist", kinds = { "bank" }, text = "Heist: the big one. The crew hits %s. Keep the police off them and drive them to %s.", steps = { { "goto", 1 }, { "hold", 1, 90, "heist" }, { "goto", 2, "getaway" } } },
    }
    local function job_def(id: string): any
        for _, j in C.GANG_JOBS do
            if j.id == id then
                return j
            end
        end
        return nil
    end

    local function make_offer(me: string)
        local rank = V.gang_rank()
        local fits = {}
        for _, j in C.GANG_JOBS do
            if j.min <= rank then
                table.insert(fits, j)
                if j.min >= rank - 1 then
                    table.insert(fits, j) -- jobs of your own rank come up more often
                end
            end
        end
        local def = pick(fits)
        local o: any = { id = def.id, t = C.JOB_ACCEPT_S, places = {} }
        if def.steps ~= nil then
            o.places[1] = V.pick_call_place(me, def.kinds)
            o.places[2] = V.pick_call_place(me, nil)
            if o.places[1] == nil or o.places[2] == nil then
                return
            end
        end
        o.text = string.format(def.text, if o.places[1] then o.places[1].name else "", if o.places[2] then o.places[2].name else "")
        offer = o
        hint("SECRET CHANNEL", string.format("%s: %s Take it in F4 > Underworld (%d s).", gang().short, o.text, C.JOB_ACCEPT_S), 12)
    end

    local function end_job(ok: boolean, why: string)
        unmark(job_blip)
        job_blip = nil
        local j = job
        job = nil
        if j == nil then
            return
        end
        local def = job_def(j.id)
        if ok and def ~= nil then
            local _, r = V.gang_rank()
            reward(def.pay * r.pay, why)
            add_rep(def.rep)
            if V.add_heat ~= nil and def.heat > 0 then
                V.add_heat(math.ceil(def.heat * (if V.disguise_heat ~= nil then V.disguise_heat() else 1)), def.id)
            end
            if def.heist and V.disguise_seen ~= nil then
                V.disguise_seen()
            end
            if def.rival then
                U.loyalty[rival()] = math.max(-50, (U.loyalty[rival()] or 0) - def.rival)
                save()
            end
        else
            U.loyalty[U.gang] = (U.loyalty[U.gang] or 0) - 3
            add_rep(-5)
            hint(string.upper(gang().short), why .. " They are not happy with you.", 7)
        end
    end

    local function mark_step(j: any)
        unmark(job_blip)
        job_blip = nil
        local st = j.steps[j.step]
        if st ~= nil and (st[1] == "goto" or st[1] == "hold") then
            local pl = j.places[st[2]]
            if pl ~= nil then
                job_blip = mark(pl.x, pl.y, pl.z)
            end
        end
    end

    local function take_offer()
        if offer == nil then
            hint("SECRET CHANNEL", "No job on the channel right now.", 4)
            return
        end
        if job ~= nil then
            hint("SECRET CHANNEL", "Finish the job you have first.", 4)
            return
        end
        local def = job_def(offer.id)
        job = offer
        offer = nil
        if def.steps == nil and not def.station then
            end_job(true, "Raid tip")
            return
        end
        job.t = if def.heist then 600 else 360
        job.steps = def.steps or {}
        job.step = 1
        job.hold = 0
        mark_step(job)
        hint("SECRET CHANNEL", "Job taken. " .. job.text, 8)
    end

    -- a heist broadcast as a dispatch call while you are on duty: let them go or arrest your own crew
    local function heist_alarm(def: any)
        if not on_duty() then
            return
        end
        job.alarm = true
        hint("DISPATCH", string.format("All units: %s in progress at %s. You are closest.", string.lower(def.heist), job.places[1].name), 9)
        hint("YOUR CHOICE", "F4 > Underworld: \"Arrest my own crew\" for the badge, or do nothing and let them go.", 9)
        if V.say ~= nil then
            pcall(V.say, { "kind_swat_bank" })
        end
    end

    local function betray()
        local j = job
        if j == nil or not (j.alarm or j.setup) then
            hint("UNDERWORLD", "Nothing to arrest right now.", 4)
            return
        end
        unmark(job_blip)
        job_blip = nil
        job = nil
        M.add_xp(if j.alarm then 200 else 120, if j.alarm then "you stopped a heist" else "you busted a drug deal")
        U.loyalty[U.gang] = (U.loyalty[U.gang] or 0) - 15
        add_rep(-30)
        if V.add_heat ~= nil then
            V.add_heat(-15, "arrested your own crew")
        end
        V.revenge = (V.revenge or 0) + 1
        vise.storage.set("gang_revenge", V.revenge)
        hint(string.upper(gang().short), "You cuffed your own crew. The badge is happy. " .. gang().name .. " are not.", 9)
    end

    local function side_with_gang()
        local j = job
        if j == nil or not j.setup then
            hint("UNDERWORLD", "Nobody is asking you to choose right now.", 4)
            return
        end
        j.setup = nil
        j.step += 1
        if V.add_heat ~= nil then
            V.add_heat(8, "covered a deal")
        end
        hint(string.upper(gang().short), "You flash your badge and the buyer backs off. The deal goes through.", 7)
    end

    local function update_job(me: string, dt: number)
        local j = job
        if j == nil then
            return
        end
        j.t -= dt
        if j.t <= 0 then
            if j.setup then
                end_job(false, "You stood there and the deal fell apart.")
            else
                end_job(false, "Too slow: the job is off.")
            end
            return
        end
        local def = job_def(j.id)
        if def.station and #j.steps == 0 then
            if V.near_station ~= nil and V.near_station(me) then
                end_job(true, "Evidence gone")
            end
            return
        end
        local st = j.steps[j.step]
        if st == nil then
            end_job(true, def.heist or "Job done")
            return
        end
        local kind = st[1]
        if kind == "setup" then
            if not j.setup_rolled then
                j.setup_rolled = true
                if rand() < 0.25 then
                    j.setup = true
                    j.t = 30
                    hint("SETUP", "The buyer is an undercover cop. F4 > Underworld: \"Side with the gang\" or \"Arrest my own crew\". 30 s.", 10)
                    return
                end
            end
            if not j.setup then
                j.step += 1
            end
            return
        end
        local pl = j.places[st[2]]
        local near = dist_to(me, pl.x, pl.y) < (if kind == "hold" then C.ARRIVE_M * 2 else C.ARRIVE_M)
        if kind == "goto" then
            if near then
                if st[3] == "pickup" then
                    U.carried += def.units or 5
                    save()
                    hint(string.upper(gang().short), string.format("Package in your trunk (%d units).", def.units or 5), 5)
                elseif st[3] == "drop" or st[3] == "getaway" then
                    if st[3] == "drop" then
                        U.carried = math.max(0, U.carried - (def.units or 5))
                        save()
                    end
                    local risk = (V.heat or 0) / 200 * (if on_duty() then 0.5 else 1) * (if U.scanner then 0.5 else 1)
                        * (if V.disguise_risk ~= nil then V.disguise_risk() else 1)
                    if rand() < risk then
                        if V.add_heat ~= nil then
                            V.add_heat(25, "busted at the drop")
                        end
                        end_job(false, "IA was waiting at the drop.")
                        return
                    end
                    if st[3] == "getaway" and on_duty() then
                        reward(500, "Getaway in a patrol car")
                    end
                end
                j.step += 1
                j.hold = 0
                mark_step(j)
            end
        elseif kind == "hold" then
            if near then
                if st[4] == "heist" and not j.alarm_done then
                    j.alarm_done = true
                    heist_alarm(def)
                end
                j.hold += dt
                if j.hold >= st[3] then
                    j.step += 1
                    j.hold = 0
                    mark_step(j)
                    if st[4] == "heist" then
                        j.alarm = false
                        hint(string.upper(gang().short), "They're out with the loot. Get them to the drop.", 6)
                    end
                end
            end
        end
    end

    -- Kingpin cut, and the heat of a high gang rank
    local cut_t = 0.0
    local function update_rank(dt: number)
        cut_t += dt
        if cut_t < 600 then
            return
        end
        cut_t = 0
        local rank = V.gang_rank()
        if rank >= 6 then
            V.add_dirty(2000)
            hint(string.upper(gang().short), "Your cut from every corner: $2000 dirty.", 6)
        end
        if rank >= 3 and V.add_heat ~= nil then
            V.add_heat(rank - 2, "gang rank")
        end
    end
    -- -----------------------------------------------------------------
    -- Garage: buy the vehicle you sit in, have it delivered later
    -- -----------------------------------------------------------------
    local function model_of(veh: string): string?
        local ok, m = call("ENTITY::GET_ENTITY_MODEL", "h->u64", veh)
        return if ok and type(m) == "string" then m else nil
    end
    local function is_model(native: string, model: string): boolean
        local ok, yes = call(native, "u64->b", model)
        return ok and yes == true
    end
    local function price_of(model: string): (number, string)
        if is_model("VEHICLE::IS_THIS_MODEL_A_HELI", model) then
            return 80000, "Helicopter"
        elseif is_model("VEHICLE::IS_THIS_MODEL_A_PLANE", model) then
            return 120000, "Plane"
        elseif is_model("VEHICLE::IS_THIS_MODEL_A_BOAT", model) then
            return 30000, "Boat"
        elseif is_model("VEHICLE::IS_THIS_MODEL_A_BIKE", model) then
            return 6000, "Motorcycle"
        end
        -- no class data for this build: a fixed price per model, $8,000 - $45,000
        local h = 0
        for i = 1, #model do
            h = (h * 31 + string.byte(model, i)) % 1000003
        end
        return 8000 + (h % 38) * 1000, "Car"
    end

    local function buy_this(me: string)
        local veh = vehicle_of(me)
        if veh == nil then
            hint("GARAGE", "Sit in the car, helicopter or boat you want to buy.", 5)
            return
        end
        local model = model_of(veh)
        if model == nil then
            hint("GARAGE", "The dealer can't read this vehicle.", 5)
            return
        end
        for _, g in U.garage do
            if g.model == model then
                hint("GARAGE", "You already own one of these.", 4)
                return
            end
        end
        if #U.garage >= C.GARAGE_MAX then
            hint("GARAGE", string.format("Your garage is full (%d). Sell one first.", C.GARAGE_MAX), 5)
            return
        end
        local price, label = price_of(model)
        if not pay(price, label) then
            return
        end
        table.insert(U.garage, { model = model, label = label .. " #" .. tostring(#U.garage + 1), price = price })
        save()
        hint("GARAGE", string.format("%s bought for $%d. Delivered anywhere from F4 > Garage.", label, price), 7)
        if V.record_note ~= nil then
            V.record_note("bought", label)
        end
    end

    local function deliver(me: string, slot: number)
        local g = U.garage[slot]
        if g == nil then
            hint("GARAGE", "That garage slot is empty.", 4)
            return
        end
        if delivery ~= nil then
            hint("GARAGE", "A delivery is already on its way.", 4)
            return
        end
        local x, y, z = pos(me)
        if x == nil then
            return
        end
        local ok_f, fx, fy = call("ENTITY::GET_ENTITY_FORWARD_VECTOR", "h->v3", me)
        if not ok_f or type(fx) ~= "number" then
            fx, fy = 0, 1
        end
        local air = string.sub(g.label, 1, 4) == "Heli" or string.sub(g.label, 1, 5) == "Plane"
        local d = if air then 18 else 7
        call("STREAMING::REQUEST_MODEL", "u64->", g.model)
        delivery = { model = g.model, label = g.label, t = 0, x = (x :: number) + (fx :: number) * d,
            y = (y :: number) + (fy :: number) * d, z = (z :: number) + 0.5, h = math.atan2(-(fx :: number), fy :: number) }
        hint("GARAGE", g.label .. " is on its way.", 4)
    end

    local function update_delivery()
        local d = delivery
        if d == nil then
            return
        end
        d.t += 1
        local ok_l, loaded = call("STREAMING::HAS_MODEL_LOADED", "u64->b", d.model)
        if ok_l and loaded == true then
            local ok, taken = pcall(vise.native.call, "VISE::_CREATE_VEHICLE", "u64,v3,f32->i32", d.model, d.x, d.y, d.z, d.h)
            if ok and taken == 0 and d.t < 400 then
                return -- the queue is busy, again next tick
            end
            delivery = nil
            call("STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED", "u64->", d.model)
            if ok and taken == 1 then
                hint("GARAGE", d.label .. " delivered in front of you.", 5)
            else
                log("garage: delivery refused: " .. tostring(taken))
                hint("GARAGE", "The delivery failed. Try again in an open spot.", 5)
            end
        elseif d.t > 400 then
            delivery = nil
            hint("GARAGE", "The delivery failed: the model did not load.", 5)
        end
    end

    -- -----------------------------------------------------------------
    -- Menu actions
    -- -----------------------------------------------------------------
    local function status()
        local fronts = {}
        for _, f in C.FRONTS do
            if U.fronts[f.id] then
                table.insert(fronts, f.name)
            end
        end
        hint("UNDERWORLD", string.format(
            "%s of %s, street rep %d (loyalty %d, %s %d). Dirty $%d, clean $%d. Drugs: %d on you, %d in %d stashes. Dealers %d. Fronts: %s. Scanner %s, judge %s.",
            select(2, V.gang_rank()).name, gang().name, U.rep, U.loyalty[U.gang] or 0, C.GANGS[rival()].short, U.loyalty[rival()] or 0, U.dirty, V.pay or 0,
            U.carried, stash_units(), #U.stashes, U.dealers, if #fronts > 0 then table.concat(fronts, ", ") else "none",
            if U.scanner then "yes" else "no", if U.judge then "yes" else "no"), 14)
    end

    local function handle(me: string, w: any)
        if w == "status" then
            status()
            return
        end
        if not active() then
            hint("UNDERWORLD", "Turn on dirty cop actions first (F4 > Leonida Patrol: Dirty work). Fired cops have no use to a gang.", 6)
            return
        end
        if w == "take" then
            take_offer()
        elseif w == "betray" then
            betray()
        elseif w == "gangside" then
            side_with_gang()
        elseif w == "switch" then
            U.gang = rival()
            C.GANG_NAME = gang().name
            save()
            U.rep = math.floor(U.rep / 2)
            hint("UNDERWORLD", "You now work for " .. gang().name .. ". You start lower in their ranks, and the others will remember.", 7)
        elseif w == "buy10" then
            if pay(10 * C.UNIT_BUY, "10 units") then
                U.carried += 10
                save()
                hint(string.upper(gang().short), "10 units in your trunk. Hide them before someone looks.", 6)
            end
        elseif w == "stash_here" then
            if #U.stashes >= C.MAX_STASHES then
                hint("STASH", string.format("You already have %d stash spots.", C.MAX_STASHES), 4)
                return
            end
            local x, y, z = pos(me)
            if x == nil then
                return
            end
            table.insert(U.stashes, { x = x, y = y, z = z, units = 0 })
            save()
            refresh_stash_blips()
            hint("STASH", "Stash spot marked on your map.", 4)
        elseif w == "stash_in" or w == "stash_out" then
            local s, d = nearest_stash(me)
            if s == nil or d > 30 then
                hint("STASH", "Go to one of your stash spots (white marks on the map).", 5)
                return
            end
            if w == "stash_in" then
                s.units += U.carried
                hint("STASH", string.format("%d units hidden. This stash holds %d.", U.carried, s.units), 5)
                U.carried = 0
            else
                U.carried += s.units
                hint("STASH", string.format("You take %d units. %d on you now.", s.units, U.carried), 5)
                s.units = 0
            end
            save()
        elseif w == "stash_drop" then
            local s, d = nearest_stash(me)
            if s == nil or d > 30 then
                hint("STASH", "Stand at the stash spot you want to give up.", 5)
                return
            end
            U.carried += s.units
            table.remove(U.stashes, table.find(U.stashes, s) :: number)
            save()
            refresh_stash_blips()
            hint("STASH", "Stash spot given up. What was in it is on you now.", 5)
        elseif w == "hire" then
            if U.dealers >= max_dealers() then
                hint("CREW", string.format("A %s can run %d dealers. Rank up for more.", select(2, V.gang_rank()).name, max_dealers()), 5)
            elseif pay(C.DEALER_COST, "A dealer") then
                U.dealers += 1
                save()
                hint("CREW", string.format("New dealer on the corner. Crew: %d. They sell from your stashes.", U.dealers), 6)
            end
        elseif w == "spend" then
            if U.dirty <= 0 then
                hint("MONEY", "No dirty money.", 4)
                return
            end
            local n = U.dirty
            V.add_dirty(-n)
            clean(n)
            if V.add_heat ~= nil then
                V.add_heat(math.max(2, math.floor(n / 1000)), "spent dirty money")
            end
            hint("MONEY", string.format("$%d dirty cash spent like it's clean. IA notices.", n), 6)
        elseif type(w) == "table" and w[1] == "front" then
            local f = C.FRONTS[w[2]]
            if U.fronts[f.id] then
                hint("FRONT", "You already own the " .. string.lower(f.name) .. ".", 4)
            elseif pay(f.price, f.name) then
                U.fronts[f.id] = true
                save()
                hint("FRONT", string.format("%s bought. It launders $%d every 10 minutes.", f.name, f.launder), 7)
            end
        elseif w == "scanner" then
            if U.scanner then
                hint("GEAR", "You already have the scanner.", 4)
            elseif pay(C.SCANNER_PRICE, "The police scanner") then
                U.scanner = true
                save()
                hint("GEAR", "Scanner on IA's channel: warnings before raids, half as many stings.", 6)
            end
        elseif w == "judge" then
            if U.judge then
                hint("GEAR", "Judge Halloran is already yours.", 4)
            elseif pay(C.JUDGE_PRICE, "A judge") then
                U.judge = true
                save()
                hint("GEAR", "Judge Halloran is on your payroll: planted cases hold up, appeals go your way.", 7)
            end
        elseif w == "buy_vehicle" then
            buy_this(me)
        elseif type(w) == "table" and w[1] == "deliver" then
            deliver(me, w[2])
        elseif type(w) == "table" and w[1] == "sell" then
            local g = U.garage[w[2]]
            if g ~= nil then
                table.remove(U.garage, w[2])
                local back = math.floor(g.price * 0.5)
                clean(back)
                save()
                hint("GARAGE", string.format("%s sold for $%d.", g.label, back), 5)
            end
        end
    end

    -- -----------------------------------------------------------------
    -- F4 pages
    -- -----------------------------------------------------------------
    V.menu_extra = V.menu_extra or {}
    table.insert(V.menu_extra, function(bridge: any)
        local p = bridge:add_menu("leonida_patrol_underworld", "Leonida Patrol: Underworld", "Gangs, drugs, stashes, crew, money.")
        local function act(id: string, label: string, about: string, w: any)
            p:add_action(id, label, about, function()
                V.uw_want = w
            end)
        end
        act("uw_status", "Status", "Gang, loyalty, money, drugs, crew.", "status")
        act("uw_take", "Take the job on the secret channel", "Gang jobs come in every 6 to 10 minutes.", "take")
        act("uw_gangside", "Side with the gang", "When a deal turns out to be a setup.", "gangside")
        act("uw_betray", "Arrest my own crew", "During a heist or a setup: the badge wins, the gang hates you.", "betray")
        act("uw_switch", "Switch gangs (Saints / Lobos)", "Loyalty to the other gang drops.", "switch")
        act("uw_buy10", "Buy 10 units from your gang ($1,500)", "They go in your trunk.", "buy10")
        act("uw_stash_here", "Mark a stash spot here", "Up to 5. White marks on the map.", "stash_here")
        act("uw_stash_in", "Hide my drugs in this stash", "Stand at a stash spot.", "stash_in")
        act("uw_stash_out", "Take the drugs from this stash", "Stand at a stash spot.", "stash_out")
        act("uw_stash_drop", "Give up this stash spot", "", "stash_drop")
        act("uw_hire", "Hire a dealer ($2,000)", "Sells 2 units every 10 minutes. Your gang rank sets how many you can run.", "hire")
        act("uw_spend", "Spend dirty cash as clean", "Moves it all to your duty pay. Adds IA heat.", "spend")
        for i, f in C.FRONTS do
            act("uw_front_" .. f.id, string.format("Buy a front: %s ($%d)", string.lower(f.name), f.price),
                string.format("Launders $%d every 10 minutes.", f.launder), { "front", i })
        end
        act("uw_scanner", "Buy a police scanner ($5,000)", "Warns before raids, halves IA stings.", "scanner")
        act("uw_judge", "Put a judge on the payroll ($15,000)", "Planted cases hold up, appeals go better.", "judge")

        local g = bridge:add_menu("leonida_patrol_garage", "Leonida Patrol: Garage", "Buy the vehicle you sit in; get it delivered.")
        g:add_action("gar_buy", "Buy the vehicle I'm sitting in", "Cars, bikes, boats, helicopters. Clean money first.", function()
            V.uw_want = "buy_vehicle"
        end)
        for i = 1, C.GARAGE_MAX do
            local slot = i
            g:add_action("gar_deliver_" .. i, "Deliver garage slot " .. i, "Appears in front of you.", function()
                V.uw_want = { "deliver", slot }
            end)
        end
        for i = 1, C.GARAGE_MAX do
            local slot = i
            g:add_action("gar_sell_" .. i, "Sell garage slot " .. i, "Half the price back, clean.", function()
                V.uw_want = { "sell", slot }
            end)
        end
    end)

    -- -----------------------------------------------------------------
    -- Every tick from the main script
    -- -----------------------------------------------------------------
    local blips_made = false
    function V.update_underworld(me: string, dt: number)
        if not blips_made then
            blips_made = true
            refresh_stash_blips()
        end
        if V.uw_want ~= nil then
            local w = V.uw_want
            V.uw_want = nil
            handle(me, w)
        end
        update_delivery()
        if not active() then
            if job ~= nil then
                end_job(false, "You dropped the job.")
            end
            return
        end
        if offer ~= nil then
            offer.t -= dt
            if offer.t <= 0 then
                offer = nil
            end
        elseif job == nil then
            next_offer -= dt
            if next_offer <= 0 then
                next_offer = C.JOB_EVERY_MIN + rand() * (C.JOB_EVERY_MAX - C.JOB_EVERY_MIN)
                make_offer(me)
            end
        end
        update_job(me, dt)
        update_rank(dt)

        -- the crew sells from the stashes
        crew_t += dt
        if crew_t >= C.CREW_EVERY_S then
            crew_t = 0
            local sold, lost = 0, 0
            for _ = 1, U.dealers do
                for _ = 1, 2 do
                    for _, s in U.stashes do
                        if s.units > 0 then
                            s.units -= 1
                            sold += 1
                            break
                        end
                    end
                end
                if rand() < 0.05 then
                    lost += 1
                end
            end
            if lost > 0 then
                U.dealers -= lost
                if V.add_heat ~= nil then
                    V.add_heat(5 * lost, "a dealer was arrested")
                end
                hint("CREW", string.format("%d of your dealers got picked up. Hope they keep quiet.", lost), 7)
            end
            if sold > 0 then
                V.add_dirty(sold * C.UNIT_SELL)
                if V.add_heat ~= nil then
                    V.add_heat(1, "crew sales")
                end
                hint("CREW", string.format("Your crew sold %d units: $%d dirty.", sold, sold * C.UNIT_SELL), 6)
            end
            save()
        end

        -- fronts launder dirty money
        launder_t += dt
        if launder_t >= 600 then
            launder_t = 0
            local cap = 0
            for _, f in C.FRONTS do
                if U.fronts[f.id] then
                    cap += f.launder
                end
            end
            local n = math.min(cap, U.dirty)
            if n > 0 then
                V.add_dirty(-n)
                clean(n)
                hint("FRONTS", string.format("$%d laundered through your businesses. Clean money now $%d.", n, V.pay or 0), 6)
            end
        end

        -- IA raids on stashes while you are hot
        raid_t += dt
        if raid_t >= 600 then
            raid_t = 0
            local heat = V.heat or 0
            if heat >= 50 and #U.stashes > 0 and rand() < heat / 300 then
                local s = pick(U.stashes)
                if U.scanner and rand() < 0.5 then
                    hint("SCANNER", "IA chatter: they're about to hit one of your stashes. Move it.", 8)
                else
                    local lost_units = s.units
                    table.remove(U.stashes, table.find(U.stashes, s) :: number)
                    save()
                    refresh_stash_blips()
                    if V.add_heat ~= nil then
                        V.add_heat(5, "stash raided")
                    end
                    hint("RAID", string.format("IA raided one of your stash spots. %d units gone.", lost_units), 8)
                end
            end
        end

        -- the rival gang strikes back
        rival_t += dt
        if rival_t >= 900 then
            rival_t = 0
            if (U.loyalty[U.gang] or 0) >= 10 and rand() < 0.2 then
                V.revenge = (V.revenge or 0) + 1
                vise.storage.set("gang_revenge", V.revenge)
                hint("STREET", C.GANGS[rival()].name .. " put a price on your head.", 7)
            end
        end
    end
end
