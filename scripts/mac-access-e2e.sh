#!/bin/bash
# Card 752EA185: runs the real macOS app off-screen against a scratch backend and operates the new-project dialog
# (see DebugLaunch.renderAccess). Needs TODO_BACKEND_BIN. Run through tools/sparsam. Exit 0 only if every claim holds.
# usage: scripts/mac-access-e2e.sh <outdir>   (run from the repo root)   builds the Debug macOS app and runs the access render against a scratch backend
set -euo pipefail
out=$1; rm -rf "$out"; mkdir -p "$out"
port=28183; base="http://127.0.0.1:$port"
bin="${TODO_BACKEND_BIN:?set TODO_BACKEND_BIN to a current backend build}"
scratch=$(mktemp -d)
export DATABASE_DRIVER=sqlite DB_NAME="$scratch/e.sqlite" RP_ID=localhost RP_ORIGIN="http://localhost:$port" OAUTH_ISSUER="$base" BOOTSTRAP_TOKEN=dev-bootstrap-only
SETTINGS_ENCRYPTION_KEY="$(head -c 32 /dev/urandom | base64)"; export SETTINGS_ENCRYPTION_KEY
pid=""; trap 'kill $pid 2>/dev/null; rm -rf "$scratch"' EXIT
xcodegen generate >/dev/null
xcodebuild build -project Todo.xcodeproj -scheme Todo-macOS -destination 'platform=macOS' -configuration Debug -derivedDataPath "$scratch/dd" CODE_SIGNING_ALLOWED=NO >"$scratch/build.log" 2>&1 || { grep error: "$scratch/build.log" | head; exit 2; }
app=$(find "$scratch/dd" -path '*/Debug/Todo-macOS.app/Contents/MacOS/Todo-macOS' | head -1)
[ -x "$app" ] || { echo "app not found"; find "$scratch/dd" -maxdepth 5 -name '*.app'; exit 2; }
"$bin" migrate --yes >"$scratch/m.log" 2>&1
"$bin" serve --hostname 127.0.0.1 --port "$port" >"$scratch/b.log" 2>&1 & pid=$!
for _ in $(seq 1 60); do curl -fs "$base/health/ready" >/dev/null 2>&1 && break; sleep 1; done
TODO_LIVE_BASE_URL="$base" TODO_LIVE_RP_ORIGIN="http://localhost:$port" TODO_LIVE_SEED_ACCESS_OUT="$scratch/seed.json" \
  swift test --package-path TodoCore --filter LiveNewProjectAccessTests/testSeedAccessTour >"$scratch/seed.log" 2>&1 || { tail -20 "$scratch/seed.log"; exit 2; }
token=$(python3 -I -c 'import json,sys;print(json.load(open(sys.argv[1]))["token"])' "$scratch/seed.json")
grep -aq TODO_DEBUG_ACCESS_RENDER "$app" "${app%/*}"/*.dylib || { echo "build has no access render mode; not started"; exit 4; }
TODO_DEBUG_SERVER="$base" TODO_DEBUG_TOKEN="$token" TODO_DEBUG_ACCESS_RENDER="$out" "$app" & apid=$!
for _ in $(seq 1 240); do kill -0 $apid 2>/dev/null || break; sleep 1; done
if kill -0 $apid 2>/dev/null; then kill $apid; echo "app timed out"; exit 6; fi
wait $apid; echo "app exit $?"
