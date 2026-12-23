#!/usr/bin/env python3
"""Builds the bundled display fonts (card 622FE789): static Doto instances with round dots and a two-dot colon.

Usage: build-display-font.py <Doto[ROND,wght].ttf from google/fonts, ofl/doto> <output directory>
Needs fontTools (pip install fonttools). Doto is under the SIL Open Font License 1.1 without reserved font names.
"""
import sys

from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer

source, out = sys.argv[1], sys.argv[2]


def circle(pen, x, y, r):
    """Clockwise TrueType circle from eight quadratic segments."""
    k, d = 0.4142135623730951 * r, 0.7071067811865476 * r
    points = [(x, y + r), (x + k, y + r), (x + d, y + d), (x + r, y + k), (x + r, y), (x + r, y - k), (x + d, y - d),
              (x + k, y - r), (x, y - r), (x - k, y - r), (x - d, y - d), (x - r, y - k), (x - r, y), (x - r, y + k),
              (x - d, y + d), (x - k, y + r)]
    points = [(round(px), round(py)) for px, py in points]
    pen.moveTo(points[0])
    for i in range(1, 16, 2):
        pen.qCurveTo(points[i], points[(i + 1) % 16])
    pen.closePath()


for weight, style in ((800, "ExtraBold"), (900, "Black")):
    font = instancer.instantiateVariableFont(TTFont(source), {"wght": weight, "ROND": 100})
    em = font["head"].unitsPerEm
    # Doto's own colon reads like a cross: two dots, proportions of the approved mockup (dotfont.html, ".cl").
    pen = TTGlyphPen(None)
    for center in (0.075, 0.415):
        circle(pen, 0.175 * em, center * em, 0.062 * em)
    name = font.getBestCmap()[ord(":")]
    font["glyf"][name] = pen.glyph()
    font["glyf"][name].recalcBounds(font["glyf"])
    font["hmtx"][name] = (round(0.37 * em), font["glyf"][name].xMin)
    postscript = f"TodolinoDoto-{style}"
    for record in font["name"].names:
        value = {1: "Todolino Doto", 2: style, 4: f"Todolino Doto {style}", 6: postscript,
                 16: "Todolino Doto", 17: style}.get(record.nameID)
        if value:
            record.string = value
    font.save(f"{out}/{postscript}.ttf")
    print(postscript)
