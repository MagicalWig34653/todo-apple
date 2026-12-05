#!/usr/bin/env python3
"""konzept.md -> konzept.html (A3 quer, je "## " eine Seite). PDF: Chromium-Druck der HTML-Datei.

Überschrift "{h=100}": Bildhöhe in mm. Bild "pfad#0-0.6": nur dieser Höhenausschnitt, mehrere mit Komma.
"+++" ... "+++" um Blöcke: nebeneinander, "|||" trennt die Spalten.
"""
import html, pathlib, re

here = pathlib.Path(__file__).parent
CSS = """@page{size:A3 landscape;margin:8mm}body{font:9.6pt/1.28 -apple-system,Helvetica,sans-serif;margin:0;color:#111}
section{break-after:page}section:last-child{break-after:auto}h2{font-size:15pt;margin:0 0 1mm}h3{font-size:10.5pt;margin:1.5mm 0 .5mm}
p{margin:1mm 0}.row{display:flex;gap:3mm;justify-content:center;align-items:flex-start;margin-bottom:1mm}
figure{margin:0;text-align:center;font-size:8.5pt;font-weight:600}.shot{display:inline-block;border:.3mm solid #999;border-radius:2mm;overflow:hidden;vertical-align:top}
.part{overflow:hidden}.part+.part{border-top:.6mm dashed #888}.part img{display:block}
table{border-collapse:collapse;width:100%}td,th{border-bottom:.2mm solid #ccc;text-align:left;vertical-align:top;padding:.45mm 1.5mm}
.cols{display:flex;gap:6mm;align-items:flex-start}.cols>div{flex:1;min-width:0}
section.dense{font-size:8.3pt;line-height:1.2}section.dense td,section.dense th{padding:.35mm 1.5mm}"""


def inline(s):
    return re.sub(r"\*\*(.+?)\*\*", r"<b>\1</b>", html.escape(s, quote=False))


def figure(alt, src, h):
    path, _, crop = src.partition("#")
    parts = [tuple(map(float, c.split("-"))) for c in (crop or "0-1").split(",")]
    full = h / sum(b - a for a, b in parts)
    shot = "".join(f'<div class="part" style="height:{full * (b - a):.2f}mm"><img src="{path}" style="height:{full:.2f}mm;margin-top:{-full * a:.2f}mm"></div>' for a, b in parts)
    return f'<figure>{alt}<br><div class="shot">{shot}</div></figure>'


def block(b, h):
    lines = b.split("\n")
    if lines[0].startswith("!["):
        m = [re.match(r"!\[(.*)\]\((.*)\)(?:\{(\d+)\})?", l).groups() for l in lines]
        return '<div class="row">' + "".join(figure(a, s, int(own or h)) for a, s, own in m) + "</div>"
    if lines[0].startswith("|") and lines[0] != "|||":
        rows = [[inline(c.strip()) for c in l.strip("|").split("|")] for l in lines if not l.startswith("|---")]
        out = "".join("<tr>" + "".join(f"<{t}>{c}</{t}>" for c in r) + "</tr>" for i, r in enumerate(rows) for t in ["th" if i == 0 else "td"])
        return f"<table>{out}</table>"
    if b == "+++open":
        return '<div class="cols"><div>'
    if b == "|||":
        return "</div><div>"
    if b == "+++close":
        return "</div></div>"
    if b.startswith("### "):
        return f"<h3>{inline(b[4:])}</h3>"
    if b.startswith("> "):
        return f"<p>{inline(b[2:])}</p>"
    return f"<p>{inline(b)}</p>"


body = ""
for page in re.split(r"^## ", (here / "konzept.md").read_text(), flags=re.M)[1:]:
    title, rest = page.split("\n", 1)
    m = re.search(r"\s*\{h=(\d+)\}", title)
    h, cls = (int(m[1]), "") if m else (100, "dense")
    title = re.sub(r"\s*\{h=\d+\}", "", title)
    body += f'<section class="{cls}"><h2>{inline(title)}</h2>' + "".join(block(b, h) for b in rest.strip().split("\n\n")) + "</section>"
(here / "konzept.html").write_text(f'<!doctype html><meta charset="utf-8"><style>{CSS}</style>{body}')
