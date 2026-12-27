#!/usr/bin/env python3
"""Builds models.json, navies.json and ROSTER.md from src/.

    python3 tools/build.py [--map-tools PATH/TO/defilade-ww2/tools/world]

src/models/*.json   {"models": {id: {type, countries, from, to, name, power, spec, note}}}
src/navies/*.json   {COUNTRY: {ships: {type: n}, named: {type: [names]}, building: [{type, name, due}], note}}
"""
import argparse
import glob
import json
import os
import sys

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CLASSES = {"rifles": 50, "mg": 30, "at": 30, "mortar": 40, "recon": 40, "ifv": 30, "tank": 30, "artillery": 40}
END = "1945-12"
START = "1939-09"
GREAT = ["DEU", "ITA", "JPN", "GBR", "FRA", "SOV", "USA", "CHI"]


def read(path):
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def write(path, data):
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write(data)


def types(units):
    return {k: v for k, v in units.items() if not k.startswith("_")}


def country_names(map_tools):
    """{id: name} from the map mod's countries.txt, in its order."""
    out = {}
    if not map_tools:
        return out
    with open(os.path.join(map_tools, "countries.txt"), encoding="utf-8") as f:
        for line in f:
            if line.strip() and not line.startswith("#"):
                x = line.rstrip("\n").split("|")
                out[x[0]] = x[1]
    return out


def navy_targets(map_tools):
    out = {}
    if not map_tools:
        return out
    with open(os.path.join(map_tools, "navies.txt"), encoding="utf-8") as f:
        for line in f:
            if line.strip() and not line.startswith("#"):
                x = line.split()
                out[x[0]] = float(x[1])
    return out


def load_models():
    out = {}
    origin = {}
    for path in sorted(glob.glob(os.path.join(HERE, "src", "models", "*.json"))):
        d = read(path)
        for k, v in d.get("models", {}).items():
            if k in out:
                sys.exit("model id %s is in both %s and %s" % (k, origin[k], os.path.basename(path)))
            out[k] = v
            origin[k] = os.path.basename(path)
    return out


def priced(model, t):
    """cost and upkeep of a model from its power, by the rule in README.md."""
    ratio = float(model["power"]) / float(t["power"])
    supply = int(round(float(t["cost"]["supply"]) * ratio ** 1.25 / 5.0)) * 5
    return {"supply": max(5, supply), "manpower": t["cost"]["manpower"]}, max(1, int(round(float(t["upkeep"]) * ratio)))


def in_service(models, country, type_id, month):
    """The model a country fields of a type in a month, or None."""
    best = None
    for k, m in models.items():
        if m["type"] != type_id or country not in m["countries"]:
            continue
        if m.get("from", "0000-00") > month or ("to" in m and month > m["to"]):
            continue
        if best is None or (m.get("from", "0000-00"), float(m["power"])) > (models[best].get("from", "0000-00"), float(models[best]["power"])):
            best = k
    return best


def line_json(d, order):
    """One model on one line, keys in a fixed order."""
    keys = [k for k in order if k in d] + [k for k in d if k not in order]
    return "{" + ", ".join("%s: %s" % (json.dumps(k), json.dumps(d[k], ensure_ascii=False)) for k in keys) + "}"


def build_models(units):
    t = types(units)
    src = load_models()
    rows = []
    for k, m in src.items():
        if m.get("type") not in t:
            sys.exit("model %s: unknown type %r" % (k, m.get("type")))
        m = dict(m)
        m["cost"], m["upkeep"] = priced(m, t[m["type"]])
        rows.append((k, m))
    type_order = list(t)
    rows.sort(key=lambda x: (x[1]["countries"][0], type_order.index(x[1]["type"]), x[1].get("from", ""), x[0]))
    order = ["type", "countries", "from", "to", "name", "power", "cost", "upkeep", "spec", "note"]
    note = ("National, dated equipment for the unit types of units.json. For (country, type, month) the model with the latest 'from' "
            "that is still in service wins and replaces the type's name, power, cost and upkeep; see README.md. Built by tools/build.py from src/models.")
    out = "{\n  \"_note\": %s,\n  \"models\": {\n" % json.dumps(note)
    out += ",\n".join("    %s: %s" % (json.dumps(k), line_json(m, order)) for k, m in rows)
    out += "\n  }\n}\n"
    write(os.path.join(HERE, "models.json"), out)
    return dict(rows)


def build_navies(ships, targets):
    src = {}
    for path in sorted(glob.glob(os.path.join(HERE, "src", "navies", "*.json"))):
        for k, v in read(path).items():
            if not k.startswith("_"):
                src[k] = v
    out = {"_note": "Every navy on 1 September 1939. fleet = the map's number (tools/world/navies.txt). quality = fleet / points of the ships listed. "
                    "named: the ships of a type by name. building: ships on the slips or ordered, with the month they came into service. Built by tools/build.py from src/navies."}
    order = list(targets) + [k for k in src if k not in targets]
    for c in order:
        if c not in src:
            continue
        n = src[c]
        points = sum(float(ships[s]["points"]) * int(x) for s, x in n["ships"].items())
        row = {}
        if c in targets:
            row["fleet"] = targets[c]
            row["quality"] = round(targets[c] / points, 3) if points > 0 else 1.0
        else:
            row["fleet"] = round(points, 1)
            row["quality"] = 1.0
        row["points"] = round(points, 2)
        for k in ["ships", "named", "building", "note"]:
            if k in n:
                row[k] = n[k]
        out[c] = row
    text = "{\n" + ",\n".join("  %s: %s" % (json.dumps(k), json.dumps(v, ensure_ascii=False)) for k, v in out.items()) + "\n}\n"
    write(os.path.join(HERE, "navies.json"), text)
    return out


def roster(units, models, ships, navies, names):
    t = types(units)
    countries = sorted({c for m in models.values() for c in m["countries"]} | set(k for k in navies if not k.startswith("_")))
    first = [c for c in GREAT if c in countries]
    countries = first + [c for c in (list(names) or countries) if c in countries and c not in first] + [c for c in countries if c not in names and c not in first]
    out = ["# WWII roster", "", "Generated by tools/build.py. Power is the unit's strength on the map; a plain rifle company is 1.0.", ""]
    out += ["## Unit types", "", "| Type | Class | Power | Men | Supply | Upkeep | Needs a model |", "|---|---|---|---|---|---|---|"]
    for k, v in t.items():
        out.append("| %s (`%s`) | %s | %s | %d | %d | %d | %s |" % (v["name"], k, v["class"], v["power"], v["men"], v["cost"]["supply"], v["upkeep"], "yes" if v.get("needs_model") else ""))
    out += ["", "## Ship types", "", "| Type | Hulls | Points | Supply | Weeks | Clash | Raid | Escort | Landing |", "|---|---|---|---|---|---|---|---|---|"]
    for k, v in ships.items():
        if k.startswith("_"):
            continue
        out.append("| %s (`%s`) | %d | %s | %d | %s | %s | %s | %s | %s |" % (v["name"], k, v["ships"], v["points"], v["cost_supply"], v["weeks"] or "-", v["clash"], v["raid"], v["escort"], v["landing"]))
    for c in countries:
        out += ["", "## %s (%s)" % (names.get(c, c), c), ""]
        mine = [(k, m) for k, m in models.items() if c in m["countries"]]
        if mine:
            out += ["| Type | From | To | Model | Power |", "|---|---|---|---|---|"]
            for type_id in t:
                rows = sorted([(m.get("from", ""), k, m) for k, m in mine if m["type"] == type_id])
                for frm, k, m in rows:
                    out.append("| %s | %s | %s | %s | %s |" % (t[type_id]["name"], frm or "start", m.get("to", ""), m["name"], m["power"]))
        n = navies.get(c)
        if n:
            out += ["", "Navy on 1 September 1939 (%s points, quality %s):" % (n["fleet"], n["quality"]), ""]
            for s, x in n["ships"].items():
                named = n.get("named", {}).get(s, [])
                out.append("- %d x %s%s" % (x, ships[s]["name"], ": " + ", ".join(named) if named else ""))
            if n.get("building"):
                out.append("- Building: " + ", ".join("%s (%s, %s)" % (b["name"], ships[b["type"]]["name"].lower(), b["due"]) for b in n["building"]))
    write(os.path.join(HERE, "ROSTER.md"), "\n".join(out) + "\n")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--map-tools", default="")
    a = ap.parse_args()
    units = read(os.path.join(HERE, "units.json"))
    ships = read(os.path.join(HERE, "ships.json"))
    models = build_models(units)
    navies = build_navies(ships, navy_targets(a.map_tools))
    roster(units, models, ships, navies, country_names(a.map_tools))
    print("models: %d, navies: %d" % (len(models), len(navies) - 1))


if __name__ == "__main__":
    main()
