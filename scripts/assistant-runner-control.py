#!/usr/bin/env python3
"""Host helper for the assistant UI tests: a UI test cannot start processes, so it asks this loopback server to run the REAL
todo-runner (paired against the test backend) and to stop it again, and to add a second account to the scratch database.

  GET /start?server=<url>&code=<pairing code>   pair (first time) and run; code may be empty once paired
  GET /stop                                     stop the runner this helper started
  GET /account?name=<name>                      insert a non-admin account with a session, answer {"token": ..}

Usage: python3 -I assistant-runner-control.py <port> <todo-runner> <claude> <state dir> <sqlite file>
(started and stopped by scripts/ui-tests.sh when TODO_UITEST_RUNNER_BIN is set; only its own runner process is ever touched)."""
import hashlib, json, os, secrets, signal, sqlite3, subprocess, sys, time, uuid
from http.server import BaseHTTPRequestHandler, HTTPServer
from urllib.parse import parse_qs, urlparse

port, runner_bin, claude, home, database = int(sys.argv[1]), sys.argv[2], sys.argv[3], sys.argv[4], sys.argv[5]
os.makedirs(home, exist_ok=True)
env = dict({k: v for k, v in os.environ.items() if not k.startswith("CLAUDE") or k == "CLAUDE_CONFIG_DIR"},
           TODO_RUNNER_HOME=home, TODO_RUNNER_SECRETS="file", TODO_RUNNER_CLAUDE=claude,
           TODO_RUNNER_INTERVAL="1", TODO_RUNNER_ASSISTANT_POLL="1")
runner = None
paired = False


def stop():
    global runner
    if runner and runner.poll() is None:
        runner.terminate()
        try:
            runner.wait(10)
        except subprocess.TimeoutExpired:
            runner.kill()
    runner = None


def start(server, code):
    global runner, paired
    if not paired:
        result = subprocess.run([runner_bin, "pair", server, code], env=env, capture_output=True, text=True, timeout=60)
        if result.returncode != 0:
            raise RuntimeError(result.stdout + result.stderr)
        paired = True
    stop()
    runner = subprocess.Popen([runner_bin, "run"], env=env, stdout=open(os.path.join(home, "runner.log"), "a"), stderr=subprocess.STDOUT)


def account(name):
    token, now = secrets.token_hex(24), int(time.time())
    user = str(uuid.uuid4()).upper()
    with sqlite3.connect(database, timeout=20) as db:
        db.execute("INSERT INTO users (id, display_name, is_admin, created_at) VALUES (?,?,0,?)", (user, name, now))
        db.execute("INSERT INTO sessions (id, user_id, token_hash, expires_at, created_at) VALUES (?,?,?,?,?)",
                   (str(uuid.uuid4()).upper(), user, hashlib.sha256(token.encode()).hexdigest(), now + 86400, now))
    return {"token": token}


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        url = urlparse(self.path)
        query = {k: v[0] for k, v in parse_qs(url.query).items()}
        status, body = 200, {"ok": True}
        try:
            if url.path == "/start":
                start(query.get("server", ""), query.get("code", ""))
            elif url.path == "/stop":
                stop()
            elif url.path == "/account":
                body = account(query["name"])
            else:
                status, body = 404, {"error": "unknown"}
        except Exception as error:  # the test shows the message
            status, body = 500, {"error": str(error)}
        data = json.dumps(body).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def log_message(self, *args):  # quiet
        pass


def shutdown(*_):
    stop()
    sys.exit(0)


signal.signal(signal.SIGTERM, shutdown)
signal.signal(signal.SIGINT, shutdown)
HTTPServer(("127.0.0.1", port), Handler).serve_forever()
