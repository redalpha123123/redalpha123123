#!/usr/bin/env python3
"""Checks the unit and ship definitions. Exit code 1 when an error is found.

    python3 tools/check_units.py --map-tools PATH/TO/defilade-ww2/tools/world [--src FILE.json] [--quiet]

--src FILE   check one file of src/models or src/navies on its own (for whoever writes it)
Without --map-tools the checks against the map mod's countries, armies and navies are left out.
"""
import argparse
import json
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build as B  # noqa: E402

HERE = B.HERE
MONTH = re.compile(r"^(19[0-4][0-9])-(0[1-9]|1[0-2])$")
MISSIONS = ["rifles", "mg", "at", "mortar", "recon", "ifv", "tanks", "artillery"]
MISSIONS_ALT = ["sf", "engineers", "apc", "manpads", "grad", "snipers", "atgm", "support"]
TERRAINS = ["plains", "hills", "mountains", "jungle", "desert", "forest", "urban", "marsh"]
TRAITS = {"attack": float, "defence": float, "terrain": dict, "winter": float, "siege": float, "anti_tank": float, "anti_air": float,
          "landing": float, "airborne": bool, "raid": float, "fast": bool, "scout": bool, "riders": bool}
KINDS = ["inf", "big", "gar", "min", "mot", "pz", "arm", "cav", "mil", "mtn"]
OLD = {"rifles": 1.0, "mg": 0.8, "at": 0.9, "mortar": 1.1, "recon": 0.5, "ifv": 2.2, "tank": 3.0, "artillery": 1.6}
OLD_TEMPLATES = {"inf": "rifles 5 mg 1 at 1 mortar 1 artillery 1", "big": "rifles 8 mg 2 at 1 mortar 2 artillery 2", "gar": "rifles 3 mg 1", "min": "rifles 2",
                 "mot": "rifles 4 mg 1 ifv 2 at 1 artillery 1", "pz": "rifles 3 ifv 2 tank 4 at 1 artillery 1", "arm": "rifles 3 tank 2 at 1 artillery 1",
                 "cav": "rifles 4 recon 2 mg 1", "mil": "rifles 5 mg 1", "mtn": "rifles 6 mg 1 mortar 2"}
POWER_BAND = (0.35, 2.1)       # a model's power as a share of its type's
NAME_MAX = 44
SPEC_KEYS = {"gun": str, "armour_mm": (int, float), "speed_kmh": (int, float), "weight_t": (int, float), "crew": int, "calibre_mm": (int, float),
             "range_km": (int, float), "weapons": str, "rockets": str}
SHIP_CLASSES = ["capital", "carrier", "cruiser", "escort", "submarine", "auxiliary"]

errors = []
warnings = []


def err(msg):
    errors.append(msg)


def warn(msg):
    warnings.append(msg)


def months(a, b):
    y, m = int(a[:4]), int(a[5:])
    while "%04d-%02d" % (y, m) <= b:
        yield "%04d-%02d" % (y, m)
        m += 1
        if m > 12:
            y, m = y + 1, 1


def check_units(units):
    t = B.types(units)
    for k in B.CLASSES:
        if k not in t or t[k]["class"] != k:
            err("units.json: the base type %s of class %s is missing" % (k, k))
        elif abs(float(t[k]["power"]) - OLD[k]) > 1e-9:
            err("units.json: base type %s must keep power %s" % (k, OLD[k]))
    for k, v in t.items():
        for f in ["name", "class", "group", "power", "men", "cost", "upkeep", "mission", "desc"]:
            if f not in v:
                err("units.json %s: no %s" % (k, f))
        if v.get("class") not in B.CLASSES:
            err("units.json %s: class %r is not one of the 8" % (k, v.get("class")))
            continue
        if v["men"] != B.CLASSES[v["class"]]:
            err("units.json %s: men %s, its class has %d" % (k, v["men"], B.CLASSES[v["class"]]))
        if v["mission"] not in MISSIONS:
            err("units.json %s: mission %r is not sent by the Europe mod" % (k, v["mission"]))
        if "mission_alt" in v and v["mission_alt"] not in MISSIONS_ALT:
            err("units.json %s: mission_alt %r unknown" % (k, v["mission_alt"]))
        if not (0 < float(v["power"]) <= 8 and v["cost"]["supply"] > 0 and v["cost"]["manpower"] == v["men"] and v["upkeep"] >= 1):
            err("units.json %s: power, cost or upkeep out of range" % k)
        for tr, x in v.get("traits", {}).items():
            if tr not in TRAITS:
                err("units.json %s: unknown trait %s" % (k, tr))
            elif TRAITS[tr] is float and not isinstance(x, (int, float)) or TRAITS[tr] is bool and x is not True or TRAITS[tr] is dict and not isinstance(x, dict):
                err("units.json %s: trait %s has the wrong kind of value" % (k, tr))
            if tr == "terrain":
                for ter in x:
                    if ter not in TERRAINS:
                        err("units.json %s: unknown terrain %s" % (k, ter))
        if v.get("needs_model"):
            chain = [k]
            while chain[-1] in t and t[chain[-1]].get("needs_model") and len(chain) < 10:
                chain.append(t[chain[-1]].get("fallback", ""))
            if chain[-1] not in t or t[chain[-1]].get("needs_model"):
                err("units.json %s: its fallback chain %s does not end in a type every country has" % (k, chain))
        elif "fallback" in v:
            err("units.json %s: fallback without needs_model" % k)
    return t


def check_models(models, t, countries, label="models"):
    seen_names = {}
    for k, m in models.items():
        where = "%s %s" % (label, k)
        if not re.match(r"^[a-z0-9_]+$", k):
            err("%s: id must be lower case letters, digits and _" % where)
        for f in ["type", "countries", "name", "power"]:
            if f not in m:
                err("%s: no %s" % (where, f))
        if m.get("type") not in t:
            err("%s: unknown type %r" % (where, m.get("type")))
            continue
        if not isinstance(m.get("countries"), list) or not m["countries"]:
            err("%s: countries must be a list with at least one id" % where)
            continue
        for c in m["countries"]:
            if countries and c not in countries:
                err("%s: unknown country %s" % (where, c))
        if len(set(m["countries"])) != len(m["countries"]):
            err("%s: a country is listed twice" % where)
        for f in ["from", "to"]:
            if f in m and not MONTH.match(str(m[f])):
                err("%s: %s must be YYYY-MM, got %r" % (where, f, m[f]))
        if "from" in m and "to" in m and m["to"] < m["from"]:
            err("%s: to is before from" % where)
        if "to" in m and m["to"] < B.START:
            err("%s: out of service before the game starts" % where)
        if "from" in m and m["from"] > B.END:
            err("%s: from is after %s" % (where, B.END))
        name = str(m.get("name", ""))
        if not name.strip() or len(name) > NAME_MAX:
            err("%s: name empty or longer than %d characters (%d)" % (where, NAME_MAX, len(name)))
        ratio = float(m["power"]) / float(t[m["type"]]["power"])
        if not POWER_BAND[0] <= ratio <= POWER_BAND[1]:
            err("%s: power %s is %.2f of its type's, outside %s" % (where, m["power"], ratio, POWER_BAND))
        for sk, sv in m.get("spec", {}).items():
            if sk not in SPEC_KEYS:
                err("%s: unknown spec field %s" % (where, sk))
            elif not isinstance(sv, SPEC_KEYS[sk]) or isinstance(sv, bool):
                err("%s: spec %s has the wrong kind of value" % (where, sk))
        if t[m["type"]]["class"] in ["tank", "ifv"] and "spec" not in m:
            warn("%s: an armoured vehicle without spec" % where)
        for extra in m:
            if extra not in ["type", "countries", "from", "to", "name", "power", "cost", "upkeep", "spec", "note"]:
                err("%s: unknown field %s" % (where, extra))
        for c in m["countries"]:
            key = (c, m["type"], m.get("from", ""))
            if key in seen_names:
                err("%s: %s already has a %s model from %s (%s)" % (where, c, m["type"], m.get("from", "start"), seen_names[key]))
            seen_names[key] = k
    # no holes: once a country has a model of a type, it has one in every later month
    pairs = {}
    for k, m in models.items():
        if m.get("type") in t and isinstance(m.get("countries"), list):
            for c in m["countries"]:
                pairs.setdefault((c, m["type"]), []).append(k)
    for (c, type_id), ids in sorted(pairs.items()):
        first = min(max(models[k].get("from", B.START), B.START) for k in ids)
        hole = [mo for mo in months(first, B.END) if B.in_service(models, c, type_id, mo) is None]
        if hole:
            last = max(models[k].get("to", "9999-99") for k in ids)
            if last < B.END and all(mo > last for mo in hole):
                if t[type_id].get("needs_model"):
                    warn("%s: %s has no %s after %s" % (label, c, type_id, last))
                continue
            err("%s: %s has no %s in service from %s to %s" % (label, c, type_id, hole[0], hole[-1]))
    return pairs


def available(models, t, country, type_id, month):
    if type_id not in t:
        return False
    if B.in_service(models, country, type_id, month):
        return True
    return not t[type_id].get("needs_model") and t[type_id].get("from", "0000-00") <= month


def resolve(models, t, country, type_id, month):
    """The type a country really gets: the type itself, or the first one down its fallback chain that it has."""
    seen = 0
    while not available(models, t, country, type_id, month) and "fallback" in t[type_id] and seen < 10:
        type_id = t[type_id]["fallback"]
        seen += 1
    return type_id


def power_of(models, t, country, pack, month):
    p = 0.0
    for type_id, n in pack.items():
        type_id = resolve(models, t, country, type_id, month)
        m = B.in_service(models, country, type_id, month)
        p += float(models[m]["power"] if m else t[type_id]["power"]) * n
    return p


def old_power(kind):
    x = OLD_TEMPLATES[kind].split()
    return sum(OLD[x[i]] * int(x[i + 1]) for i in range(0, len(x), 2))


def armies_by_kind(map_tools):
    """[(country, kind, number of armies)] from the map mod's armies.txt."""
    out = {}
    with open(os.path.join(map_tools, "armies.txt"), encoding="utf-8") as f:
        for line in f:
            line = line.strip()
            if not line or line[0] in "#%":
                continue
            c, rest = line.split(":", 1)
            x = rest.split()
            n = 0
            for r in x[1:]:
                r = r.split("=")[0]
                n += int(r.split("*")[1]) if "*" in r else 1
            out[(c.strip(), x[0])] = out.get((c.strip(), x[0]), 0) + n
    return out


def check_templates(tp, models, t, countries, map_tools, quiet):
    for k in KINDS:
        if k not in tp.get("default", {}):
            err("templates.json: default has no %s" % k)
    for c, kinds in tp.items():
        if c.startswith("_") or c == "recruit":
            continue
        if c != "default" and countries and c not in countries:
            err("templates.json: unknown country %s" % c)
        for kind, pack in kinds.items():
            for type_id, n in pack.items():
                if type_id not in t:
                    err("templates.json %s.%s: unknown type %s" % (c, kind, type_id))
                elif not isinstance(n, int) or n < 1:
                    err("templates.json %s.%s: %s needs a whole number above 0" % (c, kind, type_id))
                elif c != "default" and not available(models, t, c, type_id, B.START):
                    err("templates.json %s.%s: %s is not available to %s in %s" % (c, kind, type_id, c, B.START))
    for c, pack in tp.get("recruit", {}).items():
        for type_id in pack:
            if type_id not in t:
                err("templates.json recruit.%s: unknown type %s" % (c, type_id))
            elif c != "default" and not available(models, t, c, type_id, B.START):
                err("templates.json recruit.%s: %s is not available in %s" % (c, type_id, B.START))
            elif c == "default" and t[type_id].get("needs_model"):
                err("templates.json recruit.default: %s needs a model, not every country has one" % type_id)
    if not map_tools:
        return
    rows = []
    total = {}
    for (c, kind), n in sorted(armies_by_kind(map_tools).items()):
        pack = tp.get(c, {}).get(kind, tp["default"].get(kind))
        if pack is None:
            err("templates.json: no template for %s.%s" % (c, kind))
            continue
        for type_id in pack:
            if not available(models, t, c, type_id, B.START):
                got = resolve(models, t, c, type_id, B.START)
                (err if not available(models, t, c, got, B.START) else warn)("templates: %s has no %s in %s, its %s armies get %s instead" % (c, type_id, B.START, kind, got))
        new = power_of(models, t, c, pack, B.START)
        old = old_power(kind)
        total.setdefault(c, [0.0, 0.0])
        total[c][0] += old * n
        total[c][1] += new * n
        rows.append((c, kind, n, old, new))
        if not 0.85 <= new / old <= 1.2:
            warn("templates: %s.%s is %.2f of the old template's power (%.1f -> %.1f)" % (c, kind, new / old, old, new))
    if not quiet:
        print("power of the armies at the start, old 8 types -> new, by country:")
        for c, (o, n) in sorted(total.items(), key=lambda x: -x[1][0])[:30]:
            print("  %s %7.0f -> %7.0f  (%.2f)" % (c, o, n, n / o))
    for c, (o, n) in total.items():
        if not 0.9 <= n / o <= 1.12:
            warn("templates: %s starts with %.2f of its old army power" % (c, n / o))


def check_machines(mc, models, t, countries):
    def mix_ok(where, mix):
        if set(mix) - {"tank", "ifv", "artillery"}:
            err("machines.json %s: classes are tank, ifv, artillery" % where)
        if abs(sum(float(x) for x in mix.values()) - 1.0) > 0.011:
            err("machines.json %s: shares add up to %.3f" % (where, sum(mix.values())))
    mix_ok("mix", mc["mix"])
    mix_ok("allies_mix", mc["allies_mix"])
    for c, row in mc["countries"].items():
        if countries and c not in countries:
            err("machines.json: unknown country %s" % c)
        if "mix" in row:
            mix_ok(c + ".mix", row["mix"])
        for f in ["depot", "reserve", "per_week"]:
            for k, x in row.get(f, {}).items():
                if k not in ["tank", "ifv", "artillery"] or float(x) < 0:
                    err("machines.json %s.%s: bad entry %s" % (c, f, k))
        for cls in ["tank", "ifv"]:
            has = any(B.in_service(models, c, k, B.START) for k in t if t[k]["class"] == cls)
            if not has and (float(row.get("depot", {}).get(cls, 0)) > 0 or float(row.get("reserve", {}).get(cls, 0)) > 0):
                err("machines.json %s: %s machines in the depot, but no %s-class model in %s" % (c, cls, cls, B.START))
            ever = any(c in m["countries"] and t[m["type"]]["class"] == cls for m in models.values())
            if not ever and float(row.get("mix", mc["mix"]).get(cls, 0)) > 0:
                err("machines.json %s: makes %s, but never has a %s-class model" % (c, cls, cls))
        for cls, parts in row.get("split", {}).items():
            if abs(sum(parts.values()) - 1.0) > 0.011:
                err("machines.json %s.split.%s adds up to %.3f" % (c, cls, sum(parts.values())))
            for k in parts:
                if k not in t or t[k]["class"] != cls:
                    err("machines.json %s.split.%s: %s is not a %s type" % (c, cls, k, cls))
    for cls, parts in mc.get("split", {}).items():
        if abs(sum(parts.values()) - 1.0) > 0.011:
            err("machines.json split.%s adds up to %.3f" % (cls, sum(parts.values())))
    if countries:
        for c in countries:
            if c not in mc["countries"]:
                warn("machines.json: no row for %s" % c)


def check_ships(ships):
    s = {k: v for k, v in ships.items() if not k.startswith("_")}
    for k, v in s.items():
        for f in ["name", "class", "ships", "points", "cost_supply", "weeks", "clash", "raid", "escort", "landing", "desc"]:
            if f not in v:
                err("ships.json %s: no %s" % (k, f))
        if v.get("class") not in SHIP_CLASSES:
            err("ships.json %s: unknown class" % k)
        for f in ["from"]:
            if f in v and not MONTH.match(v[f]):
                err("ships.json %s: from must be YYYY-MM" % k)
    return s


def check_navies(navies, s, countries, targets, label="navies.json", built=True):
    for c, n in navies.items():
        if c.startswith("_"):
            continue
        if countries and c not in countries:
            err("%s: unknown country %s" % (label, c))
        if not n.get("ships"):
            err("%s %s: no ships" % (label, c))
            continue
        for k, x in n["ships"].items():
            if k not in s:
                err("%s %s: unknown ship type %s" % (label, c, k))
            elif not isinstance(x, int) or x < 1:
                err("%s %s: %s needs a whole number above 0" % (label, c, k))
            elif "countries" in s[k] and c not in s[k]["countries"]:
                err("%s %s: only %s have %s" % (label, c, s[k]["countries"], k))
        for k, names in n.get("named", {}).items():
            if k not in n["ships"]:
                err("%s %s: names for %s, which it has none of" % (label, c, k))
            elif len(names) != n["ships"][k]:
                err("%s %s: %d names for %d x %s" % (label, c, len(names), n["ships"][k], k))
            if len(set(names)) != len(names):
                err("%s %s: a %s is named twice" % (label, c, k))
        for k in n["ships"]:
            if k in s and s[k]["class"] in ["capital", "carrier"] and k not in n.get("named", {}):
                err("%s %s: its %s have no names" % (label, c, k))
        for b in n.get("building", []):
            if b.get("type") not in s:
                err("%s %s: building an unknown type %r" % (label, c, b.get("type")))
                continue
            if not MONTH.match(str(b.get("due", ""))) or not B.START <= b["due"] <= B.END:
                err("%s %s: %s is due %r" % (label, c, b.get("name"), b.get("due")))
            if s[b["type"]].get("buildable") is False:
                err("%s %s: %s cannot be built" % (label, c, b["type"]))
            if not str(b.get("name", "")).strip():
                err("%s %s: a ship on the slips has no name" % (label, c))
        points = sum(float(s[k]["points"]) * x for k, x in n["ships"].items() if k in s and isinstance(x, int))
        if c in targets and points > 0:
            q = targets[c] / points
            if not 0.8 <= q <= 1.25:
                warn("%s %s: ships add up to %.1f points, the map says %.1f (quality %.2f)" % (label, c, points, targets[c], q))
    for c in targets:
        if c not in navies:
            err("%s: no navy for %s (%.1f points in navies.txt)" % (label, c, targets[c]))


def check_air(air, countries):
    for k in ["rockets", "bomb", "missile", "shahed"]:
        if k not in air.get("weapons", {}):
            err("air.json: no weapon %s" % k)
            continue
        w = air["weapons"][k]
        for f in ["tier", "name", "supply", "loss", "stores", "roads", "stopped"]:
            if f not in w:
                err("air.json %s: no %s" % (k, f))
    for k, m in air.get("models", {}).items():
        if m.get("weapon") not in air.get("weapons", {}):
            err("air.json model %s: unknown weapon" % k)
        for c in m.get("countries", []):
            if countries and c not in countries:
                err("air.json model %s: unknown country %s" % (k, c))
        for f in ["from", "to"]:
            if f in m and not MONTH.match(str(m[f])):
                err("air.json model %s: %s must be YYYY-MM" % (k, f))
        if not str(m.get("name", "")).strip() or len(m["name"]) > NAME_MAX:
            err("air.json model %s: name empty or too long" % k)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--map-tools", default="")
    ap.add_argument("--src", default="")
    ap.add_argument("--quiet", action="store_true")
    a = ap.parse_args()
    countries = B.country_names(a.map_tools)
    targets = B.navy_targets(a.map_tools)
    t = check_units(B.read(os.path.join(HERE, "units.json")))
    s = check_ships(B.read(os.path.join(HERE, "ships.json")))
    if a.src:
        d = B.read(a.src)
        if "models" in d:
            check_models(d["models"], t, countries, os.path.basename(a.src))
            print("%d models in %s" % (len(d["models"]), a.src))
        else:
            check_navies(d, s, countries, {k: v for k, v in targets.items() if k in d}, os.path.basename(a.src))
            for c, n in d.items():
                if not c.startswith("_") and c in targets and n.get("ships"):
                    p = sum(float(s[k]["points"]) * x for k, x in n["ships"].items() if k in s)
                    print("  %s %6.1f points, the map has %6.1f (quality %.2f)" % (c, p, targets[c], targets[c] / p))
    else:
        models = B.read(os.path.join(HERE, "models.json"))["models"]
        check_models(models, t, countries)
        for name, fn in [("templates.json", lambda d: check_templates(d, models, t, countries, a.map_tools, a.quiet)),
                         ("machines.json", lambda d: check_machines(d, models, t, countries)),
                         ("navies.json", lambda d: check_navies(d, s, countries, targets)),
                         ("air.json", lambda d: check_air(d, countries))]:
            path = os.path.join(HERE, name)
            if os.path.exists(path):
                fn(B.read(path))
            else:
                err("%s is missing" % name)
        if not a.quiet:
            print("%d unit types, %d models, %d ship types" % (len(t), len(models), len(s)))
    for w in warnings:
        print("warning: " + w)
    for e in errors:
        print("ERROR: " + e)
    print("%d errors, %d warnings" % (len(errors), len(warnings)))
    sys.exit(1 if errors else 0)


if __name__ == "__main__":
    main()
