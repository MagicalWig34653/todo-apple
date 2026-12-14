#!/usr/bin/env python3
"""„Dieser Mac“ end to end, without any window on screen: sandboxed app ↔ menu bar app ↔ real runner ↔ test server.
The agent is a stand-in script; everything else is the real program. The app cancels the running job."""
import argparse
import base64
import datetime
import hashlib
import json
import os
from pathlib import Path
import plistlib
import secrets
import socket
import sqlite3
import subprocess
import tempfile
import time
import urllib.request
import uuid

TEAM = "J2DU2P47XW"
GROUP = TEAM + ".todo.ipctest"


def checked_executable(bundle, identifier, sandboxed):
    info = plistlib.loads((bundle / "Contents/Info.plist").read_bytes())
    if info["CFBundleIdentifier"] != identifier or info.get("WatchdogAppGroup") != GROUP:
        raise ValueError(f"{bundle}: expected the isolated test bundle and app group")
    subprocess.run(["codesign", "--verify", "--strict", str(bundle)], check=True)
    identity = subprocess.run(
        ["codesign", "-dv", str(bundle)], capture_output=True, text=True, check=True
    ).stderr
    if f"TeamIdentifier={TEAM}" not in identity.splitlines():
        raise ValueError(f"{bundle}: genuine same-team signature required")
    entitlements = plistlib.loads(subprocess.check_output(
        ["codesign", "-d", "--entitlements", "-", "--xml", str(bundle)], stderr=subprocess.DEVNULL
    ))
    if (entitlements.get("com.apple.security.app-sandbox", False) != sandboxed
            or entitlements.get("com.apple.security.application-groups") != [GROUP]):
        raise ValueError(f"{bundle}: unexpected sandbox or app group entitlements")
    return bundle / "Contents/MacOS" / info["CFBundleExecutable"]


FAKE_AGENT = """#!/usr/bin/env python3
import json, os, sys, time
if "--session-id" not in sys.argv:
    print("2.0.0 (Stellvertreter)")
    sys.exit(0)
open({pid!r}, "w").write(str(os.getpid()))
session = sys.argv[sys.argv.index("--session-id") + 1]
def say(value):
    print(json.dumps(value), flush=True)
say({{"type": "system", "subtype": "init", "session_id": session}})
def tool(name, **arguments):
    say({{"type": "assistant", "message": {{"content": [{{"type": "tool_use", "name": name, "input": arguments}}]}}}})
tool("Edit", file_path="LoginView.swift")
time.sleep(12)
tool("Bash", command="swift test")
time.sleep(600)
"""


def fixture(path):
    payload = {
        "zeit": datetime.datetime.now(datetime.timezone.utc).isoformat(),
        "claude_ampel": "gruen", "claude_frei_fuer_brain": 1, "claude_nutzbare_konten": [1, 2, 3],
        "codex": {"freigabe": True}, "platte_ampel": "gruen", "platte_frei_gb": 86,
    }
    path.write_text(json.dumps(payload))


def free_port():
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]


def call(base, token, method, path, body=None):
    request = urllib.request.Request(
        base + path, method=method, data=None if body is None else json.dumps(body).encode(),
        headers={"Authorization": "Bearer " + token, "Content-Type": "application/json", "Accept": "application/json"},
    )
    with urllib.request.urlopen(request, timeout=20) as response:
        data = response.read()
    return json.loads(data) if data else None


def note(text):
    print(f"{datetime.datetime.now():%H:%M:%S}  {text}", flush=True)


def probe(todo, *args, timeout=20):
    return subprocess.run([str(todo), "--watchdog-probe", *map(str, args)], capture_output=True, text=True, timeout=timeout)


def scenario(todo, watchdog, backend, runner, out, scratch):
    status = scratch / "orchestrator/runtime/status.json"
    status.parent.mkdir(parents=True)
    fixture(status)
    port = free_port()
    base = f"http://127.0.0.1:{port}"
    database = scratch / "server.sqlite"
    server_env = dict(os.environ, DATABASE_DRIVER="sqlite", DB_NAME=str(database), RP_ID="localhost",
                      RP_ORIGIN=f"http://localhost:{port}", OAUTH_ISSUER=base, BOOTSTRAP_TOKEN="dev-bootstrap-only",
                      SETTINGS_ENCRYPTION_KEY=base64.b64encode(secrets.token_bytes(32)).decode())
    pid_file = scratch / "agent.pid"
    agent = scratch / "claude"
    agent.write_text(FAKE_AGENT.format(pid=str(pid_file)))
    agent.chmod(0o755)
    home = scratch / "runner"
    runner_env = dict(os.environ, TODO_RUNNER_HOME=str(home), TODO_RUNNER_SECRETS="file",
                      TODO_RUNNER_CLAUDE=str(agent), TODO_RUNNER_INTERVAL="2")
    children = []

    def start(command, log, env=None):
        stream = open(scratch / log, "w")
        child = subprocess.Popen(command, stdout=stream, stderr=subprocess.STDOUT, env=env)
        children.append(child)
        return child

    def cli(*args):
        result = subprocess.run([str(runner), *args], env=runner_env, capture_output=True, text=True, timeout=30)
        if result.returncode:
            raise AssertionError(f"todo-runner {args[0]}: {result.stdout} {result.stderr}")
        return result.stdout

    try:
        subprocess.run([str(backend), "migrate", "--yes"], env=server_env, cwd=scratch, check=True, capture_output=True)
        start([str(backend), "serve", "--hostname", "127.0.0.1", "--port", str(port)], "server.log", server_env)
        until = time.monotonic() + 30
        while True:
            try:
                urllib.request.urlopen(base + "/health/ready", timeout=2)
                break
            except OSError:
                if time.monotonic() >= until:
                    raise AssertionError("test server did not start: " + (scratch / "server.log").read_text()[-2000:])
                time.sleep(0.3)
        token, now = secrets.token_hex(24), int(time.time())
        user = str(uuid.uuid4()).upper()
        with sqlite3.connect(database, timeout=20) as db:
            db.execute("INSERT INTO users (id, display_name, is_admin, created_at) VALUES (?,?,1,?)", (user, "Testperson", now))
            db.execute("INSERT INTO sessions (id, user_id, token_hash, expires_at, created_at) VALUES (?,?,?,?,?)",
                       (str(uuid.uuid4()).upper(), user, hashlib.sha256(token.encode()).hexdigest(), now + 86400, now))
        project = call(base, token, "POST", "/v1/projects", {"name": "Todolino"})["id"]
        code = call(base, token, "POST", "/v1/agents/devices", {"label": "MacBook Pro"})["code"]
        cli("pair", base, code)
        folder = scratch / "Projekte/todolino"
        folder.mkdir(parents=True)
        (folder / "LoginView.swift").write_text("// Anmeldung\n")
        for command in (["init", "-q"], ["add", "."], ["-c", "user.name=Test", "-c", "user.email=test@example.invalid",
                                                      "commit", "-qm", "Start"]):
            subprocess.run(["git", "-C", str(folder), *command], check=True)
        key = cli("approve", str(folder)).split()[-1]
        device = call(base, token, "GET", "/v1/agents/devices")[0]["id"]
        binding = call(base, token, "POST", "/v1/agents/bindings",
                       {"projectID": project, "deviceID": device, "repositoryKey": key, "label": "todolino"})["id"]
        task = call(base, token, "POST", "/v1/tasks",
                    {"projectID": project, "title": "Anmeldung: Lesebreite für Formulare", "description": ""})
        job = str(uuid.uuid4())
        call(base, token, "POST", "/v1/agents/jobs",
             {"id": job, "taskID": task["id"], "bindingID": binding, "taskRevision": task["version"],
              "mode": "implement", "scope": "Formulare auf Lesebreite begrenzen."})
        note("Testserver läuft, Mac gekoppelt, Ordner freigegeben, Auftrag erteilt")
        run_log = start([str(runner), "run"], "runner.log", runner_env)
        note(f"echter Runner gestartet (PID {run_log.pid})")
        menu = start([str(watchdog), "--watchdog-probe", str(status), f"orchestratorPfad={scratch / 'orchestrator'}",
                      f"runnerOrdner={home}", f"runnerPfad={runner}", "runnerSecrets=file", f"todolinoIssuer={base}"],
                     "menu.log", runner_env)
        note(f"Menüleiste gestartet (PID {menu.pid})")
        until = time.monotonic() + 30
        while True:
            result = probe(todo, "state", status, timeout=40)
            if result.returncode == 0:
                note("App (Sandbox) liest über den Socket: " + result.stdout.strip())
                break
            if menu.poll() is not None or time.monotonic() >= until:
                raise AssertionError(f"menu bar did not answer: {result.stdout} {result.stderr}")
            time.sleep(0.5)

        result = probe(todo, "cancel", status, base, token, timeout=420)
        for line in result.stdout.splitlines():
            if line.startswith("PNG "):
                _, name, data = line.split(" ", 2)
                (out / f"{name}.png").write_bytes(base64.b64decode(data))
            else:
                print(line, flush=True)
        if result.returncode:
            raise AssertionError(f"probe exit {result.returncode}: {result.stderr[-3000:]}")

        state = call(base, token, "GET", f"/v1/agents/jobs/{job}")["job"]["state"]
        assert state == "cancelled", state
        note(f"Server: Auftrag {state}")
        runs = json.loads(cli("status", "--json"))["runs"]
        assert runs and all(run["phase"] == "closed" for run in runs), runs
        note("Runner: Lauf " + runs[-1]["phase"] + ", Schritte: " + " → ".join(s["text"] for s in runs[-1]["steps"]))
        agent_pid = int(pid_file.read_text())
        try:
            os.kill(agent_pid, 0)
            raise AssertionError(f"agent {agent_pid} still runs")
        except ProcessLookupError:
            note(f"Agent (PID {agent_pid}) ist beendet")

        menu.terminate()
        menu.wait(timeout=5)
        result = probe(todo, "state", status)
        expect(result, "unavailable", 75)
        note("Menüleiste beendet: App meldet sie als nicht erreichbar")
    finally:
        for child in reversed(children):
            if child.poll() is None:
                child.terminate()
                try:
                    child.wait(timeout=10)
                except subprocess.TimeoutExpired:
                    child.kill()
        if pid_file.exists():
            try:
                os.kill(int(pid_file.read_text()), 9)  # our own stand-in agent, should it still run
            except ProcessLookupError:
                pass
        for log in ("runner.log", "menu.log"):
            if (scratch / log).exists():
                (out / log).write_text((scratch / log).read_text()[-20000:])


def expect(result, expected, code=0):
    if (result.returncode, result.stdout.strip()) != (code, expected):
        raise AssertionError(f"expected {expected!r}, got exit {result.returncode}: {result.stdout} {result.stderr}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("todo", type=Path)
    parser.add_argument("watchdog", type=Path)
    parser.add_argument("--backend", type=Path, required=True, help="backend binary (main repo, swift build)")
    parser.add_argument("--runner", type=Path, required=True, help="todo-runner binary")
    parser.add_argument("--out", type=Path, required=True, help="pictures and logs")
    args = parser.parse_args()
    todo = checked_executable(args.todo.resolve(), "de.linolaske.todo.ipctest", True)
    watchdog = checked_executable(args.watchdog.resolve(), "de.linolaske.waechter.ipctest", False)
    args.out.mkdir(parents=True, exist_ok=True)
    # In the user's home but outside both app containers and outside TCC-protected folders.
    with tempfile.TemporaryDirectory(prefix=".todolino-ipctest-", dir=Path.home()) as scratch:
        scenario(todo, watchdog, args.backend.resolve(), args.runner.resolve(), args.out.resolve(), Path(scratch))
    print("OK")


if __name__ == "__main__":
    main()
