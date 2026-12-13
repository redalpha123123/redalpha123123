-- Leonida Patrol: what people say and how they behave when they are stopped.
-- Every person gets a personality (polite, annoyed, panicked, cocky, tired, chatty,
-- drunk) the first time they talk. It colours every answer. A person who lies tells
-- a different story when asked twice; an honest one sticks to it. More questions than
-- before, answers drawn from bigger pools, an opening line when a person on foot stops,
-- and a chance that a guilty person on foot runs (see lib/leonida_patrol_foot.luau).
-- Replaces V.answer (checks module) and V.foot_answer (foot module); loaded after both.

type Record = any

return function(M: any)
    local C: any, V: any = M.C, M.V
    local pick, rand, log = M.pick, M.rand, M.log

    -- ---------------------------------------------------------------------
    -- Personalities
    -- ---------------------------------------------------------------------
    C.PERSONAS = {
        polite = {
            pre = { "", "", "Of course, officer. ", "Yes sir. ", "Sure thing. " },
            tell = { "" },
            open = { "Yes, officer? Can I help you?", "Evening, officer.", "Good evening. Is something wrong?" },
            flee = 0.6,
        },
        annoyed = {
            pre = { "Seriously? ", "Ugh. ", "Come on... ", "Are we really doing this? ", "" },
            tell = { " (rolls their eyes)", " (crosses their arms)", "" },
            open = { "What now?", "Is there a problem?", "I've got places to be, officer." },
            flee = 0.9,
        },
        panicked = {
            pre = { "I-I... ", "Oh god, ", "Please, ", "Um, uh, ", "" },
            tell = { " (hands are shaking)", " (voice cracks)", " (keeps looking around)", " (sweating)" },
            open = { "I didn't do anything! ...I swear.", "Oh no. Oh no, no, no.", "Is this about... no, it can't be." },
            flee = 1.6,
        },
        cocky = {
            pre = { "Heh. ", "Look, pal, ", "Relax, officer. ", "You know who I am? No? ", "" },
            tell = { " (smirks)", " (leans back)", " (shrugs)" },
            open = { "Something I can do for you?", "You got a problem with me?", "Make it quick." },
            flee = 0.8,
        },
        tired = {
            pre = { "*sighs* ", "Long day... ", "Honestly? ", "Mm. ", "" },
            tell = { " (rubs their eyes)", " (yawns)", "" },
            open = { "What is it?", "Make it quick, please.", "Yeah? What's going on?" },
            flee = 0.3,
        },
        chatty = {
            pre = { "Oh, ", "So, funny story, ", "Well, ", "You see, ", "" },
            tell = { "", "" },
            tail = { " Anyway, how's your night, officer?", " Nice weather tonight, huh?", " I talk a lot when I'm nervous, sorry.",
                "", "" },
            open = { "Hey officer! Great evening, isn't it?", "Oh hi! I was just thinking about you guys. Not like that!" },
            flee = 0.5,
        },
        drunk = {
            pre = { "Hic- ", "Heey officer... ", "Shhh, ", "Ahh, ", "" },
            tell = { " (sways, slurs)", " (leans on something)", " (laughs at nothing)" },
            open = { "Heeey... officer...", "Whoa. Hi there.", "Is it... is it that late already?" },
            flee = 0.5,
        },
    }

    local function persona_of(r: Record): string
        if r.persona ~= nil and C.PERSONAS[r.persona] ~= nil then
            return r.persona
        end
        local p: string
        if r.bac ~= nil and r.bac >= 0.05 and rand() < 0.7 then
            p = "drunk"
        else
            local nervous = r.nervous == true
            local bag = {
                { "polite", 0.24 }, { "annoyed", 0.18 }, { "panicked", if nervous then 0.30 else 0.06 },
                { "cocky", 0.14 }, { "tired", 0.12 }, { "chatty", 0.12 },
            }
            local total = 0.0
            for _, e in bag do
                total += e[2]
            end
            local roll = rand() * total
            p = "polite"
            for _, e in bag do
                roll -= e[2]
                if roll < 0 then
                    p = e[1]
                    break
                end
            end
        end
        r.persona = p
        return p
    end
    V.persona_of = persona_of

    -- wraps an answer in the person's manner
    local function style(r: Record, text: string): string
        local P = C.PERSONAS[persona_of(r)]
        local out = pick(P.pre) .. text
        if P.tail ~= nil then
            out ..= pick(P.tail)
        end
        local tell = pick(P.tell)
        if tell == "" and r.nervous and rand() < 0.5 then
            tell = " (avoids eye contact)"
        end
        return out .. tell
    end

    -- what the person said before about `key`; an honest person repeats it, a liar
    -- often tells something else (the officer can catch that)
    local function memo(r: Record, key: string, pool: { string }): (string, boolean)
        r.said = r.said or {}
        local prev = r.said[key]
        if prev ~= nil and (r.honest or rand() < 0.35) then
            return prev, false
        end
        local choice = pick(pool)
        for _ = 1, 4 do
            if choice ~= prev then
                break
            end
            choice = pick(pool)
        end
        r.said[key] = choice
        return choice, prev ~= nil and choice ~= prev
    end

    local SLIP = " (hesitates, the story changes)"

    -- ---------------------------------------------------------------------
    -- Car stops
    -- ---------------------------------------------------------------------
    C.QUESTIONS = {
        "Do you know why I stopped you?",
        "Where are you headed?",
        "Have you been drinking tonight?",
        "Anything illegal in the car?",
        "Is this your car?",
        "Where are you coming from?",
        "Who were you with tonight?",
        "Are you sure about that?",
    }

    local DEST = { "Just heading home.", "Going to work.", "Picking up a friend.", "Grabbing some food.", "To the gym.",
        "My sister's place.", "To the store, we're out of milk.", "Meeting someone downtown.", "The late shift starts soon.",
        "Nowhere in particular, just driving." }
    local FROM = { "From work.", "From a friend's place.", "The gym.", "I was at dinner.", "From my parents' house.",
        "A restaurant downtown.", "The beach.", "I was visiting someone.", "Church, believe it or not.",
        "From the mall." }
    local WITH = { "Nobody, just me.", "A couple of friends.", "My girlfriend.", "Coworkers.", "My brother.",
        "Nobody you know.", "My kid was with me earlier.", "A guy from work." }
    local WHY_NO = { "No idea, officer.", "Was I speeding?", "I didn't do anything wrong.",
        "Is it my taillight? It's been acting up.", "I honestly have no clue.", "Did I miss a sign?",
        "Is something wrong with the car?", "Everyone was driving like that." }
    local WHY_YES = { "Yeah... I know, I messed up.", "The light was already red. I know.",
        "I saw your lights too late, sorry.", "Probably the way I was driving, yeah." }
    local DRINK_YES = { "A couple of beers.", "Two... maybe three drinks.", "Just wine with dinner.", "A few at a friend's place." }
    local DRINK_NO = { "No, nothing, I swear.", "Just water.", "Not a drop.", "I'm the designated driver tonight." }
    local DRINK_LITE = { "One beer with dinner, hours ago.", "A glass of wine, long ago.", "A beer, around lunch." }
    local DRINK_CLEAN = { "No, officer.", "Never when I drive.", "Only coffee.", "I don't drink." }
    local NOTHING = { "No, nothing.", "Check if you want, there is nothing.", "Of course not.", "What? No." }
    local OWN_YES = { "Yes, it's mine.", "Yes. The registration is in the glove box.", "Yes, I've had it for years.",
        "It's mine, why?" }
    local OWN_STOLEN_HONEST = { "It's... a friend's car.", "I borrowed it. Sort of.", "It's my cousin's. He said it's fine." }
    local OWN_STOLEN_LIE = { "Yeah, it's mine.", "Of course it's mine.", "Bought it last year." }

    function V.answer(r: Record, kind: any, q: number): string
        r.said = r.said or {}
        local text: string
        local slip = false
        if q == 1 then
            if kind.violation and r.honest then
                text = pick(WHY_YES)
            else
                text = pick(WHY_NO)
            end
        elseif q == 2 then
            text, slip = memo(r, "dest", DEST)
        elseif q == 3 then
            if r.bac >= 0.05 then
                text = pick(if r.honest then DRINK_YES else DRINK_NO) .. " (slurred speech, smells of alcohol)"
            elseif r.bac > 0 then
                text = pick(DRINK_LITE)
            else
                text = pick(DRINK_CLEAN)
            end
        elseif q == 4 then
            local item = r.contraband or r.carry
            if item ~= nil and r.honest then
                text = pick({ "...there's %s.", "Okay, okay. %s. It's not mine.", "I should tell you: %s in there." })
                text = string.format(text, item.text)
            else
                text = pick(NOTHING)
            end
        elseif q == 5 then
            if r.stolen then
                text = pick(if r.honest then OWN_STOLEN_HONEST else OWN_STOLEN_LIE) .. " (cannot name the owner)"
            else
                text = pick(OWN_YES)
            end
        elseif q == 6 then
            text, slip = memo(r, "from", FROM)
        elseif q == 7 then
            text, slip = memo(r, "with", WITH)
        else
            -- "Are you sure about that?" asks the last question again
            local last = r.last_q
            if last == nil or last == 8 then
                text = "Sure about what?"
            elseif r.honest or rand() < 0.5 then
                text = pick({ "Yes, I'm sure.", "Yes. Why do you keep asking?", "I told you already." })
            else
                -- a liar wavers: the memo draws a new story for destination / origin / company
                local key = if last == 2 then "dest" elseif last == 6 then "from" elseif last == 7 then "with" else nil
                if key ~= nil then
                    r.said[key] = nil
                    local pool = if key == "dest" then DEST elseif key == "from" then FROM else WITH
                    text = "...Actually, " .. pick(pool)
                    slip = true
                else
                    text = pick({ "Yes, I'm sure.", "Yeah. Yeah, I think so." }) .. " (looks away)"
                end
            end
        end
        if q ~= 8 then
            r.last_q = q
        end
        return style(r, text) .. (if slip then SLIP else "")
    end

    -- ---------------------------------------------------------------------
    -- People on foot
    -- ---------------------------------------------------------------------
    C.FOOT_QUESTIONS = {
        "What are you doing here?",
        "Have you been drinking?",
        "Did you take anything from a store?",
        "Anything illegal on you?",
        "Where do you live?",
        "Did you see what happened here?",
        "Are you sure about that?",
    }

    local DOING = {
        default = { "Nothing, officer.", "Just walking.", "Minding my own business.", "Going to meet a friend.",
            "Waiting for the bus.", "Getting some air." },
        suspicious = { "Just waiting for a friend.", "Looking for my car.", "Taking a walk.", "I lost my keys around here.",
            "Is it a crime to stand here?" },
        disturbance_honest = { "That guy started it, I'm just standing up for myself.", "They were asking for it.",
            "Okay, I raised my voice. I'm sorry." },
        disturbance = { "I wasn't shouting. That's just how I talk.", "Nothing happened here.", "Ask them, not me." },
        drunk = { "Just enjoying the night.", "I'm going home. Eventually.", "Having a good time, that's all." },
        theft = { "Shopping. Like everyone else.", "I just came out of the store.", "I was looking for something." },
    }
    local STORE_NO = { "No, I didn't take anything.", "Check the cameras, I paid.", "Of course not.", "I only looked around." }
    local STORE_YES = { "...I was going to pay for it.", "It slipped into my bag, I swear.", "Okay. I didn't have the money." }
    local SAW = { "I saw nothing.", "There was shouting, then it went quiet.", "Somebody ran off that way.",
        "I only just got here.", "I don't get involved." }
    local FOOT_LIE_LIVE = { "Around here.", "Not far from here.", "A few blocks over.", "Uh, with a friend at the moment." }

    function V.foot_answer(r: Record, q: number): string
        r.said = r.said or {}
        local text: string
        local slip = false
        if q == 1 then
            local crime = r.crime
            if crime == "disturbance" then
                text = pick(if r.honest then DOING.disturbance_honest else DOING.disturbance)
            elseif crime == "suspicious" then
                text = pick(DOING.suspicious)
            elseif crime == "drunk" then
                text = pick(DOING.drunk)
            elseif crime == "theft" then
                text = pick(DOING.theft)
            else
                text = pick(DOING.default)
            end
        elseif q == 2 then
            if r.bac >= 0.05 then
                text = pick(if r.honest then { "Few drinks at the bar, so what?", "A couple. It's a free country.",
                    "Maybe one too many." } else { "Not a drop.", "Just a soda.", "No." }) .. " (slurred speech, smells of alcohol)"
            else
                text = pick({ "No, officer.", "Only coffee.", "Not tonight.", "No. Why, do I look drunk?" })
            end
        elseif q == 3 then
            if r.carry ~= nil and r.carry.theft then
                text = pick(if r.honest then STORE_YES else STORE_NO)
            else
                text = pick(STORE_NO)
            end
        elseif q == 4 then
            if r.carry ~= nil and r.honest then
                text = pick({ "...I've got %s.", "Okay. %s. Don't make it a big deal.", "In my pocket: %s." })
                text = string.format(text, r.carry.text)
            else
                text = pick({ "No, nothing.", "Search me if you want.", "I'm clean.", "What are you implying?" })
            end
        elseif q == 5 then
            if r.honest ~= false and (r.honest or r.warrant ~= true) then
                text = "I live at " .. tostring(r.address) .. "."
            else
                text, slip = memo(r, "live", FOOT_LIE_LIVE)
            end
        elseif q == 6 then
            text, slip = memo(r, "saw", SAW)
        else
            local last = r.last_q
            if last == nil or last == 7 then
                text = "Sure about what?"
            elseif r.honest or rand() < 0.5 then
                text = pick({ "Yes, I'm sure.", "Yes. Why do you keep asking?", "I told you already." })
            else
                local key = if last == 5 then "live" elseif last == 6 then "saw" else nil
                if key ~= nil then
                    r.said[key] = nil
                    local pool = if key == "live" then FOOT_LIE_LIVE else SAW
                    text = "...Actually, " .. pick(pool)
                    slip = true
                else
                    text = pick({ "Yes, I'm sure.", "Yeah. Yeah, I think so." }) .. " (looks away)"
                end
            end
        end
        if q ~= 7 then
            r.last_q = q
        end
        return style(r, text) .. (if slip then SLIP else "")
    end

    -- the first words of a person on foot who stops for the officer
    function V.opener(r: Record): string
        return pick(C.PERSONAS[persona_of(r)].open)
    end

    -- ---------------------------------------------------------------------
    -- Does a person on foot run? Guilty and scared people do, now and then.
    -- ---------------------------------------------------------------------
    -- readiness to run, 0..0.65 (used by lib/leonida_patrol_mind.luau as the person's stress limit)
    function V.foot_flee_will(r: Record): number
        local guilty = r.carry ~= nil or r.crime_arrest == true or (r.bac ~= nil and r.bac >= C.LEGAL_BAC)
            or r.crime == "disturbance" or r.warrant == true
        local chance = if guilty then 0.3 else 0.03
        if r.warrant == true then
            chance += 0.2
        end
        if r.crime_arrest == true then
            chance += 0.15
        end
        chance *= C.PERSONAS[persona_of(r)].flee
        return math.min(chance, 0.65)
    end

    function V.roll_foot_flee(r: Record): boolean
        local guilty = r.carry ~= nil or r.crime_arrest == true or (r.bac ~= nil and r.bac >= C.LEGAL_BAC)
            or r.crime == "disturbance" or r.warrant == true
        local chance = if guilty then 0.3 else 0.03
        if r.warrant == true then
            chance += 0.2
        end
        if r.crime_arrest == true then
            chance += 0.15
        end
        chance *= C.PERSONAS[persona_of(r)].flee
        local run = rand() < math.min(chance, 0.65)
        log(string.format("foot flee roll: %s, persona %s, chance %.2f", tostring(run), tostring(r.persona), chance))
        return run
    end
end
