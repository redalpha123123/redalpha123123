"""Zones: polygons with one sovereignty line of 1 September 1939, put together from Natural Earth admin-1 units and a few hand-drawn cuts.
A zone is only geometry. Which regions lie in it and who owns them comes from tools/regions/*.csv.

  zones.build(ne_dir) -> {zone id: [(unit id, shapely polygon), ...]}
"""
from __future__ import annotations
import json, os, collections
from shapely.geometry import shape, Polygon, MultiPolygon, box
from shapely.ops import unary_union
from shapely.affinity import translate

# modern country (NE adm0_a3) -> zone. Whatever is not listed is a zone of its own name, or DROP.
ADM0 = {
    "AUT": "DEU", "GEO": "SOV", "ARM": "SOV", "AZE": "SOV", "KAZ": "SOV", "UZB": "SOV", "TKM": "SOV", "KGZ": "SOV", "TJK": "SOV", "KAB": "SOV",
    "RUS": "SOV", "UKR": "SOV", "BLR": "SOV", "SVN": "YUG", "HRV": "YUG", "BIH": "YUG", "SRB": "YUG", "KOS": "YUG", "MNE": "YUG", "MKD": "YUG",
    "MDA": "ROU", "CZE": "BOH", "ALD": "FIN", "LIE": "CHE", "SMR": "ITA", "VAT": "ITA", "MCO": "FRA", "AND": "ESP", "GIB": "ESP", "IMN": "GBR",
    "GGY": "GBR", "JEY": "GBR", "FRO": "FRO", "CYN": "CYP", "CNM": "CYP", "ESB": "CYP", "WSB": "CYP",
    "ISR": "PAL", "PSX": "PAL", "LBN": "SYR", "KWT": "IRQ", "QAT": "ARA", "BHR": "ARA", "ARE": "ARA", "OMN": "ARA", "SAU": "SAU",
    "SDS": "SDN", "ERI": "ETH", "SOM": "ETH", "SOL": "SOL", "DJI": "SOL", "SAH": "SAH",
    "MRT": "AOF", "SEN": "AOF", "MLI": "AOF", "GIN": "AOF", "CIV": "AOF", "BFA": "AOF", "BEN": "AOF", "NER": "AOF", "TGO": "AOF",
    "TCD": "AEF", "CAF": "AEF", "COG": "AEF", "GAB": "AEF", "CMR": "AEF", "GMB": "GMB", "RWA": "COD", "BDI": "COD",
    "UGA": "KEN", "TZA": "KEN", "KEN": "KEN", "ZMB": "RHO", "MWI": "RHO", "ZWE": "RHO", "BWA": "ZAF", "LSO": "ZAF", "SWZ": "ZAF", "NAM": "ZAF",
    "PAK": "IND", "BGD": "IND", "KAS": "IND", "LAO": "IDC", "KHM": "IDC", "VNM": "IDC", "SGP": "MYS", "BRN": "BOR", "PRK": "KOR", "KOR": "KOR",
    "MAC": "MAC", "HKG": "HKG", "TLS": "TLS", "COM": "MDG", "SYC": "MUS", "MUS": "MUS",
    "HTI": "HTI", "GRL": "GRL", "CUW": "ANT", "ABW": "ANT", "TTO": "TTO", "BRB": "TTO", "GRD": "TTO", "VCT": "TTO", "LCA": "TTO", "DMA": "TTO",
    "ATG": "TTO", "KNA": "TTO", "MSR": "TTO", "AIA": "TTO", "VGB": "PRI", "VIR": "PRI", "BLM": "PRI", "MAF": "PRI", "SXM": "PRI",
    "TCA": "BHS", "BHS": "BHS", "CYM": "JAM", "JAM": "JAM", "BLZ": "BLZ", "GUY": "GUY", "SUR": "GUY",
}
DROP = {"ATA", "ATF", "HMD", "IOA", "IOT", "CLP", "CSI", "PGA", "SGS", "USG", "SPM", "NFK", "PCN", "NIU", "SCR", "BJN", "SER", "BRI", "BRT", "FLK_"}
# single units (iso_3166_2) -> zone
UNIT = {
    "CZ-US": "DEU", "CZ-LI": "DEU", "CZ-KA": "DEU", "PL-ZP": "DEU", "PL-LB": "DEU", "PL-DS": "DEU", "PL-OP": "DEU", "PL-WN": "DEU", "RU-KGD": "DEU", "LT-KL": "DEU",
    "UA-46": "POL", "UA-26": "POL", "UA-61": "POL", "UA-07": "POL", "UA-56": "POL", "BY-BR": "POL", "BY-HR": "POL", "LT-VL": "POL",
    "SK-KI": "HUN", "UA-21": "HUN", "UA-77": "ROU", "BG-08": "ROU", "BG-19": "ROU", "HR-18": "ITA",
    "RU-TY": "TAN", "CN-HL": "MAN", "CN-JL": "MAN", "CN-LN": "MAN", "CN-XJ": "SIK", "CN-XZ": "TIB",
    "MY-12": "BOR", "MY-13": "BOR", "MY-15": "BOR", "IN-GA": "GOA", "CA-NL": "NFL", "US-AK": "ALA", "US-HI": "HAW",
}
# polygons (lon, lat): the part of the zones named in `of` that lies inside goes to `to`
CUTS = [
    # Poland: Danzig, the German Pomerania west of the corridor, western White Russia
    ("DEU", ["POL"], [(16.0, 55.2), (17.95, 55.2), (17.75, 54.4), (17.3, 53.9), (17.05, 53.45), (16.0, 53.3)]),
    ("DEU", ["POL"], [(18.35, 54.55), (18.95, 54.75), (19.75, 54.6), (19.5, 54.1), (19.45, 53.72), (18.86, 53.55), (18.72, 53.95), (18.35, 54.2)]),
    ("POL", ["SOV"], [(24.0, 56.2), (28.35, 56.2), (28.1, 55.55), (27.75, 55.0), (27.35, 54.6), (26.95, 54.15), (26.9, 53.6), (27.05, 53.1), (27.3, 52.6), (27.6, 52.0), (23.0, 51.0)]),
    # Hungary: southern Slovakia
    ("HUN", ["SVK"], [(17.0, 47.5), (17.3, 48.0), (17.9, 48.1), (18.5, 48.12), (19.2, 48.18), (19.9, 48.33), (20.5, 48.55), (21.2, 48.8), (22.6, 48.8), (22.6, 47.5)]),
    # Rumania: southern Bessarabia (the bank of the Dniester)
    ("ROU", ["SOV"], [(28.0, 45.0), (30.0, 45.0), (30.55, 46.05), (30.25, 46.35), (29.95, 46.55), (28.5, 46.8), (28.0, 46.0)]),
    # ... and the land beyond the Dniester stays Soviet
    ("SOV", ["ROU"], [(28.55, 48.17), (28.85, 47.95), (29.05, 47.6), (29.15, 47.3), (29.45, 46.95), (29.6, 46.72), (29.95, 46.62), (30.4, 46.5), (30.4, 48.4), (28.5, 48.4)]),
    # Italy: the Julian March, Fiume, Zara; the Dodecanese is a zone of its own
    ("ITA", ["YUG"], [(13.2, 46.7), (13.75, 46.45), (14.0, 46.2), (14.15, 45.85), (14.45, 45.55), (14.5, 45.3), (14.3, 45.2), (13.9, 45.3), (13.2, 45.6)]),
    ("ITA", ["YUG"], [(15.12, 44.22), (15.32, 44.16), (15.36, 44.06), (15.27, 44.03), (15.12, 44.12)]),
    ("DOD", ["GRC"], [(26.25, 37.6), (27.6, 37.6), (28.6, 36.8), (28.6, 35.7), (27.4, 35.2), (26.6, 35.25), (26.2, 36.3)]),
    ("CRT", ["GRC"], [(23.2, 35.8), (26.5, 35.8), (26.5, 34.6), (23.2, 34.6)]),
    # Finland: the Karelian Isthmus, Ladoga Karelia, Petsamo
    ("FIN", ["SOV"], [(26.5, 60.0), (28.6, 60.05), (29.75, 60.18), (30.15, 60.22), (30.55, 60.45), (30.95, 60.6), (31.5, 61.0), (32.4, 61.15), (32.7, 61.6), (32.0, 62.2), (31.6, 62.9), (30.0, 63.2), (28.0, 61.4)]),
    ("FIN", ["SOV"], [(28.2, 68.3), (30.0, 68.7), (31.1, 69.2), (31.9, 69.6), (32.2, 70.2), (30.5, 70.2), (28.2, 69.6)]),
    # Japan: southern Sakhalin, the Kuriles
    ("KRF", ["SOV"], [(141.2, 50.0), (145.3, 50.0), (145.3, 45.5), (141.2, 45.5)]),
    ("KUR", ["SOV"], [(145.3, 42.5), (145.3, 48.5), (154.0, 51.05), (157.3, 51.05), (157.3, 43.0)]),
    # Manchukuo: Jehol and the Hsingan provinces; the Kwantung lease; Mengchiang
    ("MAN", ["CHN"], [(126.0, 54.5), (115.5, 54.5), (115.5, 46.7), (117.3, 46.4), (118.5, 45.4), (117.6, 44.6), (116.3, 43.2), (116.4, 42.0), (116.9, 41.2), (117.4, 40.65), (118.4, 40.45), (119.75, 40.0), (126.0, 40.0)]),
    ("KWA", ["MAN"], [(120.8, 38.4), (122.7, 38.4), (122.7, 39.35), (121.4, 39.45), (120.8, 39.4)]),
    ("MEN", ["CHN"], [(116.6, 47.0), (110.3, 45.2), (107.5, 42.6), (107.3, 41.2), (109.2, 40.3), (111.2, 40.2), (112.1, 39.6), (113.6, 39.5), (114.6, 40.0), (115.6, 40.35), (116.3, 41.0), (116.6, 42.2), (118.8, 45.5)]),
    # Africa: Spanish Morocco, Ifni; the Suez Canal
    ("SPM", ["MAR"], [(-6.2, 36.1), (-2.2, 35.5), (-2.4, 35.05), (-3.6, 34.85), (-5.0, 34.95), (-6.2, 35.05)]),
    ("SUZ", ["EGY"], [(32.0, 31.6), (32.65, 31.4), (32.75, 29.75), (32.35, 29.7), (32.05, 30.2), (31.95, 30.9)]),
    ("SAH", ["MAR"], [(-18, 27.67), (-8.67, 27.67), (-8.67, 20.5), (-18, 20.5)]),
    # islands and overseas parts that Natural Earth keeps with the mother country
    ("GIB", ["ESP"], [(-5.47, 36.05), (-5.28, 36.05), (-5.28, 36.22), (-5.47, 36.22)]),
    ("CIS", ["ESP"], [(-19, 27), (-13, 27), (-13, 30), (-19, 30)]),
    ("AZO", ["PRT"], [(-32, 36), (-24, 36), (-24, 40.5), (-32, 40.5)]),
    ("MDR", ["PRT"], [(-18, 29.5), (-15.5, 29.5), (-15.5, 33.5), (-18, 33.5)]),
    ("CAY", ["FRA"], [(-55, 1.5), (-51, 1.5), (-51, 6.5), (-55, 6.5)]),
    ("MTQ", ["FRA"], [(-62.5, 14), (-60, 14), (-60, 17), (-62.5, 17)]),
    ("REU", ["FRA"], [(54.5, -22), (56.5, -22), (56.5, -20), (54.5, -20)]),
    ("MDG", ["FRA"], [(44.5, -13.5), (45.8, -13.5), (45.8, -12.2), (44.5, -12.2)]),
    ("DROP", ["NLD"], [(-70, 11), (-62, 11), (-62, 18), (-70, 18)]),
    ("BUG", ["PNG"], [(154.0, -4.8), (156.3, -4.8), (156.3, -7.3), (154.0, -7.3)]),
    ("NBR", ["PNG"], [(147.8, -3.9), (148.1, -5.6), (149.0, -6.6), (152.6, -6.4), (153.6, -4.8), (154.0, -2.0), (149.0, -1.4), (145.8, -1.4), (145.8, -3.0), (147.8, -3.2)]),
    ("RYU", ["JPN"], [(122, 23.5), (132, 23.5), (132, 27.95), (128.0, 27.95), (122, 27.0)]),
    ("BON", ["JPN"], [(139.5, 23.0), (155, 23.0), (155, 28.5), (139.5, 28.5)]),
    ("ANI", ["IND"], [(91.5, 6), (94.8, 6), (94.8, 14.5), (91.5, 14.5)]),
    ("MDV", ["IND"], [(71.0, 8), (74.2, 8), (74.2, 12.6), (71.0, 12.6)]),
    ("SOK", ["YEM"], [(52, 11.5), (55, 11.5), (55, 13.2), (52, 13.2)]),
    ("ADE", ["YEM"], [(43.4, 12.4), (44.6, 13.6), (45.4, 14.2), (46.2, 15.4), (48.8, 18.8), (53.5, 19.5), (53.5, 12.0), (43.4, 12.0)]),
    ("GAL", ["ECU"], [(-93, -2), (-88, -2), (-88, 2), (-93, 2)]),
]
PACIFIC_WRAP = -168.5      # everything of the Soviet Far East and the Aleutians beyond the date line is moved next to its mainland


def _polys(g):
    if g.is_empty:
        return []
    if g.geom_type == "Polygon":
        return [g]
    return [p for p in getattr(g, "geoms", []) if p.geom_type == "Polygon" and p.area > 0]


def build(ne_dir: str):
    d = json.load(open(os.path.join(ne_dir, "ne_10m_admin_1_states_provinces.geojson")))
    units = []      # [zone, unit id, polygon]
    for f in d["features"]:
        p = f["properties"]
        a3 = p["adm0_a3"]
        if a3 in DROP:
            continue
        iso = p["iso_3166_2"] or ""
        zone = UNIT.get(iso, ADM0.get(a3, a3))
        g = shape(f["geometry"])
        if not g.is_valid:
            g = g.buffer(0)
        parts = _polys(g)
        # Chukotka and Fiji are cut by the date line: put them together again
        if a3 in ("RUS", "FJI"):
            parts = [translate(q, 360) if q.centroid.x < -100 else q for q in parts]
        if a3 == "USA" and iso == "US-AK":
            parts = [translate(q, -360) if q.centroid.x > 100 else q for q in parts]
        units.append([zone, p["adm1_code"], unary_union(parts) if len(parts) > 1 else parts[0]])
    for to, of, ring in CUTS:
        cut = Polygon(ring)
        if not cut.is_valid:
            cut = cut.buffer(0)
        more = []
        for u in units:
            if u[0] not in of or not u[2].intersects(cut):
                continue
            inside = u[2].intersection(cut)
            if inside.area < 1e-6:
                continue
            u[2] = u[2].difference(cut)
            more.append([to, u[1] + "/" + to, unary_union(_polys(inside))])
        units = [u for u in units if u[2].area > 1e-7] + more
    out = collections.defaultdict(list)
    for z, uid, g in units:
        if z != "DROP":
            out[z].append((uid, g))
    return dict(out)


if __name__ == "__main__":
    import sys
    z = build(sys.argv[1])
    for k in sorted(z):
        g = unary_union([x[1] for x in z[k]])
        b = g.bounds
        print(k, len(z[k]), "%.1f" % g.area, "%.0f,%.0f,%.0f,%.0f" % b)
