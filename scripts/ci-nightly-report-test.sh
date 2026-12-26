#!/usr/bin/env bash
# Self-check of ci-nightly-report.sh with a stubbed gh: scripts/ci-nightly-report-test.sh
set -euo pipefail
cd "$(dirname "$0")/.."
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
cat >"$work/gh" <<'S'
#!/usr/bin/env bash
echo "$*" >>"$STUB_LOG"
case "$1 $2" in
  "issue list") echo "${STUB_OPEN:-}" ;;
  "api "*) echo '{"jobs":[{"name":"Test level","conclusion":"'"${STUB_PLAN:-success}"'"},{"name":"UI (chat)","conclusion":"'"${STUB_UI:-failure}"'"},{"name":"test-scope (full)","conclusion":"failure"}]}' | jq -r "${@: -1}" ;;
esac
S
chmod +x "$work/gh"
report() { : >"$work/log"; STUB_LOG="$work/log" PATH="$work:$PATH" GITHUB_REPOSITORY=o/r RUN_ID=7 scripts/ci-nightly-report.sh "$@"; }
has() { grep -q -- "$1" "$work/log" || { echo "missing call: $1"; cat "$work/log"; exit 1; }; }
lacks() { ! grep -q -- "$1" "$work/log" || { echo "unexpected call: $1"; cat "$work/log"; exit 1; }; }

report success failure; has "issue create"; has "--assignee o"
STUB_OPEN=12 report success failure; has "issue comment 12"; lacks "issue create"
report success failure; has "- UI (chat): rot"; has "Welcher Test"; lacks "^- Test level"; lacks "^- test-scope"
STUB_PLAN=failure STUB_UI=skipped report failure skipped; has "konnte nicht geplant"; lacks "Welcher Test"; lacks "^- Test level"
report success cancelled; has "issue create"
STUB_OPEN=12 report success success; has "issue close 12"
report success success; lacks "issue create"; lacks "issue close"
echo ok
