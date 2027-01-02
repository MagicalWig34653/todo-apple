#!/usr/bin/env bash
# UI test of the deploy compare against GitHub (card A291CAB7): the main repository's SFTP test containers
# (scripts/test-deploy-servers.sh), its GitHub stand-in over a real bare repository (scripts/fake-github-hub.py, port
# TODO_UITEST_GITHUB_PORT, default 28096) and then scripts/ui-tests.sh with the backend allowed to reach loopback targets.
# Usage: scripts/deploy-ui-e2e.sh [extra xcodebuild args]; the test DeployCompareUITests is selected here
# (TODO_DEPLOY_UI_TEST=<method> runs that one test only).
# TODO_DEPLOY_UI_CLASS runs another test class against the same servers.
# Env: TODO_MAIN_REPO (default: mainRepo from .workspace.local.json), TODO_BACKEND_BIN (default <mainRepo>/.build/debug/App) and
#      everything scripts/ui-tests.sh reads. Screenshots: TEST_RUNNER_TODO_TOUR_OUT=<folder>.
set -euo pipefail
cd "$(dirname "$0")/.."
self="$PWD/scripts/deploy-ui-e2e.sh"
main="${TODO_MAIN_REPO:-$(python3 -I -c 'import json; print(json.load(open(".workspace.local.json"))["mainRepo"])')}"
[[ -x "$main/scripts/test-deploy-servers.sh" ]] || { echo "deploy-ui-e2e: main repository not found ($main)" >&2; exit 2; }
export TODO_MAIN_REPO="$main"
# First call: start the servers, then run this script again inside that environment.
if [[ -z "${TODO_TEST_DEPLOY_DIR:-}" ]]; then exec "$main/scripts/test-deploy-servers.sh" --exec "$self" "$@"; fi

port="${TODO_UITEST_PORT:-28080}"
github_port="${TODO_UITEST_GITHUB_PORT:-28096}"
scratch="$(mktemp -d)"
github_pid=""
cleanup() {
  [[ -n "$github_pid" ]] && kill "$github_pid" 2>/dev/null && wait "$github_pid" 2>/dev/null || true
  rm -rf "$scratch"
}
trap cleanup EXIT INT TERM
nc -z 127.0.0.1 "$github_port" 2>/dev/null && { echo "deploy-ui-e2e: port $github_port is already in use" >&2; exit 2; }

# The repository on "GitHub", like a checkout of the site on the SFTP server: same, changed and new files; branch feature/neu adds one.
openssl genrsa -out "$scratch/app.pem" 2048 2>/dev/null
openssl rsa -in "$scratch/app.pem" -pubout -out "$scratch/app.pub" 2>/dev/null
client_secret="cs-E2E-$(openssl rand -hex 16)"
python3 -I - "$scratch" "http://localhost:$port" "http://127.0.0.1:$github_port" "$client_secret" <<'EOF'
import json, os, subprocess, sys
scratch, origin, github, secret = sys.argv[1:5]
bare, work = os.path.join(scratch, "site.git"), os.path.join(scratch, "site")
def git(*args, env=None): subprocess.run(["git", "-C", work, "-c", "user.name=E2E", "-c", "user.email=e2e@example.invalid", "-c", "core.autocrlf=false", *args], check=True, env=env)
def write(name, text):
    path = os.path.join(work, name); os.makedirs(os.path.dirname(path), exist_ok=True); open(path, "w", newline="").write(text)
subprocess.run(["git", "init", "-q", "--bare", "-b", "main", bare], check=True)
subprocess.run(["git", "init", "-q", "-b", "main", work], check=True)
for name, text in {"index.php": "hi\n", "css/app.css": "a{}\nb{}\n", "about.php": "neu\n", "kontakt.php": "<?php echo 1;\n", ".env": "SECRET=1\n"}.items():
    write(name, text)
# main is dated before the server files (card EABB035C): the server's about.php counts as newer, an upload asks first.
old = dict(os.environ, GIT_AUTHOR_DATE="2020-01-01T00:00:00Z", GIT_COMMITTER_DATE="2020-01-01T00:00:00Z")
git("add", "-Af"); git("commit", "-q", "-m", "seed", env=old); git("push", "-q", bare, "main")
git("switch", "-q", "-c", "feature/neu"); write("aktion.php", "<?php echo 2;\n"); git("add", "-A"); git("commit", "-q", "-m", "aktion"); git("push", "-q", bare, "feature/neu")
# Branch "wie-server": exactly the three files the SFTP server has, so a target without the server-only files shows no difference.
git("switch", "-q", "-c", "wie-server", "main"); git("rm", "-q", "kontakt.php", ".env"); write("about.php", "alt\n"); git("add", "-A"); git("commit", "-q", "-m", "wie server"); git("push", "-q", bare, "wie-server")
json.dump({"appID": "424242", "slug": "todolino-e2e", "clientID": "Iv23liE2ECLIENT", "clientSecret": secret, "githubURL": github,
           "publicKey": os.path.join(scratch, "app.pub"), "callback": origin + "/github/callback", "users": {"alice": 1001},
           "installations": {"111": {"account": "alice", "accountID": 1001, "type": "User", "repositories": ["alice/site"]}},
           "repositories": {"alice/site": {"id": 5001, "private": True, "bare": bare, "permissions": {"alice": "admin"}}}},
          open(os.path.join(scratch, "config.json"), "w"))
EOF
python3 "$main/scripts/fake-github-hub.py" "$github_port" "$scratch/config.json" "$scratch/github-journal.jsonl" >"$scratch/github.log" 2>&1 & github_pid=$!
for _ in $(seq 1 30); do nc -z 127.0.0.1 "$github_port" 2>/dev/null && break; sleep 1; done
nc -z 127.0.0.1 "$github_port" 2>/dev/null || { cat "$scratch/github.log" >&2; echo "deploy-ui-e2e: GitHub stand-in did not start" >&2; exit 2; }

export DEPLOY_ALLOW_PRIVATE_HOSTS=1
SETTINGS_ENCRYPTION_KEY="$(openssl rand -base64 32)"; export SETTINGS_ENCRYPTION_KEY
export GITHUB_APP_ID=424242 GITHUB_APP_PRIVATE_KEY_FILE="$scratch/app.pem" GITHUB_APP_SLUG=todolino-e2e
export GITHUB_APP_CLIENT_ID=Iv23liE2ECLIENT GITHUB_APP_CLIENT_SECRET="$client_secret"
export GITHUB_API_URL="http://127.0.0.1:$github_port" GITHUB_WEB_URL="http://127.0.0.1:$github_port"
export TEST_RUNNER_TODO_UITEST_GITHUB_URL="http://127.0.0.1:$github_port" TEST_RUNNER_TODO_UITEST_SFTP_PORT="$TODO_TEST_DEPLOY_SFTP_PORT"
export TODO_BACKEND_BIN="${TODO_BACKEND_BIN:-$main/.build/debug/App}"
scripts/ui-tests.sh -only-testing:Todo-iOS-UITests/${TODO_DEPLOY_UI_CLASS:-DeployCompareUITests}${TODO_DEPLOY_UI_TEST:+/$TODO_DEPLOY_UI_TEST} "$@"
