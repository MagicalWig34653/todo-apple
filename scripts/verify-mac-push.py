#!/usr/bin/env python3
"""Payloads and checks of scripts/mac-push-e2e.sh (card D97C4918).

  verify-mac-push.py prepare <origin> <token> <pushes.json> <expected.json>   payloads in the backend's format
  verify-mac-push.py check <out dir>                  compares report.json and report-cold-*.json with expected.json
"""
import json
import os
import sys
import urllib.request
import uuid


def prepare(origin, token, pushes_path, expected_path):
    def get(path):
        request = urllib.request.Request(origin + path, headers={"Authorization": "Bearer " + token})
        with urllib.request.urlopen(request, timeout=15) as response:
            return json.load(response)

    project = next(p for p in get("/v1/projects") if p["name"] == "Website-Relaunch")
    task = next(t for t in get("/v1/tasks") if t["projectID"] == project["id"] and t["title"] == "Design-Review vorbereiten")
    request_id = get("/v1/feed")["confirmations"][-1]["id"]
    pid, tid = project["id"].upper(), task["id"].upper()
    # The message the chat push is about, so the picture shows it.
    post = urllib.request.Request(origin + f"/v1/projects/{project['id'].lower()}/comments", data=json.dumps({"body": "Die neuen Entwürfe sind im Ordner, bitte einmal drüberschauen."}).encode(),
                                  headers={"Authorization": "Bearer " + token, "Content-Type": "application/json"}, method="POST")
    urllib.request.urlopen(post, timeout=15).read()

    def payload(kind, category, **ids):
        return {"aps": {"alert": {"title": "Todolino", "body": "Etwas wartet."}, "category": category, "badge": 1}, "kind": kind, **ids}

    ids = {"projectID": pid, "taskID": tid}
    subject = str(uuid.uuid4()).upper()
    pushes = [
        ("reminder", payload("reminder", "TODO_REMINDER", **ids), f"project({pid})", task["title"]),
        ("comment", payload("comment", "TODO_COMMENT", subjectID=subject, **ids), f"project({pid})", task["title"]),
        ("question", payload("question", "TODO_QUESTION", subjectID=subject, **ids), f"project({pid})", task["title"]),
        ("review", payload("review", "TODO_REVIEW", subjectID=subject, **ids), f"project({pid})", task["title"]),
        ("action_request", payload("action_request", "TODO_CONFIRMATION", subjectID=request_id.upper()), "feed", ""),
        ("daily_brief", payload("daily_brief", "TODO_DAILY_BRIEF"), "commandCenter", ""),
        # Card 14B4D9C5: a chat message lands in the project chat of that project (no task).
        ("chat", {**payload("chat", "TODO_CHAT", projectID=pid), "aps": {**payload("chat", "TODO_CHAT")["aps"], "thread-id": pid}}, f"project({pid})", ""),
    ]
    with open(pushes_path, "w") as f:
        json.dump([{"name": n, "payload": p} for n, p, _, _ in pushes], f)
    with open(os.path.join(os.path.dirname(pushes_path), "cold-push.json"), "w") as f:
        json.dump(next(p for n, p, _, _ in pushes if n == "chat"), f)
    with open(expected_path, "w") as f:
        json.dump({n: {"selection": s, "task": t} for n, _, s, t in pushes}, f, indent=1)


def normalized(selection):
    """"Optional(Todo.SidebarItem.project(<uuid>))": compare the last case with its payload."""
    if selection.startswith("Optional("):
        selection = selection.removeprefix("Optional(").removesuffix(")")
    return selection.split("SidebarItem.")[-1].upper()


def check_cold(out, want):
    """The app was not running: one fresh process per scheme, the tap arrives when launch has finished."""
    fails = []
    for scheme in ("light", "dark"):
        path = os.path.join(out, f"report-cold-{scheme}.json")
        if not os.path.exists(path):
            fails.append(f"cold {scheme}: no report")
            continue
        got = json.load(open(path))
        project = want["selection"].removeprefix("project(").removesuffix(")").upper()
        picture, loading = os.path.join(out, got["file"]), os.path.join(out, f"mac-push-chat-kalt-laden-{scheme}.png")
        checks = {
            "window isolated": got["policyProhibited"] and not got["appActive"] and not got["windowOnScreen"],
            "tap before sign-in": got["phaseAtDelivery"] != "signedIn",
            "system delegate installed": got["delegateInstalled"],
            "project selected": normalized(got["selection"]) == want["selection"].upper(),
            "conversation opened": got["openedConversation"].upper() == project,
            "no notice": got["notice"] == "",
            "picture": os.path.exists(picture) and os.path.getsize(picture) > 10_000,
            "loading picture differs from the loaded one": os.path.exists(loading) and os.path.exists(picture) and open(loading, "rb").read() != open(picture, "rb").read(),
        }
        failed = [name for name, ok in checks.items() if not ok]
        print(("ok   " if not failed else "FAIL ") + f"{got['file']}: cold start, {normalized(got['selection'])}")
        if failed:
            fails.append(f"cold {scheme}: {', '.join(failed)} ({got})")
    return fails


def check(out):
    report = json.load(open(os.path.join(out, "report.json")))
    expected = json.load(open(os.path.join(out, "expected.json")))
    fails = []
    if not report["policyProhibited"] or report["appActive"] or report["windowOnScreen"]:
        fails.append(f"window not isolated: {report['policyProhibited']=} {report['appActive']=} {report['windowOnScreen']=}")
    if len(report["pushes"]) != 2 * len(expected):
        fails.append(f"{len(report['pushes'])} deliveries, expected {2 * len(expected)}")
    for got in report["pushes"]:
        want = expected[got["name"]]
        selection = normalized(got["selection"])
        ok = selection == want["selection"].upper() and got["task"] == want["task"]
        if got["name"] == "chat" and not (got.get("conversationRequestConsumed") and got.get("openedConversation")):
            ok = False   # the open chat screen takes the request and opens the conversation itself
        if not os.path.getsize(os.path.join(out, got["file"])) > 10_000:
            ok = False
        print(("ok   " if ok else "FAIL ") + f"{got['file']}: {selection} task={got['task']!r}")
        if not ok:
            fails.append(f"{got['file']}: expected {want}, got {selection} / {got['task']!r}")
    fails += check_cold(out, expected["chat"])
    for fail in fails:
        print("FAIL:", fail)
    print(f"mac-push: {len(report['pushes'])} deliveries + 2 cold starts, {len(fails)} failures")
    sys.exit(1 if fails else 0)


if __name__ == "__main__":
    if sys.argv[1] == "prepare":
        prepare(*sys.argv[2:6])
    else:
        check(sys.argv[2])
