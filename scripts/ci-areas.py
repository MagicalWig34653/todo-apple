#!/usr/bin/env python3
"""Which iOS UI areas a change touches, so CI only takes Macs for those.

    ci-areas.py --base <ref>        areas changed since the merge base with <ref> (before a merge)
    ci-areas.py --all               every area (the nightly run)
    ci-areas.py --groups "a b"      exactly these areas
    ci-areas.py --base <ref> --merged-checks
                                    after a merge: check runs of the merged head on stdin (GitHub API JSON);
                                    `overview=true` only when that area changed and did not pass there
    --skip "a b"                    leave these areas out of the matrix (another workflow runs them)

Prints `overview=true|false` and `matrix=<json>` in the format of $GITHUB_OUTPUT. A file that no rule names
selects the core areas; every area runs each night, and every UI test class has to be in a group or in NOT_ON_CI
(ci-areas-test.py).
"""
import argparse
import json
import pathlib
import re
import subprocess
import sys

# The iOS UI jobs. Each run is one call of a test script (ci-ui-run.py): `tests` are the classes, `each` starts every
# test method on a fresh backend, `env` is what those tests need, `only_env` names the script's variable for the classes.
def tests(names, **options):
    return {"tests": names, **options}


def seeded(names, seed, **options):
    return tests(names, env={"TODO_UITEST_SEEDS": seed}, **options)


DECIDE = {"TEST_RUNNER_TODO_UITEST_DECIDE": "1", "TODO_UITEST_CONFIRMATIONS": "1"}
DEMO = "FEED STATE BOARD W3 CHAT"
# The iPhone For-you page adds own entries for "Nur an mich".
FOR_YOU = DEMO + " MINE"
ASSIGN = {"script": "scripts/ui-tests-assignments.sh", "only_env": "TODO_ASSIGN_ONLY"}


def own_seed(name, seed_test):
    return tests(name, env={"TODO_UITEST_ALL": "1", "TODO_UITEST_SEED_FILTER": seed_test})


GROUPS = [
    {"group": "pairs", "web": "1",
     "runs": [seeded("PhoneForYouUITests/testForYouReadsLikeThePhoneViewOfTheWebApp", FOR_YOU)]},
    {"group": "for-you", "runs": [
        seeded("PhoneForYouUITests GeruestUITests TabSwitchUITests PhoneEntryUITests PushNavigationUITests", FOR_YOU),
        seeded("SidebarAttentionUITests", "SIDEBAR", each=True)]},
    {"group": "chat", "runs": [seeded("ChatForYouUITests", "FORYOU", each=True),
                               seeded("ChatTabUITests", "CHAT", each=True)]},
    {"group": "main", "runs": [seeded("TodoUITests", DEMO)]},
    {"group": "cards", "runs": [seeded(
        "AttachmentViewerUITests DeleteConfirmationUITests DisclosureStateUITests DuePresetsEverywhereUITests "
        "LabelManagementUITests QuestionLinkUITests QuickAddPreviewUITests RecurrenceUITests ReviewNoteLockUITests", DEMO)]},
    {"group": "system", "runs": [seeded(
        "BrainUITests DeployAllowListUITests DeviceLookUITests LogoutUnsentUITests NowBlockUITests PipelineUITests "
        "PipelineExecutionUITests ProjectsTabUITests", DEMO)]},
    {"group": "push", "runs": [
        tests("PushAccountUITests", env={"TODO_UITEST_SEEDS": DEMO}),
        tests("PushBriefPersistenceUITests PushDeepLinkUITests PushGroupingUITests PushOpenUITests PushResponseUITests",
              env={"TODO_UITEST_SEEDS": DEMO, "TODO_UITEST_CONFIRMATIONS": "1"})]},
    # These tests decide requests, so each class gets its own backend.
    {"group": "decide", "runs": [
        tests("ConfirmationOrderUITests", env=DECIDE),
        tests("PushNavigationUITests", env=DECIDE),
        tests("DeletionBundleUITests", env={"TODO_UITEST_BUNDLES": "1"})]},
    {"group": "phone", "runs": [
        seeded("IncomingCallUITests PhoneCallUITests PhoneEntryLiveUITests DeviceBarUITests", DEMO),
        tests("IncomingCallUITests", env={"TODO_UITEST_SEEDS": DEMO, "TODO_UITEST_PHONE": "1"})]},
    {"group": "assistant", "runner": "1", "runs": [seeded("AssistantUITests", "CHAT", each=True)]},
    {"group": "server-e2e", "runs": [
        own_seed("ReviewFilesServerE2E", "testSeedReviewFiles"),
        own_seed("ReviewVariantsServerE2E", "testSeedVariantReviews"),
        own_seed("AuditTimesServerE2E", "testSeedVariantReviews"),
        own_seed("ZeitanzeigeServerE2E", "testSeedZeitanzeige")]},
    # Named "Tour" because they also write pictures, but they check behaviour.
    {"group": "tours", "runs": [
        own_seed("ProjectGroupsTour", "testSeedGroupsTour"),
        own_seed("NewProjectAccessTour", "testSeedAccessTour"),
        tests("CalendarPreviewTour")]},
    {"group": "overview", "runs": [tests("OverviewFilterUITests")]},
    {"group": "speed", "runs": [tests("InstantUITests", env={"TODO_UITEST_LOAD": "1"})]},
    {"group": "assignments", "runs": [
        tests("AssignmentUITests", **ASSIGN),
        tests("AssistantAccountsUITests", **ASSIGN),
        seeded("RoleAskUITests", "ROLEASK")]},
    {"group": "accounts", "runs": [tests("AccountSwitchUITests", script="scripts/ui-tests-accounts.sh",
                                         env={"TODO_ACCOUNTS_LOOKS": "hell"})]},
    {"group": "selection", "runs": [tests("SelectionPendingTests", script="scripts/ui-tests-selection.sh",
                                          env={"TODO_SELECTION_LOOKS": "hell"})]},
]
ALL = {g["group"] for g in GROUPS}
# What a change to shared or unknown files runs before a merge.
CORE = {"main", "overview"}

# Classes no GitHub run starts, with the reason. Nothing here ran on GitHub before either.
NOT_ON_CI = {
    "DeployCompareUITests": "needs SFTP servers in Docker; GitHub's Macs have no Docker",
    "CalendarLiveTour": "iPad only",
    "CalendarScenarioTour": "iPad only",
    "PushSettingsTour": "writes pictures; the daily brief switch is checked by PushBriefPersistenceUITests",
    "ReviewVariantsTour": "writes pictures; choosing a variant is checked by ReviewVariantsServerE2E",
    "ScreenshotTour": "writes pictures, asserts nothing",
}


def classes_of(run):
    return [name.split("/")[0] for name in run["tests"].split()]


# The `part` names of the overview filter jobs in app.yml.
OVERVIEW_PARTS = ["filtering and saving", "states"]

# Files no iOS UI test sees.
IGNORED = (r"(docs|design|App/Tests|App/Watch|App/Icon|TodoCore/Tests)/|[^/]*\.md$|\.gitignore$|ExportOptions\.plist$"
           r"|\.github/workflows/(office|runner)\.yml$|scripts/(mac-|testflight-|build-)")
# First match wins. Only files that clearly belong to one feature; everything else is shared.
RULES = [
    (r"App/Shared/(ForMe|ChatForYou)", {"for-you", "pairs", "chat", "main"}),
    (r"App/Shared/(Chat|Conversation|ProjectChat)", {"chat", "main"}),
    (r"App/Shared/Assistant", {"assistant", "main"}),
    (r"App/Shared/(Phone|Call|Voice)", {"phone", "for-you", "main"}),
    (r"App/Shared/Push", {"push", "decide", "for-you", "main"}),
    (r"App/Shared/(OverviewFilter|CommandCenter)", {"overview", "main"}),
    (r"App/Shared/(Responsibility|RoleAsk)", {"assignments", "main"}),
    (r"App/Shared/(Attachment|Recurrence|Label|Due|QuickAdd|Question|Review|Disclosure)", {"cards", "main"}),
    (r"App/Shared/(Agenda|Brain|Calendar|Deploy|Office|Pipeline|ThisMac|Watchdog)", {"system", "main"}),
]


def affected(paths):
    found = set()
    for path in paths:
        if re.match(IGNORED, path):
            continue
        if path.startswith("TodoRunner/"):
            found.add("assistant")
            continue
        test = re.match(r"App/UITests/(\w+)\.swift$", path)
        if test:
            name = test[1]
            own = {g["group"] for g in GROUPS for run in g["runs"] if name in classes_of(run)}
            if own or name in NOT_ON_CI:
                found |= own
                continue
        for pattern, names in RULES:
            if re.match(pattern, path):
                found |= names
                break
        else:
            found |= CORE
    return found


def tested(check_runs):
    passed = {run["name"] for run in check_runs if run["conclusion"] == "success"}
    return all(f"Overview filter on the iPhone simulator ({part})" in passed for part in OVERVIEW_PARTS)


def matrix(names, classes):
    """The jobs for these areas, without test classes the checkout does not have."""
    jobs = []
    for group in GROUPS:
        if group["group"] not in names:
            continue
        runs = []
        for run in group["runs"]:
            there = [name for name in run["tests"].split() if name.split("/")[0] in classes]
            if there:
                runs.append({**run, "tests": " ".join(there)})
        if runs:
            # `runs` as a string: a matrix value the job passes on to ci-ui-run.py.
            jobs.append({**group, "runs": json.dumps(runs, separators=(",", ":"))})
    return jobs


def changed(base):
    return subprocess.run(["git", "diff", "--name-only", "--no-renames", f"{base}...HEAD"],
                          check=True, capture_output=True, text=True).stdout.splitlines()


def main():
    parser = argparse.ArgumentParser()
    choice = parser.add_mutually_exclusive_group(required=True)
    choice.add_argument("--base")
    choice.add_argument("--all", action="store_true")
    choice.add_argument("--groups")
    parser.add_argument("--merged-checks", action="store_true")
    parser.add_argument("--skip", default="")
    args = parser.parse_args()
    if args.all:
        names = ALL
    elif args.groups is not None:
        names = set(args.groups.split())
        if names - ALL:
            parser.error(f"unknown areas: {' '.join(sorted(names - ALL))}")
    else:
        names = affected(changed(args.base))
    if args.merged_checks:
        passed = tested(json.load(sys.stdin)["check_runs"])
        print(f"overview={'true' if 'overview' in names and not passed else 'false'}")
        return
    names = names - set(args.skip.split())
    classes = {f.stem for f in pathlib.Path("App/UITests").glob("*.swift")}
    print(f"overview={'true' if 'overview' in names else 'false'}")
    print(f"matrix={json.dumps(matrix(names, classes), separators=(',', ':'))}")


if __name__ == "__main__":
    main()
