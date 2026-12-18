#!/bin/bash
set -euo pipefail

if [[ $# -lt 2 || "$2" != /private/tmp/* ]]; then
    echo "Usage: $0 <watchdog checkout> </private/tmp/build-directory> --backend <App> --out <dir>" >&2
    exit 64
fi
root="$(cd "$(dirname "$0")/.." && pwd)"
watchdog="$(cd "$1" && pwd)"
out="$2"
shift 2
team=J2DU2P47XW
group="$team.todo.ipctest"
identity="${TODO_IPCTEST_SIGN_IDENTITY:-Apple Development}"
sparsam="$HOME/Development/orchestrator/tools/sparsam"
mkdir -p "$out"

build() {
    local checkout="$1" scheme="$2" identifier="$3" products="$4"
    (
        cd "$checkout"
        xcodegen generate
        "$sparsam" xcodebuild build -scheme "$scheme" -configuration Debug -destination 'platform=macOS' \
            -derivedDataPath "$out/$products" CODE_SIGNING_ALLOWED=NO PRODUCT_BUNDLE_IDENTIFIER="$identifier" \
            WATCHDOG_APP_GROUP="$group" RUNNER_SOURCE="$root/TodoRunner"
    ) > "$out/$products.log" 2>&1 || { tail -60 "$out/$products.log" >&2; return 1; }
}

sign() {
    local app="$1" entitlements="$2" sandbox="$3"
    python3 - "$entitlements" "$group" "$sandbox" <<'PY'
import plistlib
import sys
path, group, sandbox = sys.argv[1:]
entitlements = {"com.apple.security.application-groups": [group]}
if sandbox == "yes":
    entitlements["com.apple.security.app-sandbox"] = True
    entitlements["com.apple.security.network.client"] = True
with open(path, "wb") as stream:
    plistlib.dump(entitlements, stream)
PY
    /usr/bin/codesign --force --sign "$identity" --timestamp=none --entitlements "$entitlements" "$app"
}

build "$root" Todo-macOS de.linolaske.todo.ipctest todo
build "$watchdog" TodolinoWaechter de.linolaske.waechter.ipctest watchdog
todo_app="$out/todo/Build/Products/Debug/Todo-macOS.app"
watchdog_app="$out/watchdog/Build/Products/Debug/Todolino Waechter.app"
sign "$todo_app" "$out/todo.entitlements" yes
sign "$watchdog_app" "$out/watchdog.entitlements" no
python3 -I "$root/scripts/mac-watchdog-e2e.py" "$todo_app" "$watchdog_app" "$@"
