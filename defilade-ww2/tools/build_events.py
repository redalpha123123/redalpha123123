"""Builds data/world1939/events/events.json from tools/events/*.py and checks every name in it.
   python3 build_events.py ../mod/ww2_world/data/world1939"""
import json, os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "events"))
import common, early, late, anywhere  # noqa: E401

STATS = {"supply", "manpower", "stability", "war_support", "debt"}
BLOCS = {"ALLIES", "AXIS", "SPHERE", "COMINTERN", "CHINA", "AMERICA", ""}


def main(out):
    R = json.load(open(os.path.join(out, "regions.json")))
    R = R.get("regions", R)
    S = json.load(open(os.path.join(out, "scenario.json")))
    T = json.load(open(os.path.join(out, "templates.json")))["default"]
    F = set(S["factions"])
    cores = {r[k] for r in R.values() for k in ("core", "country")}
    ids = [e["id"] for e in common.EVENTS]
    assert len(ids) == len(set(ids)), [i for i in ids if ids.count(i) > 1]
    bad, flags, asked, chained = [], set(), set(), set()

    def country(x, at):
        for y in x if isinstance(x, list) else [x]:
            if y != "THIS" and y not in F:
                bad.append((at, "country", y))

    def effect(f, at):
        do = f["do"]
        for r in f.get("regions", []) + ([f["region"]] if "region" in f else []):
            if r not in R:
                bad.append((at, "region", r))
        for k in ("of", "by"):
            if k in f:
                country(f[k], at)
        if do in ("wars", "quiet", "wake", "truce", "war", "peace"):
            country(f["a"], at), country(f["b"], at)
        if do in ("cede", "aid"):
            country(f["to"], at)
        if do in ("enter", "leave") and f.get("to", "") not in BLOCS or do == "pact" and not {f["a"], f["b"]} <= BLOCS:
            bad.append((at, "bloc", f))
        if "from" in f:
            country(f["from"], at)
        if do == "cede" and "core" in f and f["core"] not in cores:
            bad.append((at, "core", f["core"]))
        if "in" in f and do == "shock" and not set(f["in"]) <= cores:
            bad.append((at, "in", f["in"]))
        if do == "stat" and f["stat"] not in STATS:
            bad.append((at, "stat", f))
        if "kind" in f and f["kind"] not in T:
            bad.append((at, "kind", f["kind"]))
        if do == "flag":
            flags.add(f["set"])
        if do == "event":
            chained.add(f["id"])
            if f["id"] not in ids:
                bad.append((at, "event", f["id"]))

    def condition(c, at):
        for x in c.get("any", []):
            condition(x, at)
        for k in ("alive", "dead", "share"):
            if k in c:
                country(c[k], at)
        for k in ("war", "peace"):
            if k in c:
                country(c[k], at)
        if "bloc" in c:
            country(c["of"], at)
            if c["bloc"] not in BLOCS:
                bad.append((at, "bloc", c))
        if "owner" in c:
            country(c["is"], at)
            if c["owner"] not in R:
                bad.append((at, "region", c["owner"]))
        for k in ("flag", "no_flag"):
            if k in c:
                asked.add(c[k])

    for e in common.EVENTS:
        if e["country"] != "ANY":
            country(e["country"], e["id"])
        for c in e["when"]:
            condition(c, e["id"])
        for o in e["options"]:
            for f in o["effects"] + [f for x in o.get("outcomes", []) for f in x["effects"]]:
                effect(f, e["id"])
    for x in asked:
        if x not in flags and not x.startswith("fallen_"):
            bad.append(("flags", "never set", x))
    for e in common.EVENTS:
        if e.get("chain_only") and e["id"] not in chained:
            bad.append((e["id"], "never comes", ""))
    if bad:
        print(*bad, sep="\n")
        sys.exit(1)
    os.makedirs(os.path.join(out, "events"), exist_ok=True)
    json.dump({"events": common.EVENTS}, open(os.path.join(out, "events", "events.json"), "w"), ensure_ascii=False, indent=1)
    words = sum(len((e["text"] + " ".join(o["text"] + " " + o.get("after", "") for o in e["options"])).split()) for e in common.EVENTS)
    print(len(common.EVENTS), "events,", sum(len(e["options"]) for e in common.EVENTS), "options,", words, "words")


if __name__ == "__main__":
    main(sys.argv[1])
