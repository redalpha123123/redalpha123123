"""Cuts the 1939 zones into the regions of regions/*.txt and gives them one clean, shared-border topology.

  shapes.regions(ne_dir) -> (seeds, shapes)
     seeds:  {region id: {name, lonlat, zone, core, owner, terrain, city, industry, population, vp, fort, infra}}
     shapes: {region id: shapely geometry}, borders matched vertex for vertex (a valid coverage)
"""
from __future__ import annotations
import collections, glob, math, os, pickle, re, sys, unicodedata
import numpy as np
import shapely
from shapely.geometry import LineString, MultiPolygon, Point, Polygon, box
from shapely.ops import polygonize, unary_union
from shapely.strtree import STRtree
from shapely.affinity import translate
from scipy.spatial import Voronoi
import zones

HERE = os.path.dirname(os.path.abspath(__file__))
TERRAIN = {"p": "plains", "u": "urban", "m": "mountains", "f": "forest", "h": "hills", "d": "desert", "s": "marsh", "j": "jungle"}
GRID = 0.0005


def slug(name: str) -> str:
    s = unicodedata.normalize("NFKD", name.replace("ø", "o").replace("Ø", "O").replace("ı", "i").replace("ł", "l")).encode("ascii", "ignore").decode().lower()
    s = re.split(r"\s+and\s+|,", s)[0] if len(re.split(r"\s+and\s+|,", s)[0]) > 3 else s
    return re.sub(r"[^a-z0-9]+", "_", s).strip("_")


def read_seeds() -> dict:
    out, zone, core, owner = {}, "", "", ""
    for fn in sorted(glob.glob(os.path.join(HERE, "regions", "*.txt"))):
        for n, line in enumerate(open(fn, encoding="utf-8"), 1):
            line = line.strip()
            if not line or line.startswith("#"):
                continue
            if line[0] == "@":
                p = line[1:].split()
                zone, core, owner = p[0], p[1], p[2] if len(p) > 2 else p[1]
                continue
            f = line.split("|")
            assert len(f) >= 9, f"{fn}:{n}: {line}"
            name = f[0].lstrip("*")
            r = {"name": name, "lonlat": [float(f[1]), float(f[2])], "zone": zone, "core": core, "owner": owner, "terrain": TERRAIN[f[3]], "city": f[0][0] == "*",
                 "industry": int(f[4]), "population": int(f[5]), "vp": int(f[6]), "fort": int(f[7]), "infra": int(f[8])}
            for x in f[9:]:
                if x[0] == "=":
                    r["owner"] = x[1:]
                elif x[0] == "#":
                    r["core"] = x[1:]
            rid = slug(name)
            if rid in out:
                rid = f"{rid}_{zone.lower()}"
            assert rid not in out, f"{fn}:{n}: twice {rid}"
            out[rid] = r
    return out


def _wobble(a, b, rnd, depth, reach):
    # never more than a small part of the distance between the two seeds, so that a border cannot jump over one
    if depth == 0:
        return [a]
    dx, dy = b[0] - a[0], b[1] - a[1]
    k = (rnd.random() - 0.5) * min(0.32, 0.14 * reach / max(1e-9, math.hypot(dx, dy)))
    m = (0.5 * (a[0] + b[0]) - dy * k, 0.5 * (a[1] + b[1]) + dx * k)
    return _wobble(a, m, rnd, depth - 1, reach) + _wobble(m, b, rnd, depth - 1, reach)


def split(poly, pts, key):
    """Cells of `poly`, one for every point, with natural looking borders."""
    k = math.cos(math.radians(poly.centroid.y))
    P = np.array([(x * k, y) for x, y in pts])
    c, r = P.mean(axis=0), 400.0
    far = np.array([[c[0] - r, c[1] - r], [c[0] + r, c[1] - r], [c[0] - r, c[1] + r], [c[0] + r, c[1] + r], [c[0], c[1] + 1.5 * r], [c[0], c[1] - 1.5 * r]])
    v = Voronoi(np.vstack([P, far]))
    lines = []
    env, wide = box(*poly.buffer(1.0).bounds), box(*poly.buffer(2.5).bounds)
    for (i, j), (a, b) in zip(v.ridge_points, v.ridge_vertices):
        if (i >= len(P) and j >= len(P)) or a < 0 or b < 0:
            continue
        s = LineString([(v.vertices[a][0] / k, v.vertices[a][1]), (v.vertices[b][0] / k, v.vertices[b][1])]).intersection(wide)
        if s.is_empty or s.length < 1e-9:
            continue
        A, B = s.coords[0], s.coords[-1]
        rnd = np.random.default_rng(abs(hash((round(A[0] + B[0], 3), round(A[1] + B[1], 3)))) % 2**32)
        steps = max(2, min(8, int(math.log2(max(1.0, s.length / 0.12)))))
        lines.append(LineString(_wobble(A, B, rnd, steps, math.hypot(*(P[i] - P[j])) if i < len(P) and j < len(P) else 0.3) + [B]))
    cells = polygonize(unary_union(lines + [env.exterior]))
    out = [[] for _ in pts]
    for cell in cells:
        g = cell.intersection(poly)
        if g.is_empty:
            continue
        q = cell.representative_point()
        inside = [i for i, p in enumerate(pts) if cell.contains(Point(p))]
        i = inside[0] if inside else int(np.argmin(((P - np.array([q.x * k, q.y])) ** 2).sum(axis=1)))
        out[i] += zones._polys(g)
    return out


def melt(units):
    """A capital that is a unit of its own inside its province (Berlin, Moscow, Vienna) becomes part of that province."""
    units = list(units)
    i = 0
    while i < len(units):
        uid, g = units[i]
        if g.area < 0.6 and len(units) > 1:
            rim, best, share = g.boundary, -1, 0.0
            for j, (_, h) in enumerate(units):
                if j != i and h.area > g.area * 2.0 and h.distance(g) < 1e-6:
                    x = h.buffer(0.002).intersection(rim).length / max(1e-9, rim.length)
                    if x > share:
                        best, share = j, x
            if share > 0.62:
                units[best] = (units[best][0], unary_union([units[best][1], g]).buffer(0))
                units.pop(i)
                continue
        i += 1
    return units


def assign(seeds: dict, Z: dict) -> dict:
    out = collections.defaultdict(list)
    by_zone = collections.defaultdict(list)
    for rid, s in seeds.items():
        by_zone[s["zone"]].append(rid)
    for z in Z:
        if z not in by_zone:
            print("  zone without regions:", z, "%.2f" % sum(u[1].area for u in Z[z]))
    for z, ids in by_zone.items():
        if z not in Z:
            print("  no such zone:", z)
            continue
        units = [(uid, zones._polys(g)) for uid, g in (melt(Z[z]) if len(Z[z]) < 120 else Z[z])]
        whole = [MultiPolygon(p) for _, p in units]
        k = math.cos(math.radians(np.mean([seeds[i]["lonlat"][1] for i in ids])))
        homes = collections.defaultdict(list)
        for rid in ids:
            p = Point(seeds[rid]["lonlat"])
            d = [g.distance(p) for g in whole]
            u = int(np.argmin(d))
            if d[u] > 0.0:
                if d[u] > 0.35:
                    print("  %s (%s): seed %.2f degrees outside its zone" % (rid, z, d[u]))
                part = min(units[u][1], key=lambda g: g.distance(p))
                for depth in (0.12, 0.05, 0.02, 0.008, 0.002):
                    core = part.buffer(-depth)
                    if not core.is_empty and core.distance(p) < d[u] + 3.0 * depth + 0.03:
                        inner = shapely.ops.nearest_points(core, p)[0]
                        break
                else:
                    inner = part.representative_point()
                seeds[rid]["lonlat"] = [round(inner.x, 3), round(inner.y, 3)]
            homes[u].append(rid)
        loose = []
        for u, (uid, parts) in enumerate(units):
            here = homes.get(u, [])
            if not here:
                loose += parts
                continue
            if len(here) == 1:
                # islands of a unit that lie nearer to another region's seed go there
                p0 = Point(seeds[here[0]]["lonlat"])
                for g in parts:
                    out[here[0]].append(g)
                continue
            for g in parts:
                in_part = [r for r in here if g.distance(Point(seeds[r]["lonlat"])) < 1e-9]
                if not in_part:
                    c = g.representative_point()
                    r = min(here, key=lambda r: math.hypot((seeds[r]["lonlat"][0] - c.x) * k, seeds[r]["lonlat"][1] - c.y))
                    out[r].append(g)
                elif len(in_part) == 1:
                    out[in_part[0]].append(g)
                else:
                    for r, cells in zip(in_part, split(g, [seeds[r]["lonlat"] for r in in_part], z)):
                        out[r] += cells
        # units without a seed: to the region they touch whose seed is nearest, else to the nearest one
        loose = sorted(loose, key=lambda g: -g.area)
        while loose:
            grown, rest = [], []
            have = [(r, g) for r in ids for g in out[r]]
            tree = STRtree([g for _, g in have]) if have else None
            for g in loose:
                c = g.centroid
                near = set()
                if tree is not None:
                    for i in tree.query(g, predicate="intersects"):
                        x = have[int(i)][1].intersection(g)
                        if x.length > 1e-4 or x.area > 0:
                            near.add(have[int(i)][0])
                if near:
                    grown.append((min(near, key=lambda r: math.hypot((seeds[r]["lonlat"][0] - c.x) * k, seeds[r]["lonlat"][1] - c.y)), g))
                else:
                    rest.append(g)
            if not grown:
                for g in rest:
                    c = g.centroid
                    out[min(ids, key=lambda r: math.hypot((seeds[r]["lonlat"][0] - c.x) * k, seeds[r]["lonlat"][1] - c.y))].append(g)
                break
            for r, g in grown:
                out[r].append(g)
            loose = rest
    return out


def coverage(parts: dict) -> dict:
    """Snap everything to one grid, node all borders together, give every face to one region."""
    ids = [r for r in parts for _ in parts[r]]
    geo = np.array([shapely.set_precision(g, GRID) for r in parts for g in parts[r]], dtype=object)
    ok = [i for i, g in enumerate(geo) if not g.is_empty]
    ids, geo = [ids[i] for i in ok], geo[ok]
    lines = shapely.unary_union(shapely.boundary(geo), grid_size=GRID)
    faces = list(polygonize(lines))
    tree = STRtree(geo)
    pts = [f.representative_point() for f in faces]
    hit = {}
    a, b = tree.query(pts, predicate="intersects")
    for i, j in zip(a, b):
        hit.setdefault(int(i), int(j))
    out = collections.defaultdict(list)
    gaps = []
    for i, f in enumerate(faces):
        if i in hit:
            out[ids[hit[i]]].append(f)
        elif f.area < 0.02 and f.area / max(1e-9, f.length) < 0.004:
            gaps.append(f)          # slivers between two sources: to whoever shares the most border
    flat = [(r, f) for r in out for f in out[r]]
    t2 = STRtree([f for _, f in flat])
    for g in gaps:
        best = collections.Counter()
        for i in t2.query(g, predicate="touches"):
            best[flat[int(i)][0]] += flat[int(i)][1].intersection(g).length
        if best:
            out[best.most_common(1)[0][0]].append(g)
    return {r: shapely.unary_union(out[r], grid_size=GRID) for r in out}


def regions(ne_dir: str, cache: str = ""):
    if cache and os.path.exists(cache):
        return pickle.load(open(cache, "rb"))
    seeds = read_seeds()
    print(len(seeds), "regions")
    parts = assign(seeds, zones.build(ne_dir))
    shp = coverage(parts)
    for r in seeds:
        if r not in shp or shp[r].is_empty:
            print("  no shape:", r)
    if cache:
        pickle.dump((seeds, shp), open(cache, "wb"))
    return seeds, shp


if __name__ == "__main__":
    s, g = regions(sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else "")
    small = sorted((g[r].area, r) for r in g)[:25]
    print("smallest:", ", ".join("%s %.3f" % (r, a) for a, r in small))
    print("valid coverage:", shapely.coverage_is_valid(np.array(list(g.values()), dtype=object)))
