-- Leonida Patrol: patrol car shop, the equipment side (design A of the mockup; rework 2026-12-12, untested in game).
-- Car shop (showroom module) -> A on a car you own (or right after buying one): take police parts off / put them back, change the paint.
-- Changes show on the car at once; X pays and keeps them, B puts everything back.
-- Parts are mod items (natives confirmed in game 2026-12-12): VEHICLE::_REMOVE_MOD_ITEM_FROM_VEHICLE h,u32-> /
-- _ADD_MOD_ITEM_TO_VEHICLE h,u32,b->. Paint = the item in slot PAINT1: none = black; other colours are the PAINT1 items
-- of cars you came across (their colour: _GET_PURCHASABLE_PAINT_RGB u32,buf,buf,buf->b, as vise-menu calls it).
-- Part of leonida_patrol.luau; the main script calls the returned function once.

return function(M: any)
    local C: any, V: any = M.C, M.V
    local log, hint, call, valid = M.log, M.hint, M.call, M.valid

    C.SHOP_PAINT_SLOT = 0xFDB508CB -- PAINT1
    C.SHOP_PART_PRICE = 50
    C.SHOP_PAINT_PRICE = 400
    C.SHOP_SCAN_S = 1.5 -- one passing car is asked for its paint this often
    -- view: camera place relative to the car (forward, right, up, metres)
    C.SHOP_ROWS = {
        { id = "full", name = "FULL POLICE LOOK", slots = {}, view = { 5.5, 5.0, 2.2 }, info = "Puts every police part on, in the original paint." },
        { id = "bar", name = "ROOF LIGHT BAR", slots = { 0x3B15E7E2 }, view = { 5.5, 4.5, 2.8 }, info = "The blue lights on the roof." },
        { id = "inside", name = "INSIDE LIGHTS", slots = { 0x216993EA }, view = { -6.5, 3.5, 1.7 }, info = "The blue lights behind the windows." },
        { id = "livery", name = "POLICE LIVERY", slots = { 0x805D8F10, 0x8AC08784 }, view = { 1.5, 7.5, 1.5 }, info = "Lettering and stripes." },
        { id = "push", name = "PUSH BAR", slots = { 0x7057084C }, view = { 6.5, 3.0, 1.3 }, info = "The steel bar at the front." },
        { id = "cage", name = "PRISONER CAGE", slots = { 0xD628C6AD }, view = { -4.5, 5.5, 1.9 }, info = "The grid behind the seats." },
        { id = "paint", name = "PAINT", slots = {}, view = { 3.5, 7.0, 1.7 }, info = "Drive around to find more colours." },
    }
    -- what the Montagne patrol car carries: lets a part come back that was taken off before the shop knew it
    C.SHOP_PAINT_ORDER = {}
    for i, name in { "WHITE", "SILVER", "GREY", "BEIGE", "BROWN", "DARK RED", "RED", "ORANGE", "YELLOW", "GREEN", "DARK GREEN",
        "TEAL", "BLUE", "DARK BLUE", "PURPLE", "PINK" } do
        C.SHOP_PAINT_ORDER[name] = i
    end
    C.SHOP_SEED = {
        D879B1C4 = { [0x3B15E7E2] = 0xB7EC0DD7, [0x216993EA] = 0x7CE5ED10, [0x805D8F10] = 0xFEC0D8CA,
            [0x8AC08784] = 0x9D6D6B4C, [0x7057084C] = 0xEB30AAFB, [0xD628C6AD] = 0x009A9996, [0xFDB508CB] = 0x07446F7B },
    }

    -- Parts that differ on street cars of the same model: always use the one seen in game. The Montagne the kit was learned
    -- from carries another interior item (AE17F492) in the cage slot.
    C.SHOP_FIX = { D879B1C4 = { [0xD628C6AD] = 0x009A9996 } }

    -- saved: items per model ("shop_items"), paid look per model ("shop_looks"), colours found ("shop_paints")
    local function saved_table(key: string): any
        local t = vise.storage.get(key)
        return if type(t) == "table" then t else {}
    end
    V.shop_items, V.shop_looks, V.shop_paints = saved_table("shop_items"), saved_table("shop_looks"), saved_table("shop_paints")
    V.shop_kits = saved_table("shop_kits") -- full part list of a real patrol car: short model -> { "SLOT:ITEM", ... }

    local function hex(n: number): string
        return string.format("%08X", n)
    end
    local function short(model: string): string
        return string.upper(string.sub(model, -8))
    end

    local function add(car: string, item: number)
        local ok, err = call("VEHICLE::_ADD_MOD_ITEM_TO_VEHICLE", "h,u32,b->", car, item, false)
        if not ok then
            log("shop: add " .. hex(item) .. " failed: " .. tostring(err))
        end
    end
    local function remove(car: string, item: number)
        local ok, err = call("VEHICLE::_REMOVE_MOD_ITEM_FROM_VEHICLE", "h,u32->", car, item)
        if not ok then
            log("shop: remove " .. hex(item) .. " failed: " .. tostring(err))
        end
    end

    local function item_in(car: string, slot: number): number?
        local ok, item = call("VEHICLE::_GET_CURRENT_MOD_ITEM_IN_SLOT_ON_VEHICLE", "h,u32->u32", car, slot)
        return if ok and type(item) == "number" and item ~= 0 and item ~= 0xFFFFFFFF then item else nil
    end
    -- exactly this item in the slot (nil = empty)
    local function fit(car: string, slot: number, item: number?)
        local now = item_in(car, slot)
        if now == item then
            return
        end
        if now ~= nil then
            remove(car, now)
        end
        if item ~= nil then
            add(car, item)
        end
    end
    -- "SLOT:ITEM" of a learned list
    local function parse(text: any): (number?, number?)
        if type(text) ~= "string" then
            return nil, nil
        end
        return tonumber(string.sub(text, 1, 8), 16), tonumber(string.sub(text, 10, 17), 16)
    end

    -- For the log when the lights of a car from the shop are switched on (2026-12-12: siren sounds, bar stays dark):
    -- what the game says about the parts that carry lights.
    function V.shop_light_log(car: string)
        if not V.shop_touched[car] then
            return
        end
        local out: { string } = {}
        for _, p in { { "bar", 0x3B15E7E2 }, { "sirens_interior", 0x89FF4ACF }, { "interior", 0x216993EA } } do
            local item = item_in(car, p[2])
            local inst = "-"
            if item ~= nil then
                local ok, on = call("VEHICLE::_IS_MOD_INSTALLED_ON_VEHICLE", "h,u32->b", car, item)
                inst = if ok then tostring(on) else "?"
            end
            table.insert(out, string.format("%s=%s installed %s", p[1], if item ~= nil then hex(item) else "none", inst))
        end
        log("shop: light parts: " .. table.concat(out, ", "))
    end

    -- what is fitted on this car: slot -> item
    local function read_car(car: string): { [number]: number }?
        local list = V.installed_mods(car, "shop")
        if list == nil then
            return nil
        end
        local has: { [number]: number } = {}
        for _, e in list do
            has[e[1]] = e[2]
        end
        return has
    end

    -- the known shop items of a model, slot -> item (what the car carries now is learned)
    local function items_of(model: string, has: { [number]: number }): { [number]: number }
        local key = short(model)
        local known: { [number]: number } = {}
        for slot, item in C.SHOP_SEED[key] or {} do
            known[slot] = item
        end
        local fix = C.SHOP_FIX[key] or {}
        local kit = V.shop_kits[key]
        if type(kit) == "table" then
            for _, text in kit do
                local slot, item = parse(text)
                if slot ~= nil and item ~= nil and slot ~= C.SHOP_PAINT_SLOT then
                    known[slot] = item
                end
            end
        end
        local saved = V.shop_items[key]
        if type(saved) ~= "table" then
            saved = {}
            V.shop_items[key] = saved
        end
        for slot_hex, item_hex in saved do
            local slot, item = tonumber(slot_hex, 16), tonumber(item_hex, 16)
            if slot ~= nil and item ~= nil then
                known[slot] = item
            end
        end
        local learned = false
        for _, row in C.SHOP_ROWS do
            for _, slot in row.slots do
                local item = has[slot]
                if item ~= nil and known[slot] ~= item and fix[slot] == nil then
                    known[slot] = item
                    saved[hex(slot)] = hex(item)
                    learned = true
                end
            end
        end
        -- the factory paint is learned once only: later the car may carry a bought colour
        local paint = has[C.SHOP_PAINT_SLOT]
        if known[C.SHOP_PAINT_SLOT] == nil and paint ~= nil then
            known[C.SHOP_PAINT_SLOT] = paint
            saved[hex(C.SHOP_PAINT_SLOT)] = hex(paint)
            learned = true
        end
        if learned then
            vise.storage.set("shop_items", V.shop_items)
        end
        for slot, item in fix do
            known[slot] = item
        end
        return known
    end

    -- ---------------------------------------------------------------------
    -- Colours: learned from the cars around the player
    -- ---------------------------------------------------------------------
    local function colour_name(r: number, g: number, b: number): string
        local hi, lo = math.max(r, g, b), math.min(r, g, b)
        local d = hi - lo
        if hi < 40 then
            return "BLACK"
        end
        if d < 28 or d / hi < 0.14 then
            return if hi > 215 then "WHITE" elseif hi > 150 then "SILVER" else "GREY"
        end
        local h = if hi == r then ((g - b) / d) % 6 elseif hi == g then (b - r) / d + 2 else (r - g) / d + 4
        h *= 60
        if h < 14 or h >= 345 then
            return if hi < 120 then "DARK RED" else "RED"
        elseif h < 45 then
            return if hi < 150 then "BROWN" elseif d / hi < 0.4 then "BEIGE" else "ORANGE"
        elseif h < 70 then
            return if d / hi < 0.4 then "BEIGE" else "YELLOW"
        elseif h < 160 then
            return if hi < 110 then "DARK GREEN" else "GREEN"
        elseif h < 195 then
            return "TEAL"
        elseif h < 255 then
            return if hi < 110 then "DARK BLUE" else "BLUE"
        elseif h < 290 then
            return "PURPLE"
        end
        return "PINK"
    end

    -- ---------------------------------------------------------------------
    -- Police equipment: a spawned car is an ordinary one. The full part list of a real patrol car is learned once per
    -- model from one on the street (an officer drives it, or it has the roof bar) and put on the car in the shop.
    -- ---------------------------------------------------------------------
    -- The game fits parts through a queue, and it never lists about 20 of them as installed although they are on the car
    -- (seen in game 2026-12-12: roof bar and push bar on the car, both "missing"). So a missing entry proves nothing: what
    -- we put on a car is remembered here, car -> { row id = on }. Storage "shop_state" (handles as hex) for script reloads.
    V.shop_state = {} :: { [string]: { [string]: boolean } }
    local state_read = false
    local function read_state() -- not at load time: V.unhex comes later in the main script
        if state_read then
            return
        end
        state_read = true
        for text, st in saved_table("shop_state") do
            local car = if type(text) == "string" then V.unhex(text) else nil
            if car ~= nil and type(st) == "table" and valid(car) then
                V.shop_state[car] = st
            end
        end
    end
    local function set_state(car: string, id: string, on: boolean)
        read_state()
        local st = V.shop_state[car] or {}
        V.shop_state[car] = st
        st[id] = on
    end
    local function save_state()
        local out: { [string]: any } = {}
        for car, st in V.shop_state do
            if valid(car) then
                out[V.hex(car)] = st
            else
                V.shop_state[car] = nil
            end
        end
        vise.storage.set("shop_state", out)
    end
    -- is this row's part on the car? Our own record first, else what the game lists
    local function row_on(car: string, row: any, has: { [number]: number }, known: { [number]: number }): boolean
        read_state()
        local st = V.shop_state[car]
        if st ~= nil and st[row.id] ~= nil then
            return st[row.id]
        end
        for _, slot in row.slots do
            if has[slot] ~= nil and has[slot] == known[slot] then
                return true
            end
        end
        return false
    end
    -- Once (2026-12-12): versions before this one saved "bar off" for cars whose bar the game just did not list, and
    -- learned a list of parts to leave out that held the roof bar and the siren.
    if vise.storage.get("shop_fix") ~= 2 then
        vise.storage.set("shop_fix", 2)
        vise.storage.remove("shop_skip")
        for _, look in V.shop_looks do
            if type(look) == "table" then
                look.off = {}
            end
        end
        vise.storage.set("shop_looks", V.shop_looks)
    end
    V.shop_touched = {} :: { [string]: boolean } -- cars we spawned or changed: never learned from
    C.SHOP_DRESS_PER_TICK = 2 -- every change rebuilds a piece of the car: spread them out (6 made a hitch, 2026-12-12)
    -- Ordinary parts that are swapped for the patrol car's. All other filled slots stay as they are (about 50 trim pieces
    -- that nobody sees): the police parts go into slots that are empty on an ordinary car.
    C.SHOP_SWAP = { [0x5FBD8E4D] = true, [0x85BE39BE] = true, [0x1324C9DA] = true, [0x03BC4FB4] = true, [0x76694229] = true } -- rims, tyres, engine, transmission, armour

    local function learn_kit(car: string)
        local okm, model = call("ENTITY::GET_ENTITY_MODEL", "h->u64", car)
        if not okm or type(model) ~= "string" or not V.police_models[model] or V.shop_kits[short(model)] ~= nil
            or V.shop_touched[car] or car == V.my_car or V.parts_off[car] ~= nil then
            return
        end
        local drv = M.driver_of(car)
        local real = false
        if drv ~= nil then
            local ok, cop = call("PED::_IS_PED_A_COP", "h->b", drv)
            real = ok and cop == true
        else
            real = item_in(car, 0x3B15E7E2) ~= nil
        end
        if not real then
            return
        end
        local list = V.installed_mods(car, "patrol car kit")
        if list == nil or #list < 10 then
            return
        end
        local out: { string } = {}
        for _, e in list do
            table.insert(out, hex(e[1]) .. ":" .. hex(e[2]))
        end
        V.shop_kits[short(model)] = out
        vise.storage.set("shop_kits", V.shop_kits)
        log(string.format("shop: learned the police equipment of %s, %d parts", short(model), #out))
    end

    -- the work to make this car a patrol car: { car, ops = { { add, item } }, at, note }
    function V.shop_dress(car: string, model: string): any
        local job: any = { car = car, ops = {}, at = 1, note = nil, want = {}, pass = 1, rest = 0 }
        local want: { [number]: { [number]: boolean } } = {} -- slot -> items
        local order: { { number } } = {} -- in the order of the learned kit: later parts sit on earlier ones
        local function wish(slot: number, item: number)
            want[slot] = want[slot] or {}
            want[slot][item] = true
            table.insert(order, { slot, item })
        end
        local fix = C.SHOP_FIX[short(model)] or {}
        local kit = V.shop_kits[short(model)]
        local full = type(kit) == "table"
        if full then
            for _, text in kit do
                local slot, item = parse(text)
                if slot ~= nil and item ~= nil and fix[slot] == nil then
                    wish(slot, item)
                end
            end
        elseif C.SHOP_SEED[short(model)] ~= nil then
            for slot, item in C.SHOP_SEED[short(model)] do
                if fix[slot] == nil then
                    wish(slot, item)
                end
            end
        else
            job.note = "Police parts unknown: drive past a patrol car of this type once."
        end
        for slot, item in fix do
            wish(slot, item)
        end
        local list = V.installed_mods(car, "car on show")
        if list == nil then
            job.note = "The equipment of this car cannot be changed."
            return job
        end
        for _, slot in C.MODCMP_KEEP do
            want[slot] = nil -- chassis, wear and dirt stay as they are
        end
        local swap = table.clone(C.SHOP_SWAP)
        for slot in C.SHOP_PAINT_LAYERS do
            swap[slot] = true
        end
        for _, row in C.SHOP_ROWS do
            for _, slot in row.slots do
                swap[slot] = true
            end
        end
        local left = 0
        local has: { [number]: boolean } = {}
        for _, e in list do
            if want[e[1]] ~= nil and not swap[e[1]] then
                if not want[e[1]][e[2]] then
                    left += 1
                end
                want[e[1]] = nil -- filled, and not worth a change
            end
            has[e[2]] = true
            if want[e[1]] ~= nil and not want[e[1]][e[2]] then
                table.insert(job.ops, { false, e[2] }) -- the ordinary part makes room
            end
        end
        job.want, job.slot = {}, {}
        for _, e in order do
            local slot, item = e[1], e[2]
            if want[slot] ~= nil then
                table.insert(job.want, item)
                job.slot[item] = slot
                if not has[item] then
                    table.insert(job.ops, { true, item })
                end
            end
        end
        for _, row in C.SHOP_ROWS do
            for _, slot in row.slots do
                if want[slot] ~= nil then
                    set_state(car, row.id, true)
                end
            end
        end
        save_state()
        log(string.format("shop: dressing %s from %s, %d changes, %d trim parts left alone", short(model),
            if full then "the learned kit" else "the built-in list", #job.ops, left))
        return job
    end

    -- A few parts per tick, then a look at the car. Only paint layers are put on a second time (they need each other);
    -- for other parts "not listed" is normal, see V.shop_state. True when done.
    C.SHOP_DRESS_REST = 20 -- ticks before the parts are counted
    C.SHOP_PAINT_LAYERS = { [0xFDB508CB] = true, [0xC22B0BD3] = true, [0x1FD596CB] = true, [0xDD9E4400] = true, [0xACE68306] = true,
        [0x96853611] = true, [0x7F520968] = true, [0x5A3D8325] = true, [0x05271C29] = true }
    function V.shop_dress_step(job: any): boolean
        for _ = 1, C.SHOP_DRESS_PER_TICK do
            local op = job.ops[job.at]
            if op == nil then
                break
            end
            job.at += 1
            if op[1] then
                add(job.car, op[2])
            else
                remove(job.car, op[2])
            end
        end
        if job.ops[job.at] ~= nil then
            return false
        end
        if #job.ops == 0 then
            return true
        end
        job.rest += 1
        if job.rest < C.SHOP_DRESS_REST then
            return false
        end
        job.rest = 0
        local list = V.installed_mods(job.car, "car on show")
        if list == nil then
            return true
        end
        local has: { [number]: boolean } = {}
        local slot_now: { [number]: number } = {}
        for _, e in list do
            has[e[2]] = true
            slot_now[e[1]] = e[2]
        end
        local again: { any }, names: { string } = {}, {}
        local missing = 0
        for _, item in job.want do
            if not has[item] then
                missing += 1
                if C.SHOP_PAINT_LAYERS[job.slot[item]] then
                    table.insert(again, { true, item })
                end
                if #names < 7 then -- slot:item(what is there instead); a log line holds 256 bytes
                    local now = slot_now[job.slot[item]]
                    table.insert(names, hex(job.slot[item]) .. ":" .. hex(item) .. "(" .. (if now ~= nil then hex(now) else "-") .. ")")
                end
            end
        end
        log(string.format("shop: dressed, try %d: the game lists %d of %d parts%s", job.pass, #job.want - missing, #job.want,
            if #names > 0 then ", not listed " .. table.concat(names, " ") else ""))
        if #again == 0 or job.pass >= 2 then
            return true
        end
        job.ops, job.at, job.pass = again, 1, 2
        return false
    end

    local seen_item: { [number]: boolean } = {}
    local scan_t, scan_i = 0.0, 0
    local rgb = { buffer.create(8), buffer.create(8), buffer.create(8) }
    V.shop_scan_off = false

    local function scan_paint(me: string)
        local cars = M.nearby_vehicles(me)
        if #cars == 0 then
            return
        end
        scan_i = scan_i % #cars + 1
        local car = cars[scan_i]
        if not valid(car) then
            return
        end
        if V.is_police_car(car) then
            learn_kit(car)
            return
        end
        local ok, item = call("VEHICLE::_GET_CURRENT_MOD_ITEM_IN_SLOT_ON_VEHICLE", "h,u32->u32", car, C.SHOP_PAINT_SLOT)
        if not ok or type(item) ~= "number" or item == 0 or item == 0xFFFFFFFF or seen_item[item] then
            return
        end
        seen_item[item] = true
        for _, b in rgb do
            buffer.fill(b, 0, 0)
        end
        local okc, has = pcall(vise.native.call, "VEHICLE::_GET_PURCHASABLE_PAINT_RGB", "u32,buf,buf,buf->b", item, rgb[1], rgb[2], rgb[3])
        if not okc then
            V.shop_scan_off = true
            log("shop: reading colours failed, off for this session: " .. tostring(has))
            return
        end
        if has ~= true then
            return
        end
        local r = math.clamp(buffer.readi32(rgb[1], 0), 0, 255)
        local g = math.clamp(buffer.readi32(rgb[2], 0), 0, 255)
        local b = math.clamp(buffer.readi32(rgb[3], 0), 0, 255)
        local name = colour_name(r, g, b)
        if name == "BLACK" then
            return -- the shop has black already
        end
        for _, p in V.shop_paints do
            if p.name == name then
                return -- one of each colour keeps the list short
            end
        end
        table.insert(V.shop_paints, { name = name, item = hex(item), r = r, g = g, b = b })
        vise.storage.set("shop_paints", V.shop_paints)
        log(string.format("shop: new colour %s (%d, %d, %d) item %08X", name, r, g, b, item))
    end

    function V.shop_scan(me: string, dt: number)
        if V.shop_scan_off or V.show ~= nil then
            return
        end
        scan_t += dt
        if scan_t < C.SHOP_SCAN_S then
            return
        end
        scan_t = 0.0
        local ok, err = pcall(scan_paint, me)
        if not ok then
            V.shop_scan_off = true
            log("shop: colour scan off: " .. tostring(err))
        end
    end

    -- ---------------------------------------------------------------------
    -- The shop on one car
    -- ---------------------------------------------------------------------
    C.SHOP_CHECK_S = 0.5
    local function set_slot(shop: any, slot: number, item: number?)
        fit(shop.car, slot, item)
        shop.want[slot] = item or false
        shop.check, shop.again = C.SHOP_CHECK_S, true
    end

    local function set_part(shop: any, row: any, on: boolean)
        for _, slot in row.slots do
            local item = shop.known[slot]
            if item ~= nil then
                if not on and item_in(shop.car, slot) ~= item then
                    remove(shop.car, item) -- on the car, but not listed by the game
                end
                set_slot(shop, slot, if on then item else nil)
            end
        end
        shop.on[row.id] = on
        set_state(shop.car, row.id, on) -- written to storage only when paid: a script reload here drops the trial changes
    end

    -- paint: index into shop.paints; item nil = black (nothing in the slot)
    local function set_paint(shop: any, at: number)
        set_slot(shop, C.SHOP_PAINT_SLOT, shop.paints[at].item)
        shop.paint = at
    end

    -- a moment after a change: did the car take it? Tried once more, then it is only logged
    local function check_slots(shop: any, dt: number)
        if shop.check == nil then
            return
        end
        shop.check -= dt
        if shop.check > 0 then
            return
        end
        shop.check = nil
        local odd = false
        for slot, item in shop.want do
            local now = item_in(shop.car, slot)
            if (now or false) ~= item then
                odd = true
                log(string.format("shop: slot %s holds %s instead of %s%s", hex(slot), if now ~= nil then hex(now) else "nothing",
                    if item then hex(item) else "nothing", if shop.again then ", once more" else ""))
                if shop.again and (now ~= nil or C.SHOP_PAINT_LAYERS[slot]) then
                    fit(shop.car, slot, item or nil)
                end
            end
        end
        if odd and shop.again then
            shop.check, shop.again = C.SHOP_CHECK_S, false
        else
            shop.want = {}
        end
    end

    -- everything on, original paint?
    local function is_full(shop: any): boolean
        for _, row in shop.rows do
            if #row.slots > 0 and not shop.on[row.id] then
                return false
            end
        end
        return shop.paints[shop.paint].name == "ORIGINAL" or shop.paints[1].name ~= "ORIGINAL"
    end
    local function make_full(shop: any)
        for _, row in shop.rows do
            if #row.slots > 0 and not shop.on[row.id] then
                set_part(shop, row, true)
            end
        end
        if shop.paints[1].name == "ORIGINAL" and shop.paint ~= 1 then
            set_paint(shop, 1)
        end
    end

    function V.shop_start(s: any, car: string, model: string): boolean
        local has = read_car(car)
        if has == nil then
            hint("PATROL CAR SHOP", "This car cannot be changed.", 4)
            return false
        end
        local known = items_of(model, has)
        local shop: any = { car = car, model = model, known = known, at = 1, t = 0.0, msg = nil, msg_t = 0.0, want = {}, check = nil, again = false,
            name = V.shop_offer(model).name, rows = {}, on = {}, base = {}, paints = {}, paint = 0, base_paint = 0 }
        for _, row in C.SHOP_ROWS do
            local can, on = #row.slots == 0, row_on(car, row, has, known)
            for _, slot in row.slots do
                can = can or known[slot] ~= nil
            end
            if can then
                table.insert(shop.rows, row)
                shop.on[row.id], shop.base[row.id] = on, on
            end
        end
        local factory, now = known[C.SHOP_PAINT_SLOT], has[C.SHOP_PAINT_SLOT]
        if factory ~= nil then
            table.insert(shop.paints, { name = "ORIGINAL", item = factory })
        end
        table.insert(shop.paints, { name = "BLACK", item = nil })
        -- the colours you found: white to grey first, then around the colour wheel
        local found = table.clone(V.shop_paints)
        table.sort(found, function(a: any, b: any): boolean
            local ra, rb = C.SHOP_PAINT_ORDER[a.name] or 99, C.SHOP_PAINT_ORDER[b.name] or 99
            return if ra ~= rb then ra < rb else a.item < b.item
        end)
        for _, p in found do
            local item = tonumber(p.item, 16)
            if item ~= nil and item ~= factory then
                table.insert(shop.paints, { name = p.name, item = item, r = p.r, g = p.g, b = p.b })
            end
        end
        for i, p in shop.paints do
            if p.item == now then
                shop.paint = i
                break
            end
        end
        if shop.paint == 0 then
            table.insert(shop.paints, { name = "CURRENT", item = now })
            shop.paint = #shop.paints
        end
        shop.base_paint = shop.paint
        s.shop = shop
        V.show_aim(s, car, shop.rows[1].view)
        log(string.format("shop: open, model %s, %d rows, %d paints", model, #shop.rows, #shop.paints))
        return true
    end

    local function changed(shop: any, row: any): boolean
        if row.id == "full" then
            return false -- its parts are counted one by one
        end
        if row.id == "paint" then
            return shop.paint ~= shop.base_paint
        end
        return shop.on[row.id] ~= shop.base[row.id]
    end
    local function price(row: any): number
        return if row.id == "paint" then C.SHOP_PAINT_PRICE else C.SHOP_PART_PRICE
    end
    local function total(shop: any): number
        local n = 0
        for _, row in shop.rows do
            if changed(shop, row) then
                n += price(row)
            end
        end
        return n
    end
    local function value_of(shop: any, row: any): string
        if row.id == "paint" then
            return shop.paints[shop.paint].name
        elseif row.id == "full" then
            return if is_full(shop) then "ON" else "OFF"
        end
        return if shop.on[row.id] then "ON" else "OFF"
    end

    -- everything that was not paid for goes back
    function V.shop_revert(s: any)
        local shop = s.shop
        s.shop = nil
        if shop == nil or not valid(shop.car) then
            return
        end
        for _, row in shop.rows do
            if #row.slots > 0 and changed(shop, row) then
                set_part(shop, row, shop.base[row.id])
            end
        end
        if shop.paint ~= shop.base_paint then
            set_paint(shop, shop.base_paint)
        end
        log("shop: closed, nothing kept")
    end

    local function pay(me: string, s: any, shop: any)
        local sum = total(shop)
        if sum == 0 then
            s.shop = nil
            V.take_show_car(me, s) -- nothing to pay: the car is yours as it is
            return
        end
        if V.pay < sum then
            shop.msg, shop.msg_t = string.format("Not enough duty pay: $%d missing.", sum - V.pay), 4.0
            return
        end
        if not V.charge(sum, "Patrol car shop") then
            return
        end
        local off: { string } = {}
        for _, row in shop.rows do
            if #row.slots > 0 and not shop.on[row.id] then
                table.insert(off, row.id)
            end
        end
        local p = shop.paints[shop.paint]
        local paint = if p.item ~= nil then hex(p.item) else "black"
        V.shop_looks[short(shop.model)] = { off = off, paint = paint }
        save_state()
        vise.storage.set("shop_looks", V.shop_looks)
        log(string.format("shop: paid $%d, off: %s, paint %s", sum, table.concat(off, " "), paint))
        s.shop = nil
        V.take_show_car(me, s)
    end

    -- the paid look on another car of the model (the garage brings you one)
    function V.shop_apply(car: string)
        local okm, model = call("ENTITY::GET_ENTITY_MODEL", "h->u64", car)
        local look = if okm and type(model) == "string" then V.shop_looks[short(model)] else nil
        if type(look) ~= "table" then
            return
        end
        local has = read_car(car)
        if has == nil then
            return
        end
        V.shop_touched[car] = true
        local known = items_of(model, has)
        local off: { [string]: boolean } = {}
        for _, id in look.off or {} do
            off[id] = true
        end
        for _, row in C.SHOP_ROWS do
            local on = not off[row.id]
            if #row.slots > 0 and row_on(car, row, has, known) ~= on then
                for _, slot in row.slots do
                    if on and known[slot] ~= nil then
                        fit(car, slot, known[slot])
                    elseif not on then
                        if has[slot] ~= nil then
                            remove(car, has[slot])
                        end
                        if known[slot] ~= nil and known[slot] ~= has[slot] then
                            remove(car, known[slot])
                        end
                    end
                end
                set_state(car, row.id, on)
            end
        end
        save_state()
        if look.paint == "black" then
            fit(car, C.SHOP_PAINT_SLOT, nil)
        elseif type(look.paint) == "string" then
            local item = tonumber(look.paint, 16)
            if item ~= nil then
                fit(car, C.SHOP_PAINT_SLOT, item)
            end
        end
        log("shop: your look is on the car")
    end

    -- one tick of the open shop (called by the showroom)
    function V.shop_step(me: string, dt: number, s: any)
        local shop = s.shop
        shop.t += dt
        if shop.msg ~= nil then
            shop.msg_t -= dt
            if shop.msg_t <= 0 then
                shop.msg = nil
            end
        end
        if not valid(shop.car) or M.driver_of(shop.car) ~= nil then
            V.close_showroom(false)
            hint("PATROL CAR SHOP", "The car was driven away.", 4)
            return
        end
        check_slots(shop, dt)
        if shop.t < C.SHOW_INPUT_DELAY_S then
            return
        end
        local inp = vise.input
        local up = inp.pad_just_pressed("DPAD_UP") or inp.just_pressed("UP")
        local down = inp.pad_just_pressed("DPAD_DOWN") or inp.just_pressed("DOWN")
        local left = inp.pad_just_pressed("DPAD_LEFT") or inp.just_pressed("LEFT")
        local right = inp.pad_just_pressed("DPAD_RIGHT") or inp.just_pressed("RIGHT")
        local press = inp.pad_just_pressed("A") or inp.just_pressed("ENTER")
        if up or down then
            local n = #shop.rows
            shop.at = if down then shop.at % n + 1 else (shop.at - 2) % n + 1
            V.show_aim(s, shop.car, shop.rows[shop.at].view)
        elseif press or left or right then
            local row = shop.rows[shop.at]
            shop.msg = nil
            if row.id == "full" then
                if is_full(shop) then
                    shop.msg, shop.msg_t = "Everything is on already.", 3.0
                else
                    make_full(shop)
                end
            elseif row.id == "paint" then
                local n = #shop.paints
                set_paint(shop, if left then (shop.paint - 2) % n + 1 else shop.paint % n + 1)
            else
                set_part(shop, row, not shop.on[row.id])
            end
        elseif inp.pad_just_pressed("X") or inp.just_pressed("SPACE") then
            pay(me, s, shop)
        elseif inp.pad_just_pressed("B") or inp.just_pressed("BACKSPACE") then
            local car = shop.car
            V.shop_revert(s)
            s.t = 0 -- the same press must not close the showroom too
            V.show_aim(s, car)
        end
    end

    -- ---------------------------------------------------------------------
    -- The panel (game font; the game draws at most ~360 sprites a frame)
    -- ---------------------------------------------------------------------
    function V.draw_shop_kit(shop: any)
        local UI = V.UI
        local Draw = UI.draw
        local H = Draw.height()
        local x, w = 70, 540
        local ink, white = { 16, 20, 28, 1 }, { 255, 255, 255, 1 }
        local function text(t: string, tx: number, ty: number, cap: number, color: any, align: string?, plain: boolean?)
            local face = if plain then "plain" else "condensed"
            UI.text(t, tx, ty, { size = Draw.cap_size(cap, face), face = face, capline = true,
                tracking = if plain then 0 else 0.8, color = color, align = align or "left" })
        end
        Draw.rect(0, 0, x + w + 20, H, { 12, 16, 24, 0.9 })
        Draw.shape("fade_right", x + w + 20, 0, 120, H, { 12, 16, 24, 0.9 })
        V.draw_chip("PATROL CAR SHOP", x, 110, 14, C.HUD_CHIP_BLUE, false)
        text(shop.name, x, 168, 34, white)
        local y = 250
        for i, row in shop.rows do
            local here = i == shop.at
            if here then
                Draw.rect(x - 16, y, w + 32, 64, white)
            end
            local col = if here then ink else white
            local value = value_of(shop, row)
            text(row.name, x, y + 22, 20, col)
            text(value, x + w, y + 22, 20, col, "right")
            local p = shop.paints[shop.paint]
            if row.id == "paint" and p.r ~= nil then
                local vw = Draw.measure(value, Draw.cap_size(20, "condensed"), "condensed", 0.8)
                Draw.rect(x + w - vw - 40, y + 20, 26, 24, { p.r, p.g, p.b, 1 })
            end
            if changed(shop, row) then
                text(string.format("$%d", price(row)), x + 330, y + 22, 20, if here then { 36, 80, 184, 1 } else { 169, 193, 255, 1 }, "right")
            end
            y += 68
        end
        text(shop.msg or shop.rows[shop.at].info, x, y + 26, 14, if shop.msg ~= nil then { 255, 190, 120, 1 } else C.HUD_SOFT, "left", true)
        text(string.format("TOTAL $%d", total(shop)), x, H - 220, 24, white)
        text(string.format("YOU HAVE $%d", V.pay), x + w, H - 217, 18, { 139, 224, 166, 1 }, "right")
        local px = x
        for _, p in { { key = "shop_change", label = "Change" }, { key = "shop_pay", label = if total(shop) == 0 then "Take the car" else "Pay and take" }, { key = "shop_back", label = "Back" } } do
            px += V.draw_prompt(p, px, H - 160, 30) + 34
        end
    end

    -- plain overlay version, only when the game-font HUD is off
    function V.draw_shop_plain(shop: any)
        vise.ui.draw_rect(40, 120, 460, 90 + #shop.rows * 26, 0.03, 0.04, 0.055, 0.88, 8)
        vise.ui.draw_text(60, 132, "PATROL CAR SHOP   " .. shop.name, 1, 1, 1, 1)
        for i, row in shop.rows do
            vise.ui.draw_text(60, 136 + i * 26, (if i == shop.at then "> " else "   ") .. row.name .. ": " .. value_of(shop, row), 1, 1, 1, 1)
        end
        vise.ui.draw_text(60, 140 + (#shop.rows + 1) * 26, shop.msg or string.format("Total $%d of $%d   A change   X pay / take   B back", total(shop), V.pay), 1, 1, 1, 1)
    end
end
