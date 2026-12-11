#!/usr/bin/python3 -I
"""Stand-in for the `claude` CLI in the assistant UI tests: the REAL todo-runner calls it, so the way app -> server -> runner
-> server -> app is real and only the model is replaced. The question decides what happens:
  "langsam"  answers after 20 s (the working state can be seen and cancelled)
  "kaputt"   fails the first time and answers on the second ("Noch einmal senden")
  "abo voll" answers with the subscription limit message of the CLI
  "dem brain" proposes an order to the brain (chat 10c, ADR 0052)
  "schreib"  proposes a comment on the colour card
  "markdown" answers with headings, lists, links, code and a table (card F5347950)
  otherwise  answers at once and names the first card of the context, so the source chip appears."""
import json, os, re, sys, time

prompt = sys.stdin.read()
question = re.findall(r"<frage>\s*(.*?)\s*</frage>", prompt, re.S)
question = question[-1].lower() if question else ""
# The runner's working folder is temporary per job: remember a first failure next to this script's state folder.
marker = os.path.join(os.environ.get("TODO_RUNNER_HOME") or os.environ.get("HOME", "/tmp"), "fake-claude-failed")

if "kaputt" in question and not os.path.exists(marker):
    open(marker, "w").close()
    print(json.dumps({"result": "boom", "is_error": True}))
    sys.exit(1)
if "geht nie" in question:  # fails every time: the Mac picture run asks once per colour scheme
    print(json.dumps({"result": "boom", "is_error": True}))
    sys.exit(1)
if "abo voll" in question:
    print(json.dumps({"result": f"Claude AI usage limit reached|{int(time.time()) + 3600}", "is_error": True}))
    sys.exit(1)
if "langsam" in question:
    time.sleep(20)

cards = re.findall(r"^- #([0-9a-f]{8}) \| (.*?) \|", prompt, re.M)
card = cards[0] if cards else None


def named(word):
    return next((c for c in cards if word in c[1].lower()), card)


MARKDOWN = """## Diese Woche
Drei Dinge sind **in Arbeit**, eines ist *fast fertig*. Prüf zuerst `sichtbar()`.

**In Arbeit**
- Mockups fürs Handy zeichnen
  - Farben hell und dunkel
- Anleitung lesen: [Todolino-Hilfe](https://example.com/hilfe)
- Offen ist noch #KARTE für dich

**Nächste Schritte**
1. Mockups ansehen
2. Farben freigeben

| Karte | Stand | Nächster Schritt |
|---|---|---|
| Mockups | in Arbeit | Bilder fürs Handy ergänzen |
| Akzentfarbe | in Prüfung | du entscheidest |

So fragst du den Runner:

```
todo-runner status
  assistent: bereit
```

> Nur du siehst dieses Gespräch.

Kein Link: [Skript](javascript:alert(1)) <b>kein HTML</b>"""

if "markdown" in question:
    # The server turns the short id into the card's title and lists the card under "Quellen".
    answer = MARKDOWN.replace("#KARTE", f"#{named('akzentfarbe')[0]}" if card else "eine Karte")
elif card and "dem brain" in question:
    # A question that names no card gets the colour card: the model's wrong guess, which the person corrects.
    text = "Farben fürs Handy prüfen" if "farben" in question.rsplit("dem brain", 1)[-1] else "Mockups für den Chat am Handy ergänzen"
    answer = f'<aktion art="auftrag" karte="#{named("akzentfarbe")[0]}">{text}</aktion>'
elif card and "schreib" in question:
    answer = f'<aktion art="kommentar" karte="#{named("akzentfarbe")[0]}">Ich prüfe die Farben am Montag.</aktion>'
elif card:
    answer = f"Zwei Punkte sind offen:\n• Die Mockups fürs Handy fehlen.\n• „{card[1]}“ wartet auf dich (#{card[0]})."
else:
    answer = "Heute braucht dich nichts Dringendes."
print(json.dumps({"result": answer, "is_error": False}))
