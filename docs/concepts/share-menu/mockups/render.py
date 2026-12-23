#!/usr/bin/env python3
"""Renders the share menu mockups (HTML -> PNG) for the concept PDF.

Usage: python3 -I render.py <chrome-headless-shell> <out-dir>
These are design mockups, not screenshots of the app.
"""
import pathlib
import subprocess
import sys
import tempfile

CSS = """
*{box-sizing:border-box;margin:0;padding:0}
body{font-family:-apple-system,system-ui;-webkit-font-smoothing:antialiased;background:transparent;font-size:17px;line-height:1.3}
.light{--bg:#fff;--raised:#f2f2f4;--line:#e3e3e6;--ink:#111113;--dim:#66666c;--brand:#bd3529;--on:#fff;--sheet:#fff;--sys:#ececf0;--page:#fff;--warn:#8a5200;--warnbg:#fff2da;--bad:#a92b20;--badbg:#fdeae7;--ok:#1d7a3a}
.dark{--bg:#1c1c1e;--raised:#2c2c2e;--line:#3a3a3c;--ink:#f5f5f7;--dim:#a5a5ac;--brand:#ed6e5e;--on:#1c0d0d;--sheet:#1c1c1e;--sys:#2a2a2d;--page:#000;--warn:#ffc266;--warnbg:#3a2a10;--bad:#ff8a7d;--badbg:#3d1d1a;--ok:#5fd583}
.device{color:var(--ink);background:var(--page);overflow:hidden;position:relative}
.phone{width:390px;height:780px;border-radius:52px;border:9px solid #0b0b0c;box-shadow:0 0 0 2px #77777c}
.status{height:47px;display:flex;justify-content:space-between;align-items:center;padding:4px 28px 0;font-weight:600}
.dim{color:var(--dim)} .small{font-size:13px} .foot{font-size:15px} .b{font-weight:600}
.veil{position:absolute;inset:0;background:rgba(0,0,0,.32)}
.sheet{position:absolute;left:0;right:0;bottom:0;top:58px;background:var(--sheet);border-radius:28px 28px 0 0;padding:0 18px}
.sheet.short{top:auto;padding-bottom:30px}
.grab{width:38px;height:5px;border-radius:3px;background:var(--line);margin:8px auto 2px}
.nav{display:flex;justify-content:space-between;align-items:center;height:52px;color:var(--brand)}
.nav .t{color:var(--ink);font-weight:600}
.title{font-size:22px;font-weight:700;padding:10px 0 6px}
.note{color:var(--ink);padding:2px 0 8px;font-size:16px}
.link{display:flex;gap:10px;align-items:center;background:var(--raised);border-radius:14px;padding:10px 12px;margin:6px 0}
.ic{width:36px;height:44px;border-radius:7px;background:var(--line);display:flex;align-items:center;justify-content:center;font-size:11px;font-weight:700;color:var(--ink);flex:none}
.chips{display:flex;gap:8px;margin:12px 0;flex-wrap:wrap}
.chip{border:1px solid var(--line);border-radius:999px;padding:8px 13px;font-size:15px;color:var(--dim)}
.chip.on{border-color:var(--brand);color:var(--brand);font-weight:600}
.row{display:flex;justify-content:space-between;align-items:center;border-top:1px solid var(--line);min-height:50px}
.thumbs{display:flex;gap:8px;margin:8px 0}
.thumb{width:84px;height:84px;border-radius:12px;position:relative;overflow:hidden;flex:none}
.x{position:absolute;right:4px;top:4px;width:22px;height:22px;border-radius:11px;background:rgba(0,0,0,.65);color:#fff;font-size:13px;display:flex;align-items:center;justify-content:center}
.banner{border-radius:14px;padding:12px;margin:10px 0;font-size:15px}
.warn{background:var(--warnbg);color:var(--warn)} .bad{background:var(--badbg);color:var(--bad)}
.btn{display:block;background:var(--brand);color:var(--on);border-radius:14px;text-align:center;padding:14px;font-weight:600;margin-top:10px}
.btn.plain{background:var(--raised);color:var(--ink)}
.center{text-align:center}
.big{width:76px;height:76px;border-radius:38px;margin:26px auto 14px;display:flex;align-items:center;justify-content:center;font-size:40px;background:var(--raised)}
.appicon{width:58px;height:58px;border-radius:14px;margin:0 auto 6px;display:flex;align-items:center;justify-content:center;font-size:30px;color:#fff}
.apps{display:flex;gap:12px;margin:14px 0}
.app{width:74px;text-align:center;font-size:12px}
.todo{background:#bd3529}
.hl{outline:3px solid #0a7aff;outline-offset:4px;border-radius:16px}
.skel{height:14px;border-radius:7px;background:var(--line);margin:10px 0}
.spin{width:22px;height:22px;border-radius:11px;border:3px solid var(--line);border-top-color:var(--brand);display:inline-block;vertical-align:middle;margin-right:8px}
.web{padding:6px 22px}.web h1{font-size:27px;line-height:1.15;margin:12px 0}
.urlbar{background:var(--raised);border-radius:12px;padding:9px;text-align:center;font-size:15px;margin:0 16px}
.bar{position:absolute;bottom:0;left:0;right:0;height:74px;border-top:1px solid var(--line);display:flex;justify-content:space-around;align-items:center;background:var(--bg);color:#0a7aff;font-size:24px}
.panel{width:390px;height:560px;border-radius:30px;border:2px solid #77777c;background:var(--sheet);padding:0 16px;font-size:20px}
.panel .nav,.panel .dim,.panel .btn{font-size:20px}.panel .title,.macpanel .title{font-size:25px}.panel .banner,.macpanel .banner{font-size:18px}.panel .foot,.macpanel .foot{font-size:18px}.panel .small,.macpanel .small{font-size:16px}.panel .chip,.macpanel .chip{font-size:17px;padding:7px 11px}.macpanel .mbtns{font-size:18px;white-space:nowrap}
.macpanel{width:470px;height:660px;border-radius:16px;border:2px solid #77777c;background:var(--sheet);padding:16px 22px;font-size:19px}
.pad{width:1024px;height:720px;border-radius:30px;border:12px solid #0b0b0c;box-shadow:0 0 0 2px #77777c}
.form{position:absolute;left:252px;top:62px;width:496px;background:var(--sheet);border-radius:22px;padding:4px 22px 16px;box-shadow:0 18px 60px rgba(0,0,0,.35)}
.win{width:1080px;height:660px;border-radius:14px;border:1px solid #77777c}
.tool{height:52px;background:var(--sys);display:flex;align-items:center;gap:14px;padding:0 16px}
.dot{width:12px;height:12px;border-radius:6px;display:inline-block}
.menu{position:absolute;right:20px;top:46px;width:230px;background:var(--sys);border:1px solid var(--line);border-radius:12px;box-shadow:0 10px 30px rgba(0,0,0,.3);padding:6px;font-size:14px}
.menu div{padding:7px 10px;border-radius:7px;display:flex;gap:9px;align-items:center}
.menu .sel{background:#0a7aff;color:#fff}
.mform{position:absolute;left:300px;top:90px;width:470px;background:var(--sheet);border:1px solid var(--line);border-radius:14px;box-shadow:0 18px 55px rgba(0,0,0,.4);padding:14px 20px;font-size:14px}
.mbtns{display:flex;justify-content:flex-end;gap:8px;margin-top:10px}
.mbtns span{padding:6px 16px;border-radius:7px;background:var(--raised)}
.mbtns span.p{background:var(--brand);color:var(--on);font-weight:600}
"""

# Illustrations standing in for shared photos.
RADIATOR = ('<svg width="84" height="84" viewBox="0 0 84 84"><rect width="84" height="84" fill="#c9b79c"/>'
            + "".join(f'<rect x="{12 + i * 11}" y="18" width="8" height="48" rx="4" fill="#f4f1ea"/>' for i in range(6))
            + '<circle cx="66" cy="72" r="5" fill="#4a86c5"/></svg>')
METER = ('<svg width="84" height="84" viewBox="0 0 84 84"><rect width="84" height="84" fill="#5d6b75"/>'
         '<rect x="12" y="20" width="60" height="44" rx="6" fill="#e9ecee"/><rect x="20" y="30" width="44" height="15" fill="#222"/>'
         '<text x="24" y="42" font-size="12" fill="#fff" font-family="Menlo">04817</text></svg>')

STATUS = '<div class="status"><span>9:41</span><span style="font-size:12px;letter-spacing:2px">▂▄▆ ▮</span></div>'
PAGE = ('<div class="urlbar">stadtwerke.example</div><div class="web"><h1>Heizungswartung: Termine für 2027</h1>'
        '<p class="dim">Ab sofort können Sie Ihren Wartungstermin online buchen. Freie Termine gibt es ab dem 11. Januar.</p>'
        '<div class="skel"></div><div class="skel"></div><div class="skel" style="width:70%"></div></div>')
MAIL = ('<div class="web"><div class="dim small">Mail · Eingang</div><h1>Angebot Dachrinne</h1><p class="b">Malerbetrieb Kern</p>'
        '<p>Hallo, anbei unser Angebot. Bitte bis Freitag Bescheid geben.</p>'
        '<div class="link" style="max-width:330px"><div class="ic">PDF</div><div><div class="b foot">Angebot-Dachrinne.pdf</div>'
        '<div class="small dim">240 KB · gedrückt halten → Teilen</div></div></div></div>')


def phone(body):
    return f'<div class="device phone">{STATUS}{body}</div>'


def sheet(body, short=False):
    cls = "sheet short" if short else "sheet"
    return f'<div class="veil"></div><div class="{cls}"><div class="grab"></div>{body}</div>'


def nav(save="Speichern", faded=False):
    style = "opacity:.4" if faded else "font-weight:600"
    return f'<div class="nav"><span>Abbrechen</span><span class="t">Neue Aufgabe</span><span style="{style}">{save}</span></div>'


def linkcard():
    return ('<div class="link"><div class="ic">🔗</div><div><div class="b foot">Heizungswartung: Termine für 2027</div>'
            '<div class="small dim">stadtwerke.example/heizung/wartung</div></div></div>')


CHIPS = ('<div class="chips"><span class="chip">Heute</span><span class="chip">Morgen</span><span class="chip">Wochenende</span>'
         '<span class="chip">Datum</span><span class="chip">⚑ Priorität</span><span class="chip">Labels</span></div>')
PROJECT = '<div class="row"><span>Projekt</span><span><span style="color:#e0578f">●</span> Eingang ⌄</span></div>'
REMOVE = '<span style="margin-left:auto;width:26px;height:26px;border-radius:13px;background:rgba(0,0,0,.65);color:#fff;display:flex;align-items:center;justify-content:center;font-size:14px;flex:none">✕</span>'
PDF = ('<div class="link"><div class="ic">PDF</div><div><div class="b foot">Angebot-Dachrinne.pdf</div><div class="small dim">240 KB</div></div>'
       + REMOVE + '</div>')
FILES = (f'<div class="thumbs"><div class="thumb">{RADIATOR}<div class="x">✕</div></div><div class="thumb">{METER}<div class="x">✕</div></div></div>'
         + PDF)
THREE = "3 Dateien vom 22.12."


def form_a(extra=None, title="Heizungswartung: Termine für 2027", note="", chips=CHIPS, save="Speichern"):
    note = f'<div class="note">{note}</div>' if note else '<div class="note dim">Notiz hinzufügen</div>'
    return (nav(save) + f'<div class="title">{title}</div>' + note
            + (extra if extra is not None else linkcard()) + chips + PROJECT)


def share_system(head=None):
    apps = [("#34c759", "💬", "Nachrichten"), ("#0a7aff", "✉︎", "Mail"), ("#bd3529", "✓", "Todolino"), ("#f5a623", "📝", "Notizen")]
    icons = "".join(
        f'<div class="app{" hl" if n == "Todolino" else ""}"><div class="appicon" style="background:{c}">{g}</div>{n}</div>'
        for c, g, n in apps)
    web = head is None
    head = head or ('<div class="link"><div class="ic">🔗</div><div><div class="b foot">Heizungswartung: Termine für 2027</div>'
                    '<div class="small dim">stadtwerke.example</div></div></div>')
    second = "Zur Leseliste hinzufügen" if web else "In Dateien sichern"
    return (head + f'<div class="apps">{icons}</div>'
            '<div class="link" style="justify-content:space-between"><span>Kopieren</span><span>⧉</span></div>'
            f'<div class="link" style="justify-content:space-between"><span>{second}</span><span>＋</span></div>')


SAFARI_BAR = '<div class="bar"><span>‹</span><span>›</span><span class="hl">⬆︎</span><span>📖</span><span>⧉</span></div>'

def panel(body):
    """A cropped sheet without the phone frame, so that the message stays readable in the PDF."""
    return f'<div class="device panel"><div class="grab"></div>{body}</div>'


def message(icon, title, text, button):
    return (f'<div class="center"><div class="big">{icon}</div><div class="title">{title}</div><p class="dim">{text}</p></div>'
            f'<span class="btn">{button}</span>')


def bar(title, left="", right=""):
    return f'<div class="nav"><span>{left}</span><span class="t">{title}</span><span style="opacity:.4">{right}</span></div>'


NO_RIGHTS = "In „Verein“ darfst du nichts anlegen. Wähle ein anderes Projekt."

PHONE = {
    "1-safari": phone(PAGE + SAFARI_BAR),
    "2-share": phone(PAGE + sheet(share_system(), short=True)),
    "3-form": phone(PAGE + sheet(form_a())),
    "4-saved": phone(PAGE + sheet('<div class="center"><div class="big" style="color:var(--ok)">✓</div><div class="title">Gespeichert</div>'
                                  '<p class="dim">in „Eingang“, ohne Datum</p></div>', short=True)),
    "b-quick": phone(PAGE + sheet('<div class="center"><div class="big" style="color:var(--ok)">✓</div><div class="title">In „Eingang“ gespeichert</div>'
                                  '<p class="dim">Heizungswartung: Termine für 2027<br>ohne Datum</p></div><span class="btn plain">Rückgängig</span>', short=True)),
    "files": phone(sheet(form_a(FILES, THREE))),
    "toolarge": phone(sheet(form_a(FILES + '<div class="banner bad"><b>Video-Rundgang.mov ist zu groß</b><br>38 MB, erlaubt sind 10 MB je Datei. '
                                   'Alles andere wird gespeichert.</div>', "4 Dateien vom 22.12."))),
}

PANELS = {
    "reading": panel(nav(faded=True) + '<div class="skel" style="height:26px;width:85%"></div><div class="skel" style="width:55%"></div>'
                     '<div class="skel" style="height:64px;margin-top:20px"></div><div class="skel" style="height:36px;width:80%"></div>'
                     '<div class="skel" style="height:36px;width:45%"></div>'),
    "empty": panel(bar("Neue Aufgabe") + message("∅", "Nichts zum Übernehmen",
                   "Das Geteilte enthält weder Text noch Link noch Datei. Markiere den Text oder teile die Datei selbst.", "Schließen")),
    "sending": panel(bar("Aufgabe gespeichert") + f'<div class="title">{THREE}</div>'
                     '<p style="margin:30px 0 8px"><span class="spin"></span>Datei 2 von 3 wird gesendet</p>'
                     '<p class="dim">Du kannst das Fenster schließen. Der Rest wird gesendet, sobald du Todolino öffnest.</p>'
                     '<span class="btn plain" style="margin-top:24px">Später senden</span>'),
    "norights": panel(nav(faded=True) + f'<div class="title">Angebot-Dachrinne</div><div class="note dim">Notiz hinzufügen</div>{PDF}'
                      + f'<div class="banner warn">{NO_RIGHTS}</div>' + CHIPS
                      + '<div class="row"><span>Projekt</span><span><span style="color:#2a9d8f">●</span> Verein ⌄</span></div>'),
    "failed": panel(bar("Aufgabe gespeichert") + f'<div class="title">{THREE}</div><div class="banner warn"><b>1 Datei fehlt noch</b><br>'
                    'Angebot-Dachrinne.pdf kam nicht beim Server an. Die Aufgabe und die anderen Dateien sind da.</div>'
                    '<span class="btn">Datei erneut senden</span><span class="btn plain">Ohne diese Datei fertig</span>'),
    "login": panel(bar("Neue Aufgabe") + message("👤", "Gemerkt, bitte anmelden",
                   "Öffne Todolino und melde dich an. Danach wird die Aufgabe gesendet, du musst nicht noch einmal teilen.", "Fertig")),
    "rejected": panel(bar("Wartet auf dich") + f'<div class="title">{THREE}</div>'
                      '<div class="banner bad"><b>Nicht gesendet</b><br>In „Verein“ darfst du nichts mehr anlegen.</div>'
                      '<span class="btn">In anderes Projekt legen</span><span class="btn plain">Verwerfen</span>'),
    "offline": panel(bar("Neue Aufgabe") + message("⏱", "Gemerkt, noch nicht gesendet",
                     "Keine Verbindung. Todolino sendet die Aufgabe samt Dateien, sobald du die App mit Netz öffnest.", "Fertig")),
    "waiting": panel('<div style="font-size:30px;font-weight:700;padding:14px 0 4px">Heute</div>'
                     '<div class="banner warn"><b>2 geteilte Aufgaben warten</b><br>Sie werden gesendet, sobald du online bist.</div>'
                     f'<div class="row"><div><div>{THREE}</div><div class="small dim">wartet auf Netz</div></div><span style="color:var(--brand)">Verwerfen</span></div>'
                     '<div class="row"><div><div>Foto vom 22.12.</div><div class="small dim">wartet auf Netz</div></div><span style="color:var(--brand)">Verwerfen</span></div>'
                     '<div class="row"><span>○ Müll rausbringen</span></div>'),
}


def mac_panel(body):
    return f'<div class="device macpanel">{body}</div>'


def mac_buttons(*labels):
    spans = "".join(f'<span class="{"p" if i == len(labels) - 1 else ""}">{label}</span>' for i, label in enumerate(labels))
    return f'<div class="mbtns">{spans}</div>'


MACPANELS = {
    "mac-files": mac_panel(f'<div class="b">Neue Aufgabe</div><div class="title">4 Dateien vom 22.12.</div><div class="note dim">Notiz hinzufügen</div>{FILES}'
                           '<div class="banner bad"><b>Video-Rundgang.mov ist zu groß</b><br>38 MB, erlaubt sind 10 MB je Datei. Alles andere wird gespeichert.</div>'
                           + CHIPS + PROJECT + mac_buttons("Abbrechen", "Speichern")),
    "mac-failed": mac_panel(f'<div class="b">Aufgabe gespeichert</div><div class="title">{THREE}</div><div class="banner warn"><b>1 Datei fehlt noch</b><br>'
                            'Angebot-Dachrinne.pdf kam nicht beim Server an. Die Aufgabe und die anderen Dateien sind da.</div>'
                            + mac_buttons("Ohne diese Datei fertig", "Datei erneut senden")),
    "mac-offline": mac_panel('<div class="b">Neue Aufgabe</div><div class="center"><div class="big">⏱</div><div class="title">Gemerkt, noch nicht gesendet</div>'
                             '<p class="dim">Keine Verbindung. Todolino sendet die Aufgabe samt Dateien, sobald du die App mit Netz öffnest.</p></div>'
                             + mac_buttons("Fertig")),
}

PAD = ('<div class="device pad"><div style="width:600px">' + MAIL + '</div><div class="veil"></div>'
       + '<div class="form">' + form_a(PDF, "Angebot-Dachrinne") + '</div></div>')
PADSHARE = ('<div class="device pad"><div style="width:600px">' + MAIL + '</div>'
            '<div class="form" style="left:400px;top:150px;width:440px;padding:16px">' + share_system('<div class="link"><div class="ic">PDF</div><div><div class="b foot">Angebot-Dachrinne.pdf</div><div class="small dim">240 KB</div></div></div>') + '</div></div>')

TOOLBAR = ('<div class="tool"><span class="dot" style="background:#ff5f57"></span><span class="dot" style="background:#febc2e"></span>'
           '<span class="dot" style="background:#28c840"></span><span class="dim">‹ ›</span><div class="urlbar" style="flex:1;margin:0 150px">stadtwerke.example</div>'
           '<span class="hl" style="font-size:20px">⬆︎</span><span style="font-size:20px">＋</span></div>')
MENU = ('<div class="menu"><div>✉︎ E-Mail</div><div>💬 Nachrichten</div><div class="sel">✓ Todolino</div><div>📝 Notizen</div><div>⏰ Erinnerungen</div></div>')
MACPAGE = '<div class="web" style="max-width:640px;margin:0 auto">' + PAGE.split('<div class="web">', 1)[1]

MACFORM = ('<div class="mform"><div class="b">Neue Aufgabe</div><div class="title" style="font-size:19px">Heizungswartung: Termine für 2027</div>'
           '<div class="note dim">Notiz hinzufügen</div>' + linkcard() + CHIPS + PROJECT
           + '<div class="mbtns"><span>Abbrechen</span><span class="p">Speichern</span></div></div>')

MAC = {
    "mac-menu": f'<div class="device win">{TOOLBAR}{MACPAGE}{MENU}</div>',
    "mac-form": f'<div class="device win">{TOOLBAR}{MACPAGE}<div class="veil" style="top:52px"></div>{MACFORM}</div>',
}


def main():
    chrome, out = sys.argv[1], pathlib.Path(sys.argv[2]).resolve()
    out.mkdir(parents=True, exist_ok=True)
    shots = ([(n, h, 390, 780) for n, h in PHONE.items()] + [(n, h, 390, 560) for n, h in PANELS.items()]
             + [(n, h, 470, 660) for n, h in MACPANELS.items()] + [("ipad", PAD, 1024, 720), ("ipad-share", PADSHARE, 1024, 720)]
             + [(n, h, 1080, 660) for n, h in MAC.items()])
    with tempfile.TemporaryDirectory() as tmp:
        for name, html, width, height in shots:
            for mode in ("light", "dark"):
                page = pathlib.Path(tmp) / f"{name}-{mode}.html"
                page.write_text(f'<!doctype html><meta charset="utf-8"><style>{CSS}body{{padding:4px}}</style><body class="{mode}">{html}')
                subprocess.run(
                    [chrome, "--hide-scrollbars", "--force-device-scale-factor=2", "--default-background-color=00000000",
                     f"--window-size={width + 8},{height + 8}", f"--screenshot={out / f'{name}-{mode}.png'}", page.as_uri()],
                    check=True, capture_output=True, timeout=60)
    print(len(shots) * 2, "mockups")


if __name__ == "__main__":
    main()
