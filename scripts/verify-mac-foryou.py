#!/usr/bin/env python3
"""Checks report.json of scripts/mac-foryou-e2e.sh (card 08ACA0F2): usage verify-mac-foryou.py <out dir>."""
import json
import os
import sys

CARD, CHAT = "task:", "project"
TITLE = "Neue Nachrichten an dich"

out = sys.argv[1]
report = json.load(open(os.path.join(out, "report.json")))
stages = {s["stage"]: s for s in report["stages"]}
fails = []


def check(name, ok):
    print(("ok   " if ok else "FAIL ") + name)
    if not ok:
        fails.append(name)


def shows(stage, text):
    return any(text in t for t in stages[stage]["texts"])


def kinds(stage):
    return sorted(CARD if key.startswith(CARD) else key for key in stages[stage]["forYou"])


check("window stays off screen", report["policyProhibited"] and not report["appActive"] and not report["windowOnScreen"])
check("five stages", len(stages) == 5)
for s in stages.values():
    check(f"{s['file']}: picture written", os.path.getsize(os.path.join(out, s["file"])) > 10_000)
check("both conversations listed", shows("1-fuer-dich", TITLE) and kinds("1-fuer-dich") == [CHAT, CARD])
check("card: button pressed, project opened, request taken",
      stages["2-gespraech-karte"]["pressed"] and "project(" in stages["2-gespraech-karte"]["selection"] and stages["2-gespraech-karte"]["requestConsumed"])
check("card: its conversation is shown", shows("2-gespraech-karte", "Der Bäcker braucht die Anzahl bis Freitag.") and shows("2-gespraech-karte", "Gespräch an der Karte"))
check("card conversation is read", kinds("3-fuer-dich-gelesen") == [CHAT] and not shows("3-fuer-dich-gelesen", "Kuchen bestellen in Gartenfest"))
check("project chat: button pressed, request taken", stages["4-projekt-chat"]["pressed"] and stages["4-projekt-chat"]["requestConsumed"])
check("project chat: the mention is shown", shows("4-projekt-chat", "bringst du die Bierbänke mit?") and shows("4-projekt-chat", "Gespräch mit dem Team"))
check("all read: section gone", kinds("5-fuer-dich-leer") == [] and not shows("5-fuer-dich-leer", TITLE))
print(f"mac-foryou: {len(fails)} failures")
sys.exit(1 if fails else 0)
