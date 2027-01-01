# shellcheck shell=bash
# Start and stop of the throwaway test server of the scripts/mac-* runs. Source it, do not execute it.
# A new required server variable belongs here.
BACKEND_PID=""

# start_test_server <port> <sqlite file> <log dir>; needs $BACKEND, exits on failure.
start_test_server() {
  local origin="http://127.0.0.1:$1"
  # Otherwise the health check would be answered by a foreign server.
  nc -z 127.0.0.1 "$1" 2>/dev/null && { echo "port $1 is in use"; exit 2; }
  # sqlite is always set: without it the backend would try the configured MySQL.
  export DATABASE_DRIVER=sqlite DB_NAME="$2" OAUTH_ISSUER="$origin" BOOTSTRAP_TOKEN=dev-bootstrap-only
  SETTINGS_ENCRYPTION_KEY="$(head -c 32 /dev/urandom | base64)"; export SETTINGS_ENCRYPTION_KEY
  "$BACKEND" migrate --yes >"$3/migrate.log" 2>&1 || { echo "migration failed"; tail -20 "$3/migrate.log"; exit 1; }
  "$BACKEND" serve --env production --hostname 127.0.0.1 --port "$1" >"$3/backend.log" 2>&1 &
  BACKEND_PID=$!
  for _ in $(seq 1 60); do curl -fsS -o /dev/null "$origin/health/live" 2>/dev/null && break; sleep 1; done
  curl -fsS -o /dev/null "$origin/health/live" || { echo "backend did not start"; tail -20 "$3/backend.log"; exit 1; }
}

# Safe to call twice and from an EXIT trap.
stop_test_server() {
  [ -n "$BACKEND_PID" ] || return 0
  kill "$BACKEND_PID" 2>/dev/null || true
  wait "$BACKEND_PID" 2>/dev/null || true
  BACKEND_PID=""
}
