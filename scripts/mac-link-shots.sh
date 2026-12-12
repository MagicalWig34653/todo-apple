#!/bin/bash
# Pictures of the REAL Mac window following todolino://frage/<id> (card 5B57CF02), off screen like mac-window-e2e.sh:
# app running (link handed to the signed-in window) and app started by the link; answered, unknown, offline. Light and dark.
# The link enters through AppModel.openExternal (what .onOpenURL calls); the hand-over by LaunchServices is not covered here.
# The build MUST have its own bundle ID and no sandbox, otherwise the run overwrites the installed app's saved server:
#   xcodebuild build -scheme Todo-macOS … TODO_BUNDLE_ID_PREFIX=de.linolaske.todo.linkshots ENABLE_APP_SANDBOX=NO CODE_SIGN_IDENTITY=- \
#     CODE_SIGN_STYLE=Manual PROVISIONING_PROFILE_SPECIFIER= CODE_SIGN_ENTITLEMENTS=
# Usage: scripts/mac-link-shots.sh <Todo.app/Contents/MacOS/Todo (Debug)> <out-dir>   env: TODO_BACKEND_BIN, E2E_PORT
set -euo pipefail
cd "$(dirname "$0")/.."
APP="$1"; OUT="$2"; BACKEND="${TODO_BACKEND_BIN:?}"
grep -aq "TODO_DEBUG_WINDOW_LINK" "$APP" "${APP%/*}"/*.dylib || { echo "FAIL: build without the link mode, not started (would show a window)"; exit 4; }
[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "${APP%/MacOS/*}/Info.plist")" = de.linolaske.todo.linkshots ] \
  || { echo "FAIL: not the linkshots bundle ID, not started (would write into the installed app's settings)"; exit 4; }
PORT="${E2E_PORT:-28933}"; ORIGIN="http://127.0.0.1:$PORT"; PROXY_PORT=$((PORT + 1)); PROXY="http://127.0.0.1:$PROXY_PORT"
WORK="$(mktemp -d /private/tmp/todo-mac-link.XXXXXX)"; mkdir -p "$OUT"
BACKEND_PID="" PROXY_PID=""
trap '[ -n "$PROXY_PID" ] && kill "$PROXY_PID" 2>/dev/null; [ -n "$BACKEND_PID" ] && kill "$BACKEND_PID" 2>/dev/null; rm -rf "$WORK"' EXIT
export DATABASE_DRIVER=sqlite DB_NAME="$WORK/e2e.sqlite" OAUTH_ISSUER="$ORIGIN" BOOTSTRAP_TOKEN=dev-bootstrap-only
SETTINGS_ENCRYPTION_KEY="$(head -c 32 /dev/urandom | base64)"; export SETTINGS_ENCRYPTION_KEY
"$BACKEND" migrate --yes >"$WORK/migrate.log" 2>&1
"$BACKEND" serve --env production --hostname 127.0.0.1 --port "$PORT" >"$WORK/backend.log" 2>&1 &
BACKEND_PID=$!
for _ in $(seq 1 60); do curl -fsS -o /dev/null "$ORIGIN/health/live" 2>/dev/null && break; sleep 1; done
(cd TodoCore && TODO_LIVE_BASE_URL="$ORIGIN" TODO_LIVE_SEED_OUT="$WORK/seed.json" TODO_LIVE_SEED_STATE=1 TODO_LIVE_SEED_FEED=1 TODO_LIVE_SEED_BOARD=1 \
  swift test --filter 'LiveEtappe2Tests/testSeedDemoData' >"$WORK/seed.log" 2>&1) || { tail -20 "$WORK/seed.log"; exit 1; }
TOKEN="$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["token"])' "$WORK/seed.json")"
export ORIGIN TOKEN
# Two questions on the seeded card "Design-Review vorbereiten": one open, one answered. Prints "<open id> <answered id>".
cat >"$WORK/ask.py" <<'PY'
import json, os, urllib.request
def api(method, path, body=None):
    r = urllib.request.Request(os.environ["ORIGIN"] + path, method=method, data=None if body is None else json.dumps(body).encode(),
                               headers={"Authorization": "Bearer " + os.environ["TOKEN"], "Content-Type": "application/json"})
    with urllib.request.urlopen(r) as response:
        return json.loads(response.read() or b"null")
task = next(t["id"] for t in api("GET", "/v1/tasks") if t["title"] == "Design-Review vorbereiten")
def ask(prompt, options):
    return api("POST", "/v1/tasks/%s/questions" % task, {"prompt": prompt, "options": options})["id"]
answered = ask("Soll der Newsletter-Hinweis bleiben?", ["Ja", "Nein"])
api("POST", "/v1/questions/%s/answer" % answered, {"answer": "Ja"})
print(ask("Welche Überschrift soll die Startseite tragen?", ["Kurz und knapp", "Mit Nutzen"]), answered)
PY
ids="$(python3 -I "$WORK/ask.py")"; OPEN="${ids% *}"; ANSWERED="${ids#* }"
python3 -I scripts/selection-proxy.py "$PROXY_PORT" "$PORT" >"$WORK/proxy.log" 2>&1 &
PROXY_PID=$!
for _ in $(seq 1 30); do curl -fsS -o /dev/null "$PROXY/health/live" 2>/dev/null && break; sleep 1; done
curl -fsS -X POST "$PROXY/__control" -d '{"questions":{"status":500}}' >/dev/null
shot() { # <case> <link id> <cold 0|1> <server>
  for scheme in light dark; do
    env TODO_DEBUG_SERVER="$4" TODO_DEBUG_TOKEN="$TOKEN" TODO_DEBUG_WINDOW_SHOTS="$WORK/$1" TODO_DEBUG_WINDOW_SCHEME="$scheme" \
      TODO_DEBUG_WINDOW_LINK="todolino://frage/$2" TODO_DEBUG_WINDOW_LINK_COLD="$3" "$APP" >"$WORK/app.log" 2>&1 || { tail -20 "$WORK/app.log"; exit 1; }
    echo "$1 $scheme: $(grep '^window link:' "$WORK/app.log")"
  done
  for f in "$WORK/$1"/{vorher,nachher}-*.png; do [ -f "$f" ] && cp "$f" "$OUT/mac-$1-$(basename "$f")"; done; true
}
shot laeuft "$OPEN" 0 "$ORIGIN"
shot start "$OPEN" 1 "$ORIGIN"
shot beantwortet "$ANSWERED" 0 "$ORIGIN"
shot unbekannt 00000000-0000-0000-0000-000000000000 0 "$ORIGIN"
shot offline "$OPEN" 0 "$PROXY"
