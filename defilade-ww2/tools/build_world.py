"""Puts the world of 1 September 1939 together from world/*.txt and the map: world1939.json (countries, commanders, names), scenario.json.

  python3 build_world.py DATA_DIR
"""
import json, os, re, sys

HERE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "world")
WARS = [("DEU", "POL"), ("SVK", "POL"), ("DEU", "GBR"), ("DEU", "FRA"), ("DEU", "CAN"), ("DEU", "AUS"), ("DEU", "NZL"), ("DEU", "ZAF"), ("DEU", "IND"),
        ("JPN", "CHI"), ("JPN", "CCP"), ("MAN", "CHI"), ("MAN", "CCP"), ("MEN", "CHI"), ("MEN", "CCP")]      # who attacked first stands first

# at war, but nobody attacks before the spring of 1940 (the "phoney war"): the computer's generals wait until that week
QUIET = [["DEU", x, 40] for x in ("FRA", "GBR", "CAN", "AUS", "NZL", "ZAF", "IND")] + [[a, b, 8] for a in ("JPN", "MAN", "MEN") for b in ("CHI", "CCP")]


def lines(name):
    for n, x in enumerate(open(os.path.join(HERE, name), encoding="utf-8"), 1):
        x = x.strip()
        if x and x[0] != "#":
            yield n, x


def main(out):
    R = json.load(open(os.path.join(out, "regions.json")))["regions"]
    names = {x.split(":")[0]: [y.strip() for y in x.split(":", 1)[1].split(",")] for _, x in lines("names.txt")}
    countries, factions = {}, {}
    for n, x in lines("countries.txt"):
        p = x.split("|")
        assert len(p) in (16, 17), (n, x)
        i, name, adj, colour, cap, al, regime, title, leader, supply, men, eco, stab, ws, debt, nm = p[:16]
        state = p[16] if len(p) > 16 else ""
        assert cap in R and regime in ("full_democracy", "flawed_democracy", "hybrid", "authoritarian") and nm in names, (n, x)
        countries[i] = {"name_en": name, "adjective": adj, "government": {"regime": regime}, "head_of_state": {"name_en": leader}, "leader": "head_of_state", "leader_title": title,
                        "alliances": [al] if al else [], "economy": {"debt_pct_gdp_2025": float(debt)}, "names": nm,
                        "game": {"supply_per_turn": float(supply), "manpower_per_turn": float(men), "posture": eco, "stability": float(stab), "war_support": float(ws)}}
        f = {"name": name, "color": colour, "capital": cap, "alliance": al, "ai": True, "stock": {"supply": round(float(supply) * 3.0), "manpower": round(float(men) * 40)}, "adjective": adj}
        if state:
            f["state"] = state          # exile: comes back when an ally frees its land; dormant: only an event brings it to life
        factions[i] = f
    for n, x in lines("navies.txt"):
        p = x.split()
        factions[p[0]].update({"fleet": float(p[1]), "yard": float(p[2]), "stations": {p[k]: float(p[k + 1]) for k in range(3, len(p), 2)}})
    general = []
    for n, x in lines("commanders.txt"):
        c, rest = x.split(":", 1)
        assert c in factions, c
        for g in rest.split(";"):
            m = re.match(r"\s*(.+?)\s+([1-5])\s+(assault|line|armor|staff|air)\s*$", g)
            assert m, (c, g)
            general.append({"country": c, "name_en": m[1], "game": {"level": int(m[2]), "trait": m[3]}})
    kinds, armies = {}, []
    for n, x in lines("armies.txt"):
        if x[0] == "%":
            w = x[1:].split()
            kinds[w[0]] = {w[k]: int(w[k + 1]) for k in range(1, len(w), 2)}
            continue
        f, rest = x.split(":")
        w = rest.split()
        for y in w[1:]:
            m = re.match(r"([^=*]+)(?:\*(\d+))?(?:=(\w+))?$", y)
            assert m[1] in R and R[m[1]]["owner"] == (m[3] or f), (n, y)
            armies += [{"faction": f, "region": m[1], "kind": w[0]} for _ in range(int(m[2] or 1))]
    # What stands behind a kind of army: templates.json, by country, with a default. Kept when it is there already (the units are defined elsewhere).
    path = os.path.join(out, "templates.json")
    if not os.path.exists(path):
        json.dump({"default": kinds}, open(path, "w"), indent=1)
    kinds = json.load(open(path))
    for a in armies:
        a["units"] = kinds.get(a["faction"], {}).get(a["kind"]) or kinds["default"][a["kind"]]
    owners = {r: R[r]["owner"] for r in R}
    assert all(o in factions for o in owners.values()), sorted({o for o in owners.values() if o not in factions})
    # whose land it is by right: the country it is called after when that country is in the game, else whoever holds it at the start
    homes = {r: R[r]["core"] if R[r]["core"] in factions else R[r]["owner"] for r in R}
    json.dump({"_note": "Countries of 1939: rounded game numbers after their real size, written for this mod. Leaders and commanders are historical persons.",
               "alliances": {a: {"defence_pact": True} for a in ["ALLIES", "AXIS", "COMINTERN", "SPHERE", "CHINA", "AMERICA"]},
               "countries": countries, "commanders": general, "names": names, "wars": []}, open(os.path.join(out, "world1939.json"), "w"), ensure_ascii=False, indent=1)
    json.dump({"_note": "1 September 1939. Built by tools/build_world.py.", "name": "1939", "start_turn": 1, "start_month": 9, "start_year": 1939, "events_dir": "events",
               "rules": {"total_war": True}, "factions": factions, "owners": owners, "homes": homes, "wars": [list(x) for x in WARS], "quiet": QUIET, "armies": armies},
              open(os.path.join(out, "scenario.json"), "w"), ensure_ascii=False, indent=1)
    print(len(factions), "countries,", len(armies), "armies,", len(general), "commanders")


if __name__ == "__main__":
    main(sys.argv[1])
