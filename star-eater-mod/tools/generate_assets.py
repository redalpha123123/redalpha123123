#!/usr/bin/env python3
"""Builds the Star-Eater's GeckoLib model, animations and textures.

Run from the project root:  python3 tools/generate_assets.py
Needs Pillow and numpy. The output files open in Blockbench, so they can also be edited by hand from there.

Model space: 16 units = 1 block, +Y is up and -Z is the front. The model is 160 units (10 blocks) tall and the
renderer scales it by 1, 2.5 or 5 for the three growth stages.
"""
import json
import math
import random
from pathlib import Path

import numpy as np
from PIL import Image

ASSETS = Path(__file__).resolve().parent.parent / "src/main/resources/assets/stareater"
TEX = 256
CORE_Y = 88  # 55% of 160, the same point as StarEaterEntity.CORE_HEIGHT
rng = random.Random(7)

# ------------------------------------------------------------------------------------------------ texture atlas

# name: x, y, width, height
ATLAS = {
    "flesh": (0, 0, 128, 96),
    "chitin": (128, 0, 128, 96),
    "crack": (0, 96, 64, 64),
    "horn": (64, 96, 64, 64),
    "eye": (128, 96, 32, 32),
    "tooth": (160, 96, 32, 32),
    "glow": (192, 96, 32, 32),
    "throat": (224, 96, 32, 32),
    "sucker": (128, 128, 32, 32),
    "iris": (160, 128, 32, 32),
    "horn_dark": (128, 160, 64, 64),
    "disk_in": (0, 160, 128, 32),
    "disk_out": (0, 192, 128, 32),
}


def noise(w, h, cell, seed):
    """Smooth value noise in 0..1."""
    r = np.random.default_rng(seed)
    gw, gh = w // cell + 2, h // cell + 2
    grid = r.random((gh, gw))
    ys, xs = np.mgrid[0:h, 0:w] / cell
    x0, y0 = xs.astype(int), ys.astype(int)
    fx, fy = xs - x0, ys - y0
    fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
    top = grid[y0, x0] * (1 - fx) + grid[y0, x0 + 1] * fx
    bottom = grid[y0 + 1, x0] * (1 - fx) + grid[y0 + 1, x0 + 1] * fx
    return top * (1 - fy) + bottom * fy


def fractal(w, h, seed):
    return noise(w, h, 24, seed) * 0.5 + noise(w, h, 9, seed + 1) * 0.3 + noise(w, h, 3, seed + 2) * 0.2


def ramp(values, stops):
    """Maps 0..1 to colours, in hard steps like hand-made pixel art."""
    values = np.clip(values, 0, 1)
    out = np.zeros(values.shape + (3,))
    steps = len(stops)
    index = np.minimum((values * steps).astype(int), steps - 1)
    for i, colour in enumerate(stops):
        out[index == i] = colour
    return out


def build_textures():
    rgb = np.zeros((TEX, TEX, 3))
    alpha = np.zeros((TEX, TEX))
    glow = np.zeros((TEX, TEX))

    def put(name, colours, opaque=1.0, glowing=0.0):
        x, y, w, h = ATLAS[name]
        rgb[y:y + h, x:x + w] = colours
        alpha[y:y + h, x:x + w] = opaque
        glow[y:y + h, x:x + w] = glowing

    # Flesh: near-black violet with faint magenta veins and a scatter of swallowed stars.
    x, y, w, h = ATLAS["flesh"]
    f = fractal(w, h, 11)
    f = (f - f.min()) / (f.max() - f.min())
    flesh = ramp(f, [(14, 8, 24), (21, 12, 36), (30, 17, 50), (41, 23, 66), (54, 31, 82)])
    veins = np.abs(noise(w, h, 14, 21) - 0.5)
    flesh[veins < 0.022] = (112, 34, 118)
    glowing = np.zeros((h, w))
    stars = np.random.default_rng(5).random((h, w))
    flesh[stars > 0.993] = (196, 226, 255)
    glowing[stars > 0.993] = 1
    flesh[(stars > 0.988) & (stars <= 0.993)] = (140, 96, 220)
    glowing[(stars > 0.988) & (stars <= 0.993)] = 1
    put("flesh", flesh, glowing=glowing)

    # Chitin: blue-black plates with a lit upper edge every 12 pixels.
    x, y, w, h = ATLAS["chitin"]
    f = fractal(w, h, 31)
    f = (f - f.min()) / (f.max() - f.min())
    rows = (np.mgrid[0:h, 0:w][0] + (noise(w, h, 10, 33) * 5).astype(int)) % 12
    shade = f * 0.6 + np.where(rows == 0, 0.45, np.where(rows == 1, 0.25, np.where(rows >= 10, -0.25, 0.0)))
    chitin = ramp(shade, [(10, 12, 26), (17, 21, 42), (27, 33, 62), (42, 51, 88), (66, 80, 124)])
    put("chitin", chitin)

    # Cracked shell around the core: cyan light leaks through.
    x, y, w, h = ATLAS["crack"]
    f = fractal(w, h, 41)
    f = (f - f.min()) / (f.max() - f.min())
    crack = ramp(f, [(12, 8, 24), (20, 13, 38), (30, 20, 54), (42, 28, 72)])
    line = np.minimum(np.abs(noise(w, h, 11, 43) - 0.5), np.abs(noise(w, h, 16, 47) - 0.5))
    crack[line < 0.055] = (32, 92, 150)
    crack[line < 0.034] = (78, 205, 238)
    crack[line < 0.013] = (222, 252, 255)
    put("crack", crack, glowing=(line < 0.055) * 1.0)

    # Horn: ringed bone. The dark patch is for roots and the pale one for tips. v = 0 is the tip.
    for name, seed, stops in (
            ("horn_dark", 53, [(28, 17, 44), (42, 27, 62), (62, 43, 84), (88, 66, 108), (116, 94, 132)]),
            ("horn", 51, [(88, 66, 108), (116, 94, 132), (150, 130, 158), (188, 172, 186), (226, 216, 216)])):
        x, y, w, h = ATLAS[name]
        rows = np.mgrid[0:h, 0:w][0]
        rings = np.where(rows % 5 == 4, -0.24, np.where(rows % 5 == 0, 0.1, 0.0))
        put(name, ramp(1 - rows / 26 + rings + (fractal(w, h, seed) - 0.5) * 0.5, stops))

    # Eye: white-hot centre, cyan and violet iris, black slit.
    x, y, w, h = ATLAS["eye"]
    yy, xx = np.mgrid[0:h, 0:w]
    dx, dy = xx - 15.5, yy - 15.5
    r = np.hypot(dx, dy)
    angle = np.arctan2(dy, dx)
    fibre = np.sin(angle * 14) * 1.2
    eye = ramp(1 - (r + fibre) / 19, [(38, 10, 70), (92, 32, 170), (150, 62, 240), (70, 160, 250), (120, 232, 255), (235, 255, 255)])
    eye[(np.abs(dx) < 2.6 * np.sqrt(np.clip(1 - (dy / 13) ** 2, 0, 1)))] = (4, 0, 10)
    inside = (r <= 15.6) * 1.0  # cut to a circle
    put("eye", eye, opaque=inside, glowing=inside)

    # The side of the eyeball, behind the iris.
    x, y, w, h = ATLAS["iris"]
    put("iris", ramp(noise(w, h, 5, 57), [(34, 10, 62), (56, 18, 98), (84, 30, 142), (112, 52, 190)]), glowing=1.0)

    x, y, w, h = ATLAS["tooth"]
    v = np.mgrid[0:h, 0:w][0] / h
    put("tooth", ramp(1 - v * 0.8 + (noise(w, h, 4, 61) - 0.5) * 0.3,
                      [(82, 60, 92), (134, 112, 134), (186, 170, 176), (228, 220, 214), (248, 244, 236)]))

    x, y, w, h = ATLAS["glow"]
    put("glow", ramp(noise(w, h, 6, 71) * 0.7 + 0.3,
                     [(44, 120, 190), (64, 176, 226), (110, 226, 250), (176, 246, 255), (236, 255, 255)]), glowing=1.0)

    # Throat: hot pink to violet, seen between the petals.
    x, y, w, h = ATLAS["throat"]
    f = fractal(w, h, 81)
    f = (f - f.min()) / (f.max() - f.min())
    throat = ramp(f, [(60, 8, 66), (104, 14, 96), (160, 26, 130), (216, 60, 160)])
    put("throat", throat, glowing=(f > 0.62) * 1.0)

    x, y, w, h = ATLAS["sucker"]
    yy, xx = np.mgrid[0:h, 0:w] % 8
    r = np.hypot(xx - 3.5, yy - 3.5)
    sucker = np.zeros((h, w, 3)) + (44, 22, 62)
    sucker[r < 3.4] = (122, 62, 138)
    sucker[r < 2.0] = (34, 12, 48)
    put("sucker", sucker)

    # Accretion disk: streaks of swallowed starlight with ragged gaps. v = 0 is the inner edge.
    for name, seed, stops, low, high in (
            ("disk_in", 91, [(190, 60, 60), (240, 120, 50), (255, 184, 80), (255, 226, 150), (255, 252, 232)], 0.10, 0.34),
            ("disk_out", 95, [(70, 20, 120), (130, 30, 150), (196, 48, 140), (236, 92, 92), (250, 150, 80)], 0.24, 0.72)):
        x, y, w, h = ATLAS[name]
        r = np.random.default_rng(seed)
        streak = np.repeat(r.random((h, 1)), w, axis=1) * 0.55 + noise(w, h, 20, seed) * 0.45
        v = np.mgrid[0:h, 0:w][0] / h
        colours = ramp(streak * 0.7 + (1 - v) * 0.4 - 0.05, stops)
        gap = noise(w, h, 7, seed + 1) * 0.5 + np.repeat(r.random((h, 1)), w, axis=1) * 0.5
        solid = gap > low + (high - low) * v
        put(name, colours, opaque=solid * 1.0, glowing=solid * 1.0)

    base = np.dstack([rgb, alpha * 255]).round().astype(np.uint8)
    # GeckoLib takes the shape of the glow from the mask and its colour from the base texture.
    mask = np.dstack([rgb, glow * 255]).round().astype(np.uint8)
    folder = ASSETS / "textures/entity"
    Image.fromarray(base, "RGBA").save(folder / "star_eater.png", optimize=True)
    Image.fromarray(mask, "RGBA").save(folder / "star_eater_glowmask.png", optimize=True)


# ------------------------------------------------------------------------------------------------ model

bones = []


def bone(name, parent=None, pivot=(0, 0, 0), rotation=None):
    b = {"name": name}
    if parent:
        b["parent"] = parent
    b["pivot"] = [round(v, 3) for v in pivot]
    if rotation and any(rotation):
        b["rotation"] = [round(v, 3) for v in rotation]
    b["cubes"] = []
    bones.append(b)
    return b


def face_uv(material, w, h, stretch):
    ax, ay, aw, ah = ATLAS[material]
    if stretch:  # the whole patch on one face, for eyes and disk segments
        return {"uv": [ax, ay], "uv_size": [aw, ah]}
    w, h = min(max(1, round(w)), aw), min(max(1, round(h)), ah)
    u = ax + rng.randint(0, aw - w)
    # Horns and teeth shade from tip to root, so they always start at the top of the patch.
    v = ay if material in ("horn", "horn_dark", "tooth") else ay + rng.randint(0, ah - h)
    return {"uv": [u, v], "uv_size": [w, h]}


def cube(b, origin, size, material, rotation=None, pivot=None, faces=None, inflate=None):
    """faces limits which sides exist."""
    sx, sy, sz = size
    dims = {"north": (sx, sy), "south": (sx, sy), "east": (sz, sy), "west": (sz, sy), "up": (sx, sz), "down": (sx, sz)}
    c = {"origin": [round(v, 3) for v in origin], "size": [round(v, 3) for v in size]}
    if inflate:
        c["inflate"] = inflate
    if rotation:
        c["pivot"] = [round(v, 3) for v in pivot]
        c["rotation"] = [round(v, 3) for v in rotation]
    c["uv"] = {}
    for face, (w, h) in dims.items():
        if faces and face not in faces:
            continue
        c["uv"][face] = face_uv(material, w, h, material == "eye" or material.startswith("disk"))
    b["cubes"].append(c)


def centred(b, cx, cy, cz, sx, sy, sz, material, **kw):
    cube(b, (cx - sx / 2, cy - sy / 2, cz - sz / 2), (sx, sy, sz), material, **kw)


def build_model():
    bone("root")
    bone("body", "root", (0, CORE_Y, 0))

    # Core: a ball from octagonal layers. Each octagon is four overlapping boxes.
    core = bone("core", "body", (0, CORE_Y, 0))
    radius = 24
    for layer in range(8):
        y = -21 + layer * 6
        apothem = math.sqrt(radius ** 2 - y ** 2)
        for turn in range(4):
            shrink = turn * 0.12  # keeps the overlapping tops from flickering
            centred(core, 0, CORE_Y + y, 0, apothem * 2, 6 - shrink, apothem * 0.828,
                    "crack" if layer in (2, 3, 4, 5) else "flesh", rotation=(0, turn * 45, 0), pivot=(0, CORE_Y, 0))

    # Maw: an eye in a throat, ringed by six toothed petals.
    maw = bone("maw", "body", (0, CORE_Y, -20))
    for turn in range(4):
        centred(maw, 0, CORE_Y, -23.5, 26, 10.8, 7 - turn * 0.12, "throat", rotation=(0, 0, turn * 45), pivot=(0, CORE_Y, -23.5))
    eye = bone("eye", "maw", (0, CORE_Y, -24))
    for turn in range(4):
        centred(eye, 0, CORE_Y, -26, 18, 7.4, 6 - turn * 0.12, "iris", rotation=(0, 0, turn * 45), pivot=(0, CORE_Y, -26))
        centred(eye, 0, CORE_Y, -24.6, 21, 8.7, 5 - turn * 0.12, "chitin", rotation=(0, 0, turn * 45), pivot=(0, CORE_Y, -24.6))
    centred(eye, 0, CORE_Y, -29.2, 17, 17, 0, "eye", faces=("north",))

    for i in range(6):
        ring = bone(f"petal_{i}", "maw", (0, CORE_Y, -22), (0, 0, i * 60))
        del ring["cubes"]
        inner = bone(f"petal_{i}_inner", f"petal_{i}", (0, CORE_Y + 11, -24), (-28, 0, 0))
        centred(inner, 0, CORE_Y + 18, -24, 13, 15, 4, "flesh")
        centred(inner, 0, CORE_Y + 18, -21.6, 10, 13, 2, "chitin")
        centred(inner, 0, CORE_Y + 18, -26.4, 9, 13, 1, "throat")
        for side in (-1, 1):
            for step in range(3):
                centred(inner, side * 5.5, CORE_Y + 13.5 + step * 4.5, -28, 1.6, 1.8, 5 - step * 0.6, "tooth",
                        rotation=(0, side * 14, 0), pivot=(side * 5.5, CORE_Y + 13.5 + step * 4.5, -26))
        outer = bone(f"petal_{i}_outer", f"petal_{i}_inner", (0, CORE_Y + 25, -24), (-34, 0, 0))
        centred(outer, 0, CORE_Y + 31, -24, 9, 13, 3, "flesh")
        centred(outer, 0, CORE_Y + 31, -25.9, 6, 11, 1, "throat")
        centred(outer, 0, CORE_Y + 40.5, -24, 4.5, 7, 2, "horn")
        for side in (-1, 1):
            centred(outer, side * 3.6, CORE_Y + 30, -27, 1.4, 1.6, 4, "tooth")

    # Small eyes scattered over the shell.
    lesser = bone("lesser_eyes", "body", (0, CORE_Y, 0))
    for yaw, pitch, size in ((48, 28, 6), (-48, 28, 6), (66, 8, 5), (-66, 8, 5), (34, 44, 4), (-34, 44, 4), (84, 30, 4), (-84, 30, 4)):
        turned = {"rotation": (-pitch, yaw, 0), "pivot": (0, CORE_Y, 0)}
        centred(lesser, 0, CORE_Y, -24.5, size + 1, size + 1, 3, "chitin", **turned)
        centred(lesser, 0, CORE_Y, -26.3, size, size, 0, "eye", faces=("north",), **turned)

    # Carapace over the top and back.
    shell = bone("carapace", "body", (0, CORE_Y, 0))
    for pitch, width, length in ((30, 30, 18), (62, 38, 20), (96, 40, 20), (130, 32, 18)):
        for turn in (-38, 0, 38):
            centred(shell, 0, CORE_Y + 26, 0, width * (0.62 if turn else 0.8), 4, length, "chitin",
                    rotation=(pitch - 45, 0, turn), pivot=(0, CORE_Y, 0))

    # Crown of horns, tallest in the middle. The middle one ends at 160.
    for i in range(7):
        side = i - 3
        lean = side * 21
        scale = 1 - abs(side) * 0.13
        base = bone(f"horn_{i}", "body", (0, CORE_Y + 4, 6), (0, 0, lean))
        y0 = CORE_Y + 22
        l1, l2, l3 = 18 * scale, 17 * scale, 16 * scale
        centred(base, 0, y0 + l1 / 2, 6, 7 * scale + 1, l1 + 6, 7 * scale + 1, "chitin")
        middle = bone(f"horn_{i}_mid", f"horn_{i}", (0, y0 + l1, 6), (14, 0, -side * 3))
        centred(middle, 0, y0 + l1 + l2 / 2, 6, 5 * scale + 0.6, l2 + 2, 5 * scale + 0.6, "horn_dark")
        centred(middle, 0, y0 + l1 + 1, 6, 7 * scale, 2.4, 7 * scale, "glow")
        tip = bone(f"horn_{i}_tip", f"horn_{i}_mid", (0, y0 + l1 + l2, 6), (-24, 0, -side * 4))
        centred(tip, 0, y0 + l1 + l2 + l3 / 2, 6, 2.8 * scale + 0.4, l3, 2.8 * scale + 0.4, "horn")

    # Ribs that cage the core from behind.
    for i, height in enumerate((16, 4, -8)):
        for side, label in ((1, "l"), (-1, "r")):
            b = bone(f"rib_{label}_{i}", "body", (side * 8, CORE_Y + height, 22), (0, side * 18, side * (8 - i * 8)))
            centred(b, side * 19, CORE_Y + height, 24, 24, 5, 5, "horn_dark")
            bend = bone(f"rib_{label}_{i}_bend", f"rib_{label}_{i}", (side * 30, CORE_Y + height, 24), (0, side * 62, 0))
            centred(bend, side * 41, CORE_Y + height, 24, 24, 4, 4, "horn_dark")
            end = bone(f"rib_{label}_{i}_end", f"rib_{label}_{i}_bend", (side * 52, CORE_Y + height, 24), (0, side * 42, 0))
            centred(end, side * 59, CORE_Y + height, 24, 16, 2.6, 2.6, "horn")

    # Two heavy arms for the slam.
    for side, label in ((1, "l"), (-1, "r")):
        shoulder = (side * 20, CORE_Y + 6, 2)
        b = bone(f"arm_{label}", "body", shoulder, (0, side * -12, side * -28))
        centred(b, shoulder[0] + side * 15, shoulder[1], shoulder[2], 34, 10, 10, "flesh")
        centred(b, shoulder[0] + side * 15, shoulder[1] + 5.5, shoulder[2], 26, 3, 12, "chitin")
        elbow = (shoulder[0] + side * 31, shoulder[1], shoulder[2])
        fore = bone(f"arm_{label}_fore", f"arm_{label}", elbow, (0, side * -20, side * 92))
        centred(fore, elbow[0] + side * 17, elbow[1], elbow[2], 36, 8, 8, "flesh")
        centred(fore, elbow[0] + side * 15, elbow[1] + 4.5, elbow[2], 30, 3, 9.6, "chitin")
        centred(fore, elbow[0], elbow[1], elbow[2], 11, 11, 11, "crack")
        wrist = (elbow[0] + side * 34, elbow[1], elbow[2])
        hand = bone(f"arm_{label}_hand", f"arm_{label}_fore", wrist, (0, 0, side * 14))
        centred(hand, wrist[0] + side * 3, wrist[1], wrist[2], 9, 9, 11, "crack")
        for spread in (-26, 0, 26):
            centred(hand, wrist[0] + side * 15, wrist[1], wrist[2], 20, 3.4, 3.4, "horn",
                    rotation=(0, spread, 0), pivot=(wrist[0] + side * 4, wrist[1], wrist[2]))

    # Eight tentacles that hang to the ground.
    widths = (10, 8.6, 7.2, 5.8, 4.2)
    for i in range(8):
        yaw = i * 45 + 22.5
        reach = 13
        px, pz = math.sin(math.radians(yaw)) * reach, -math.cos(math.radians(yaw)) * reach
        parent = "body"
        length = 15.5
        top = CORE_Y - 14
        for s, width in enumerate(widths):
            name = f"tentacle_{i}_{s}"
            # The first joint turns the whole chain to face outwards, so later joints only need an X bend.
            rotation = (-26, -yaw, 0) if s == 0 else ((-4, 16, 14, 6)[s - 1], 0, 0)
            pivot = (px, top - s * length, pz)
            b = bone(name, parent, pivot, rotation)
            centred(b, px, top - (s + 0.5) * length, pz, width, length + 1.5, width, "flesh")
            centred(b, px, top - (s + 0.5) * length, pz - width / 2 - 0.4, width * 0.5, length - 2, 1.2, "crack")
            centred(b, px, top - (s + 0.5) * length, pz + width / 2 + 0.2, width * 0.7, length - 1, 0.8, "sucker")
            if s in (1, 2, 3):
                centred(b, px, top - s * length - 5, pz - width / 2 - 3, 2, 2.4, 6, "horn",
                        rotation=(-30, 0, 0), pivot=(px, top - s * length - 5, pz - width / 2))
            parent = name

    # Accretion disk: two rings of flat glowing segments, tilted around the core.
    bone("disk_tilt", "body", (0, CORE_Y - 2, 0), (14, 0, 9)).pop("cubes")
    for ring, material, inner, outer in (("disk_inner", "disk_in", 35, 45), ("disk_outer", "disk_out", 45, 58)):
        b = bone(ring, "disk_tilt", (0, CORE_Y - 2, 0))
        segments = 16
        width = 2 * outer * math.tan(math.pi / segments)
        for i in range(segments):
            lift = 0.25 if i % 2 else -0.25  # neighbours overlap, so they sit at two heights
            cube(b, (-width / 2, CORE_Y - 2 + lift, -outer), (width, 0, outer - inner), material,
                 rotation=(0, i * 360 / segments, 0), pivot=(0, CORE_Y - 2, 0), faces=("up",))
    shards = bone("shards", "disk_tilt", (0, CORE_Y - 2, 0))
    for i in range(9):
        a = math.radians(i * 40 + rng.uniform(-9, 9))
        d = rng.uniform(47, 57)
        s = rng.uniform(3, 6.5)
        x, z = math.cos(a) * d, math.sin(a) * d
        y = CORE_Y - 2 + rng.uniform(-4, 4)
        centred(shards, x, y, z, s, s * 1.3, s, "chitin" if i % 3 else "crack",
                rotation=(rng.uniform(0, 90), rng.uniform(0, 90), rng.uniform(0, 90)), pivot=(x, y, z))

    for b in bones:
        if not b.get("cubes", True):
            del b["cubes"]

    geo = {
        "format_version": "1.12.0",
        "minecraft:geometry": [{
            "description": {
                "identifier": "geometry.star_eater",
                "texture_width": TEX, "texture_height": TEX,
                "visible_bounds_width": 12, "visible_bounds_height": 12, "visible_bounds_offset": [0, 5, 0],
            },
            "bones": bones,
        }],
    }
    (ASSETS / "geo/entity/star_eater.geo.json").write_text(pretty(geo) + "\n")


# ------------------------------------------------------------------------------------------------ animations

def key(vector, easing=None):
    vector = [round(v, 3) for v in vector]
    return {"vector": vector, "easing": easing} if easing else {"vector": vector}


def wave(length, amplitude, cycles=1, phase=0.0, offset=(0, 0, 0), samples=12):
    """A sine that ends where it began, so the loop has no seam."""
    out = {}
    count = samples * cycles
    for k in range(count + 1):
        t = length * k / count
        s = math.sin(2 * math.pi * (cycles * k / count) + phase)
        out[f"{t:.4g}"] = key([offset[a] + amplitude[a] * s for a in range(3)])
    return out


def pose(*frames, easing="easeInOutSine"):
    """frames: (time, x, y, z) or (time, x, y, z, easing). The easing leads up to that frame."""
    out = {}
    for frame in frames:
        t, x, y, z = frame[:4]
        out[f"{t:.4g}"] = key((x, y, z), None if t == 0 else (frame[4] if len(frame) > 4 else easing))
    return out


def tentacles(maker):
    out = {}
    for i in range(8):
        for s in range(5):
            out[f"tentacle_{i}_{s}"] = {"rotation": maker(i, s)}
    return out


def petals(maker):
    out = {}
    for i in range(6):
        out[f"petal_{i}_inner"] = {"rotation": maker(i, 0)}
        out[f"petal_{i}_outer"] = {"rotation": maker(i, 1)}
    return out


def spin(length, inner, outer, shards=None):
    """Turns over the whole clip. Whole numbers keep a loop seamless."""
    turn = lambda n: {"0": key((0, 0, 0)), f"{length:.4g}": key((0, 360 * n, 0))}
    return {
        "disk_inner": {"rotation": turn(inner)},
        "disk_outer": {"rotation": turn(outer)},
        "shards": {"rotation": turn(shards if shards is not None else outer)},
    }


def arms(maker):
    """maker(part, side) with part 0 upper, 1 fore, 2 hand. side is 1 for left and -1 for right."""
    out = {}
    for side, label in ((1, "l"), (-1, "r")):
        for part, suffix in enumerate(("", "_fore", "_hand")):
            out[f"arm_{label}{suffix}"] = {"rotation": maker(part, side)}
    return out


def horns(maker):
    return {f"horn_{i}{suffix}": {"rotation": maker(i, part)} for i in range(7) for part, suffix in enumerate(("", "_mid", "_tip"))}


def ribs(maker):
    out = {}
    for i in range(3):
        for side, label in ((1, "l"), (-1, "r")):
            out[f"rib_{label}_{i}"] = {"rotation": maker(i, side)}
    return out


def shake(start, end, amount, step=0.05, seed=3):
    r = random.Random(seed)
    out = {"0": key((0, 0, 0))}
    t = start
    while t < end:
        out[f"{t:.4g}"] = key([r.uniform(-amount, amount) for _ in range(3)])
        t += step
    out[f"{end:.4g}"] = key((0, 0, 0))
    return out


def build_animations():
    clips = {}

    def clip(name, length, loop, *groups):
        merged = {}
        for group in groups:
            for b, channels in group.items():
                merged.setdefault(b, {}).update(channels)
        entry = {"loop": loop} if loop else {}
        entry["animation_length"] = length
        entry["bones"] = merged
        clips[f"animation.star_eater.{name}"] = entry

    t = 8.0
    clip("idle", t, True,
         {"body": {"position": wave(t, (0, 3.5, 0)), "rotation": wave(t, (1.5, 0, 1.5), phase=1.2)},
          "eye": {"rotation": wave(t, (4, 7, 0), phase=0.6), "scale": wave(t, (0.04, 0.04, 0), 2, offset=(1, 1, 1))},
          "carapace": {"scale": wave(t, (0.015, 0.015, 0.015), 2, offset=(1, 1, 1))}},
         tentacles(lambda i, s: wave(t, (4 + s * 2.2, 0, 3 + s), 1 + i % 2, phase=i * 0.9 - s * 0.7)),
         petals(lambda i, p: wave(t, (5 + p * 4, 0, 0), 2, phase=i * 0.5 - p * 0.6)),
         arms(lambda p, side: wave(t, (0, side * 3, side * (4 + p * 2)), 1, phase=-p * 0.8)),
         horns(lambda i, p: wave(t, (1.2 + p * 1.6, 0, 0.8 * p), 1, phase=i * 0.6 - p * 0.7)),
         ribs(lambda i, side: wave(t, (0, side * 4, 0), 2, phase=-i * 0.7)),
         spin(t, 2, 1))

    t = 4.0
    clip("drift", t, True,
         {"body": {"position": wave(t, (0, 2, 0)), "rotation": wave(t, (2, 0, 2), offset=(-11, 0, 0))},
          "eye": {"rotation": wave(t, (3, 5, 0))}},
         tentacles(lambda i, s: wave(t, (6 + s * 2.5, 0, 4 + s), 1, phase=i * 0.9 - s * 0.8,
                                     offset=(9 * math.cos(math.radians(i * 45 + 22.5)), 0, 9 * -math.sin(math.radians(i * 45 + 22.5))))),
         petals(lambda i, p: wave(t, (6, 0, 0), 1, phase=i * 0.5 - p, offset=(8, 0, 0))),
         arms(lambda p, side: wave(t, (0, side * 4, side * 6), 1, phase=-p * 0.8 + side, offset=(0, side * -16 if p == 0 else 0, 0))),
         spin(t, 2, 1))

    # 1.5 s. The arms land at 0.8 s, which is tick 16 in TentacleSlamGoal.
    t = 1.5
    clip("slam", t, False,
         {"body": {"position": pose((0, 0, 0, 0), (0.5, 0, 10, 4), (0.8, 0, -14, -6, "easeInQuad"), (1.0, 0, -11, -5), (t, 0, 0, 0)),
                   "rotation": pose((0, 0, 0, 0), (0.5, 16, 0, 0), (0.8, -24, 0, 0, "easeInQuad"), (1.0, -20, 0, 0), (t, 0, 0, 0))}},
         arms(lambda p, side: (
             pose((0, 0, 0, 0), (0.5, 0, side * -14, side * -34), (0.8, 0, side * 58, side * 42, "easeInQuad"), (1.05, 0, side * 56, side * 38), (t, 0, 0, 0)) if p == 0 else
             pose((0, 0, 0, 0), (0.5, 0, 0, side * -66), (0.8, 0, side * 14, side * -36, "easeInQuad"), (1.05, 0, side * 14, side * -34), (t, 0, 0, 0)) if p == 1 else
             pose((0, 0, 0, 0), (0.5, 0, 0, side * -30), (0.8, 0, 0, side * 22, "easeInQuad"), (t, 0, 0, 0)))),
         petals(lambda i, p: pose((0, 0, 0, 0), (0.5, 26, 0, 0), (0.85, -10, 0, 0, "easeInQuad"), (t, 0, 0, 0))))

    # 4 s. Gravity triples from 1.0 s to 4.0 s, see GravitySurgeGoal.
    t = 4.0
    clip("surge", t, False,
         {"body": {"position": pose((0, 0, 0, 0), (1.0, 0, 8, 0), (3.6, 0, 11, 0), (3.85, 0, -4, 0, "easeInQuad"), (t, 0, 0, 0)),
                   "rotation": shake(1.0, 3.7, 1.6)},
          "core": {"scale": pose((0, 1, 1, 1), (1.0, 0.9, 0.9, 0.9), (3.6, 0.84, 0.84, 0.84), (3.8, 1.16, 1.16, 1.16, "easeInQuad"), (t, 1, 1, 1))},
          "eye": {"scale": pose((0, 1, 1, 1), (1.0, 1.25, 1.25, 1.1), (3.6, 1.35, 1.35, 1.2), (t, 1, 1, 1))}},
         tentacles(lambda i, s: pose((0, 0, 0, 0), (1.0, -34 if s == 0 else -10, 0, 0), (2.3, -40 if s == 0 else -14, 0, 0),
                                     (3.6, -44 if s == 0 else -16, 0, 0), (3.8, 22 if s == 0 else 14, 0, 0, "easeInQuad"), (t, 0, 0, 0))),
         petals(lambda i, p: pose((0, 0, 0, 0), (1.0, 44 - p * 14, 0, 0), (3.6, 50 - p * 14, 0, 0), (3.8, -18, 0, 0, "easeInQuad"), (t, 0, 0, 0))),
         arms(lambda p, side: pose((0, 0, 0, 0), (1.0, 0, side * -18, side * (30 if p == 0 else -34)), (3.6, 0, side * -22, side * (36 if p == 0 else -40)),
                                   (3.8, 0, side * 40, 0, "easeInQuad"), (t, 0, 0, 0))),
         spin(t, 6, 4))

    # 5 s, the same length as EVOLVE_TICKS. The renderer swells the whole model at the same time.
    t = 5.0
    clip("evolve", t, "hold_on_last_frame",
         {"body": {"position": pose((0, 0, 0, 0), (1.6, 0, 6, 0), (3.8, 0, 9, 0), (4.3, 0, 0, 0), (t, 0, 0, 0)),
                   "rotation": shake(0.8, 4.0, 2.6, seed=9)},
          "core": {"scale": pose((0, 1, 1, 1), (1.6, 0.78, 0.78, 0.78), (2.4, 0.9, 0.9, 0.9), (3.0, 0.76, 0.76, 0.76),
                                 (3.9, 0.7, 0.7, 0.7), (4.2, 1.22, 1.22, 1.22, "easeOutQuad"), (t, 1, 1, 1))},
          "eye": {"scale": pose((0, 1, 1, 1), (3.9, 0.5, 0.5, 0.8), (4.2, 1.5, 1.5, 1.2, "easeOutQuad"), (t, 1, 1, 1))}},
         tentacles(lambda i, s: pose((0, 0, 0, 0), (1.6, 30 if s == 0 else 26, 0, 0), (3.9, 34 if s == 0 else 32, 0, 0),
                                     (4.25, -46 if s == 0 else -14, 0, 0, "easeOutQuad"), (t, 0, 0, 0))),
         petals(lambda i, p: pose((0, 0, 0, 0), (1.6, -26, 0, 0), (3.9, -30, 0, 0), (4.2, 52 - p * 12, 0, 0, "easeOutQuad"), (t, 0, 0, 0))),
         arms(lambda p, side: pose((0, 0, 0, 0), (1.6, 0, side * 44, side * (-14 if p == 0 else 20)), (3.9, 0, side * 50, side * (-16 if p == 0 else 24)),
                                   (4.25, 0, side * -26, side * (46 if p == 0 else -40), "easeOutQuad"), (t, 0, 0, 0))),
         horns(lambda i, p: pose((0, 0, 0, 0), (1.6, 10, 0, 0), (3.9, 14, 0, 0), (4.2, -8, 0, 0, "easeOutQuad"), (t, 0, 0, 0))),
         spin(t, 7, 5))

    t = 2.0
    droop = lambda i, s: wave(t, (3 + s, 0, 2 + s), 1, phase=i * 1.3 - s * 0.6, offset=(12 if s == 0 else 5, 0, 0))
    clip("stagger", t, True,
         {"body": {"position": wave(t, (0, 1.5, 0), offset=(0, -12, 0)), "rotation": wave(t, (2, 0, 4), offset=(-20, 0, 7))},
          "eye": {"scale": wave(t, (0.08, 0.12, 0), 3, offset=(0.8, 0.45, 1))}},
         tentacles(droop),
         petals(lambda i, p: wave(t, (7, 0, 0), 2, phase=i * 1.1, offset=(-16, 0, 0))),
         arms(lambda p, side: wave(t, (0, 0, side * 3), 1, phase=side, offset=(0, side * 16, side * (34 if p == 0 else -18)))),
         horns(lambda i, p: wave(t, (1, 0, 0), 1, offset=(-6, 0, 0))),
         {"disk_tilt": {"rotation": wave(t, (5, 0, 5), 1, offset=(12, 0, 8))}},
         spin(t, 0, 0, 0))

    t = 2.0
    clip("beam_charge", t, "hold_on_last_frame",
         {"body": {"position": pose((0, 0, 0, 0), (1.4, 0, 4, 7), (t, 0, 3, 5)), "rotation": pose((0, 0, 0, 0), (1.4, 9, 0, 0), (t, 6, 0, 0))},
          "eye": {"scale": pose((0, 1, 1, 1), (0.8, 0.6, 0.6, 1), (t, 1.35, 1.35, 1.2, "easeInQuad"))}},
         petals(lambda i, p: pose((0, 0, 0, 0), (0.8, -30, 0, 0), (1.7, 54 - p * 10, 0, 0, "easeInQuad"), (t, 58 - p * 10, 0, 0))),
         tentacles(lambda i, s: pose((0, 0, 0, 0), (1.4, -16 if s == 0 else -6, 0, 0), (t, -18 if s == 0 else -7, 0, 0))),
         arms(lambda p, side: pose((0, 0, 0, 0), (1.4, 0, side * -34, side * (16 if p == 0 else -10)), (t, 0, side * -36, side * (18 if p == 0 else -12)))),
         spin(t, 3, 2))

    t = 1.0
    clip("beam_fire", t, True,
         {"body": {"position": wave(t, (0, 0.6, 0.8), 3, offset=(0, 3, 5)), "rotation": wave(t, (0.8, 0, 0.8), 2, offset=(6, 0, 0))},
          "eye": {"scale": wave(t, (0.1, 0.1, 0), 4, offset=(1.35, 1.35, 1.2), samples=6)}},
         petals(lambda i, p: wave(t, (2.5, 0, 0), 3, phase=i, offset=(58 - p * 10, 0, 0), samples=6)),
         tentacles(lambda i, s: wave(t, (2 + s, 0, 1.5), 1, phase=i * 0.9 - s * 0.6, offset=(-18 if s == 0 else -7, 0, 0))),
         arms(lambda p, side: wave(t, (0, 0, 1.5), 2, phase=p, offset=(0, side * -36, side * (18 if p == 0 else -12)))),
         spin(t, 2, 1))

    # 6 s, the same length as DEATH_TICKS: spasms, folds up, then falls into itself.
    t = 6.0
    clip("death", t, "hold_on_last_frame",
         {"body": {"rotation": shake(0.0, 4.4, 4.5, seed=17),
                   "position": pose((0, 0, 0, 0), (1.5, 0, -6, 0), (4.6, 0, -2, 0), (t, 0, 0, 0)),
                   "scale": pose((0, 1, 1, 1), (4.6, 0.86, 0.86, 0.86), (5.1, 1.14, 1.14, 1.14, "easeOutQuad"), (5.85, 0.02, 0.02, 0.02, "easeInQuad"), (t, 0, 0, 0))},
          "eye": {"scale": pose((0, 1, 1, 1), (1.0, 1.3, 0.3, 1), (2.0, 1.2, 1.2, 1), (3.0, 1.2, 0.2, 1), (4.6, 0.7, 0.1, 1), (5.1, 1.8, 1.8, 1.4))}},
         tentacles(lambda i, s: pose((0, 0, 0, 0), (0.8, -20 if s == 0 else 10, 0, 8 * (-1) ** i), (1.8, 6, 0, -8 * (-1) ** i),
                                     (4.6, 40 if s == 0 else 38, 0, 0), (5.1, -52 if s == 0 else -12, 0, 0, "easeOutQuad"), (5.85, 40, 0, 0, "easeInQuad"))),
         petals(lambda i, p: pose((0, 0, 0, 0), (0.8, 40, 0, 0), (1.8, -10, 0, 0), (2.8, 34, 0, 0), (4.6, -30, 0, 0), (5.1, 58, 0, 0, "easeOutQuad"))),
         arms(lambda p, side: pose((0, 0, 0, 0), (0.9, 0, side * -30, side * (50 if p == 0 else -30)), (2.4, 0, side * 30, side * -10),
                                   (4.6, 0, side * 56, side * (-20 if p == 0 else 30)), (5.1, 0, side * -30, side * (40 if p == 0 else -30), "easeOutQuad"))),
         spin(t, 14, 10))

    data = {"format_version": "1.8.0", "animations": clips, "geckolib_format_version": 2}
    (ASSETS / "animations/entity/star_eater.animation.json").write_text(pretty(data) + "\n")


def pretty(value, indent=0):
    """Indented JSON that keeps short things, such as vectors and keyframes, on one line."""
    flat = json.dumps(value)
    if len(flat) + indent <= 110 or not isinstance(value, (dict, list)):
        return flat
    pad, inner = "\t" * indent, "\t" * (indent + 1)
    if isinstance(value, dict):
        body = ",\n".join(f"{inner}{json.dumps(k)}: {pretty(v, indent + 1)}" for k, v in value.items())
        return "{\n" + body + "\n" + pad + "}"
    return "[\n" + ",\n".join(inner + pretty(v, indent + 1) for v in value) + "\n" + pad + "]"


if __name__ == "__main__":
    build_textures()
    build_model()
    build_animations()
    cubes = sum(len(b.get("cubes", ())) for b in bones)
    print(f"{len(bones)} bones, {cubes} cubes")
