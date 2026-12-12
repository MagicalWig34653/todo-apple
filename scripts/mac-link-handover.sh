#!/bin/bash
# The hand-over by macOS (card 5B57CF02): `open` (LaunchServices, what NSWorkspace.open does) gives todolino://frage/<id> to the
# app, started hidden, first while it is not running, then twice while it is. Counts the windows before and after.
# Build as for mac-link-shots.sh (own bundle ID, no sandbox). Usage: scripts/mac-link-handover.sh <Todo-macOS.app> <out-dir> <link-file>
#   <link-file>: command run with ORIGIN and TOKEN set that prints two links (different tasks); env: TODO_BACKEND_BIN
set -euo pipefail
cd "$(dirname "$0")/.."
APP="$1"; OUT="$2"; LINK_CMD="$3"; BACKEND="${TODO_BACKEND_BIN:?}"
[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP/Contents/Info.plist")" = de.linolaske.todo.linkshots ] || { echo "FAIL: wrong bundle ID"; exit 4; }
PORT="${E2E_PORT:-28937}"; ORIGIN="http://127.0.0.1:$PORT"
WORK="$(mktemp -d /private/tmp/todo-mac-hand.XXXXXX)"; mkdir -p "$OUT"
BACKEND_PID="" APP_PID="" FAILED=0
defaults write de.linolaske.todo.linkshots NSAppSleepDisabled -bool YES # no App Nap for the hidden test app
pid_of() { python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["pid"])' "$1/probe.json" 2>/dev/null || true; }
stop_app() { [ -n "$APP_PID" ] || return 0; kill "$APP_PID" 2>/dev/null || true
  for _ in $(seq 1 30); do kill -0 "$APP_PID" 2>/dev/null || break; sleep 1; done; APP_PID=""; sleep 2; }
trap 'APP_PID="${APP_PID:-$(pid_of "$WORK/a")}"; stop_app; [ -n "$BACKEND_PID" ] && kill "$BACKEND_PID" 2>/dev/null; /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -u "$APP"; rm -rf "$WORK"' EXIT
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
{ read -r URL_A; read -r URL_B; } < <("$LINK_CMD"); echo "links: $URL_A $URL_B"
hand() { # <dir> [link] : one `open` with the app as target; the environment only matters when this starts the app
  open -g -j -a "$APP" --env TODO_DEBUG_SERVER="$ORIGIN" --env TODO_DEBUG_TOKEN="$TOKEN" --env TODO_DEBUG_LINK_PROBE="$1" "${@:2}"; }
# report <dir> <step> <expected task title>: polls up to 45 s for that task (a hidden app is slow), then prints the state.
report() { local t=0; while [ $t -lt 45 ]; do
    [ -f "$1/probe.json" ] && python3 -I -c 'import json,sys; sys.exit(json.load(open(sys.argv[1]))["task"] != sys.argv[2])' "$1/probe.json" "$3" 2>/dev/null && break
    sleep 1; t=$((t+1)); done
  [ -f "$1/probe.json" ] || { echo "FAIL $2: no probe (app not started?)"; exit 1; }
  sleep 3; APP_PID="$(pid_of "$1")"; echo "$2 [${t}s]: $(cat "$1/probe.json")"
  python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); sys.exit(d["task"] != sys.argv[2] or d["windows"] > 1)' "$1/probe.json" "$3" || { echo "FAIL $2: expected task $3 in one window"; FAILED=1; }; }
mkdir -p "$WORK/a" "$WORK/b"
hand "$WORK/a" "$URL_A"; report "$WORK/a" "1-nicht-gestartet_link-A" "Design-Review vorbereiten"
hand "$WORK/a" "$URL_B"; report "$WORK/a" "2-laeuft_link-B" "Rechnung Hosting pruefen"
hand "$WORK/a" "$URL_A"; report "$WORK/a" "3-laeuft_wieder-link-A" "Design-Review vorbereiten"
stop_app
hand "$WORK/b"; report "$WORK/b" "4-laeuft-ohne-fenster_vorher" ""
hand "$WORK/b" "$URL_A"; report "$WORK/b" "5-laeuft-ohne-fenster_link-A" "Design-Review vorbereiten"
[ $FAILED = 0 ] && echo "OK: every step one window at most, the expected task open" || exit 1
