"""Draws every picture of the mod as small pixel art: the Ark, the rainbow, the button icons and the mod icon."""
import math
import os

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RES = os.path.join(HERE, "GreatFlood", "GameResources")

OUT = (43, 27, 20, 255)
WOOD = [(92, 56, 33, 255), (122, 76, 43, 255), (150, 98, 56, 255), (178, 123, 73, 255)]
ROOF = [(112, 45, 34, 255), (148, 62, 43, 255), (178, 84, 56, 255)]
WALL = [(196, 158, 104, 255), (221, 188, 132, 255)]
WINDOW = (58, 40, 38, 255)
GLOW = (255, 214, 110, 255)
SEA = [(24, 62, 118, 255), (42, 98, 168, 255), (78, 150, 214, 255), (150, 208, 240, 255)]
FOAM = (236, 248, 255, 255)
RAIN = (168, 210, 240, 255)
CLOUD = [(70, 80, 100, 255), (98, 110, 132, 255), (134, 147, 168, 255)]
LAND = [(74, 122, 52, 255), (106, 160, 70, 255), (144, 196, 92, 255)]
SAND = (224, 202, 138, 255)
GIRAFFE = [(214, 160, 70, 255), (240, 196, 104, 255), (134, 84, 40, 255)]
BOW = [(214, 60, 58), (236, 128, 48), (246, 208, 66), (98, 186, 84), (62, 140, 214), (72, 86, 186), (134, 78, 178)]


def new(w, h):
    return Image.new("RGBA", (w, h), (0, 0, 0, 0))


def outline(img, color=OUT):
    """Puts a one pixel dark line around everything that is drawn."""
    w, h = img.size
    src = img.load()
    out = img.copy()
    px = out.load()
    for y in range(h):
        for x in range(w):
            if src[x, y][3]:
                continue
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                nx, ny = x + dx, y + dy
                if 0 <= nx < w and 0 <= ny < h and src[nx, ny][3]:
                    px[x, y] = color
                    break
    return out


def giraffe(px, x, top, base, facing):
    for y in range(top, base):
        px[x, y] = GIRAFFE[0] if (y - top) % 3 else GIRAFFE[2]
        px[x + 1, y] = GIRAFFE[1]
    px[x, top - 1] = GIRAFFE[1]
    px[x + 1, top - 1] = GIRAFFE[1]
    px[x + (2 if facing > 0 else -1), top - 1] = GIRAFFE[0]
    px[x + (0 if facing > 0 else 1), top - 2] = GIRAFFE[2]


def ark(bob=0, broken=False):
    """The Ark from the side, bow to the right. 52 x 38 pixels, the keel on the bottom row."""
    w, h = 52, 38
    img = new(w, h)
    d = ImageDraw.Draw(img)
    px = img.load()
    lift = bob
    # Hull: a deep bowl of planks with raised ends.
    for x in range(2, 50):
        t = (x - 26) / 24.0
        top = 24 - int(round(5 * abs(t) ** 3)) - lift
        bottom = 36 - int(round(9 * abs(t) ** 2.6)) - lift
        for y in range(top, bottom + 1):
            row = y - top
            shade = 3 if row == 0 else 2 if row < 4 else 1 if row < 8 else 0
            if row > 0 and row % 4 == 3:
                shade = max(0, shade - 1)
            if row > 1 and (x * 3 + (row // 4) * 7) % 17 == 0:
                shade = max(0, shade - 1)
            px[x, y] = WOOD[shade]
    # Posts at bow and stern.
    for x, top in ((49, 14), (48, 15), (2, 15), (3, 16)):
        for y in range(top - lift, 22 - lift):
            px[x, y] = WOOD[2]
    # The house on deck, two floors.
    d.rectangle((10, 15 - lift, 41, 23 - lift), fill=WALL[1])
    d.rectangle((10, 20 - lift, 41, 23 - lift), fill=WALL[0])
    for x in range(10, 42, 5):
        for y in range(15 - lift, 24 - lift):
            px[x, y] = WOOD[2]
    for i, x in enumerate(range(12, 41, 5)):
        lit = GLOW if i % 2 == 0 else WINDOW
        d.rectangle((x, 17 - lift, x + 1, 18 - lift), fill=lit)
    d.rectangle((24, 19 - lift, 27, 23 - lift), fill=WINDOW)
    px[27, 21 - lift] = GLOW
    # Roof with rows of shingles.
    for row in range(6):
        y = 14 - row - lift
        x0, x1 = 8 + row * 2, 43 - row * 2
        for x in range(x0, x1 + 1):
            shade = 0 if row == 0 else 2 if row == 5 else 1
            if row and (x + row * 2) % 5 == 0:
                shade = max(0, shade - 1)
            px[x, y] = ROOF[shade]
    # Two giraffes look out at the front, their heads above the roof.
    giraffe(px, 44, 11 - lift, 21 - lift, 1)
    giraffe(px, 6, 13 - lift, 21 - lift, -1)
    if broken:
        for x, y, r in ((18, 30, 3), (34, 28, 4), (28, 12, 3)):
            d.ellipse((x - r, y - r, x + r, y + r), fill=WINDOW)
    return outline(img)


def with_wake(img, step):
    """Foam along the water line for the sailing pictures."""
    img = img.copy()
    px = img.load()
    w, h = img.size
    for x in range(5, 47):
        wave = (x + step * 2) % 6
        y = h - 6 + (1 if wave < 3 else 0)
        for yy in range(y, h):
            if px[x, yy][3]:
                px[x, yy] = SEA[1] if yy > y else (FOAM if wave in (0, 3) else SEA[3])
    return img


def mirror(img):
    return img.transpose(Image.FLIP_LEFT_RIGHT)


def save(img, *path):
    target = os.path.join(RES, *path)
    os.makedirs(os.path.dirname(target), exist_ok=True)
    img.save(target, optimize=True)


def make_ark():
    folder = ("actors", "boats", "great_flood_ark")
    save(ark(), *folder, "normal.png")
    save(ark(broken=True), *folder, "broken.png")
    frames = [with_wake(ark(0), 0), with_wake(ark(1), 1)]
    for angle in range(-180, 181, 45):
        left = abs(angle) > 90
        for i, frame in enumerate(frames):
            save(mirror(frame) if left else frame, *folder, "%d@%d.png" % (angle, i))


def make_rainbow():
    w, h = 192, 100
    img = new(w, h)
    px = img.load()
    cx, cy, outer, band = w / 2 - 0.5, h - 1, 95, 4
    for y in range(h):
        for x in range(w):
            r = math.hypot(x - cx, y - cy)
            i = int((outer - r) // band)
            if 0 <= i < len(BOW) and r <= outer:
                foot = min(1.0, (cy - y) / 26.0)
                edge = 0.55 if i in (0, len(BOW) - 1) else 0.8
                px[x, y] = BOW[i] + (int(255 * edge * foot),)
    save(img, "effects", "great_flood_rainbow.png")


def water(d, px, top, size=32, step=0):
    """Water with a wavy, foamy surface up to the given row."""
    for x in range(2, size - 2):
        y0 = top + int(round(1.2 * math.sin((x + step) * 0.75)))
        for y in range(y0, size - 2):
            depth = y - y0
            px[x, y] = FOAM if depth == 0 else SEA[3] if depth == 1 else SEA[2] if depth < 5 else SEA[1] if depth < 11 else SEA[0]


def cloud(d, x, y):
    d.ellipse((x, y + 2, x + 8, y + 9), fill=CLOUD[1])
    d.ellipse((x + 5, y - 1, x + 15, y + 9), fill=CLOUD[2])
    d.ellipse((x + 12, y + 1, x + 20, y + 9), fill=CLOUD[1])
    d.rectangle((x + 3, y + 6, x + 17, y + 9), fill=CLOUD[0])


def arrow(d, x, y, up, fill=(255, 226, 92, 255), dark=(206, 142, 34, 255)):
    for i in range(6):
        row = y + i if up else y + 13 - i
        d.line((x - i, row, x + i, row), fill=fill)
    a, b = (y + 6, y + 13) if up else (y, y + 7)
    d.rectangle((x - 2, a, x + 2, b), fill=fill)
    d.line((x + 2, a, x + 2, b), fill=dark)


def icon_flood():
    img = new(32, 32)
    d, px = ImageDraw.Draw(img), img.load()
    d.polygon([(4, 29), (13, 13), (17, 17), (21, 11), (28, 29)], fill=LAND[0])
    d.polygon([(13, 13), (17, 17), (15, 20), (10, 19)], fill=LAND[2])
    d.polygon([(21, 11), (24, 19), (20, 18)], fill=LAND[2])
    water(d, px, 19)
    cloud(d, 6, 2)
    for x, y in ((8, 13), (13, 14), (18, 12), (24, 14), (26, 12)):
        d.line((x, y, x - 1, y + 3), fill=RAIN)
    return outline(img)


def icon_recede():
    img = new(32, 32)
    d, px = ImageDraw.Draw(img), img.load()
    d.polygon([(2, 29), (8, 14), (15, 8), (21, 15), (29, 29)], fill=LAND[1])
    d.polygon([(8, 14), (15, 8), (21, 15), (15, 17)], fill=LAND[2])
    d.line((4, 23, 27, 23), fill=SAND, width=2)
    water(d, px, 25)
    arrow(d, 23, 3, False)
    return outline(img)


def icon_ark():
    small = ark()
    img = new(56, 56)
    img.paste(small, (2, 8))
    d, px = ImageDraw.Draw(img), img.load()
    for x in range(1, 55):
        y0 = 41 + int(round(1.4 * math.sin(x * 0.6)))
        for y in range(y0, 52):
            depth = y - y0
            px[x, y] = FOAM if depth == 0 else SEA[3] if depth < 2 else SEA[2] if depth < 6 else SEA[1]
    return outline(img)


def icon_find_ark():
    img = icon_ark()
    d = ImageDraw.Draw(img)
    d.ellipse((28, 24, 50, 46), outline=OUT, width=5)
    d.ellipse((29, 25, 49, 45), outline=(236, 240, 246, 255), width=3)
    d.line((47, 44, 54, 51), fill=OUT, width=6)
    d.line((47, 44, 53, 50), fill=(196, 134, 58, 255), width=3)
    return img


def icon_level(up):
    img = new(32, 32)
    d, px = ImageDraw.Draw(img), img.load()
    water(d, px, 16 if up else 22)
    if not up:
        for x in range(3, 29, 5):
            d.line((x, 17, x + 2, 17), fill=SEA[3])
    arrow(d, 16, 2 if up else 5, up)
    return outline(img)


def icon_drain():
    img = new(32, 32)
    d = ImageDraw.Draw(img)
    d.ellipse((2, 4, 29, 28), fill=SEA[1])
    for i in range(300):
        t = i / 300.0
        a = t * math.pi * 5.2
        r = 13 * (1 - t)
        x, y = 15.5 + r * math.cos(a), 16 + r * 0.86 * math.sin(a)
        d.point((x, y), fill=FOAM if t < 0.6 else SEA[3])
        d.point((x + 1, y), fill=SEA[3])
    d.ellipse((12, 13, 19, 19), fill=(14, 28, 60, 255))
    return outline(img)


def icon_tsunami():
    img = new(32, 32)
    d, px = ImageDraw.Draw(img), img.load()
    for x in range(2, 30):
        t = (x - 2) / 27.0
        top = 28 - 22 * math.sin(min(1.0, t * 1.35) * math.pi / 2) ** 1.6 if t < 0.72 else 6 + (t - 0.72) * 14
        for y in range(int(top), 30):
            depth = y - top
            px[x, y] = SEA[3] if depth < 2 else SEA[2] if depth < 8 else SEA[1] if depth < 15 else SEA[0]
    d.ellipse((15, 11, 33, 27), fill=(0, 0, 0, 0))
    for x, y in ((14, 5), (17, 4), (20, 4), (23, 5), (26, 7), (28, 10), (29, 13)):
        d.ellipse((x - 2, y - 1, x + 2, y + 3), fill=FOAM)
    for x in range(12, 30):
        y0 = 26 + int(round(math.sin(x * 0.9)))
        for y in range(y0, 30):
            px[x, y] = SEA[3] if y == y0 else SEA[1]
    d.rectangle((23, 21, 27, 25), fill=WALL[1])
    d.polygon([(21, 21), (25, 17), (29, 21)], fill=ROOF[1])
    return outline(img)


def icon_options():
    img = new(32, 32)
    d = ImageDraw.Draw(img)
    steel = [(120, 132, 150, 255), (170, 182, 200, 255), (212, 222, 236, 255)]
    for i in range(8):
        a = i * math.pi / 4
        x, y = 15.5 + 11 * math.cos(a), 15.5 + 11 * math.sin(a)
        d.rectangle((x - 2.5, y - 2.5, x + 2.5, y + 2.5), fill=steel[1])
    d.ellipse((5, 5, 26, 26), fill=steel[1])
    d.arc((6, 6, 25, 25), 180, 300, fill=steel[2], width=2)
    d.arc((6, 6, 25, 25), 10, 110, fill=steel[0], width=2)
    d.ellipse((10, 10, 21, 21), fill=OUT)
    d.polygon([(15.5, 10), (19, 16), (12, 16)], fill=SEA[2])
    d.ellipse((12, 13, 19, 20), fill=SEA[2])
    d.point((14, 16), fill=FOAM)
    return outline(img)


def icon_rainbow():
    img = new(32, 32)
    d, px = ImageDraw.Draw(img), img.load()
    for y in range(32):
        for x in range(32):
            r = math.hypot(x - 15.5, y - 22)
            i = int((14 - r) // 1.35)
            if 0 <= i < len(BOW) and y < 22:
                px[x, y] = BOW[i] + (255,)
    d.ellipse((1, 19, 11, 27), fill=(240, 244, 250, 255))
    d.ellipse((20, 19, 30, 27), fill=(240, 244, 250, 255))
    d.ellipse((5, 17, 13, 25), fill=(250, 252, 255, 255))
    d.ellipse((18, 17, 26, 25), fill=(250, 252, 255, 255))
    return outline(img, (60, 70, 96, 255))


def mod_icon():
    img = Image.new("RGBA", (128, 128), (0, 0, 0, 255))
    px = img.load()
    for y in range(128):
        t = y / 127.0
        for x in range(128):
            px[x, y] = (int(36 + 70 * t), int(48 + 84 * t), int(78 + 96 * t), 255)
    d = ImageDraw.Draw(img)
    for i, c in enumerate(BOW):
        d.arc((14 + i * 2, 12 + i * 2, 113 - i * 2, 111 - i * 2), 180, 360, fill=c + (255,), width=2)
    boat = ark().resize((104, 76), Image.NEAREST)
    img.paste(boat, (12, 24), boat)
    for x in range(128):
        for layer, (base, amp, freq) in enumerate(((92, 3, 0.16), (102, 3, 0.11), (113, 2, 0.2))):
            y0 = int(base + amp * math.sin((x // 2 * 2) * freq + layer * 2))
            for y in range(y0, 128):
                px[x, y] = FOAM if y < y0 + 2 else SEA[2 - layer] if layer < 3 else SEA[0]
    for i in range(46):
        x, y = (i * 53) % 128, (i * 37) % 84
        d.line((x, y, x - 2, y + 6), fill=RAIN)
    return img


def main():
    make_ark()
    make_rainbow()
    icons = {
        "flood": icon_flood(), "recede": icon_recede(), "ark": icon_ark(), "find_ark": icon_find_ark(),
        "raise": icon_level(True), "lower": icon_level(False), "drain": icon_drain(), "tsunami": icon_tsunami(),
        "options": icon_options(), "rainbow": icon_rainbow(),
    }
    for name, img in icons.items():
        save(img, "ui", "Icons", "great_flood", name + ".png")
    mod_icon().save(os.path.join(HERE, "GreatFlood", "icon.png"), optimize=True)


if __name__ == "__main__":
    main()
