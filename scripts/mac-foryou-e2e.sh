#!/bin/bash
# E2E of "Neue Nachrichten an dich" in the REAL macOS main window, invisible (card 08ACA0F2; same harness as
# scripts/mac-push-e2e.sh). Per colour scheme: native backend on a scratch SQLite DB, fresh seed, then "Gespräch öffnen" is
# pressed for the card conversation and the project chat; scripts/verify-mac-foryou.py checks what each press shows and reads.
# Usage: scripts/mac-foryou-e2e.sh <Todo-macOS.app/Contents/MacOS/Todo-macOS (Debug)>   env: TODO_BACKEND_BIN, E2E_PORT, TODO_WINDOW_OUT
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH=/usr/bin:/bin:/usr/sbin:/sbin:$PATH
BACKEND="${TODO_BACKEND_BIN:-/Users/linolaske/Documents/Code Projekte/PhpstormProjects/todo/.build/debug/App}"
APP="${1:-}"
[ -x "$APP" ] || { echo "usage: $0 <path to Todo-macOS.app/Contents/MacOS/Todo-macOS> (Debug build)"; exit 2; }
# Safety: a build without this mode would open a normal window on the desktop.
grep -aq "TODO_DEBUG_WINDOW_FORYOU" "$APP" "${APP%/*}"/*.dylib || { echo "FAIL: build has no TODO_DEBUG_WINDOW_FORYOU mode; not started"; exit 4; }
PORT="${E2E_PORT:-28942}"
ORIGIN="http://127.0.0.1:$PORT"
nc -z 127.0.0.1 "$PORT" 2>/dev/null && { echo "port $PORT is in use"; exit 2; }
WORK="$(mktemp -d /private/tmp/todo-mac-foryou.XXXXXX)"
OUT="${TODO_WINDOW_OUT:-$WORK/shots}"
BACKEND_PID=""
cleanup() { [ -n "$BACKEND_PID" ] && kill "$BACKEND_PID" 2>/dev/null || true; [ "${KEEP:-0}" = 1 ] || rm -rf "$WORK"; }
trap cleanup EXIT INT TERM

export DATABASE_DRIVER=sqlite OAUTH_ISSUER="$ORIGIN" BOOTSTRAP_TOKEN=dev-bootstrap-only
SETTINGS_ENCRYPTION_KEY="$(head -c 32 /dev/urandom | base64)"; export SETTINGS_ENCRYPTION_KEY
status=0
for scheme in light dark; do
  export DB_NAME="$WORK/$scheme.sqlite"
  "$BACKEND" migrate --yes >"$WORK/migrate.log" 2>&1
  "$BACKEND" serve --env production --hostname 127.0.0.1 --port "$PORT" >"$WORK/backend.log" 2>&1 &
  BACKEND_PID=$!
  for _ in $(seq 1 60); do curl -fsS -o /dev/null "$ORIGIN/health/live" 2>/dev/null && break; sleep 1; done
  curl -fsS -o /dev/null "$ORIGIN/health/live" || { echo "backend did not start"; tail -20 "$WORK/backend.log"; exit 1; }
  (cd TodoCore && TODO_LIVE_BASE_URL="$ORIGIN" TODO_LIVE_SEED_OUT="$WORK/seed.json" TODO_LIVE_SEED_FORYOU=1 \
    swift test --filter 'LiveEtappe2Tests/testSeedDemoData' >"$WORK/seed.log" 2>&1) || { echo "seed failed"; tail -20 "$WORK/seed.log"; exit 1; }
  TOKEN="$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["token"])' "$WORK/seed.json")"
  mkdir -p "$OUT/$scheme"
  env TODO_DEBUG_SERVER="$ORIGIN" TODO_DEBUG_TOKEN="$TOKEN" TODO_DEBUG_WINDOW_SHOTS="$OUT/$scheme" TODO_DEBUG_WINDOW_FORYOU=1 \
    TODO_DEBUG_WINDOW_SCHEME="$scheme" TODO_DEBUG_WINDOW_ACTIVE=1 "$APP" -AppleLanguages "(de)" -AppleLocale de_DE >"$WORK/app.log" 2>&1 \
    || { echo "app exited with $?"; tail -20 "$WORK/app.log"; exit 1; }
  kill "$BACKEND_PID"; wait "$BACKEND_PID" 2>/dev/null || true; BACKEND_PID=""
  echo "== $scheme"
  python3 -I scripts/verify-mac-foryou.py "$OUT/$scheme" || status=1
done
echo "shots: $OUT"
exit $status
