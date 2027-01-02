#!/usr/bin/env bash
# One command for the iOS UI tests (merge checks): starts a local Todolino test backend (native build, scratch SQLite) on
# 127.0.0.1:28080, seeds demo data through the TodoCore live test (token via TODO_LIVE_SEED_OUT), runs the Todo-iOS-UITests
# on a throw-away simulator (headless, no Simulator window) and always cleans up (trap): backend, simulator, scratch.
# Usage: scripts/ui-tests.sh [extra xcodebuild args, e.g. -only-testing:Todo-iOS-UITests/TodoUITests]
# The simulator build is signed ad hoc: without entitlements the share extension has neither app group nor keychain.
# Exit code: that of xcodebuild (0 = all green); 2 = setup problem (port taken, backend binary missing).
# Env (all optional):
#   TODO_BACKEND_BIN   backend binary; default <mainRepo>/.build/debug/App, mainRepo from .workspace.local.json
#   TODO_UITEST_CONFIRMATIONS=1  also seed three pending confirmation requests (push tap on action_request)
#   TODO_UITEST_LOAD=1  after the seed, fill the account with a lot of data (scripts/seed-load.py: 30 projects, 600 cards)
#   TODO_UITEST_PORT   default 28080 (the app's default server); a taken port is refused, never killed
#   TODO_UITEST_SEEDS  space-separated TODO_LIVE_SEED_* switches, default "FEED STATE BOARD W3" (all set to 1)
#   TODO_UITEST_RUNTIME simulator runtime id, default com.apple.CoreSimulator.SimRuntime.iOS-27-3
#   TODO_UITEST_BUNDLES=1  seed bundled deletion requests instead of the demo data (DeletionBundleUITests) and make the database
#                      refuse one comment request; TODO_TOUR_LOOK=dunkel
#                      and TODO_TOUR_OUT=<dir> are passed to the test for its pictures
#   TODO_UITEST_TYPE   simulator device type of the throw-away simulator, default "iPhone 18 Pro"
#   TODO_UITEST_DEVICE  existing simulator UDID to use instead of a throw-away one (it is left alone afterwards)
#   TODO_UITEST_ALL=1  also run the local helpers, which are skipped by default because each needs its own seed. Run one with
#                      TODO_UITEST_ALL=1 TODO_UITEST_SEED_FILTER=<seed> scripts/ui-tests.sh -only-testing:Todo-iOS-UITests/<class>
#                        AuditTimesServerE2E, ReviewVariantsServerE2E  LiveReviewVariantsTests/testSeedVariantReviews
#                        ZeitanzeigeServerE2E                          LiveZeitanzeigeTests/testSeedZeitanzeige
#                      ChatTabUITests, SidebarAttentionUITests and RoleAskUITests are skipped too unless TODO_UITEST_SEEDS names CHAT, SIDEBAR or ROLEASK
#   TODO_UITEST_SEED_CMD  shell command run after the seed, before xcodebuild (env TODO_UITEST_SERVER/TOKEN)
#   TODO_UITEST_RETRIES failed tests are repeated up to this many times (default 1, 0 = none; accessibility audits and lazy stacks
#                      flake once in a while); a test that passed on a retry is still reported as such by xcodebuild
#   TODO_UITEST_HELPER_PORT  loopback port of scripts/sim-text-size-helper.py (default 28090), started for the run so UI tests can
#                      change the system text size while the app runs; a taken port is refused, never killed
#   TODO_UITEST_PROXY_PORT  loopback port of scripts/selection-proxy.py (default 28095) in front of the backend, so UI tests can
#                      delay or fail single requests (pipeline sending states); a taken port is refused, never killed
#   TODO_UITEST_RUNNER_BIN  todo-runner binary; starts scripts/assistant-runner-control.py (port TODO_UITEST_RUNNER_PORT,
#                      default 28097) for AssistantUITests, with the stand-in scripts/assistant-fake-claude.py as claude
#                      (TODO_UITEST_CLAUDE replaces it; TODO_UITEST_REAL_CLAUDE=1 tells the test the real CLI answers)
#   TODO_UITEST_PHONE=1  the backend talks to scripts/telefon-openai-standin.py instead of OpenAI (port TODO_UITEST_AI_PORT, default
#                      28098), for IncomingCallUITests' answered-call conversation
#   TODO_UITEST_POST_CMD  shell command run after xcodebuild against the same backend (env TODO_UITEST_SERVER/TOKEN); its exit code is reported, not returned
#   TODO_UITEST_TMP    scratch directory (default mktemp); TODO_UITEST_KEEP=1 keeps it
#   TODO_UITEST_SEED_PREBUILT=1  the TodoCore tests (the seed tool) are built already: do not build them again (CI cache)
set -euo pipefail
cd "$(dirname "$0")/.."
port="${TODO_UITEST_PORT:-28080}"
base="http://127.0.0.1:$port"
runtime="${TODO_UITEST_RUNTIME:-com.apple.CoreSimulator.SimRuntime.iOS-27-3}"
scratch="${TODO_UITEST_TMP:-$(mktemp -d)}"
backend_pid="" sim_created="" helper_pid="" proxy_pid="" control_pid="" ai_pid=""

die() { echo "ui-tests: $*" >&2; exit 2; }
cleanup() {
  local code=$?
  [[ -n "$ai_pid" ]] && kill "$ai_pid" 2>/dev/null && wait "$ai_pid" 2>/dev/null || true
  [[ -n "$control_pid" ]] && kill "$control_pid" 2>/dev/null && wait "$control_pid" 2>/dev/null || true
  [[ -n "$helper_pid" ]] && kill "$helper_pid" 2>/dev/null && wait "$helper_pid" 2>/dev/null || true
  [[ -n "$proxy_pid" ]] && kill "$proxy_pid" 2>/dev/null && wait "$proxy_pid" 2>/dev/null || true
  [[ -n "$backend_pid" ]] && kill "$backend_pid" 2>/dev/null && wait "$backend_pid" 2>/dev/null || true
  if [[ -n "$sim_created" ]]; then xcrun simctl shutdown "$sim_created" >/dev/null 2>&1 || true; xcrun simctl delete "$sim_created" >/dev/null 2>&1 || true; fi
  [[ "${TODO_UITEST_KEEP:-0}" == "1" ]] && echo "ui-tests: scratch kept at $scratch" || rm -rf "$scratch"
  exit $code
}
trap cleanup EXIT INT TERM

nc -z 127.0.0.1 "$port" 2>/dev/null && die "port $port is already in use (another backend running?); stop it or set TODO_UITEST_PORT"

# Backend binary: env, else the main repository named in .workspace.local.json (repo root or the main worktree's root).
bin="${TODO_BACKEND_BIN:-}"
if [[ -z "$bin" ]]; then
  for dir in "$PWD" "$(cd "$(git rev-parse --git-common-dir)/.." && pwd)"; do
    [[ -f "$dir/.workspace.local.json" ]] || continue
    main="$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["mainRepo"])' "$dir/.workspace.local.json")"
    bin="$main/.build/debug/App"; break
  done
fi
[[ -x "$bin" ]] || die "backend binary not found (${bin:-no .workspace.local.json}); build it in the main repo (swift build) or set TODO_BACKEND_BIN"

mkdir -p "$scratch"
export DATABASE_DRIVER=sqlite DB_NAME="$scratch/ui.sqlite" RP_ID=localhost RP_ORIGIN="http://localhost:$port" OAUTH_ISSUER="$base" BOOTSTRAP_TOKEN=dev-bootstrap-only
if [[ "${TODO_UITEST_PHONE:-0}" == "1" ]]; then
  ai_port="${TODO_UITEST_AI_PORT:-28098}"
  nc -z 127.0.0.1 "$ai_port" 2>/dev/null && die "port $ai_port is already in use; stop it or set TODO_UITEST_AI_PORT"
  python3 -I scripts/telefon-openai-standin.py "$ai_port" "$scratch/standin.log" >"$scratch/standin.out" 2>&1 & ai_pid=$!
  export OPENAI_API_KEY="sk-uitest-standin" TODO_OPENAI_BASE_URL="http://127.0.0.1:$ai_port" TODO_TTS_MONTHLY_LIMIT_CENTS=500
  export TEST_RUNNER_TODO_UITEST_PHONE=1
fi
"$bin" migrate --yes >"$scratch/migrate.log" 2>&1 || { cat "$scratch/migrate.log" >&2; die "migrate failed"; }
"$bin" serve --hostname 127.0.0.1 --port "$port" >"$scratch/backend.log" 2>&1 & backend_pid=$!
for _ in $(seq 1 60); do curl -fs "$base/health/ready" >/dev/null 2>&1 && break; kill -0 "$backend_pid" 2>/dev/null || { cat "$scratch/backend.log" >&2; die "backend exited"; }; sleep 1; done
curl -fs "$base/health/ready" >/dev/null 2>&1 || die "backend not ready after 60 s (log: $scratch/backend.log)"
echo "ui-tests: backend up on $base ($bin)"

# Seed: virtual-passkey registration of "Alice" + demo data; the session token lands in seed.json.
seeds=(); for s in ${TODO_UITEST_SEEDS:-FEED STATE BOARD W3}; do seeds+=("TODO_LIVE_SEED_$s=1"); done
# Tests with their own account (e.g. testSeedZeitanzeige, testSeedVariantReviews): TODO_UITEST_SEED_FILTER replaces the demo seed.
seed_filter="${TODO_UITEST_SEED_FILTER:-LiveEtappe2Tests/testSeedDemoData}"
[[ "${TODO_UITEST_CONFIRMATIONS:-0}" == "1" ]] && seed_filter="$seed_filter|testSeedConfirmationRequests"
if [[ "${TODO_UITEST_BUNDLES:-0}" == "1" ]]; then
  seed_filter='LiveBundleSeed/testSeedDeletionBundles'; seeds=("TODO_LIVE_SEED_BUNDLES=$scratch/token")
  export TEST_RUNNER_TODO_UITEST_DECIDE=1 TEST_RUNNER_TODO_TOUR_LOOK="${TODO_TOUR_LOOK:-hell}" TEST_RUNNER_TODO_TOUR_OUT="${TODO_TOUR_OUT:-}"
fi
env TODO_LIVE_BASE_URL="$base" TODO_LIVE_RP_ORIGIN="$RP_ORIGIN" TODO_LIVE_SEED_OUT="$scratch/seed.json" "${seeds[@]}" \
  TODO_LIVE_SEED_GROUPS_OUT="$scratch/seed.json" TODO_LIVE_SEED_ACCESS_OUT="$scratch/seed.json" \
  swift test --package-path TodoCore ${TODO_UITEST_SEED_PREBUILT:+--skip-build} --filter "$seed_filter" >"$scratch/seed.log" 2>&1 \
  || { tail -30 "$scratch/seed.log" >&2; die "seeding failed"; }
echo "ui-tests: seeded after ${SECONDS}s"
if [[ "${TODO_UITEST_BUNDLES:-0}" == "1" ]]; then token="$(cat "$scratch/token")"
  # The database refuses to update one comment request: bulk deciding reports it as server_error (server card DCF70AB8).
  sqlite3 "$DB_NAME" "CREATE TRIGGER broken BEFORE UPDATE ON action_requests WHEN OLD.rowid = (SELECT MIN(rowid) FROM action_requests WHERE tool = 'delete_comment') BEGIN SELECT RAISE(ABORT, 'broken row'); END"
else token="$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["token"])' "$scratch/seed.json")"; fi

# Additional made-up data of one test (card 90421CDE).
[[ -z "${TODO_UITEST_SEED_CMD:-}" ]] || TODO_UITEST_SERVER="$base" TODO_UITEST_TOKEN="$token" bash -c "$TODO_UITEST_SEED_CMD" || die "extra seed failed"

if [[ "${TODO_UITEST_LOAD:-0}" == "1" ]]; then
  python3 -I scripts/seed-load.py "$base" "$token" >"$scratch/load.log" 2>&1 || { tail -20 "$scratch/load.log" >&2; die "load seed failed"; }
  export TEST_RUNNER_TODO_SEED_BIG="${TODO_SEED_BIG:-0}" TEST_RUNNER_TODO_UITEST_LOAD=1 TEST_RUNNER_TODO_TOUR_OUT="${TODO_TOUR_OUT:-}" TEST_RUNNER_TODO_TOUR_LOOK="${TODO_TOUR_LOOK:-hell}"
fi

# Timing limits of InstantUITests allow for a shared virtual Mac.
[[ -z "${CI:-}" ]] || export TEST_RUNNER_TODO_UITEST_SHARED_VM=1

sim="${TODO_UITEST_DEVICE:-}"
if [[ -z "$sim" ]]; then
  sim="$(xcrun simctl create "todo-uitest-$$" "${TODO_UITEST_TYPE:-iPhone 18 Pro}" "$runtime")"; sim_created="$sim"
fi

# A new device introduces the keyboard over the first text field and swallows what the test types. Needs a booted device
# (CI boots it up front); otherwise it is left as it is.
for key in DidShowContinuousPathIntroduction DidShowGestureKeyboardIntroduction; do
  xcrun simctl spawn "$sim" defaults write com.apple.keyboard.preferences "$key" -bool true >/dev/null 2>&1 || true
done

helper_port="${TODO_UITEST_HELPER_PORT:-28090}"
nc -z 127.0.0.1 "$helper_port" 2>/dev/null && die "port $helper_port is already in use; stop it or set TODO_UITEST_HELPER_PORT"
mkdir -p "$scratch/shots"
python3 -I scripts/sim-text-size-helper.py "$sim" "$helper_port" "$scratch/shots" & helper_pid=$!
proxy_port="${TODO_UITEST_PROXY_PORT:-28095}"
nc -z 127.0.0.1 "$proxy_port" 2>/dev/null && die "port $proxy_port is already in use; stop it or set TODO_UITEST_PROXY_PORT"
python3 -I scripts/selection-proxy.py "$proxy_port" "$port" >"$scratch/proxy.log" 2>&1 & proxy_pid=$!

control_url=""
if [[ -n "${TODO_UITEST_RUNNER_BIN:-}" ]]; then
  control_port="${TODO_UITEST_RUNNER_PORT:-28097}"
  nc -z 127.0.0.1 "$control_port" 2>/dev/null && die "port $control_port is already in use; stop it or set TODO_UITEST_RUNNER_PORT"
  python3 -I scripts/assistant-runner-control.py "$control_port" "$TODO_UITEST_RUNNER_BIN" \
    "${TODO_UITEST_CLAUDE:-$PWD/scripts/assistant-fake-claude.py}" "$scratch/runner-home" "$DB_NAME" & control_pid=$!
  control_url="http://127.0.0.1:$control_port"
fi

xcodegen generate >/dev/null
echo "ui-tests: running Todo-iOS-UITests on simulator $sim"
skip=(-skip-testing:Todo-iOS-UITests/AuditTimesServerE2E -skip-testing:Todo-iOS-UITests/ReviewVariantsServerE2E
  -skip-testing:Todo-iOS-UITests/ZeitanzeigeServerE2E)
# These need their own seed, fresh per test (see their headers); with that seed they run.
[[ " ${TODO_UITEST_SEEDS:-} " == *" CHAT "* ]] || skip+=(-skip-testing:Todo-iOS-UITests/ChatTabUITests)
[[ " ${TODO_UITEST_SEEDS:-} " == *" SIDEBAR "* ]] || skip+=(-skip-testing:Todo-iOS-UITests/SidebarAttentionUITests)
[[ " ${TODO_UITEST_SEEDS:-} " == *" ROLEASK "* ]] || skip+=(-skip-testing:Todo-iOS-UITests/RoleAskUITests)
[[ "${TODO_UITEST_ALL:-0}" == "1" ]] && skip=()
retry=(); (( ${TODO_UITEST_RETRIES:-1} > 0 )) && retry=(-retry-tests-on-failure -test-iterations $(( ${TODO_UITEST_RETRIES:-1} + 1 )))
set +e
TEST_RUNNER_TODO_UITEST_SERVER="$base" TEST_RUNNER_TODO_UITEST_TOKEN="$token" TEST_RUNNER_TODO_UITEST_HELPER="http://127.0.0.1:$helper_port" \
  TEST_RUNNER_TODO_UITEST_DELAY_PROXY="http://127.0.0.1:$proxy_port" \
  TEST_RUNNER_TODO_UITEST_RUNNER="$control_url" TEST_RUNNER_TODO_UITEST_REAL_CLAUDE="${TODO_UITEST_REAL_CLAUDE:-}" \
  xcodebuild test -project Todo.xcodeproj -scheme Todo-iOS -destination "id=$sim" -collect-test-diagnostics never -testLanguage de -testRegion DE \
  -resultBundlePath "$scratch/result.xcresult" ${retry[@]+"${retry[@]}"} \
  -test-timeouts-enabled YES -default-test-execution-time-allowance 900 -maximum-test-execution-time-allowance 2400CODE_SIGNING_ALLOWED=YES CODE_SIGN_IDENTITY=- ${skip[@]+"${skip[@]}"} "$@"
code=$?
set -e
# Optional follow-up against the same backend, account and day (e.g. the PWA pictures of scripts/pwa-shots.mjs).
if [[ -n "${TODO_UITEST_POST_CMD:-}" ]]; then
  TODO_UITEST_SERVER="$base" TODO_UITEST_TOKEN="$token" bash -c "$TODO_UITEST_POST_CMD" || echo "ui-tests: post command failed ($?)" >&2
fi
# Summary line (the number to quote in progress notes).
if [[ -d "$scratch/result.xcresult" ]]; then
  xcrun xcresulttool get test-results summary --path "$scratch/result.xcresult" --format json 2>/dev/null \
    | python3 -I -c 'import json,sys; d=json.load(sys.stdin); print("ui-tests: %s tests, %s passed, %s failed, %s skipped" % tuple(d.get(k,"?") for k in ("totalTestCount","passedTests","failedTests","skippedTests")))' || true
fi
# A red CI call keeps the screenshots, recordings and view trees of its failures next to the pictures.
if (( code != 0 )) && [[ -n "${CI:-}" && -n "${TODO_TOUR_OUT:-}" && -d "$scratch/result.xcresult" ]]; then
  xcrun xcresulttool export attachments --only-failures --path "$scratch/result.xcresult" --output-path "$TODO_TOUR_OUT/failures-$$" || true
  for log in backend standin runner-home/runner; do
    [[ -f "$scratch/$log.log" ]] && cp "$scratch/$log.log" "$TODO_TOUR_OUT/failures-$$/${log##*/}.log" || true
  done
fi
echo "ui-tests: exit $code"
exit $code
