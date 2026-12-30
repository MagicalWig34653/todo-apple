#!/usr/bin/env python3
"""Fill the scratch backend with enough invented data for the start page: due dates, finished cards over the last weeks, a
milestone and a seat report. Runs on top of the demo seed.

  seed-dashboard.py <base url> <session token> <sqlite file>

Loopback only, so it can never hit a live server. Dates are written straight into the scratch database: the API cannot
backdate anything.
"""
import datetime as dt
import json
import random
import sqlite3
import sys
import urllib.error
import urllib.parse
import urllib.request
import uuid

base, token, db_path = sys.argv[1].rstrip("/"), sys.argv[2], sys.argv[3]
assert urllib.parse.urlparse(base).hostname in ("127.0.0.1", "localhost"), "loopback only"


def call(method, path, body=None):
    request = urllib.request.Request(
        base + path, data=None if body is None else json.dumps(body).encode(), method=method,
        headers={"Authorization": f"Bearer {token}", "Content-Type": "application/json", "Accept": "application/json"})
    with urllib.request.urlopen(request, timeout=60) as response:
        data = response.read()
    return json.loads(data) if data else None


rnd = random.Random(7)
now = dt.datetime.now(dt.timezone.utc)
noon = now.replace(hour=10, minute=0, second=0, microsecond=0)
projects = [p for p in call("GET", "/v1/projects") if not p.get("parentID")]
garden = call("POST", "/v1/projects", {"name": "Garten"})


def card(project, title):
    try:
        return call("POST", "/v1/tasks", {"projectID": project["id"], "title": title, "description": ""})
    except urllib.error.HTTPError as error:
        if error.code != 403 or project is garden:
            raise
        return card(garden, title)  # other seeds add projects the account may only read


def at(days, hours=0):
    return (noon + dt.timedelta(days=days, hours=hours)).timestamp()


db = sqlite3.connect(db_path, timeout=30)


def due(task, days):
    key = task["id"].upper()
    if db.execute("UPDATE task_planning SET due_at = ? WHERE id = ?", (at(days), key)).rowcount == 0:
        db.execute("INSERT INTO task_planning (id, due_at, priority, position, reminders) VALUES (?, ?, 0, 0, '[]')", (key, at(days)))


done_titles = ["Beet abstecken", "Zaun messen", "Erde bestellen", "Saatgut sortieren", "Werkzeug pflegen", "Kompost umsetzen",
               "Regentonne reinigen", "Rasen kalken", "Hecke schneiden", "Wege fegen"]
finished = []
for i in range(46):
    task = card(projects[i % len(projects)] if i % 3 else garden, f"{done_titles[i % len(done_titles)]} {i // len(done_titles) + 1}")
    finished.append((task, 1 + int(rnd.random() ** 1.4 * 55) if i > 3 else 0))
week = [card(garden, t) for t in ["Tomaten anziehen", "Bewässerung planen", "Pflanzplan drucken"]]
late = card(garden, "Gewächshaus lüften reparieren")
milestone_cards = week + [t for t, _ in finished[:5]]
db.commit()
for task, days in finished:
    stamp = at(-days, rnd.choice([-3, -1, 0, 2, 4])) if days else now.timestamp() - 60
    db.execute("UPDATE tasks SET status = 'done', updated_at = ?, created_at = ? WHERE id = ?", (stamp, at(-days - 6), task["id"].upper()))
    if days and days % 7 == 3:
        due(task, -days - 2)  # finished after its due date
for index, task in enumerate(week):
    due(task, index + 1)
due(late, -2)
milestone = str(uuid.uuid4()).upper()
db.execute("INSERT INTO planning_milestones (id, project_id, title, due_at) VALUES (?, ?, ?, ?)",
           (milestone, garden["id"].upper(), "Frühjahrsstart", at(12)))
for task in milestone_cards:
    db.execute("INSERT INTO planning_milestone_tasks (id, milestone_id, task_id) VALUES (?, ?, ?)",
               (str(uuid.uuid4()).upper(), milestone, task["id"].upper()))
db.commit()
db.close()

iso = lambda hours: (now - dt.timedelta(hours=hours)).strftime("%Y-%m-%dT%H:%M:%SZ")
call("PUT", "/v1/seats", {
    "header": {"ampel": "gruen"},
    "seats": [
        {"id": "claude-1", "kind": "claude", "state": "running", "project": "Garten", "card": "Bewässerung planen", "since": iso(1), "lastSign": iso(0),
         "verdict": {"kind": "working", "since": iso(1)}},
        {"id": "claude-2", "kind": "claude", "state": "running", "project": "Garten", "card": "Pflanzplan drucken", "since": iso(2), "lastSign": iso(0),
         "verdict": {"kind": "waiting", "since": iso(1)}},
        {"id": "claude-3", "kind": "claude", "state": "free"},
        {"id": "codex-1", "kind": "codex", "state": "free"},
        {"id": "codex-2", "kind": "codex", "state": "blocked", "blockReason": "Wochenziel"},
    ],
    "queue": [
        {"id": "f-1", "type": "folge", "card": "Regentonne anschließen", "project": "Garten", "since": iso(3)},
        {"id": "f-2", "type": "pruefung", "card": "Zaun streichen", "project": "Garten", "since": iso(1), "reviewer": "Codex"},
    ],
})
print(json.dumps({"finished": len(finished), "week": len(week), "milestone": "Frühjahrsstart"}))
