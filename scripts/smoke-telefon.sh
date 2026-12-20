#!/bin/bash
# E2E smoke T2-U "Fragen klaeren per Gespraech": app code (TodoCore, real APIClient/PhoneCall/WebSocket) against a LOCAL
# Todolino server. Starts MariaDB (Docker/Colima), an OpenAI stand-in on loopback (no real key) and the server twice
# (with key, and without key for the 409 case), runs TodoCore PhoneE2ETests, cleans up. No deploy, no live system.
#
# Usage: scripts/smoke-telefon.sh
#   TODO_SERVER_DIR   server checkout (default ../k5-t2u-e2e-server next to this worktree); needs a built `.build/debug/App`
#                     (the script builds it via tools/sparsam when missing: `swift build --product App`)
#   TODO_SERVER_BIN   explicit path to the App binary (overrides TODO_SERVER_DIR/.build/debug/App)
#   TODO_E2E_SERVER_WITHOUT_CALL_ID=1  the binary predates the `callID` field (voice.yaml < 1.9.0): the answered call then
#                     runs as before, without the reason
#   TODO_SMOKE_PORT   first of 3 ports (default 28940: server 1, server 2, stand-in)
set -eu
cd "$(dirname "$0")/.."
root="$PWD"
sparsam="${TODO_SPARSAM:-$HOME/Development/orchestrator/tools/sparsam}"
[ -x "$sparsam" ] || sparsam=""
# One sparsam slot for the whole run (nested sparsam calls inherit it), so servers never idle while the test waits for a slot.
if [ -z "${TODO_SMOKE_INNER:-}" ] && [ -n "$sparsam" ]; then
  exec env TODO_SMOKE_INNER=1 "$sparsam" "$0" "$@"
fi
server_dir="${TODO_SERVER_DIR:-$root/../k5-t2u-e2e-server}"
bin="${TODO_SERVER_BIN:-$server_dir/.build/debug/App}"
p1="${TODO_SMOKE_PORT:-28940}"; p2=$((p1 + 1)); pai=$((p1 + 2)); pdb=$((p1 + 3))
scratch="$(mktemp -d "${TMPDIR:-/tmp}/smoke-telefon.XXXXXX")"
name="smoke-telefon-db-$$"
pids=""

cleanup() {
  for p in $pids; do kill "$p" 2>/dev/null || true; done   # only processes this script started
  docker rm -fv "$name" >/dev/null 2>&1 || true
  rm -rf "$scratch"
}
trap cleanup EXIT

if [ ! -x "$bin" ]; then
  echo "== build server ($server_dir)"
  (cd "$server_dir" && $sparsam swift build --product App)
fi

echo "== MariaDB (container $name, port $pdb)"
docker run -d --name "$name" -p "127.0.0.1:$pdb:3306" -e MARIADB_ROOT_PASSWORD=smoke-only \
  -e MARIADB_DATABASE=smoke_key mariadb:12.3 --character-set-server=utf8mb4 --collation-server=utf8mb4_unicode_ci >/dev/null
for _ in $(seq 1 60); do
  docker exec "$name" mariadb -uroot -psmoke-only -e "CREATE DATABASE IF NOT EXISTS smoke_nokey CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci" 2>/dev/null && break
  sleep 1
done

echo "== OpenAI stand-in (port $pai)"
python3 -I "$root/scripts/telefon-openai-standin.py" "$pai" "$scratch/standin.log" >"$scratch/standin.out" 2>&1 & pids="$pids $!"

start() { # db port [key]
  db="$1"; port="$2"; key="${3:-}"
  (
    export DATABASE_DRIVER=mariadb DB_HOST=127.0.0.1 DB_PORT="$pdb" DB_NAME="$db" DB_USER=root DB_PASSWORD=smoke-only \
      RP_ID=localhost RP_ORIGIN="http://localhost:25173" BOOTSTRAP_TOKEN=dev-bootstrap-only
    unset OPENAI_API_KEY TODO_OPENAI_BASE_URL
    if [ -n "$key" ]; then export OPENAI_API_KEY="sk-smoke-standin" TODO_OPENAI_BASE_URL="http://127.0.0.1:$pai" TODO_TTS_MONTHLY_LIMIT_CENTS=500; fi
    "$bin" migrate --yes >"$scratch/migrate-$port.log" 2>&1
    exec "$bin" serve --hostname 127.0.0.1 --port "$port" >"$scratch/server-$port.log" 2>&1
  ) & pids="$pids $!"
  for _ in $(seq 1 90); do curl -fs "http://127.0.0.1:$port/health/ready" >/dev/null 2>&1 && return 0; sleep 1; done
  echo "server on port $port did not become ready"; tail -20 "$scratch/server-$port.log" "$scratch/migrate-$port.log" 2>/dev/null; exit 1
}
echo "== server with key (port $p1), server without key (port $p2)"
start smoke_key "$p1" key
start smoke_nokey "$p2"

echo "== TodoCore PhoneE2ETests"
set +e
(cd "$root/TodoCore" && TODO_E2E_SERVER="http://127.0.0.1:$p1" TODO_E2E_NOKEY_SERVER="http://127.0.0.1:$p2" \
  TODO_E2E_STANDIN_LOG="$scratch/standin.log" \
  $sparsam swift test --filter PhoneE2ETests)
rc=$?
set -e
echo "== stand-in saw (event types only):"; sort "$scratch/standin.log" 2>/dev/null | uniq -c
[ $rc -eq 0 ] || { echo "== server log (tail)"; tail -30 "$scratch/server-$p1.log"; }
exit $rc
