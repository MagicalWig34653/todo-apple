#!/usr/bin/env python3
"""Fill a local test backend with a large account for load and speed tests.

  seed-load.py <base url> <session token>

Creates 30 projects (every third one a sub-project), 600 cards, 24 open questions, 16 pending reviews and progress notes on
top of whatever the account already has. Loopback only, so it can never hit a live server.
"""
import json
import sys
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


projects = []
for i in range(30):
    body = {"name": f"Lastprojekt {i + 1:02d}"}
    if i % 3 == 2:
        body["parentID"] = projects[-1]["id"]
    projects.append(call("POST", "/v1/projects", body))

tasks = []
for i in range(600):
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

print(json.dumps({"projects": len(projects), "tasks": len(tasks)}))
