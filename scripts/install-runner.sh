#!/bin/sh
# Build the runner, sign it, replace ~/.local/bin/todo-runner and restart the LaunchAgent (docs/RUNNER.md).
# The stable signature keeps the keychain approval ("Immer erlauben") across rebuilds; an ad-hoc binary asks again every time.
set -eu
root=$(cd "$(dirname "$0")/.." && pwd)
scratch=${TODO_RUNNER_SCRATCH:-/private/tmp/todo-runner-build}
target=$HOME/.local/bin/todo-runner
identity=${TODO_RUNNER_SIGN_IDENTITY:-$(security find-identity -v -p codesigning | sed -n 's/.*"\(Apple Development: [^"]*\)".*/\1/p' | head -n 1)}
[ -n "$identity" ] || { echo "Kein Zertifikat 'Apple Development' gefunden." >&2; exit 1; }
swift build -c release --package-path "$root/TodoRunner" --scratch-path "$scratch"
codesign --force --identifier de.todo.runner --sign "$identity" "$scratch/release/todo-runner"
[ ! -f "$target" ] || cp "$target" "$target.bak"
rm -f "$target" # first remove: copying over a running binary gets it killed
cp "$scratch/release/todo-runner" "$target"
launchctl kickstart -k "gui/$(id -u)/de.todo.runner"
echo "Installiert: $(git -C "$root" rev-parse --short HEAD). Fragt macOS nach dem Schlüsselbund: Passwort eingeben, 'Immer erlauben'."
