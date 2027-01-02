#!/usr/bin/env python3
"""Which iOS UI areas a change touches, so CI only takes Macs for those (used by test_level.py).

Before a merge the changed areas run, every night all of them. A file that no rule names selects the core areas, and
every UI test class has to be in a group or in NOT_ON_CI (ci-areas-test.py).
"""
import json
import re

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
    # Two calls: all classes in one call take longer than a call may on a slow Mac (CALL_LIMIT in ci-ui-run.py).
    {"group": "cards", "runs": [
        seeded("AttachmentViewerUITests DeleteConfirmationUITests DisclosureStateUITests DuePresetsEverywhereUITests "
               "LabelManagementUITests PhoneProjectUITests", DEMO),
        seeded("QuestionLinkUITests QuickAddPreviewUITests RecurrenceUITests ReviewNoteLockUITests", DEMO)]},
    {"group": "system", "runs": [seeded(
        "BrainUITests DeployAllowListUITests DeviceLookUITests LogoutUnsentUITests NowBlockUITests PipelineUITests "
        "PipelineExecutionUITests ProjectsTabUITests", DEMO)]},
    {"group": "push", "runs": [
        tests("PushAccountUITests", env={"TODO_UITEST_SEEDS": DEMO}),
        tests("PushBriefPersistenceUITests PushDeepLinkUITests PushGroupingUITests PushOpenUITests PushResponseUITests "
              "SecurityAlarmUITests",
              env={"TODO_UITEST_SEEDS": DEMO, "TODO_UITEST_CONFIRMATIONS": "1"})]},
    # These tests decide requests, so each class gets its own backend.
    {"group": "decide", "runs": [
        tests("ConfirmationOrderUITests", env=DECIDE),
        tests("PushNavigationUITests", env=DECIDE),
        tests("DeletionBundleUITests", env={"TODO_UITEST_BUNDLES": "1"})]},
    {"group": "phone", "runs": [
        seeded("IncomingCallUITests PhoneCallUITests DeviceBarUITests", DEMO),
        # A conversation is possible here (stand-in for OpenAI): the question in "Für dich" only then has its button.
        tests("IncomingCallUITests PhoneEntryLiveUITests", env={"TODO_UITEST_SEEDS": DEMO, "TODO_UITEST_PHONE": "1"})]},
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
    "ShareMenuUITests": "drives the share sheets of Safari and Photos, too slow and unreliable for GitHub; run with scripts/ui-tests.sh before a release",
    "CalendarScenarioTour": "iPad only",
    "PushSettingsTour": "writes pictures; the daily brief switch is checked by PushBriefPersistenceUITests",
    "ReviewVariantsTour": "writes pictures; choosing a variant is checked by ReviewVariantsServerE2E",
    "ScreenshotTour": "writes pictures, asserts nothing",
}


def classes_of(run):
    return [name.split("/")[0] for name in run["tests"].split()]



# Stage 2 (card 670699E0): before a merge a change to only these screens (App/Shared/<name>.swift) runs only the screen's
# own tests, per group. Every night and in a run by hand everything runs. A screen not listed here keeps its whole areas.
SCREENS = {
    "AssistantView": {"assistant": "AssistantUITests"},
    "BrainView": {"system": "BrainUITests"},
    "CallLogViews": {"phone": "IncomingCallUITests"},
    "ChatForYouSection": {"chat": "ChatForYouUITests"},
    "PhoneCallView": {"phone": "PhoneCallUITests"},
    "PhoneEntry": {"for-you": "PhoneEntryUITests"},
    "PhoneForYou": {"for-you": "PhoneForYouUITests GeruestUITests/testForYouUsesTheNamesOfThePWA"},
    "PhoneProject": {"cards": "PhoneProjectUITests"},
    "PhoneProjectBoard": {"cards": "PhoneProjectUITests"},
    "PhoneProjectList": {"cards": "PhoneProjectUITests"},
    "PipelineCard": {"system": "PipelineUITests PipelineExecutionUITests"},
    "PipelineExecutionView": {"system": "PipelineExecutionUITests"},
    "ProjectChatView": {"chat": "ChatTabUITests"},
    "QuickAddSheet": {"cards": "QuickAddPreviewUITests DuePresetsEverywhereUITests",
                      "main": "TodoUITests/testQuickAddReturnKeySaves TodoUITests/testAccessibilityAuditQuickAdd"},
}


# Files no iOS UI test sees.
IGNORED = (r"(docs|design|App/Tests|App/Watch|App/Icon|TodoCore/Tests)/|[^/]*\.md$|\.gitignore$|ExportOptions\.plist$"
           r"|scripts/(mac-|testflight-|build-)")
# First match wins. Only files that clearly belong to one feature; everything else is shared.
RULES = [
    (r"App/Shared/(ForMe|ChatForYou)", {"for-you", "pairs", "chat", "main"}),
    (r"App/Shared/(Chat|Conversation|ProjectChat)", {"chat", "main"}),
    (r"App/Shared/Assistant", {"assistant", "main"}),
    (r"App/Shared/PhoneProject", {"cards", "main"}),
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


def screen_tests(paths):
    """{group: test names} when every path is a listed screen or a UI test file; None = whole areas."""
    picked = {}
    for path in paths:
        source = re.fullmatch(r"App/Shared/(\w+)\.swift", path)
        test = re.fullmatch(r"App/UITests/(\w+)\.swift", path)
        if source and source[1] in SCREENS:
            found = SCREENS[source[1]]
        elif test and test[1] in NOT_ON_CI:
            continue
        else:
            found = {g["group"]: test[1] for g in GROUPS for run in g["runs"]
                     if test and test[1] in classes_of(run)}
            if not found:
                return None
        for group, entries in found.items():
            picked.setdefault(group, set()).update(entries.split())
    return picked


def _narrow(names, wanted):
    """The entries of a run's `names` that `wanted` asks for: a whole class keeps them as they are, a method narrows."""
    kept = []
    for name in names:
        cls = name.split("/")[0]
        if cls in wanted or name in wanted:
            kept.append(name)
        elif "/" not in name:
            kept += sorted(entry for entry in wanted if entry.startswith(cls + "/"))
    return kept


def matrix(names, classes, only=None):
    """The jobs for these areas, without test classes the checkout does not have. `only` (screen_tests) narrows them."""
    jobs = []
    for group in GROUPS:
        if group["group"] not in names:
            continue
        runs = []
        for run in group["runs"]:
            there = [name for name in run["tests"].split() if name.split("/")[0] in classes]
            if only is not None:
                there = _narrow(there, only.get(group["group"], set()))
            if there:
                runs.append({**run, "tests": " ".join(there)})
        if runs:
            # `runs` as a string: a matrix value the job passes on to ci-ui-run.py.
            jobs.append({**group, "runs": json.dumps(runs, separators=(",", ":"))})
    return jobs
