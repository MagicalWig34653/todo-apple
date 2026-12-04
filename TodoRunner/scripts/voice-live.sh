#!/bin/bash
# Live voice test against a native todolino backend with a scratch SQLite database (no Docker, no mocks).
# Two runs, each with a fresh database (card E0D21E27): 1. server without an OpenAI key (the local voice speaks),
# 2. server with a fake key and OpenAI replaced by a stub on loopback (the runner gets the voice through the server).
# Usage: TODO_BACKEND_BIN=/path/to/App [RUNNER_VOICE_MODEL_FOLDER=/path/to/whisperkit/model] scripts/voice-live.sh
set -u
bin="${TODO_BACKEND_BIN:?path of the backend binary (swift build product App)}"
scratch="$(mktemp -d /private/tmp/claude-501/voice-live.XXXXXX)"
port="${PORT:-28741}"
stubport="${STUB_PORT:-28742}"
pid="" stub=""
stop() { for p in $pid $stub; do kill "$p" 2>/dev/null; wait "$p" 2>/dev/null; done; pid="" stub=""; }
trap 'stop; rm -rf "$scratch"' EXIT
export DATABASE_DRIVER=sqlite RP_ID=localhost RP_ORIGIN="http://localhost:$port" BOOTSTRAP_TOKEN=live-bootstrap-only
unset OPENAI_API_KEY OPENAI_API_KEY_FILE TODO_OPENAI_BASE_URL  # a real key of the shell never reaches the test server
cat >"$scratch/openai-stub.py" <<'STUB'
import http.server, struct, math, sys
class H(http.server.BaseHTTPRequestHandler):
    def do_POST(self):
        self.rfile.read(int(self.headers.get("content-length", 0)))
        ok = self.path == "/v1/audio/speech" and self.headers.get("authorization") == "Bearer stub-key"
        pcm = b"".join(struct.pack("<h", int(3000 * math.sin(i * 2 * math.pi * 440 / 24000))) for i in range(12000)) if ok else b""
        self.send_response(200 if ok else 401); self.send_header("content-length", str(len(pcm))); self.end_headers(); self.wfile.write(pcm)
        print("STUB", self.path, 200 if ok else 401, len(pcm), "bytes", flush=True)
    def log_message(self, *a): pass
http.server.HTTPServer(("127.0.0.1", int(sys.argv[1])), H).serve_forever()
STUB
cd "$(dirname "$0")/.."
runner=(swift test)
if [ "${NET_LOOPBACK_ONLY:-0}" = 1 ]; then
  # Network proof: after a normal build, the whole test process (engines included) runs in a macOS sandbox that only allows
  # connections to loopback. A download or any other outbound connection would fail the run.
  swift build --build-tests >/dev/null 2>&1
  runner=(sandbox-exec -p '(version 1)(allow default)(deny network-outbound (remote ip))(allow network-outbound (remote ip "localhost:*"))' swift test --disable-sandbox --skip-build)
fi
code=0
run() {  # run <database name> <test filter> [extra environment for the runner tests]
  local name="$1" filter="$2"; shift 2
  export DB_NAME="$scratch/$name.sqlite"
  "$bin" migrate --yes >/dev/null 2>&1
  "$bin" serve --hostname 127.0.0.1 --port "$port" >"$scratch/$name.log" 2>&1 & pid=$!
  for _ in $(seq 1 60); do curl -sf "http://127.0.0.1:$port/health" >/dev/null 2>&1 && break; sleep 0.5; done
  env RUNNER_VOICE_LIVE=1 RUNNER_LIVE_BASE_URL="http://127.0.0.1:$port" RUNNER_LIVE_BOOTSTRAP_TOKEN=live-bootstrap-only \
    RUNNER_LIVE_RP_ORIGIN="http://localhost:$port" "$@" "${runner[@]}" --filter "$filter" || code=1
  if grep -qE "Live Testsatz|Wie steht es" "$scratch/$name.log"; then echo "FAIL: transcript in backend log"; code=1; fi
  kill "$pid"; wait "$pid" 2>/dev/null; pid=""
}
run local VoiceLiveTests
python3 -I "$scratch/openai-stub.py" "$stubport" >"$scratch/stub.log" 2>&1 & stub=$!
export OPENAI_API_KEY=stub-key TODO_OPENAI_BASE_URL="http://127.0.0.1:$stubport"
run openai runnerFetchesTheOpenAIVoiceThroughTheServer RUNNER_LIVE_OPENAI_STUB=1
cat "$scratch/stub.log"
exit $code
