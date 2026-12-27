#!/bin/bash
# The security alarm in the REAL macOS main window, invisible, against a real backend (card 6B3F41C9; harness as in
# scripts/mac-foryou-e2e.sh). Per colour scheme: scratch SQLite DB, demo seed, one alarm question in its own project,
# then pictures of the card, "Jetzt" and the card conversation; fails unless each of them shows the alarm word.
# Usage: scripts/mac-alarm-shots.sh <Todo-macOS.app/Contents/MacOS/Todo-macOS (Debug)>   env: TODO_BACKEND_BIN, E2E_PORT, TODO_WINDOW_OUT
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/lib/test-server.sh
export PATH=/usr/bin:/bin:/usr/sbin:/sbin:$PATH
BACKEND="${TODO_BACKEND_BIN:?set TODO_BACKEND_BIN}"
APP="${1:-}"
[ -x "$APP" ] || { echo "usage: $0 <path to Todo-macOS.app/Contents/MacOS/Todo-macOS> (Debug build)"; exit 2; }
# Safety: a build without this mode would open a normal window on the desktop.
grep -aq "TODO_DEBUG_WINDOW_ALARM" "$APP" "${APP%/*}"/*.dylib || { echo "FAIL: build has no TODO_DEBUG_WINDOW_ALARM mode; not started"; exit 4; }
PORT="${E2E_PORT:-28952}"
ORIGIN="http://127.0.0.1:$PORT"
WORK="$(mktemp -d /private/tmp/todo-mac-alarm.XXXXXX)"
OUT="${TODO_WINDOW_OUT:-$WORK/shots}"
cleanup() { stop_test_server; [ "${KEEP:-0}" = 1 ] || rm -rf "$WORK"; }
trap cleanup EXIT INT TERM

status=0
for scheme in light dark; do
  start_test_server "$PORT" "$WORK/$scheme.sqlite" "$WORK"
  (cd TodoCore && TODO_LIVE_BASE_URL="$ORIGIN" TODO_LIVE_SEED_OUT="$WORK/seed.json" TODO_LIVE_SEED_FORYOU=1 \
    swift test --filter 'LiveEtappe2Tests/testSeedDemoData' >"$WORK/seed.log" 2>&1) || { echo "seed failed"; tail -20 "$WORK/seed.log"; exit 1; }
  TOKEN="$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["token"])' "$WORK/seed.json")"
  python3 -I - "$ORIGIN" "$TOKEN" <<'PY'
import json, sys, urllib.request
origin, token = sys.argv[1:]
def call(path, body=None):
    request = urllib.request.Request(origin + path, data=None if body is None else json.dumps(body).encode(),
                                     headers={"Authorization": "Bearer " + token, "Content-Type": "application/json"})
    with urllib.request.urlopen(request) as response:
        return json.load(response)
me = call("/v1/me")["id"]
project = call("/v1/projects", {"name": "Zuhause"})["id"]
card = call("/v1/tasks", {"projectID": project, "title": "Server im Keller"})["id"]
asked = call(f"/v1/tasks/{card}/questions", {"prompt": "Ein neues Gerät hat sich angemeldet. Warst du das?",
             "options": ["Nein, bitte prüfen", "Ja, das war ich"], "assigneeID": me, "alarm": True,
             "agentName": "Einbruchs-Überwachung"})
assert asked.get("alarm") is True, "this server does not know security alarms"
PY
  mkdir -p "$OUT/$scheme"
  env TODO_DEBUG_SERVER="$ORIGIN" TODO_DEBUG_TOKEN="$TOKEN" TODO_DEBUG_WINDOW_SHOTS="$OUT/$scheme" TODO_DEBUG_WINDOW_ALARM=Zuhause \
    TODO_DEBUG_PROJECT_TAB=chat TODO_DEBUG_WINDOW_SCHEME="$scheme" TODO_DEBUG_WINDOW_ACTIVE=1 "$APP" -AppleLanguages "(de)" \
    -AppleLocale de_DE >"$WORK/app.log" 2>&1 || { echo "app exited with $?"; tail -20 "$WORK/app.log"; exit 1; }
  stop_test_server
  echo "== $scheme"
  python3 -I - "$OUT/$scheme/report.json" <<'PY' || status=1
import json, sys
report = json.load(open(sys.argv[1]))
ok = report["policyProhibited"] and not report["appActive"] and not report["windowOnScreen"]
print("invisible:", ok)
# A word only the wanted view shows: the alarm word alone would also pass on "Für dich".
views = {"1-karte": "Unterhaltung zur Frage", "2-jetzt": "Wartet auf dich", "3-karten-chat": "An der Karte beantworten"}
for stage in report["stages"]:
    seen = any("Sicherheitsalarm" in text for text in stage["texts"])
    there = any(views[stage["stage"]] in text for text in stage["texts"])
    print(stage["stage"], "right view" if there else "WRONG VIEW", "alarm word found" if seen else "ALARM WORD MISSING")
    ok = ok and stage["pressed"] and there and seen
sys.exit(0 if ok else 1)
PY
done
echo "shots: $OUT"
exit $status
