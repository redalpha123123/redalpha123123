"""Small words to write events with. See mod/ww2_world/core/gc_events.gd and gc_total.gd for what the effects do."""
EVENTS = []


def week(y, m, w=1):
    """The turn of a week: turn 1 is the first week of September 1939, a month has four weeks."""
    return (y - 1939) * 48 + (m - 9) * 4 + w


def ev(id, who, title, text, options, frm=None, to=None, when=(), chance=1.0, chain=False, region=None, pool=None, repeat=None):
    e = {"id": id, "country": who, "title": title, "text": " ".join(text.split()), "options": options, "when": list(when)}
    if frm:
        e["when"].insert(0, {"turn": frm})
    if to:
        e["when"].insert(0, {"turn": to, "op": "<="})
    if chain:
        e["chain_only"] = True
    elif who != "ANY":
        e["spine"] = True
    e["chance"] = chance
    if region:
        e["region"] = region
    if pool:
        e["pool"] = pool
    if repeat:
        e["repeat"] = repeat
    EVENTS.append(e)


def opt(text, ai, *effects, after="", odds=None):
    o = {"text": text, "ai": ai, "effects": list(effects)}
    if after:
        o["after"] = " ".join(after.split())
    if odds:
        o["outcomes"] = [{"chance": c, "text": " ".join(t.split()), "effects": list(fx)} for c, t, *fx in odds]
    return o


def fx(do, **k):
    if "for_good" not in k and do == "cede":
        k["for_good"] = False
    return {("from" if a == "frm" else "in" if a == "in_" else a): b for a, b in {"do": do, **k}.items()}


def stat(name, add, of="THIS"):
    return {"do": "stat", "stat": name, "add": add, "of": of}


def support(add, of="THIS"):
    return stat("war_support", add, of)


def stability(add, of="THIS"):
    return stat("stability", add, of)


def supply(add, of="THIS"):
    return stat("supply", add, of)


def men(add, of="THIS"):
    return stat("manpower", add, of)


def then(id, weeks=1):
    return {"do": "event", "id": id, "in": weeks}


def flag(x):
    return {"do": "flag", "set": x}


def war(a, b):
    return {"war": [a, b]}


def peace(a, b):
    return {"peace": [a, b]}


def alive(x):
    return {"alive": x}


def dead(x):
    return {"dead": x}


def has(x):
    return {"flag": x}


def hasnt(x):
    return {"no_flag": x}


def holds(region, who="THIS"):
    return {"owner": region, "is": who}


def share(who, op, value):
    return {"share": who, "op": op, "value": value}


def bloc(of, name):
    return {"bloc": name, "of": of}


def either(*c):
    return {"any": list(c)}
