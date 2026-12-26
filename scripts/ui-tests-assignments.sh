#!/usr/bin/env bash
# End-to-end responsibility (card E9300901, App/UITests/AssignmentUITests.swift): one native backend with scratch SQLite
# and two accounts behind scripts/selection-proxy.py, a throw-away simulator per look. Ends only what it started.
# Run it under the machine-wide simulator lock:
#   python3 -I ~/Development/orchestrator/tools/sim-sperre.py -- scripts/ui-tests-assignments.sh [extra xcodebuild args]
# Env (optional):
#   TODO_BACKEND_BIN    backend binary; default <mainRepo>/.build/debug/App from .workspace.local.json of the main checkout
#   TODO_ASSIGN_OUT     directory for pictures (<out>/bilder) and logs (<out>/tests); default a kept scratch directory
#   TODO_ASSIGN_LOOKS   default "hell dunkel"
#   TODO_ASSIGN_ONLY    test selectors below Todo-iOS-UITests (space separated), default AssignmentUITests (parts need a fitting seed state)
#   TODO_ASSIGN_PORT    backend, default 28971; the proxy takes the next port; a taken port is refused
#   TODO_ASSIGN_DD      derived data directory (kept between runs)
set -euo pipefail
cd "$(dirname "$0")/.."
port="${TODO_ASSIGN_PORT:-28971}"
proxy_port=$((port + 1))
base="http://127.0.0.1:$port"
scratch="$(mktemp -d)"
out="${TODO_ASSIGN_OUT:-$scratch/out}"
backend_pid="" proxy_pid="" sim=""

die() { echo "ui-tests-assignments: $*" >&2; exit 2; }
stop() { [[ -n "$1" ]] && kill "$1" 2>/dev/null && wait "$1" 2>/dev/null || true; }
stop_all() { stop "$proxy_pid"; stop "$backend_pid"; proxy_pid="" backend_pid=""; }
drop_sim() { if [[ -n "$sim" ]]; then xcrun simctl shutdown "$sim" >/dev/null 2>&1 || true; xcrun simctl delete "$sim" >/dev/null 2>&1 || true; sim=""; fi; }
cleanup() {
  local code=$?
  stop_all; drop_sim
  [[ -n "${TODO_ASSIGN_OUT:-}" ]] && rm -rf "$scratch" || echo "ui-tests-assignments: output in $out"
  exit $code
}
trap cleanup EXIT INT TERM

bin="${TODO_BACKEND_BIN:-}"
if [[ -z "$bin" ]]; then
  dir="$(cd "$(git rev-parse --git-common-dir)/.." && pwd)"
  [[ -f "$dir/.workspace.local.json" ]] && bin="$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["mainRepo"])' "$dir/.workspace.local.json")/.build/debug/App"
fi
[[ -x "$bin" ]] || die "backend binary not found (${bin:-no .workspace.local.json}); set TODO_BACKEND_BIN"
mkdir -p "$out/bilder" "$out/tests"

xcodegen generate >/dev/null
status=0
only=(); for t in ${TODO_ASSIGN_ONLY:-AssignmentUITests}; do only+=("-only-testing:Todo-iOS-UITests/$t"); done
for look in ${TODO_ASSIGN_LOOKS:-hell dunkel}; do
  stop_all; drop_sim
  for p in "$port" "$proxy_port"; do nc -z 127.0.0.1 "$p" 2>/dev/null && die "port $p is already in use"; done
  envs=(DATABASE_DRIVER=sqlite DB_NAME="$scratch/$look.sqlite" RP_ID=localhost RP_ORIGIN="http://localhost:$port" OAUTH_ISSUER="$base" BOOTSTRAP_TOKEN=dev-bootstrap-only PASSWORD_LOGIN_ENABLED=true)
  env "${envs[@]}" "$bin" migrate --yes >"$out/tests/migrate-$look.log" 2>&1 || die "migrate failed"
  env "${envs[@]}" "$bin" serve --hostname 127.0.0.1 --port "$port" >"$out/tests/backend-$look.log" 2>&1 & backend_pid=$!
  ready=""
  for _ in $(seq 1 60); do curl -fs "$base/health/ready" >/dev/null 2>&1 && { ready=1; break; }; kill -0 "$backend_pid" 2>/dev/null || die "backend exited"; sleep 1; done
  [[ -n "$ready" ]] || die "backend not ready"
  env TODO_LIVE_BASE_URL="$base" TODO_LIVE_RP_ORIGIN="http://localhost:$port" TODO_LIVE_ASSIGN_OUT="$scratch/seed-$look.json" \
    swift test --package-path TodoCore --filter LiveAssignmentSeed >"$out/tests/seed-$look.log" 2>&1 || die "seeding failed (see $out/tests/seed-$look.log)"
  [[ -s "$scratch/seed-$look.json" ]] || die "seed wrote nothing"
  python3 -I scripts/selection-proxy.py "$proxy_port" "$port" >"$out/tests/proxy-$look.log" 2>&1 & proxy_pid=$!
  sleep 1
  kill -0 "$proxy_pid" 2>/dev/null || die "proxy exited"
  sim="$(xcrun simctl create "todo-assign-$$-$look" "iPhone 18 Pro" "${TODO_UITEST_RUNTIME:-com.apple.CoreSimulator.SimRuntime.iOS-27-3}")"
  xcrun simctl boot "$sim" >/dev/null 2>&1 || true
  xcrun simctl ui "$sim" appearance "$([[ $look == dunkel ]] && echo dark || echo light)"
  set +e
  TEST_RUNNER_TODO_ASSIGN_PROXY="http://127.0.0.1:$proxy_port" TEST_RUNNER_TODO_ASSIGN_BACKEND="$base" \
    TEST_RUNNER_TODO_ASSIGN_JSON="$(cat "$scratch/seed-$look.json")" TEST_RUNNER_TODO_TOUR_OUT="$(cd "$out/bilder" && pwd)" \
    TEST_RUNNER_TODO_PROOF_LOOK="$look" \
    xcodebuild test -project Todo.xcodeproj -scheme Todo-iOS -destination "id=$sim" -derivedDataPath "${TODO_ASSIGN_DD:-$scratch/dd}" \
    -collect-test-diagnostics never -testLanguage de -testRegion DE "${only[@]}" "$@" \
    >"$out/tests/ui-assign-$look.log" 2>&1
  code=$?
  set -e
  (( code == 0 )) || status=$code
  echo "ui-tests-assignments: $look xcodebuild exit $code"
  grep -E "Test Case .*(passed|failed|skipped)|Executed [0-9]+ test|TEST (SUCCEEDED|FAILED)|error: " "$out/tests/ui-assign-$look.log" | tail -30 || true
done
exit $status
