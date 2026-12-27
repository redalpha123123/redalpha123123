"""Packs the mod for a player: ww2_world/ with the licence and the read-me, without tests and Godot's own files.

  python3 package.py OUT.zip
"""
import json, os, sys, zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
MOD = os.path.join(HERE, "..", "mod", "ww2_world")
LEAVE = {"tests", ".godot", "project.godot"}      # project.godot only serves the tests
EXT = (".gd", ".json", ".bin", ".jpg", ".png", ".txt", ".md")


def main(out):
    json.load(open(os.path.join(MOD, "mod.json"), encoding="utf-8"))
    n = 0
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        for root, dirs, files in os.walk(MOD):
            dirs[:] = sorted(d for d in dirs if d not in LEAVE)
            for f in sorted(files):
                path = os.path.join(root, f)
                if f in LEAVE or not f.endswith(EXT):
                    continue
                z.write(path, "ww2_world/" + os.path.relpath(path, MOD).replace(os.sep, "/"))
                n += 1
        z.write(os.path.join(HERE, "..", "LICENSE"), "ww2_world/LICENSE")
        z.write(os.path.join(HERE, "..", "README.md"), "ww2_world/README.md")
    print(out, n + 2, "files,", os.path.getsize(out) // 1024, "KB")


if __name__ == "__main__":
    main(sys.argv[1])
