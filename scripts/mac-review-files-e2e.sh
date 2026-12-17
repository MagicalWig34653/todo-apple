#!/bin/bash
# Mac pictures for card BE8064D1: the REAL macOS app window on the review-files seed (task "Angebot Küche"). Copy of mac-window-e2e.sh.
# Run: TODO_DEBUG_WINDOW_ONLY=reviewfiles VERIFY_SCREENS=reviewfiles scripts/mac-review-files-e2e.sh <Todo.app/Contents/MacOS/Todo>
# (original header:) Isolated E2E of the REAL macOS app window (card A6B0D5E3, Glow-up W4). Nothing appears on the desktop and nothing is activated:
#  - native backend (Hauptrepo `.build/debug/App`) on a scratch SQLite DB, 127.0.0.1, own port; DATABASE_DRIVER=sqlite is ALWAYS set
#    (without it the backend would try the configured MySQL),
#  - seed via `LiveEtappe2Tests/testSeedDemoData` (TodoCore), real HTTP,
#  - the Debug Todo.app executable is started directly (no LaunchServices, no `open`) with `TODO_DEBUG_WINDOW_SHOTS=<dir>`:
#    activation policy .prohibited, a real NSWindow with NSHostingController, sidebar rows selected through the real AppKit
#    outline view, window never ordered front; PNGs of light/dark per screen plus report.json,
#  - `scripts/verify-mac-window.py` checks the claims.
# Usage: scripts/mac-window-e2e.sh [app-executable]   env: TODO_MAIN_REPO, E2E_PORT, TODO_WINDOW_OUT, KEEP=1
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH=/usr/bin:/bin:/usr/sbin:/sbin:$PATH
MAIN="${TODO_MAIN_REPO:-/Users/linolaske/Documents/Code Projekte/PhpstormProjects/todo}"
BACKEND="$MAIN/.build/debug/App"
APP="${1:-${TODO_MAC_APP:-}}"
[ -x "$APP" ] || { echo "usage: $0 <path to Todo.app/Contents/MacOS/Todo> (Debug build)"; exit 2; }
# Safety: a build without the window-shots mode would open a normal window on the desktop. Refuse to start it then.
grep -aq "TODO_DEBUG_WINDOW_SHOTS" "$APP" "${APP%/*}"/*.dylib || { echo "FAIL: this app build has no TODO_DEBUG_WINDOW_SHOTS mode; not started (would show a window)"; exit 4; }
PORT="${E2E_PORT:-28931}"
ORIGIN="http://127.0.0.1:$PORT"
WORK="$(mktemp -d /private/tmp/todo-mac-window.XXXXXX)"
OUT="${TODO_WINDOW_OUT:-$WORK/shots}"
mkdir -p "$OUT"
BACKEND_PID="" RUNNER_PID=""
cleanup() { [ -n "$RUNNER_PID" ] && kill "$RUNNER_PID" 2>/dev/null || true; [ -n "$BACKEND_PID" ] && kill "$BACKEND_PID" 2>/dev/null || true; [ "${KEEP:-0}" = 1 ] || rm -rf "$WORK"; }
trap cleanup EXIT INT TERM

export DATABASE_DRIVER=sqlite DB_NAME="$WORK/e2e.sqlite" OAUTH_ISSUER="$ORIGIN" RP_ID=localhost RP_ORIGIN="http://localhost:$PORT" BOOTSTRAP_TOKEN=dev-bootstrap-only
SETTINGS_ENCRYPTION_KEY="$(head -c 32 /dev/urandom | base64)"; export SETTINGS_ENCRYPTION_KEY
"$BACKEND" migrate --yes >"$WORK/migrate.log" 2>&1
"$BACKEND" serve --env production --hostname 127.0.0.1 --port "$PORT" >"$WORK/backend.log" 2>&1 &
BACKEND_PID=$!
for _ in $(seq 1 60); do curl -fsS -o /dev/null "$ORIGIN/health/live" 2>/dev/null && break; sleep 1; done
curl -fsS -o /dev/null "$ORIGIN/health/live" || { echo "backend did not start"; tail -20 "$WORK/backend.log"; exit 1; }

SEED_TEST='LiveReviewFilesTests/testSeedReviewFiles'
(cd TodoCore && TODO_LIVE_BASE_URL="$ORIGIN" TODO_LIVE_RP_ORIGIN="http://localhost:$PORT" TODO_LIVE_SEED_OUT="$WORK/seed.json" \
  swift test --filter "$SEED_TEST" >"$WORK/seed.log" 2>&1) || { echo "seed failed"; tail -20 "$WORK/seed.log"; exit 1; }
TOKEN="$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["token"])' "$WORK/seed.json")"

# E2E_ASSISTANT_RUNNER=<todo-runner>: the account gets the assistant and the real runner answers (stand-in for the model:
# scripts/assistant-fake-claude.py). Use with TODO_DEBUG_WINDOW_ONLY=assistant, VERIFY_SCREENS=assistant and E2E_SEED_CHAT=1.
if [ -n "${E2E_ASSISTANT_RUNNER:-}" ]; then
  api() { curl -fsS -X "$1" "$ORIGIN$2" -H "Authorization: Bearer $TOKEN" -H "Content-Type: application/json" ${3:+-d "$3"}; }
  me="$(api GET /v1/me | python3 -I -c 'import json,sys; d=json.load(sys.stdin); print(d.get("id") or d["user"]["id"])')"
  api PUT "/v1/admin/assistant-access/accounts/$me" >/dev/null
  code="$(api POST /v1/agents/devices '{"label":"Mac-Bildlauf"}' | python3 -I -c 'import json,sys; print(json.load(sys.stdin)["code"])')"
  export TODO_RUNNER_HOME="$WORK/runner" TODO_RUNNER_SECRETS=file TODO_RUNNER_CLAUDE="$PWD/scripts/assistant-fake-claude.py" TODO_RUNNER_INTERVAL=1 TODO_RUNNER_ASSISTANT_POLL=1
  "$E2E_ASSISTANT_RUNNER" pair "$ORIGIN" "$code" >"$WORK/runner.log" 2>&1
  "$E2E_ASSISTANT_RUNNER" run >>"$WORK/runner.log" 2>&1 & RUNNER_PID=$!
  for _ in $(seq 1 60); do api GET /v1/assistant/status | grep -q '"runner":"online"' && break; sleep 1; done
  # E2E_ASSISTANT_RUNNER_OFF=1: the runner was there and is gone again (picture "Runner nicht erreichbar", step assistant-aus).
  if [ "${E2E_ASSISTANT_RUNNER_OFF:-0}" = 1 ]; then
    kill "$RUNNER_PID"; RUNNER_PID=""
    for _ in $(seq 1 75); do api GET /v1/assistant/status | grep -q '"runner":"offline"' && break; sleep 2; done
  fi
fi

# One scheme per app run: switching appearance inside a run leaves the sidebar cells/selection as drawn before (never-key window).
for scheme in dark light; do
  mkdir -p "$OUT/.$scheme"
  env TODO_DEBUG_SERVER="$ORIGIN" TODO_DEBUG_TOKEN="$TOKEN" TODO_DEBUG_WINDOW_SHOTS="$OUT/.$scheme" TODO_DEBUG_WINDOW_SCHEME="$scheme" "$APP" >"$WORK/app-$scheme.log" 2>&1 \
    || { echo "app ($scheme) exited with $?"; tail -20 "$WORK/app-$scheme.log"; exit 1; }
done
python3 -I - "$OUT" <<'PY'
import json, os, shutil, sys
out = sys.argv[1]
merged = None
for scheme in ("light", "dark"):
    d = os.path.join(out, "." + scheme)
    r = json.load(open(os.path.join(d, "report.json")))
    if merged is None: merged = r
    else: merged["shots"] += r["shots"]; merged["control"].update(r.get("control", {}))
    for f in os.listdir(d):
        if f != "report.json": shutil.move(os.path.join(d, f), os.path.join(out, f))
    shutil.rmtree(d)
json.dump(merged, open(os.path.join(out, "report.json"), "w"), indent=1, sort_keys=True)
PY
python3 -I scripts/verify-mac-window.py "$OUT"
echo "shots: $OUT"
