#!/usr/bin/env bash
# Makes a red nightly full run visible: one open issue while it is red, closed by the next green run.
# Usage: scripts/ci-nightly-report.sh <level job result> <gate job result>   (needs gh, GITHUB_REPOSITORY, RUN_ID)
# The issue text is German: it is a message to the repository owner.
set -euo pipefail
title="Nächtlicher Komplettlauf ist rot"
url="${GITHUB_SERVER_URL:-https://github.com}/$GITHUB_REPOSITORY/actions/runs/$RUN_ID"
open="$(gh issue list --state open --search "in:title \"$title\"" --json number --jq '.[0].number // empty')"

if [[ "$1" == success && "$2" == success ]]; then
  [[ -z "$open" ]] || gh issue close "$open" --comment "Wieder grün: $url"
  exit 0
fi
failed="$(gh api "repos/$GITHUB_REPOSITORY/actions/runs/$RUN_ID/jobs?per_page=100" \
  --jq '.jobs[] | select((.name != "Test level") and (.name | startswith("test-scope") | not)
        and .conclusion != null and .conclusion != "success" and .conclusion != "skipped")
        | "- \(.name): \({failure: "rot", cancelled: "abgebrochen", timed_out: "Zeit abgelaufen"}[.conclusion] // "nicht grün")"')"
if [[ -n "$failed" ]]; then
  details="Nicht grüne Jobs:
$failed

Welcher Test es war, steht in der Zusammenfassung des Laufs; Bilder liegen unten als Downloads."
else
  details="Kein Testjob ist gescheitert: Der Lauf konnte nicht geplant oder nicht bewertet werden."
fi
body="Der Lauf ist nicht grün: $url

$details"
if [[ -n "$open" ]]; then
  gh issue comment "$open" --body "$body"
else
  gh issue create --title "$title" --body "$body" --assignee "${GITHUB_REPOSITORY%%/*}"
fi
