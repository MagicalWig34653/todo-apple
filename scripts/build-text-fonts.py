#!/usr/bin/env python3
"""Builds the bundled text fonts of the iPhone "Für dich" page (card 59C7CAC4): static Geist and Geist Mono instances,
the faces of the web app.

Usage: build-text-fonts.py <node_modules/@fontsource-variable> <output directory>
Needs fontTools and brotli (pip install fonttools brotli). Both fonts are under the SIL Open Font License 1.1.
"""
import shutil
import sys

from fontTools.ttLib import TTFont
from fontTools.varLib import instancer

root, out = sys.argv[1], sys.argv[2]
FACES = {"geist": ("TodolinoGeist", {200: "ExtraLight", 300: "Light", 400: "Regular", 500: "Medium", 600: "SemiBold", 700: "Bold"}),
         "geist-mono": ("TodolinoGeistMono", {400: "Regular", 500: "Medium"})}

for package, (family, weights) in FACES.items():
    for weight, style in weights.items():
        font = TTFont(f"{root}/{package}/files/{package}-latin-wght-normal.woff2")
        font = instancer.instantiateVariableFont(font, {"wght": weight})
        font.flavor = None
        postscript = f"{family}-{style}"
        for record in font["name"].names:
            text = {1: f"{family} {style}", 2: "Regular", 3: postscript, 4: f"{family} {style}", 6: postscript, 16: family, 17: style}
            if record.nameID in text:
                record.string = text[record.nameID]
        font.save(f"{out}/{postscript}.ttf")
shutil.copyfile(f"{root}/geist/LICENSE", f"{out}/OFL-Geist.txt")
