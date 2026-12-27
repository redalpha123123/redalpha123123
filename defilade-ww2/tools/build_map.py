"""Builds the map of the mod from Natural Earth (public domain) and regions/*.txt, seas.txt.

  python3 build_map.py NE_DIR OUT_DIR [--cache FILE] [--raster TIF]

Writes regions.json, seas.json, geometry.json + geometry.bin and, with --raster, basemap.jpg + basemap.json.
All drawing coordinates are Mercator: x = longitude in degrees, y = degrees(ln tan(45 + lat / 2)), north is up.
"""
from __future__ import annotations
import argparse, collections, json, math, os
import numpy as np
import shapely
from shapely.geometry import MultiPolygon, Point, Polygon, shape, box
from shapely.strtree import STRtree
import shapes, zones

HERE = os.path.dirname(os.path.abspath(__file__))
# land armies cross here although the regions do not touch (ferries and bridges inside one country)
STRAITS = [("messina", "calabria"), ("hiroshima", "fukuoka"), ("shikoku", "hiroshima"), ("shikoku", "osaka"), ("hakodate", "aomori"), ("copenhagen", "jutland"),
    ("legaspi", "leyte"), ("leyte", "davao"), ("cebu", "leyte"), ("cebu", "zamboanga"), ("mindoro", "manila"), ("bali", "surabaya"), ("lampung", "batavia"), ("wellington", "christchurch"),
    ("estonian_islands", "tallinn"), ("gibraltar", "cadiz"), ("singapore", "kuala_lumpur"), ("hong_kong", "canton"), ("istanbul", "bursa"), ("cadiz", "seville")]
# islands whose nearest named sea is not the one they command
SEA_OF = {"bermuda": ["bermuda"], "midway": ["midway"], "wake_island": ["wake"], "kwajalein": ["wake"], "saipan": ["marianas", "philippine"], "guam": ["marianas", "philippine"],
    "iwo_jima": ["marianas", "tokyo"], "southern_kuriles": ["kurils", "okhotsk"], "paramushir": ["kurils", "okhotsk"], "hawaii": ["hawaii"], "malta": ["cmed"], "gibraltar": ["iberia", "wmed"],
    "peleliu": ["carolines", "philippine"], "okinawa": ["echina", "philippine"], "tarawa": ["gilberts"], "truk": ["carolines"], "crete": ["aegean", "emed", "cmed"], "cyprus": ["emed"],
    "london": ["north_sea"], "istanbul": ["black", "aegean"], "bursa": ["aegean", "black"], "cairo": [], "tunis": ["cmed", "tyrrhenian", "wmed"], "palermo": ["tyrrhenian", "cmed"], "dairen": ["yellow"]}
LODS = [(0.030, 0.0006), (0.13, 0.03)]      # simplification, smallest island kept (map units)


def merc(lat):
    return np.degrees(np.log(np.tan(np.radians(45.0 + np.clip(lat, -84, 84.5) / 2.0))))


def project(g):
    return shapely.transform(g, lambda a: np.column_stack([a[:, 0], merc(a[:, 1])]))


def polys(g):
    return zones._polys(g)


def segments(cov: dict):
    """{(a, b): segments} and {a: coast segments} of a valid coverage."""
    own = {}
    for r, g in cov.items():
        for p in polys(g):
            for ring in [p.exterior, *p.interiors]:
                c = [tuple(x) for x in np.round(np.asarray(ring.coords), 5)]
                for a, b in zip(c, c[1:]):
                    if a != b:
                        own.setdefault((a, b) if a < b else (b, a), []).append(r)
    edges, coast = collections.defaultdict(list), collections.defaultdict(list)
    for s, who in own.items():
        who = sorted(set(who))
        if len(who) == 1:
            coast[who[0]].append(s)
        else:
            edges[(who[0], who[1])].append(s)
    return edges, coast


class Bin:
    def __init__(self):
        self.v, self.i, self.nv, self.ni = [], [], 0, 0

    def verts(self, a):
        a = np.asarray(a, dtype="<f4").reshape(-1, 2)
        at = self.nv
        self.v.append(a)
        self.nv += len(a)
        return [at, len(a)]

    def index(self, a):
        a = np.asarray(a, dtype="<i4").ravel()
        at = self.ni
        self.i.append(a)
        self.ni += len(a)
        return [at, len(a)]

    def mesh(self, plist):
        """Triangles of a list of polygons (holes respected): [first vertex, count, first index, count]."""
        vs, idx, n = [], [], 0
        for p in plist:
            tris = shapely.constrained_delaunay_triangles(p)
            t = shapely.get_coordinates(tris).reshape(-1, 4, 2)[:, :3]
            if not len(t):
                continue
            u, inv = np.unique(np.round(t.reshape(-1, 2), 6), axis=0, return_inverse=True)
            vs.append(u)
            idx.append(inv.ravel() + n)
            n += len(u)
        if not vs:
            return [0, 0, 0, 0]
        return self.verts(np.vstack(vs)) + self.index(np.concatenate(idx))


def read_seas():
    seas, lanes = {}, []
    for line in open(os.path.join(HERE, "seas.txt"), encoding="utf-8"):
        line = line.strip()
        if not line or line[0] == "#":
            continue
        if line[0] == "=":
            lanes.append(line[1:].split())
            continue
        f = line.split("|")
        more = [tuple(map(float, x.split(","))) for x in f[5].split(";") if x]
        seas[f[0]] = {"name": f[1], "lonlat": [float(f[2]), float(f[3])], "ne": [x for x in f[4].split(";") if x], "anchors": [(float(f[2]), float(f[3]))] + more, "lanes": {}}
    for x in lanes:
        gate = x[2] if len(x) > 2 else ""
        seas[x[0]]["lanes"][x[1]] = gate
        seas[x[1]]["lanes"][x[0]] = gate
    return seas


def far(lon1, lat1, lon2, lat2):
    a, b = np.radians(lat1), np.radians(lat2)
    d = np.radians(np.asarray(lon1) - lon2)
    return np.degrees(np.arccos(np.clip(np.sin(a) * np.sin(b) + np.cos(a) * np.cos(b) * np.cos(d), -1, 1)))


OCEANS = {"North Atlantic Ocean", "North Pacific Ocean", "South Pacific Ocean", "INDIAN OCEAN", "South Atlantic Ocean", "SOUTHERN OCEAN", "Mediterranean Sea", "Tasman Sea", "Coral Sea"}


def sea_of_coast(coast, seas, ne):
    """{region: {sea: length of its coast there}}; coast in lon/lat."""
    d = json.load(open(os.path.join(ne, "ne_10m_geography_marine_polys.geojson")))
    name2 = {n: z for z, s in seas.items() for n in s["ne"]}
    wet, who = [], []
    for f in d["features"]:
        n = f["properties"]["name"]
        if n in name2 or n in OCEANS or n is None:
            wet.append(shape(f["geometry"]).buffer(0))
            who.append(name2.get(n, "?"))
    # small named seas before the oceans
    wet = [w.buffer(0.08) if who[i] != "?" else w for i, w in enumerate(wet)]
    tree = STRtree(wet)
    med = {"wmed", "tyrrhenian", "cmed", "emed", "adriatic", "aegean"}
    closed = med | {"black", "caspian", "baltic", "redsea", "gulf"}
    anchors = [(z, x, y) for z, s in seas.items() if z not in closed for x, y in s["anchors"]]
    A = np.array([[x, y] for _, x, y in anchors])
    M = [(z, x, y) for z in med for x, y in seas[z]["anchors"]]
    out = {}
    for r, segs in coast.items():
        s = np.array(segs)
        mid = s.mean(axis=1)
        ln = np.hypot((s[:, 0, 0] - s[:, 1, 0]) * np.cos(np.radians(mid[:, 1])), s[:, 0, 1] - s[:, 1, 1])
        lon = (mid[:, 0] + 180.0) % 360.0 - 180.0
        pts = shapely.points(lon, mid[:, 1])
        a, b = tree.query_nearest(pts, max_distance=0.6)
        cand = collections.defaultdict(list)
        for i, j in zip(a, b):
            cand[int(i)].append(who[int(j)])
        got = collections.Counter()
        for i in range(len(s)):
            c = [x for x in cand.get(i, []) if x != "?"]
            if c:
                z = c[0]
            elif 0 < lon[i] < 36.5 and 30 < mid[i, 1] < 41.5 and not (lon[i] > 32.2 and mid[i, 1] < 31.0):
                k = np.argmin([far(lon[i], mid[i, 1], x, y) for _, x, y in M])
                z = M[int(k)][0]
            else:
                z = anchors[int(np.argmin(far(A[:, 0], A[:, 1], lon[i], mid[i, 1])))][0]
            got[z] += float(ln[i])
        out[r] = got
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("ne")
    ap.add_argument("out")
    ap.add_argument("--cache", default="")
    ap.add_argument("--raster", default="")
    a = ap.parse_args()
    os.makedirs(a.out, exist_ok=True)
    seeds, shp = shapes.regions(a.ne, a.cache)
    ids = list(shp)
    lakes = [shape(f["geometry"]).buffer(0) for f in json.load(open(os.path.join(a.ne, "ne_10m_lakes.geojson")))["features"]
             if f["geometry"] and (f["properties"]["scalerank"] or 0) <= 4 and "eservoir" not in (f["properties"]["featurecla"] or "")]
    lakes = [g for g in lakes if g.area > 0.06]
    big = shapely.unary_union([g for g in lakes if g.area > 0.25])

    # ---- borders in lon/lat, for neighbours and coasts
    edges, coast = segments(shp)
    near = collections.defaultdict(set)
    for (r, q), segs in edges.items():
        ml = shapely.multilinestrings([shapely.linestrings(s) for s in segs])
        dry = ml.difference(big)
        if dry.length > 0.035:
            near[r].add(q)
            near[q].add(r)
    for r, q in STRAITS:
        assert r in shp and q in shp, (r, q)
        near[r].add(q)
        near[q].add(r)
    seas = read_seas()
    wet = sea_of_coast(coast, seas, a.ne)
    k = {r: math.cos(math.radians(seeds[r]["lonlat"][1])) for r in ids}
    land = collections.Counter()
    for r in ids:
        land[seeds[r]["core"]] += shp[r].area * k[r]
    regions = {}
    for r in ids:
        s = dict(seeds[r])
        c = wet.get(r, {})
        whole = sum(c.values())
        z = [x for x, n in sorted(c.items(), key=lambda t: -t[1]) if n > max(0.12, 0.12 * whole) or (n == max(c.values()) and n > 0.05)]
        z = SEA_OF.get(r, z)
        s.update({"country": s["core"], "neighbors": sorted(near[r]), "seas": z, "port": z[0] if z else "", "share": round(shp[r].area * k[r] / land[s["core"]], 4),
                  "km2": int(shp[r].area * k[r] * 12364)})
        regions[r] = s
    lone = [r for r in ids if not near[r] and not regions[r]["seas"]]
    print("without neighbours and sea:", lone)
    json.dump({"_note": "World of 1 September 1939. Borders: Natural Earth (public domain), cut by tools/. A region: name, lonlat, core, owner, neighbors, seas.", "regions": regions},
              open(os.path.join(a.out, "regions.json"), "w"), ensure_ascii=False, separators=(",", ":"))
    for z, s in seas.items():
        s["coast"] = sorted(r for r in ids if z in regions[r]["seas"])
        del s["ne"], s["anchors"]
        s["lonlat"] = [(s["lonlat"][0] + 180.0) % 360.0 - 180.0, s["lonlat"][1]]
    json.dump(seas, open(os.path.join(a.out, "seas.json"), "w"), ensure_ascii=False, separators=(",", ":"))
    print("seas without coast:", [z for z in seas if not seas[z]["coast"]])

    # ---- geometry
    merged = {r: project(g) for r, g in shp.items()}
    B = Bin()
    head = {"_note": "Mercator degrees, y north. regions: [first vertex, vertices, first index, indices, x, y, w, h]; edges and coast: [first vertex, vertices] of segment pairs.", "lods": []}
    for n, (tol, small) in enumerate(LODS):
        arr = shapely.coverage_simplify(np.array([merged[r] for r in ids], dtype=object), tol)
        cov = {}
        for r, g in zip(ids, arr):
            ps = sorted(polys(g), key=lambda p: -p.area)
            keep = [p for i, p in enumerate(ps) if i == 0 or p.area > small]
            if not keep:
                print("  lost in lod", n, r)
                keep = polys(merged[r])
            cov[r] = MultiPolygon(keep)
        e, c = segments(cov)
        lod = {"regions": {}, "edges": {}, "coast": {}, "rings": {}}
        for r, g in cov.items():
            x0, y0, x1, y1 = g.bounds
            lod["regions"][r] = B.mesh(polys(g)) + [round(x0, 3), round(y0, 3), round(x1 - x0, 3), round(y1 - y0, 3)]
            if n == 0:
                lod["rings"][r] = [B.verts(np.asarray(p.exterior.coords)[:-1]) for p in polys(g)]
        for (r, q), s in e.items():
            lod["edges"][r + "|" + q] = B.verts(s)
        for r, s in c.items():
            lod["coast"][r] = B.verts(s)
        lod["lakes"] = B.mesh([p for g in lakes for p in polys(project(g).simplify(tol))])
        head["lods"].append(lod)
        print("lod %d: %d vertices so far, %d edges" % (n, B.nv, len(e)))
    # railways
    rail = []
    for f in json.load(open(os.path.join(a.ne, "ne_10m_railroads.geojson")))["features"]:
        if f["geometry"] is None or (f["properties"].get("scalerank") or 9) > 8:
            continue
        g = project(shape(f["geometry"])).simplify(0.05)
        for ln in getattr(g, "geoms", [g]):
            c = np.asarray(ln.coords)
            if ln.length > 0.15:
                rail.append(np.stack([c[:-1], c[1:]], axis=1).reshape(-1, 2))
    head["rail"] = B.verts(np.vstack(rail))
    head["ports"] = [[round(f["geometry"]["coordinates"][0], 2), round(float(merc(f["geometry"]["coordinates"][1])), 2)] for f in
                     json.load(open(os.path.join(a.ne, "ne_10m_ports.geojson")))["features"] if (f["properties"].get("scalerank") or 9) <= 5]
    head["vertices"], head["indices"] = B.nv, B.ni
    json.dump(head, open(os.path.join(a.out, "geometry.json"), "w"), separators=(",", ":"))
    with open(os.path.join(a.out, "geometry.bin"), "wb") as f:
        f.write(np.vstack(B.v).tobytes())
        f.write(np.concatenate(B.i).tobytes())
    print("vertices", B.nv, "indices", B.ni, "rail", head["rail"], "ports", len(head["ports"]))
    if a.raster:
        raster(a.raster, a.out)


def raster(tif, out):
    from PIL import Image
    Image.MAX_IMAGE_PIXELS = None
    src = np.asarray(Image.open(tif).convert("RGB").resize((9600, 4800), Image.LANCZOS))
    lo, hi, u = float(merc(-58.0)), float(merc(80.0)), 9600 / 360.0
    h = int((hi - lo) * u)
    y = hi - (np.arange(h) + 0.5) / u
    lat = np.degrees(2 * np.arctan(np.exp(np.radians(y)))) - 90.0
    row = np.clip((90.0 - lat) / 180.0 * 4800 - 0.5, 0, 4799)
    r0 = np.floor(row).astype(int)
    w = (row - r0)[:, None, None].astype(np.float32)
    img = np.empty((h, 9600, 3), np.uint8)
    for s in range(0, h, 400):
        i = slice(s, min(h, s + 400))
        img[i] = (src[r0[i]] * (1 - w[i]) + src[np.minimum(4799, r0[i] + 1)] * w[i]).astype(np.uint8)
    Image.fromarray(img).save(os.path.join(out, "basemap.jpg"), quality=86)
    json.dump({"_note": "Natural Earth I with shaded relief, water and drainages, 1:10m, public domain. Mercator.", "file": "basemap.jpg", "bounds": [-180.0, lo, 180.0, hi], "size": [9600, h]},
              open(os.path.join(out, "basemap.json"), "w"))
    print("basemap 9600 x", h)


if __name__ == "__main__":
    main()
