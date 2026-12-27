#!/usr/bin/env python3
"""Writes machines.json: every country's production mix, depots, old stores and how a class divides over its types.

    python3 tools/make_machines.py --map-tools PATH/TO/defilade-ww2/tools/world

Numbers are of the game (one machine stands for about three real ones), set from each army's real state in 1939.
A class a country has no model for at the start gets no depot; a class it never has a model for is taken out of its mix.
Needs models.json (run tools/build.py first).
"""
import argparse
import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build as B  # noqa: E402

CLASSES = ["tank", "ifv", "artillery"]

# country: (mix tank/ifv/artillery, depot, reserve, weeks the old stores last)
ROWS = {
    # great powers
    "DEU": ((0.30, 0.30, 0.40), (18, 90, 54), (0, 60, 90), 50),        # few mediums yet; Czech stocks and Panzer I hulls in store
    "SOV": ((0.30, 0.35, 0.35), (30, 240, 180), (60, 900, 540), 150),   # the world's largest tank park, mostly T-26 and BT
    "GBR": ((0.30, 0.30, 0.40), (12, 60, 54), (0, 30, 108), 60),
    "FRA": ((0.30, 0.35, 0.35), (30, 120, 108), (12, 150, 360), 60),    # Renault FTs and 75s of 1918 by the thousand
    "ITA": ((0.15, 0.40, 0.45), (6, 90, 54), (0, 60, 180), 80),
    "JPN": ((0.20, 0.35, 0.45), (12, 60, 54), (6, 45, 90), 70),
    "USA": ((0.40, 0.30, 0.30), (0, 30, 36), (0, 60, 270), 80),         # a small army, with the artillery of 1918 in store
    "CHI": ((0.00, 0.10, 0.90), (0, 6, 18), (0, 0, 18), 60),
    # other armies with armour or an arms industry of their own
    "POL": ((0.00, 0.45, 0.55), (0, 30, 36), (0, 30, 54), 30),
    "CZE": ((0.20, 0.35, 0.45), (0, 0, 0), (0, 0, 0), 0),               # in exile: equipped by its allies
    "CAN": ((0.35, 0.35, 0.30), (0, 6, 12), (0, 0, 18), 40),
    "AUS": ((0.20, 0.35, 0.45), (0, 6, 12), (0, 0, 18), 40),
    "NZL": ((0.00, 0.30, 0.70), (0, 0, 6), (0, 0, 6), 30),
    "ZAF": ((0.00, 0.50, 0.50), (0, 6, 6), (0, 0, 12), 30),             # Marmon-Herrington armoured cars
    "IND": ((0.00, 0.25, 0.75), (0, 6, 18), (0, 0, 36), 60),
    "BEL": ((0.00, 0.35, 0.65), (0, 18, 24), (0, 0, 36), 30),
    "NLD": ((0.00, 0.25, 0.75), (0, 6, 18), (0, 0, 24), 30),
    "SWE": ((0.15, 0.35, 0.50), (0, 12, 24), (0, 0, 24), 40),
    "CHE": ((0.00, 0.20, 0.80), (0, 6, 30), (0, 0, 36), 40),
    "FIN": ((0.00, 0.15, 0.85), (0, 6, 18), (0, 0, 30), 30),
    "HUN": ((0.20, 0.35, 0.45), (0, 18, 18), (0, 0, 24), 40),
    "ROU": ((0.10, 0.30, 0.60), (0, 18, 24), (0, 6, 36), 40),
    "BGR": ((0.05, 0.20, 0.75), (0, 6, 12), (0, 0, 24), 40),
    "YUG": ((0.00, 0.20, 0.80), (0, 12, 18), (0, 6, 36), 30),
    "GRC": ((0.00, 0.10, 0.90), (0, 0, 12), (0, 0, 24), 30),
    "TUR": ((0.05, 0.25, 0.70), (0, 12, 18), (0, 0, 36), 50),
    "ESP": ((0.05, 0.30, 0.65), (0, 18, 24), (0, 12, 54), 50),          # the leftovers of the civil war
    "PRT": ((0.00, 0.15, 0.85), (0, 0, 6), (0, 0, 12), 40),
    "SVK": ((0.00, 0.40, 0.60), (0, 6, 6), (0, 0, 6), 20),
    "MAN": ((0.00, 0.20, 0.80), (0, 0, 6), (0, 0, 6), 30),
    "THA": ((0.00, 0.25, 0.75), (0, 6, 6), (0, 0, 6), 30),
    "IRN": ((0.00, 0.30, 0.70), (0, 6, 6), (0, 0, 6), 30),
    "MNG": ((0.00, 0.30, 0.70), (0, 0, 0), (0, 0, 0), 0),
    "BRA": ((0.10, 0.25, 0.65), (0, 0, 6), (0, 0, 12), 40),
    "ARG": ((0.05, 0.20, 0.75), (0, 0, 6), (0, 0, 12), 40),
    "MEX": ((0.00, 0.15, 0.85), (0, 0, 6), (0, 0, 6), 40),
    "DNK": ((0.00, 0.15, 0.85), (0, 0, 6), (0, 0, 6), 20),
    "NOR": ((0.00, 0.05, 0.95), (0, 0, 6), (0, 0, 12), 20),
    "VIC": ((0.10, 0.30, 0.60), (0, 0, 0), (0, 0, 0), 0),               # dormant until 1940; the armistice allows it little
}
# everybody else: guns only, a battery or two in store for the ones with an army of some size
SMALL_WITH_GUNS = ["EST", "LVA", "LTU", "IRL", "EGY", "IRQ", "AFG", "SAU", "PER", "CHL", "COL", "VEN", "BOL", "CUB", "URY", "PRY", "ECU", "ETH", "KOR", "CCP", "MEN", "SIK", "ALB"]

SPLIT = {"tank": {"tank": 0.7, "assault_gun": 0.2, "tank_heavy": 0.1},
         "ifv": {"ifv": 0.4, "tankette": 0.2, "armoured_car": 0.2, "halftrack": 0.2},
         "artillery": {"artillery": 0.65, "heavy_gun": 0.2, "sp_artillery": 0.1, "rocket_artillery": 0.05}}
SPLITS = {
    "DEU": {"tank": {"tank": 0.6, "assault_gun": 0.3, "tank_heavy": 0.1}, "ifv": {"ifv": 0.3, "tankette": 0.1, "armoured_car": 0.2, "halftrack": 0.4}},
    "SOV": {"tank": {"tank": 0.7, "assault_gun": 0.15, "tank_heavy": 0.15}, "ifv": {"ifv": 0.6, "tankette": 0.1, "armoured_car": 0.25, "halftrack": 0.05},
            "artillery": {"artillery": 0.6, "heavy_gun": 0.2, "rocket_artillery": 0.15, "sp_artillery": 0.05}},
    "USA": {"tank": {"tank": 0.75, "assault_gun": 0.2, "tank_heavy": 0.05}, "ifv": {"ifv": 0.3, "armoured_car": 0.2, "halftrack": 0.5},
            "artillery": {"artillery": 0.55, "heavy_gun": 0.25, "sp_artillery": 0.15, "rocket_artillery": 0.05}},
    "GBR": {"tank": {"tank": 0.55, "tank_heavy": 0.35, "assault_gun": 0.1}, "ifv": {"ifv": 0.2, "tankette": 0.2, "armoured_car": 0.3, "halftrack": 0.3}},
    "FRA": {"tank": {"tank": 0.6, "tank_heavy": 0.4}, "ifv": {"ifv": 0.6, "tankette": 0.2, "armoured_car": 0.2}},
    "ITA": {"tank": {"tank": 0.6, "assault_gun": 0.4}, "ifv": {"tankette": 0.5, "ifv": 0.25, "armoured_car": 0.25}},
    "JPN": {"tank": {"tank": 0.8, "assault_gun": 0.2}, "ifv": {"ifv": 0.5, "tankette": 0.4, "halftrack": 0.1}},
}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--map-tools", required=True)
    a = ap.parse_args()
    t = B.types(B.read(os.path.join(B.HERE, "units.json")))
    models = B.read(os.path.join(B.HERE, "models.json"))["models"]
    countries = B.country_names(a.map_tools)

    def has(c, cls, month=None):
        for k, m in models.items():
            if c in m["countries"] and t[m["type"]]["class"] == cls:
                if month is None or B.in_service(models, c, m["type"], month):
                    return True
        return False

    out = {}
    notes = []
    for c in countries:
        mix, depot, reserve, weeks = ROWS.get(c, ((0.0, 0.0, 1.0), (0, 0, 6 if c in SMALL_WITH_GUNS else 0), (0, 0, 6 if c in SMALL_WITH_GUNS else 0), 30))
        mix = dict(zip(CLASSES, mix))
        depot = dict(zip(CLASSES, depot))
        reserve = dict(zip(CLASSES, reserve))
        for cls in ["tank", "ifv"]:
            if not has(c, cls):
                if mix[cls] > 0:
                    notes.append("%s never has a %s-class model: its share goes to the guns" % (c, cls))
                mix["artillery"] += mix[cls]
                mix[cls] = 0.0
            if not has(c, cls, B.START):
                if depot[cls] or reserve[cls]:
                    notes.append("%s has no %s-class model in 1939-09: depot and stores emptied" % (c, cls))
                depot[cls] = 0
                reserve[cls] = 0
        total = sum(mix.values())
        mix = {k: round(v / total, 2) for k, v in mix.items()}
        mix["artillery"] = round(1.0 - mix["tank"] - mix["ifv"], 2)
        row = {"mix": mix, "depot": depot, "reserve": reserve,
               "per_week": {k: (round(reserve[k] / float(weeks), 2) if weeks else 0.0) for k in CLASSES}}
        if c in SPLITS:
            row["split"] = SPLITS[c]
        out[c] = row
    for n in notes:
        print("note: " + n)
    head = {"_note": "Tanks, light armour and guns (core/gc_machines.gd), by class: tank = medium and heavy tanks and assault guns, ifv = light tanks, tankettes, armoured cars "
                     "and carriers, artillery = guns of every kind. mix: what a country's works make. allies_mix: what allied aid brings (aid of a class the country has no model "
                     "for goes to its guns). countries: depot = ready at the start, reserve = old stores, per_week = how many of them are put in order every week of war until "
                     "they run out. split: how a class's machines divide over its unit types, renormalised over the types the country has at that date. Numbers are of the game "
                     "(one machine stands for about three real ones). Written by tools/make_machines.py.",
            "mix": {"tank": 0.0, "ifv": 0.0, "artillery": 1.0},
            "allies_mix": {"tank": 0.3, "ifv": 0.3, "artillery": 0.4},
            "split": SPLIT}
    text = "{\n" + ",\n".join("  %s: %s" % (json.dumps(k), json.dumps(v)) for k, v in head.items())
    text += ",\n  \"countries\": {\n" + ",\n".join("    %s: %s" % (json.dumps(k), json.dumps(v)) for k, v in out.items()) + "\n  }\n}\n"
    B.write(os.path.join(B.HERE, "machines.json"), text)
    print("machines.json: %d countries" % len(out))


if __name__ == "__main__":
    main()
