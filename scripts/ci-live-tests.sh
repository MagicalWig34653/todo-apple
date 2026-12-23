#!/usr/bin/env bash
# Runs the tests that need a real backend (they skip themselves in a plain `swift test`): every test of the TodoCore
# Live* classes and PhoneE2ETests, each against its own fresh SQLite backend (most of them use up the bootstrap token), plus the runner's
# DateRuleTests. Used by .github/workflows/ci.yml; works locally too.
# Not run here: LiveBackendTests and LiveClaudeTests of the runner (they need a signed-in Claude CLI).
# Usage: TODO_BACKEND_BIN=<App binary> scripts/ci-live-tests.sh [Class/method ...]
set -uo pipefail
cd "$(dirname "$0")/.." || exit 2
. scripts/lib/test-server.sh
BACKEND="${TODO_BACKEND_BIN:?set TODO_BACKEND_BIN}"
port="${CI_LIVE_PORT:-28940}"
work="$(mktemp -d)"
ai_pid="" second_pid=""
cleanup() { stop_test_server; [ -n "$ai_pid" ] && kill "$ai_pid" 2>/dev/null; [ -n "$second_pid" ] && kill "$second_pid" 2>/dev/null; rm -rf "$work"; }
trap cleanup EXIT

# One entry per test method ("Class/method"): methods of one class change the same data, so each gets its own backend.
swift build --package-path TodoCore --build-tests >/dev/null
tests=("$@")
if [ ${#tests[@]} -eq 0 ]; then
  while IFS= read -r line; do tests+=("$line"); done < <(swift test list --package-path TodoCore --skip-build |
    sed -nE 's/^TodoCoreTests\.((Live[A-Za-z0-9]+|PhoneE2ETests)\/test[A-Za-z0-9_]+).*/\1/p' | sort)
fi
[ ${#tests[@]} -gt 0 ] || { echo "no live tests found"; exit 2; }
failed=() passed=0 skipped=0 total=0

# Count "Executed N tests, with S tests skipped" of the last suite line.
count() {
  local line n s
  line="$(grep -E "Executed [0-9]+ tests?" "$1" | tail -1)"
  n="$(sed -E 's/.*Executed ([0-9]+) tests?.*/\1/' <<<"$line")"
  s="$(grep -oE "with [0-9]+ tests? skipped" <<<"$line" | grep -oE "[0-9]+")"
  total=$((total + ${n:-0})); skipped=$((skipped + ${s:-0}))
}

export RP_ID=localhost RP_ORIGIN="http://localhost:$port" PASSWORD_LOGIN_ENABLED=true
for test in "${tests[@]}"; do
  class="${test%%/*}"
  echo "::group::$test"
  dir="$work/${test//\//-}"; mkdir -p "$dir"
  env_extra=()
  # Calls need a voice provider: a local stand-in, never the real one.
  if [ "$class" = PhoneE2ETests ] || [ "$class" = LiveEtappe2Tests ]; then
    python3 -I scripts/telefon-openai-standin.py $((port + 2)) "$dir/standin.log" >"$dir/standin.out" 2>&1 & ai_pid=$!
    # Second server without an OpenAI key, for the 409 case.
    env -u OPENAI_API_KEY DATABASE_DRIVER=sqlite DB_NAME="$dir/nokey.sqlite" OAUTH_ISSUER="http://127.0.0.1:$((port + 1))" \
      BOOTSTRAP_TOKEN=dev-bootstrap-only SETTINGS_ENCRYPTION_KEY="$(head -c 32 /dev/urandom | base64)" RP_ORIGIN=http://localhost:25173 \
      bash -c '"$0" migrate --yes && exec "$0" serve --hostname 127.0.0.1 --port "$1"' "$BACKEND" $((port + 1)) >"$dir/nokey.log" 2>&1 & second_pid=$!
    export OPENAI_API_KEY=sk-ci-standin TODO_OPENAI_BASE_URL="http://127.0.0.1:$((port + 2))" TODO_TTS_MONTHLY_LIMIT_CENTS=500 RP_ORIGIN=http://localhost:25173
    env_extra=(TODO_E2E_SERVER="http://127.0.0.1:$port" TODO_E2E_NOKEY_SERVER="http://127.0.0.1:$((port + 1))" TODO_E2E_STANDIN_LOG="$dir/standin.log")
  fi
  start_test_server "$port" "$dir/db.sqlite" "$dir"
  env TODO_LIVE_BASE_URL="http://127.0.0.1:$port" TODO_LIVE_RP_ORIGIN="$RP_ORIGIN" TODO_LIVE_SEED_OUT="$dir/seed.json" \
    TODO_LIVE_SEED_CC_OUT="$dir/cc.json" TODO_LIVE_SEED_GROUPS_OUT="$dir/groups.json" TODO_LIVE_SEED_ACCESS_OUT="$dir/access.json" \
    TODO_LIVE_SEED_BUNDLES="$dir/bundles" TODO_LIVE_ASSIGN_OUT="$dir/assign.json" ${env_extra[@]+"${env_extra[@]}"} \
    swift test --package-path TodoCore --skip-build --filter "TodoCoreTests\.$test\$" >"$dir/test.log" 2>&1
  code=$?
  stop_test_server
  if [ -n "$ai_pid" ]; then
    kill "$ai_pid" "$second_pid" 2>/dev/null; wait "$ai_pid" "$second_pid" 2>/dev/null; ai_pid="" second_pid=""
    unset OPENAI_API_KEY TODO_OPENAI_BASE_URL TODO_TTS_MONTHLY_LIMIT_CENTS; export RP_ORIGIN="http://localhost:$port"
  fi
  grep -E "error:|Executed [0-9]+ test|skipped \(" "$dir/test.log" | tail -15
  count "$dir/test.log"
  if [ $code -ne 0 ] || ! grep -qE "Executed [1-9][0-9]* tests?" "$dir/test.log"; then
    failed+=("$test"); echo "::endgroup::"; echo "::error title=Live test failed::$test (exit $code)"; tail -30 "$dir/test.log"; tail -10 "$dir/backend.log"
  else
    echo "::endgroup::"; echo "ok $test"
  fi
done

echo "::group::DateRuleTests (TodoRunner)"
mkdir -p "$work/runner"
start_test_server "$port" "$work/runner/db.sqlite" "$work/runner"
RUNNER_LIVE_BASE_URL="http://127.0.0.1:$port" RUNNER_LIVE_RP_ORIGIN="$RP_ORIGIN" swift test --package-path TodoRunner --skip-build --filter DateRuleTests >"$work/runner/test.log" 2>&1
code=$?
stop_test_server
tail -15 "$work/runner/test.log"; echo "::endgroup::"
count "$work/runner/test.log"
[ $code -eq 0 ] || { failed+=(DateRuleTests); echo "::error title=Live test failed::DateRuleTests"; }

summary="Live tests against a fresh backend: $total tests, $skipped skipped, failed: ${failed[*]:-none}"
echo "$summary"
[ -n "${GITHUB_STEP_SUMMARY:-}" ] && echo "- $summary" >>"$GITHUB_STEP_SUMMARY"
[ ${#failed[@]} -eq 0 ]
