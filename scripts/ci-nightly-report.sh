#!/usr/bin/env bash
# Makes a red nightly UI run visible: one open issue while it is red, closed by the next green run.
# Usage: scripts/ci-nightly-report.sh <plan job result> <ui job result>   (needs gh, GITHUB_REPOSITORY, RUN_ID)
# The issue text is German: it is a message to the repository owner.
set -euo pipefail
title="Nächtliche iPhone-Oberflächentests sind rot"
url="${GITHUB_SERVER_URL:-https://github.com}/$GITHUB_REPOSITORY/actions/runs/$RUN_ID"
open="$(gh issue list --state open --search "in:title \"$title\"" --json number --jq '.[0].number // empty')"

if [[ "$1" == success && "$2" == success ]]; then
  [[ -z "$open" ]] || gh issue close "$open" --comment "Wieder grün: $url"
  exit 0
fi
failed="$(gh api "repos/$GITHUB_REPOSITORY/actions/runs/$RUN_ID/jobs?per_page=100" \
  --jq '.jobs[] | select((.name | startswith("UI (")) and .conclusion != null and .conclusion != "success" and .conclusion != "skipped")
        | "- \(.name): \({failure: "rot", cancelled: "abgebrochen", timed_out: "Zeit abgelaufen"}[.conclusion] // "nicht grün")"')"
if [[ -n "$failed" ]]; then
  details="Nicht grüne Gruppen:
$failed

Welcher Test es war, steht in der Zusammenfassung des Laufs; Bilder liegen unten als Downloads."
else
  details="Keine Testgruppe ist gelaufen: Der Lauf konnte nicht geplant werden."
fi
body="Der Lauf ist nicht grün: $url

$details"
if [[ -n "$open" ]]; then
  gh issue comment "$open" --body "$body"
else
  gh issue create --title "$title" --body "$body" --assignee "${GITHUB_REPOSITORY%%/*}"
fi
