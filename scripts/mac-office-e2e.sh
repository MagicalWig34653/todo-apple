#!/bin/bash
# E2E of the agent office (card 7BBD6482) in the real macOS app: a throwaway backend (scripts/lib/test-server.sh) gets the
# Brain's seat report by `PUT /v1/seats`, the Debug app (test host, activation policy .prohibited, windows off screen) reads it
# back, renders the office light and dark, clicks a figure and opens its card (App/Tests/AgentOfficeMacTests.swift).
# Usage: scripts/mac-office-e2e.sh <report.json>   (e.g. `tools/seats.py --trocken` of the orchestrator)
# Built under its own bundle ID, so the run never touches the settings of the installed app. DerivedData must be on the
# internal disk: the ad-hoc signed test app hangs at start from an external one.
# Tests run in German: the app has German texts only, on an English Mac it would show the string keys.
# env: TODO_MAIN_REPO, TODO_BACKEND_BIN, E2E_PORT, TODO_OFFICE_SHOTS (folder for the pictures), DERIVED (build folder), KEEP=1
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/lib/test-server.sh
REPORT="${1:?usage: $0 <report.json>}"
MAIN="${TODO_MAIN_REPO:-/Users/linolaske/Development/PhpstormProjects/todo}"
BACKEND="${TODO_BACKEND_BIN:-$MAIN/.build/debug/App}"
BUNDLE_ID=de.linolaske.todo.officeshots
PORT="${E2E_PORT:-28947}"
ORIGIN="http://127.0.0.1:$PORT"
WORK="$(mktemp -d /private/tmp/todo-mac-office.XXXXXX)"
SHOTS="${TODO_OFFICE_SHOTS:-$WORK/shots}"
mkdir -p "$SHOTS"
cleanup() {
  stop_test_server
  # The built app declares todolino://; unregister it so links keep going to the installed app.
  /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -u "${DERIVED:-$WORK/derived}/Build/Products/Debug/Todo-macOS.app" 2>/dev/null || true
  [ "${KEEP:-0}" = 1 ] || rm -rf "$WORK"
}
trap cleanup EXIT INT TERM

start_test_server "$PORT" "$WORK/e2e.sqlite" "$WORK"
(cd TodoCore && TODO_LIVE_BASE_URL="$ORIGIN" TODO_LIVE_SEED_OUT="$WORK/seed.json" swift test --filter 'LiveEtappe2Tests/testSeedDemoData' >"$WORK/seed.log" 2>&1) \
  || { echo "seed failed"; tail -20 "$WORK/seed.log"; exit 1; }
TOKEN="$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["token"])' "$WORK/seed.json")"
curl -fsS -o /dev/null -X PUT "$ORIGIN/v1/seats" -H "Authorization: Bearer $TOKEN" -H "Content-Type: application/json" --data-binary "@$REPORT"
# Figures the office must show: every seat but a person's unused instant seat.
STATUS=0
SEATS="$(python3 -I -c 'import json,sys; print(sum(1 for s in json.load(open(sys.argv[1]))["seats"] if s["kind"] != "instant" or s["state"] == "running"))' "$REPORT")"

TEST_RUNNER_TODO_OFFICE_SERVER="$ORIGIN" TEST_RUNNER_TODO_OFFICE_TOKEN="$TOKEN" TEST_RUNNER_TODO_OFFICE_SEATS="$SEATS" \
  xcodebuild test -project Todo.xcodeproj -scheme Todo-macOS -destination 'platform=macOS' -derivedDataPath "${DERIVED:-$WORK/derived}" \
  -resultBundlePath "$WORK/result.xcresult" -testLanguage de -testRegion DE -collect-test-diagnostics never CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM= CODE_SIGN_ENTITLEMENTS= TODO_BUNDLE_ID_PREFIX="$BUNDLE_ID" \
  -only-testing:Todo-macOS-Tests/AgentOfficeMacTests 2>&1 | grep -E "error:|Test Case|Executed|TEST (SUCCEEDED|FAILED)" || STATUS=1
# The pictures are attachments of the result bundle; give them back their names.
xcrun xcresulttool export attachments --path "$WORK/result.xcresult" --output-path "$WORK/attachments" >/dev/null
python3 -I - "$WORK/attachments" "$SHOTS" <<'PY'
import json, re, shutil, sys
source, target = sys.argv[1:]
for test in json.load(open(source + "/manifest.json")):
    for item in test["attachments"]:
        name = re.sub(r"_\d+_[0-9A-F-]{36}(?=\.png$)", "", item["suggestedHumanReadableName"])
        if name.endswith(".png"):
            shutil.copy(source + "/" + item["exportedFileName"], target + "/" + name)
PY
echo "pictures: $SHOTS"
exit "$STATUS"
