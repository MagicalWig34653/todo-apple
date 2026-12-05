#!/usr/bin/env python3
"""konzept.md -> konzept.html (A3 quer, je "## " eine Seite). PDF: Chromium-Druck der HTML-Datei."""
import html, pathlib, re

here = pathlib.Path(__file__).parent
CSS = """@page{size:A3 landscape;margin:9mm}body{font:10.5pt/1.35 -apple-system,Helvetica,sans-serif;margin:0;color:#111}
section{break-after:page}section:last-child{break-after:auto}h2{font-size:17pt;margin:0 0 2mm}h3{font-size:11pt;margin:2mm 0 1mm}
.lead{margin:0 0 3mm}.row{display:flex;gap:4mm;justify-content:center;align-items:flex-start;margin-bottom:2mm}
figure{margin:0;text-align:center;font-size:9pt;font-weight:600}img{display:block;height:var(--h);border:.3mm solid #999;border-radius:2mm;margin-top:1mm}
section{--h:155mm}section.two{--h:112mm}section.two p{margin:1mm 0}section.mid{--h:92mm}section.mid p{margin:1mm 0}
table{border-collapse:collapse;width:100%}td,th{border-bottom:.2mm solid #ccc;text-align:left;vertical-align:top;padding:.7mm 2mm}p{margin:2mm 0}
section.last{font-size:8.6pt;line-height:1.25}section.last td,section.last th{padding:.45mm 2mm}"""


def inline(s):
    return re.sub(r"\*\*(.+?)\*\*", r"<b>\1</b>", html.escape(s, quote=False))


def block(b):
    lines = b.split("\n")
    if lines[0].startswith("!["):
        figs = (re.match(r"!\[(.*)\]\((.*)\)", l).groups() for l in lines)
        return '<div class="row">' + "".join(f'<figure>{a}<img src="{s}"></figure>' for a, s in figs) + "</div>"
    if lines[0].startswith("|"):
        rows = [[inline(c.strip()) for c in l.strip("|").split("|")] for l in lines if not l.startswith("|---")]
        out = "".join("<tr>" + "".join(f"<{t}>{c}</{t}>" for c in r) + "</tr>" for i, r in enumerate(rows) for t in ["th" if i == 0 else "td"])
        return f"<table>{out}</table>"
    if b.startswith("### "):
        return f"<h3>{inline(b[4:])}</h3>"
    if b.startswith("> "):
        return f'<p class="lead">{inline(b[2:])}</p>'
    return f"<p>{inline(b)}</p>"


pages = re.split(r"^## ", (here / "konzept.md").read_text(), flags=re.M)[1:]
body = ""
for i, page in enumerate(pages):
    title, rest = page.split("\n", 1)
    cls = "mid" if title.startswith("2") else "two" if title.startswith("5") else "last" if title.startswith("6") else ""
    body += f'<section class="{cls}"><h2>{inline(title)}</h2>' + "".join(block(b) for b in rest.strip().split("\n\n")) + "</section>"
(here / "konzept.html").write_text(f'<!doctype html><meta charset="utf-8"><style>{CSS}</style>{body}')
