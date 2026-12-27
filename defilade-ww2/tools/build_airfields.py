"""Finds the region of every airfield in world/airfields.txt and writes airfields.json for the mod (core/gc_targets.gd).

  python3 build_airfields.py ../mod/ww2_world/data/world1939

Needs only geometry.json + geometry.bin of build_map.py. An airfield whose rounded place lies in the sea goes to the nearest region
within NEAR degrees; one farther away is an error in the list. {region: [[name, "YYYY-MM" or ""], ...]}, in the order of the list.
"""
from __future__ import annotations

import json
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
NEAR = 0.35


def merc(lat: float) -> float:
    return float(np.degrees(np.log(np.tan(np.radians(45.0 + lat / 2.0)))))


def triangles(folder: str) -> tuple[np.ndarray, list[str]]:
    """All triangles of the finest map, [n, 3, 2], and the region of each."""
    g = json.load(open(os.path.join(folder, "geometry.json"), encoding="utf-8"))
    raw = open(os.path.join(folder, "geometry.bin"), "rb").read()
    verts = np.frombuffer(raw, "<f4", g["vertices"] * 2).reshape(-1, 2)
    index = np.frombuffer(raw, "<i4", g["indices"], g["vertices"] * 8)
    tris, who = [], []
    for name, (v0, nv, i0, ni, *_box) in g["lods"][0]["regions"].items():
        t = verts[v0:v0 + nv][index[i0:i0 + ni]].reshape(-1, 3, 2).astype(float)
        tris.append(t)
        who += [name] * len(t)
    return np.concatenate(tris), who


def region_of(p: np.ndarray, tris: np.ndarray, who: list[str]) -> tuple[str, float]:
    a, b, c = tris[:, 0], tris[:, 1], tris[:, 2]
    cross = lambda u, v: u[:, 0] * v[:, 1] - u[:, 1] * v[:, 0]
    d = np.stack([cross(b - a, p - a), cross(c - b, p - b), cross(a - c, p - c)])
    inside = np.where((d >= 0).all(0) | (d <= 0).all(0))[0]
    if len(inside):
        return who[inside[0]], 0.0
    best = np.full(len(tris), np.inf)
    for u, v in ((a, b), (b, c), (c, a)):
        w = v - u
        t = np.clip(((p - u) * w).sum(1) / np.maximum((w * w).sum(1), 1e-12), 0, 1)
        best = np.minimum(best, np.hypot(*(u + t[:, None] * w - p).T))
    i = int(best.argmin())
    return who[i], float(best[i])


def main() -> int:
    folder = sys.argv[1]
    tris, who = triangles(folder)
    names = {k: v["name"] for k, v in json.load(open(os.path.join(folder, "regions.json"), encoding="utf-8"))["regions"].items()}
    out: dict[str, list] = {}
    bad = 0
    for n, line in enumerate(open(os.path.join(HERE, "world", "airfields.txt"), encoding="utf-8"), 1):
        line = line.split("#")[0].strip()
        if not line:
            continue
        name, lat, lon, since, *said = [x.strip() for x in line.split("|")]
        region, off = (said[0], 0.0) if said else region_of(np.array([float(lon), merc(float(lat))]), tris, who)
        if region not in names:
            sys.exit(f"line {n}: no region {region}")
        if off > NEAR:
            print(f"line {n}: {name} lies {off:.2f} degrees off {region}")
            bad += 1
            continue
        out.setdefault(region, []).append([name, since])
        if "-v" in sys.argv:
            print(f"{name:22} {names[region]}{'  (%.2f off)' % off if off else ''}")
    if bad:
        return 1
    with open(os.path.join(folder, "airfields.json"), "w", encoding="utf-8") as f:
        f.write('{"_note": "Airfields by region, made by tools/build_airfields.py from tools/world/airfields.txt: [name, working since].", "regions": {\n')
        f.write(",\n".join(f'"{r}": {json.dumps(x, ensure_ascii=False)}' for r, x in sorted(out.items())))
        f.write("\n}}\n")
    print(f"{sum(map(len, out.values()))} airfields in {len(out)} regions")
    return 0


if __name__ == "__main__":
    sys.exit(main())
