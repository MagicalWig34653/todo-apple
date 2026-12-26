#!/usr/bin/env python3
"""Which iOS UI areas a change touches, so CI only takes Macs for those.

    ci-areas.py --base <ref>        areas changed since the merge base with <ref>
    ci-areas.py --all               every area (before a merge)
    ci-areas.py --groups "a b"      exactly these areas
    ci-areas.py --merged-checks     after a merge: check runs of the merged head on stdin (GitHub API JSON);
                                    `overview=false` only when every simulator part passed there

Prints `overview=true|false` and `matrix=<json>` in the format of $GITHUB_OUTPUT. A file that no rule names
selects everything, so a new file is never skipped by accident.
"""
import argparse
import json
import pathlib
import re
import subprocess
import sys

# The iOS UI jobs: `only` is the space separated list of test classes (empty: the workflow knows what to run).
GROUPS = [
    {"group": "pairs", "only": "PhoneForYouUITests/testForYouReadsLikeThePhoneViewOfTheWebApp", "web": "1"},
    {"group": "for-you",
     "only": "PhoneForYouUITests GeruestUITests TabSwitchUITests PhoneEntryUITests PushNavigationUITests"},
    {"group": "chat", "only": ""},
    {"group": "main", "only": "TodoUITests BarReadabilityUITests"},
    {"group": "speed", "only": "InstantUITests", "load": "1"},
    {"group": "assignments", "only": ""},
    {"group": "accounts", "only": ""},
]
ALL = {g["group"] for g in GROUPS} | {"overview"}

# The `part` names of the overview filter jobs in app.yml.
OVERVIEW_PARTS = ["filtering and saving", "states"]

# Files no iOS UI test sees.
IGNORED = r"(docs|design|App/Tests|App/Watch|TodoRunner|TodoCore/Tests)/|[^/]*\.md$|\.gitignore$"
# First match wins. Only files that clearly belong to one feature; everything else is shared.
RULES = [
    (r"App/Shared/(ForMe|ChatForYou)", {"for-you", "pairs", "chat", "main"}),
    (r"App/Shared/(Chat|Conversation|ProjectChat)", {"chat", "main"}),
    (r"App/Shared/(Phone|Call|Voice|Push)", {"for-you", "main"}),
    (r"App/Shared/(OverviewFilter|CommandCenter)", {"overview", "main"}),
    (r"App/Shared/(Responsibility|RoleAsk)", {"assignments", "main"}),
    (r"App/Shared/(Agenda|Assistant|Brain|Calendar|Deploy|Office|Pipeline|ThisMac|Watchdog)", {"main"}),
]


def affected(paths):
    found = set()
    for path in paths:
        if re.match(IGNORED, path):
            continue
        test = re.match(r"App/UITests/(\w+(UITests|Tour|E2E))\.swift$", path)
        if test:
            name = test[1]
            if name == "OverviewFilterUITests":
                found.add("overview")
            elif name.startswith("Chat"):
                found.add("chat")
            elif name.startswith("Assign"):
                found.add("assignments")
            elif name.startswith("Account"):
                found.add("accounts")
            else:
                found |= {g["group"] for g in GROUPS if name in g["only"].split()}
            continue
        for pattern, names in RULES:
            if re.match(pattern, path):
                found |= names
                break
        else:
            return set(ALL)
    return found


def tested(check_runs):
    passed = {run["name"] for run in check_runs if run["conclusion"] == "success"}
    return all(f"Overview filter on the iPhone simulator ({part})" in passed for part in OVERVIEW_PARTS)


def matrix(names, classes):
    """The jobs for these areas, without test classes the checkout does not have."""
    jobs = []
    for group in GROUPS:
        only = [t for t in group["only"].split() if t.split("/")[0] in classes]
        if group["group"] in names and (only or not group["only"]):
            jobs.append({**group, "only": " ".join(only)})
    return jobs


def main():
    parser = argparse.ArgumentParser()
    choice = parser.add_mutually_exclusive_group(required=True)
    choice.add_argument("--base")
    choice.add_argument("--all", action="store_true")
    choice.add_argument("--groups")
    choice.add_argument("--merged-checks", action="store_true")
    args = parser.parse_args()
    if args.merged_checks:
        print(f"overview={'false' if tested(json.load(sys.stdin)['check_runs']) else 'true'}")
        return
    if args.all:
        names = ALL
    elif args.groups is not None:
        names = set(args.groups.split())
        if names - ALL:
            parser.error(f"unknown areas: {' '.join(sorted(names - ALL))}")
    else:
        diff = subprocess.run(["git", "diff", "--name-only", "--no-renames", f"{args.base}...HEAD"],
                              check=True, capture_output=True, text=True).stdout
        names = affected(diff.splitlines())
    classes = {f.stem for f in pathlib.Path("App/UITests").glob("*.swift")}
    print(f"overview={'true' if 'overview' in names else 'false'}")
    print(f"matrix={json.dumps(matrix(names, classes), separators=(',', ':'))}")


if __name__ == "__main__":
    main()
