#!/usr/bin/env python3
"""Checks the Todolino logo (card AB57FEDE): B2 is the icon, the single-row B replaces it up to 64 px.

The artwork comes from the main repository (design/icon/apple, written by web/scripts/build-icons.mjs).

Usage: scripts/check-icon.py [--app PATH.app ...]
  --app  additionally check a built app bundle (iOS, macOS or watchOS)
Exit code 0 = everything holds, 1 = at least one check failed.
"""
import argparse
import json
import plistlib
import struct
import subprocess
import sys
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CATALOG = ROOT / "App" / "Icon" / "Assets.xcassets"
ICONSET = CATALOG / "AppIcon.appiconset"
LOGOSET = CATALOG / "Logo.imageset"
TARGETS = ("Todo-iOS", "Todo-macOS", "Todo-watchOS")
# Upper lit row of each grid column on the unit canvas; B2 also lights the row below.
LARGE = {"box": 100, "start": 17.6, "pitch": 7.2, "rows": (5, 6, 7, 8, 7, 6, 5, 4, 3, 2)}
SMALL = {"box": 16, "start": 2, "pitch": 3, "rows": (2, 3, 2, 1, 0)}
SMALL_MAX = 64
# Card 37259666. The PNGs carry a Display P3 profile, so the raw values are P3 values: the orange tip is
# color(display-p3 0.979 0.401 0.006), the light tile is the light grey #E9EAED.
ORANGE = (250, 102, 2)
LIGHT_TILE = (233, 234, 237)
# Red primary (XYZ) of the Display P3 profile; sRGB has (0.436, 0.223, 0.014).
P3_RED = (0.5151, 0.2412, -0.0011)

failures = []


def check(ok, message):
    print(("ok    " if ok else "FAIL  ") + message)
    if not ok:
        failures.append(message)


def check_catalog():
    check(not (ROOT / "App" / "Icon" / "AppIcon.icon").exists(), "old Icon Composer package AppIcon.icon is gone")
    if not (ICONSET / "Contents.json").is_file():
        check(False, "App/Icon/Assets.xcassets/AppIcon.appiconset/Contents.json exists")
        return
    images = json.loads((ICONSET / "Contents.json").read_text())["images"]
    wrong = []
    for image in images:
        points = float(image["size"].split("x")[0])
        size = round(points * int(image.get("scale", "1x").rstrip("x")))
        path = ICONSET / image["filename"]
        if not path.is_file() or struct.unpack(">II", path.read_bytes()[16:24]) != (size, size):
            wrong.append(image["filename"])
    check(not wrong, f"all {len(images)} icon images exist at their pixel size {wrong}")
    platforms = {i.get("platform", i["idiom"]) for i in images}
    check(platforms == {"ios", "mac", "watchos"}, f"icon covers iOS, macOS and watchOS ({sorted(platforms)})")
    for name, size in (("ios-light-29@2x.png", 58), ("ios-light-20@3x.png", 60), ("ios-light-60@2x.png", 120),
                       ("ios-light-1024@1x.png", 1024)):
        check_mark(ICONSET / name, size)
    light = read_png(ICONSET / "ios-light-1024@1x.png")
    tile = light(1, 1)
    check(max(abs(a - b) for a, b in zip(tile, LIGHT_TILE)) <= 2, f"light tile is light grey {tile}")
    for theme in ("light", "dark"):
        pixel = read_png(ICONSET / f"ios-{theme}-1024@1x.png")
        # Column 9, row 2 of the large grid: the tip of the check.
        tip = pixel(*(int((LARGE["start"] + n * LARGE["pitch"]) / LARGE["box"] * 1024) for n in (9, 2)))
        check(max(abs(a - b) for a, b in zip(tip, ORANGE)) <= 3, f"{theme}: tip of the check is the new orange {tip}")
    untagged = [p.name for p in sorted(ICONSET.glob("*.png")) + sorted(LOGOSET.glob("*.png")) if not is_display_p3(p)]
    check(not untagged, f"all icon and logo PNGs embed a Display P3 profile ({len(untagged)} do not, {untagged[:3]})")
    logos = sorted(p.name for p in LOGOSET.glob("logo-*"))
    expected = sorted(f"logo-{t}@{s}x.png" for t in ("light", "dark") for s in (1, 2, 3))
    check(logos == expected, f"in-app logo ships light and dark as 1x to 3x PNG ({logos})")
    login = (ROOT / "App" / "Shared" / "LoginView.swift").read_text()
    check('Image("Logo")' in login and "LogoMark" not in login, "sign-in screen shows the logo asset, not the old mark")


def check_mark(path, size):
    """Samples every grid cell: one lit row per column up to SMALL_MAX pixels, two above."""
    if not path.is_file():
        check(False, f"{path.name} exists")
        return
    pixel = read_png(path)
    small = size <= SMALL_MAX
    grid = SMALL if small else LARGE
    background = pixel(0, 0)
    wrong = []
    for column, top in enumerate(grid["rows"]):
        for row in range(len(grid["rows"])):
            x, y = (int((grid["start"] + n * grid["pitch"]) / grid["box"] * 1024) for n in (column, row))
            lit = row == top or (not small and row == top + 1)
            contrast = max(abs(a - b) for a, b in zip(pixel(x, y), background))
            if (contrast > 80) != lit:
                wrong.append((column, row))
    check(not wrong, f"{path.name}: {'B (one row)' if small else 'B2 (two rows)'} {wrong[:4]}")


def is_display_p3(path):
    data = path.read_bytes()
    at = 8
    while at < len(data):
        length, kind = struct.unpack(">I4s", data[at:at + 8])
        if kind == b"iCCP":
            chunk = data[at + 8:at + 8 + length]
            icc = zlib.decompress(chunk[chunk.index(0) + 2:])
            for tag in range(132, 132 + struct.unpack(">I", icc[128:132])[0] * 12, 12):
                if icc[tag:tag + 4] == b"rXYZ":
                    offset = struct.unpack(">I", icc[tag + 4:tag + 8])[0]
                    red = [v / 65536 for v in struct.unpack(">iii", icc[offset + 8:offset + 20])]
                    return all(abs(a - b) < 0.002 for a, b in zip(red, P3_RED))
        at += length + 12
    return False


def check_targets():
    dump = subprocess.run(["xcodegen", "dump", "--type", "json", "--spec", str(ROOT / "project.yml")],
                          capture_output=True, text=True, check=True).stdout
    targets = json.loads(dump)["targets"]
    for name in TARGETS:
        sources = [s if isinstance(s, str) else s.get("path") for s in targets[name].get("sources", [])]
        check("App/Icon/Assets.xcassets" in sources, f"{name} compiles App/Icon/Assets.xcassets")
        setting = targets[name].get("settings", {}).get("base", {}).get("ASSETCATALOG_COMPILER_APPICON_NAME")
        check(setting == "AppIcon", f"{name} sets ASSETCATALOG_COMPILER_APPICON_NAME=AppIcon (found {setting})")


def read_png(path):
    """Returns a pixel(x, y) -> (r, g, b) reader (0..255) for a non-interlaced 8 or 16 bit RGB(A) PNG."""
    data = path.read_bytes()
    at, idat = 8, b""
    while at < len(data):
        length, kind = struct.unpack(">I4s", data[at:at + 8])
        chunk = data[at + 8:at + 8 + length]
        if kind == b"IHDR":
            width, height, depth, colour, _, _, interlace = struct.unpack(">IIBBBBB", chunk)
        elif kind == b"IDAT":
            idat += chunk
        at += length + 12
    if depth not in (8, 16) or colour not in (2, 6) or interlace:
        raise ValueError(f"unsupported PNG {path}: depth {depth}, colour type {colour}")
    channels, sample = (4 if colour == 6 else 3), depth // 8
    step, stride = channels * sample, width * channels * sample
    raw, rows, previous = zlib.decompress(idat), [], bytearray(stride)
    for y in range(height):
        start = y * (stride + 1)
        kind, row = raw[start], bytearray(raw[start + 1:start + 1 + stride])
        for x in range(stride):
            a = row[x - step] if x >= step else 0
            b, c = previous[x], previous[x - step] if x >= step else 0
            if kind == 1:
                row[x] = (row[x] + a) & 255
            elif kind == 2:
                row[x] = (row[x] + b) & 255
            elif kind == 3:
                row[x] = (row[x] + (a + b) // 2) & 255
            elif kind == 4:
                p = a + b - c
                best = min((abs(p - a), 0, a), (abs(p - b), 1, b), (abs(p - c), 2, c))[2]
                row[x] = (row[x] + best) & 255
        rows.append(row)
        previous = row

    def pixel(x, y):
        i = (y * height // 1024) , (x * width // 1024) * step
        return tuple(rows[i[0]][i[1] + n * sample] for n in range(3))

    return pixel


def check_app(app):
    contents = app / "Contents" if (app / "Contents").is_dir() else app
    resources = contents / "Resources" if contents != app else app
    label = app.name
    info = plistlib.loads((contents / "Info.plist").read_bytes())
    platform = info.get("DTPlatformName", "?")
    label = f"{app.name} ({platform})"
    icons = info.get("CFBundleIcons", {}).get("CFBundlePrimaryIcon", {})
    name = info.get("CFBundleIconName") or icons.get("CFBundleIconName")
    check(name == "AppIcon", f"{label}: Info.plist names the icon AppIcon (found {name})")
    catalog = resources / "Assets.car"
    if not catalog.is_file():
        check(False, f"{label}: Assets.car exists")
        return
    listing = subprocess.run(["xcrun", "assetutil", "--info", str(catalog)],
                             capture_output=True, text=True, check=True).stdout
    names = sorted({str(e.get("Name")) for e in json.loads(listing) if e.get("Name")})
    check("AppIcon" in names, f"{label}: Assets.car holds AppIcon")
    check("Logo" in names, f"{label}: Assets.car holds the in-app Logo")
    stale = [n for n in names if "block" in n.lower()]
    check(not stale, f"{label}: nothing of the old icon left {stale}")
    if platform.startswith("macosx"):
        check((resources / "AppIcon.icns").is_file(), f"{label}: fallback AppIcon.icns for older macOS")
    elif platform.startswith("iphone"):
        check(any(app.glob("AppIcon60x60*.png")), f"{label}: fallback AppIcon60x60 PNG for older iOS")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--app", type=Path, action="append", default=[])
    args = parser.parse_args()
    check_catalog()
    check_targets()
    for app in args.app:
        check_app(app)
    print(f"check-icon: {len(failures)} failed")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
