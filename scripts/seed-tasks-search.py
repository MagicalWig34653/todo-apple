#!/usr/bin/env python3
"""Made-up data for the pages "Aufgaben", "Suche" and "Neue Aufgabe" (card 90421CDE), on top of the demo seed.

Env: TODO_UITEST_SERVER (loopback only), TODO_UITEST_TOKEN.
"""
import datetime
import json
import os
import urllib.parse
import urllib.request

base, token = os.environ["TODO_UITEST_SERVER"].rstrip("/"), os.environ["TODO_UITEST_TOKEN"]
assert urllib.parse.urlparse(base).hostname in ("127.0.0.1", "localhost"), "loopback only"


def call(method, path, body=None):
    request = urllib.request.Request(
        base + path, data=None if body is None else json.dumps(body).encode(), method=method,
        headers={"Authorization": f"Bearer {token}", "Content-Type": "application/json", "Accept": "application/json"})
    with urllib.request.urlopen(request, timeout=60) as response:
        data = response.read()
    return json.loads(data) if data else None


now = datetime.datetime.now(datetime.timezone.utc).replace(microsecond=0)
project = call("POST", "/v1/projects", {"name": "Gartenhaus"})
labels = {n: call("POST", "/v1/labels", {"name": n}) for n in ("wichtig", "draußen", "Einkauf")}
# title, description, days from now (None = no date), priority, label
tasks = [
    ("Angebot für das Dach einholen", "Zwei Betriebe anfragen.", -2, 3, "wichtig"),
    ("Holzschutz kaufen", "", 0, 1, "Einkauf"),
    ("Fundament ausmessen", "Vor dem Termin mit dem Betrieb.", 0, 2, "draußen"),
    ("Baugenehmigung nachfragen", "", 2, 0, None),
    ("Fenster bestellen", "Maße stehen im Projekt.", 6, 0, "Einkauf"),
    ("Regenrinne planen", "", None, 0, None),
    ("Werkzeug sortieren", "", None, 0, "draußen"),
]
for title, description, days, priority, label in tasks:
    task = call("POST", "/v1/tasks", {"projectID": project["id"], "title": title, "description": description})
    if days is not None or priority:
        planning = {"priority": priority, "reminders": [], "plannedAllDay": False}
        if days is not None:
            planning["dueAt"] = (now + datetime.timedelta(days=days, minutes=5)).isoformat().replace("+00:00", "Z")
        call("PUT", f"/v1/planning/tasks/{task['id']}", planning)
    if label:
        call("PUT", f"/v1/tasks/{task['id']}/labels/{labels[label]['id']}")
call("POST", "/v1/filters", {"name": "Einkaufsliste", "criteria": {"labelID": labels["Einkauf"]["id"]}})
print("seeded tasks and search data")
