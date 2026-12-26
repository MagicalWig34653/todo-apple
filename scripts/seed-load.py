#!/usr/bin/env python3
"""Fill a local test backend with a large account for load and speed tests.

  seed-load.py <base url> <session token>

With TODO_SEED_LONG=1 an extra project "Langliste" holds 1,500 open cards.
With TODO_SEED_BIG=1 it becomes the large case: 1,500 cards (900 of them done) and, in the first project "Anhangprojekt",
one card with 50 pictures of about 389 kB and one with 200 attachments.

Creates 30 projects (every third one a sub-project), 600 cards, 24 open questions, 16 pending reviews and progress notes on
top of whatever the account already has. Loopback only, so it can never hit a live server.
"""
import hashlib
import json
import os
import random
import struct
import sys
import zlib
import urllib.parse
import urllib.request

base, token = sys.argv[1].rstrip("/"), sys.argv[2]
assert urllib.parse.urlparse(base).hostname in ("127.0.0.1", "localhost"), "loopback only"


def call(method, path, body=None):
    request = urllib.request.Request(
        base + path, data=None if body is None else json.dumps(body).encode(), method=method,
        headers={"Authorization": f"Bearer {token}", "Content-Type": "application/json", "Accept": "application/json"})
    with urllib.request.urlopen(request, timeout=60) as response:
        data = response.read()
    return json.loads(data) if data else None


def picture(seed, side):
    """A valid PNG of noisy magenta: barely compressible, and a test can find it in a screenshot."""
    rnd = random.Random(seed)
    rows = b"".join(b"\0" + bytes(v for _ in range(side) for v in (rnd.randrange(200, 256), rnd.randrange(0, 40), rnd.randrange(200, 256)))
                    for _ in range(side))
    chunk = lambda kind, data: struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", side, side, 8, 2, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(rows)) + chunk(b"IEND", b""))


def attach(task, filename, data):
    grant = call("POST", "/v1/attachments/begin", {
        "taskID": task, "filename": filename, "role": "reference", "mediaType": "image/png",
        "size": len(data), "checksum": hashlib.sha256(data).hexdigest()})
    put = urllib.request.Request(urllib.parse.urljoin(base + "/", grant["uploadURL"]), data=data, method="PUT",
                                 headers={"Authorization": f"Bearer {grant['token']}", "Content-Type": "application/octet-stream"})
    urllib.request.urlopen(put, timeout=60).read()
    call("POST", f"/v1/attachments/{grant['attachmentID']}/complete")


big = os.environ.get("TODO_SEED_BIG") == "1"
if big:
    holder = call("POST", "/v1/projects", {"name": "Anhangprojekt"})
    for title, count, side in (("Bilderkarte mit 50 Dateien", 50, 440), ("Anhangkarte mit 200 Dateien", 200, 120)):
        card = call("POST", "/v1/tasks", {"projectID": holder["id"], "title": title, "description": "Karte mit vielen Anhängen."})
        data = [picture(i, side) for i in range(count)]  # all different: equal content is listed once
        for i in range(count):
            attach(card["id"], f"Bild {i + 1:03d}.png", data[i])

# Card C7C51871: one list with 1,500 open cards, the worst case for opening and scrolling it.
if os.environ.get("TODO_SEED_LONG") == "1":
    long_list = call("POST", "/v1/projects", {"name": "Langliste"})
    for i in range(1500):
        call("POST", "/v1/tasks", {"projectID": long_list["id"], "title": f"Posten {i + 1:04d}: Unterlagen prüfen",
                                   "description": "Beschreibung mit etwas Inhalt."})

projects = []
for i in range(30):
    body = {"name": f"Lastprojekt {i + 1:02d}"}
    if i % 3 == 2:
        body["parentID"] = projects[-1]["id"]
    projects.append(call("POST", "/v1/projects", body))

tasks = []
for i in range(1500 if big else 600):
    tasks.append(call("POST", "/v1/tasks", {
        "projectID": projects[i % len(projects)]["id"],
        "title": f"Lastkarte {i + 1:03d}: Angebot prüfen und Rückmeldung geben",
        "description": "Beschreibung mit etwas Inhalt. " * (1 + i % 5),
    }))

for i in range(24):
    call("POST", f"/v1/tasks/{tasks[i * 7]['id']}/questions", {
        "prompt": f"Lastfrage {i + 1:02d}: Welche Variante soll gebaut werden?",
        "options": ["Variante A", "Variante B"], "blocking": i % 2 == 0, "agentName": "Claude"})

for i in range(16):
    call("POST", f"/v1/tasks/{tasks[300 + i * 9]['id']}/review",
         {"summary": f"Lastabnahme {i + 1:02d}: bitte ansehen.", "agentName": "Claude"})

for i in range(40):
    call("POST", f"/v1/tasks/{tasks[i * 11]['id']}/progress-notes",
         {"note": f"Zwischenstand {i + 1}: die Oberfläche ist gebaut.", "percent": 10 + i % 80})

done = 0
if big:
    # Cards without a question, review or note: from the back.
    for task in tasks[600:]:
        call("PATCH", f"/v1/tasks/{task['id']}", {"version": task["version"], "status": "done"})
        done += 1

print(json.dumps({"projects": len(projects), "tasks": len(tasks), "done": done}))
