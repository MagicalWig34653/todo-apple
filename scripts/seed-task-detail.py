#!/usr/bin/env python3
"""Add the invented cards of the task detail pictures to a local test backend (card 5A6D2F68).

  seed-task-detail.py <base url> <session token>

Creates the project "Sommerfest" with three cards: one with everything the detail page can show (question, subtasks,
labels, planning, attachments, chat, progress), one that waits for a review and a bare one. Loopback only. Running it twice
adds nothing. Prints the card ids as JSON.
"""
import hashlib
import json
import struct
import sys
import urllib.parse
import urllib.request
import zlib
from datetime import datetime, timedelta, timezone

base, token = sys.argv[1].rstrip("/"), sys.argv[2]
assert urllib.parse.urlparse(base).hostname in ("127.0.0.1", "localhost"), "loopback only"


def call(method, path, body=None):
    request = urllib.request.Request(
        base + path, data=None if body is None else json.dumps(body).encode(), method=method,
        headers={"Authorization": f"Bearer {token}", "Content-Type": "application/json", "Accept": "application/json"})
    with urllib.request.urlopen(request, timeout=60) as response:
        data = response.read()
    return json.loads(data) if data else None


def poster(width, height):
    """A plain two-colour PNG that looks like a draft of a flyer."""
    def pixel(x, y):
        if 30 < x < width - 30 and 40 < y < 100:
            return (250, 246, 236)
        if 60 < x < width - 60 and y % 40 < 12 and 140 < y < height - 40:
            return (250, 246, 236)
        return (232, 116, 59) if y < height // 2 else (47, 110, 92)
    rows = b"".join(b"\0" + bytes(v for x in range(width) for v in pixel(x, y)) for y in range(height))
    chunk = lambda kind, data: struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(rows)) + chunk(b"IEND", b""))


def attach(task, filename, data):
    grant = call("POST", "/v1/attachments/begin", {
        "taskID": task, "filename": filename, "role": "reference", "mediaType": "image/png",
        "size": len(data), "checksum": hashlib.sha256(data).hexdigest()})
    put = urllib.request.Request(urllib.parse.urljoin(base + "/", grant["uploadURL"]), data=data, method="PUT",
                                 headers={"Authorization": f"Bearer {grant['token']}", "Content-Type": "application/octet-stream"})
    urllib.request.urlopen(put, timeout=60).read()
    call("POST", f"/v1/attachments/{grant['attachmentID']}/complete")


def task(project, title, description=""):
    return call("POST", "/v1/tasks", {"projectID": project, "title": title, "description": description})


NAME = sys.argv[3] if len(sys.argv) > 3 else "Sommerfest"
titles = {"rich": "Einladungen für das Sommerfest gestalten", "review": "Getränke für den Stand bestellen", "bare": "Zelt beim Hausmeister abholen"}
existing = next((p["id"] for p in call("GET", "/v1/projects") if p["name"] == NAME), None)
if existing:
    found = {t["title"]: t["id"] for t in call("GET", f"/v1/tasks?projectID={existing}")}
    if all(t in found for t in titles.values()):
        print(json.dumps({k: found[t] for k, t in titles.items()}))
        sys.exit(0)
    sys.exit("the project exists but is incomplete: start with an empty database")

me = call("GET", "/v1/me")["id"]
project = call("POST", "/v1/projects", {"name": NAME})["id"]
call("PATCH", f"/v1/me/project-prefs/{project.lower()}", {"revision": 0, "mode": "management"})

rich = task(project, titles["rich"],
            "Die Einladung soll **bis Freitag** in den Druck.\n\n- Datum und Uhrzeit groß\n- Anfahrt auf der Rückseite\n- Helferliste als QR-Code")["id"]
due = (datetime.now(timezone.utc) + timedelta(days=2)).replace(hour=14, minute=0, second=0, microsecond=0)
start = due - timedelta(days=1)
call("PUT", f"/v1/planning/tasks/{rich}", {"priority": 3, "reminders": [], "dueAt": due.strftime("%Y-%m-%dT%H:%M:%SZ"),
                                           "plannedAt": start.strftime("%Y-%m-%dT%H:%M:%SZ"), "plannedAllDay": False})
# A paired test Mac with a folder of the project, so the automatic start can be allowed on the card.
pairing = call("POST", "/v1/agents/devices", {"label": "Test-Mac"})
call("POST", "/v1/runner/pair", {"code": pairing["code"]})
call("POST", "/v1/agents/bindings", {"projectID": project, "deviceID": pairing["deviceID"],
                                     "repositoryKey": "0B0B0B0B-1111-4222-8333-444444444444", "label": "sommerfest"})
call("PUT", f"/v1/tasks/{rich.lower()}/assignee", {"assigneeID": me})
for name in ("Druck", "Ehrenamt"):
    label = call("POST", "/v1/labels", {"name": name})
    call("PUT", f"/v1/tasks/{rich}/labels/{label['id']}")
for title, done in (("Texte vom Vorstand einholen", True), ("Entwurf an die Druckerei schicken", False)):
    sub = task(project, title)
    call("PUT", f"/v1/tasks/{sub['id'].lower()}/structure", {"parentTaskID": rich})
    if done:
        call("PATCH", f"/v1/tasks/{sub['id']}", {"version": sub["version"], "status": "done"})
for text in ("Datum und Ort stehen auf der Vorderseite", "Druckdatei liegt als PDF vor"):
    call("POST", f"/v1/tasks/{rich}/acceptance-criteria", {"text": text})
call("POST", f"/v1/tasks/{rich}/progress-notes", {"note": "Zwei Entwürfe sind fertig, die Farben passen zum Vereinslogo.", "percent": 60})
attach(rich, "Entwurf Vorderseite.png", poster(360, 480))
call("POST", f"/v1/tasks/{rich}/comments", {"body": "Bitte das Logo der Feuerwehr nicht vergessen."})
call("POST", f"/v1/tasks/{rich.lower()}/questions", {
    "prompt": "Sollen die Einladungen in A5 oder als Postkarte gedruckt werden?",
    "options": ["A5", "Postkarte"], "blocking": True, "agentName": "Claude"})

review = task(project, titles["review"], "Wasser, Apfelschorle und zwei Fässer. Angebot vom Getränkemarkt liegt bei.")["id"]
call("POST", f"/v1/tasks/{review.lower()}/review",
     {"summary": "Die Bestellung ist vorbereitet: 12 Kisten Wasser, 8 Kisten Schorle, 2 Fässer. Bitte Menge prüfen.", "agentName": "Claude"})

bare = task(project, titles["bare"])["id"]
print(json.dumps({"rich": rich, "review": review, "bare": bare}))
