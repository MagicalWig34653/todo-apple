#!/usr/bin/env python3
"""Runs one shard of the iOS UI tests on a CI Mac (.github/workflows/ci.yml).

Classes are read from App/UITests, so a new class lands in a default shard without editing anything. Classes that need
their own seed are listed below and run the way their headers and scripts say.

Usage: scripts/ci-ui-tests.py <default-1|default-2|seeded|per-method>   run a shard
       scripts/ci-ui-tests.py --list                                    print every shard and its runs
Env: TODO_BACKEND_BIN (required), TODO_UITEST_RUNNER_BIN (per-method), CI_UI_OUT (logs, default mktemp).
"""
import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DEFAULT_SHARDS = 2
# Needs Docker (SFTP and PHP servers), which GitHub's macOS runners do not have.
NOT_ON_CI = {"DeployCompareUITests"}


def classes():
    """{class name: [test method names]} of every XCTestCase in App/UITests."""
    found = {}
    for path in sorted((ROOT / "App/UITests").glob("*.swift")):
        current = None
        for line in path.read_text().splitlines():
            header = re.match(r"\s*(?:@\w+\s+)*(?:final\s+)?class\s+(\w+)\s*:\s*XCTestCase", line)
            if header:
                current = header.group(1)
                found[current] = []
                continue
            extension = re.match(r"\s*extension\s+(\w+)", line)
            if extension:
                current = extension.group(1) if extension.group(1) in found else None
                continue
            method = re.match(r"\s*(?:@\w+\s+)*func\s+(test\w+)\s*\(\s*\)", line)
            if method and current:
                found[current].append(method.group(1))
    return found


def run(name, only, env=None, script="scripts/ui-tests.sh"):
    return {"name": name, "only": only, "env": env or {}, "script": script}


def seeded_runs():
    helpers = {"TODO_UITEST_ALL": "1"}

    def helper(cls, seed, out_variable=None):
        env = dict(helpers, TODO_UITEST_SEED_FILTER=seed)
        if out_variable:
            env[out_variable] = "{seed}"
        return run(cls, [cls], env)

    confirmations = {"TODO_UITEST_CONFIRMATIONS": "1", "TEST_RUNNER_TODO_UITEST_DECIDE": "1"}
    return [
        run("ConfirmationOrderUITests", ["ConfirmationOrderUITests"], confirmations),
        run("PushNavigationUITests", ["PushNavigationUITests"], confirmations),
        run("PushDeepLinkUITests", ["PushDeepLinkUITests"], confirmations),
        run("IncomingCallUITests", ["IncomingCallUITests"], {"TODO_UITEST_PHONE": "1"}),
        run("RoleAskUITests", ["RoleAskUITests"], {"TODO_UITEST_SEEDS": "ROLEASK", "TODO_UITEST_RETRIES": "0"}),
        run("DeletionBundleUITests", ["DeletionBundleUITests"], {"TODO_UITEST_BUNDLES": "1"}),
        helper("AuditTimesServerE2E", "LiveReviewVariantsTests/testSeedVariantReviews"),
        helper("ReviewVariantsServerE2E", "LiveReviewVariantsTests/testSeedVariantReviews"),
        helper("ReviewVariantsTour", "LiveReviewVariantsTests/testSeedVariantReviews"),
        helper("ZeitanzeigeServerE2E", "LiveZeitanzeigeTests/testSeedZeitanzeige"),
        helper("ReviewFilesServerE2E", "LiveReviewFilesTests/testSeedReviewFiles"),
        helper("NewProjectAccessTour", "LiveNewProjectAccessTests/testSeedAccessTour", "TODO_LIVE_SEED_ACCESS_OUT"),
        helper("ProjectGroupsTour", "LiveProjectGroupsTests/testSeedGroupsTour", "TODO_LIVE_SEED_GROUPS_OUT"),
        run("AssignmentUITests", ["AssignmentUITests"], {"TODO_ASSIGN_LOOKS": "hell"}, "scripts/ui-tests-assignments.sh"),
        run("AssistantAccountsUITests", ["AssistantAccountsUITests"],
            {"TODO_ASSIGN_LOOKS": "hell", "TODO_ASSIGN_ONLY": "AssistantAccountsUITests"}, "scripts/ui-tests-assignments.sh"),
        run("SelectionPendingTests", ["SelectionPendingTests"], {"TODO_SELECTION_LOOKS": "hell"}, "scripts/ui-tests-selection.sh"),
        run("AccountSwitchUITests", ["AccountSwitchUITests"], {"TODO_ACCOUNTS_LOOKS": "hell"}, "scripts/ui-tests-accounts.sh"),
    ]


def per_method_runs(found):
    """Classes whose tests change the data they look at: a fresh backend per method."""
    seeds = {"AssistantUITests": "CHAT", "ChatTabUITests": "CHAT", "SidebarAttentionUITests": "SIDEBAR",
             "ChatForYouUITests": "FORYOU"}
    return [run(f"{cls}/{method}", [f"{cls}/{method}"], {"TODO_UITEST_SEEDS": seed})
            for cls, seed in seeds.items() for method in found.get(cls, [])]


def shards():
    found = classes()
    special = {"seeded": seeded_runs(), "per-method": per_method_runs(found)}
    taken = {r["only"][0].split("/")[0] for runs in special.values() for r in runs}
    missing = taken - set(found)
    if missing:
        sys.exit(f"ci-ui-tests: listed classes not found in App/UITests: {sorted(missing)}")
    rest = sorted((c for c in found if c not in taken | NOT_ON_CI), key=lambda c: (-len(found[c]), c))
    buckets = [[] for _ in range(DEFAULT_SHARDS)]
    for cls in rest:
        min(buckets, key=lambda b: sum(len(found[c]) for c in b)).append(cls)
    result = {f"default-{i + 1}": [run(f"default-{i + 1}", sorted(b))] for i, b in enumerate(buckets)}
    result.update(special)
    return found, result


def execute(shard, runs):
    out = Path(os.environ.get("CI_UI_OUT") or tempfile.mkdtemp(prefix="ci-ui-"))
    out.mkdir(parents=True, exist_ok=True)
    rows, failed = [], False
    for index, item in enumerate(runs):
        label = item["name"].replace("/", "-")
        scratch = out / f"{index:02d}-{label}"
        (scratch / "pictures").mkdir(parents=True, exist_ok=True)
        env = dict(os.environ)
        env.setdefault("TEST_RUNNER_TODO_TOUR_OUT", str(scratch / "pictures"))
        env.update({k: v.replace("{seed}", str(scratch / "tmp/seed.json")) for k, v in item["env"].items()})
        args = []
        if item["script"] == "scripts/ui-tests.sh":
            env.update(TODO_UITEST_TMP=str(scratch / "tmp"), TODO_UITEST_KEEP="1")
            args = [f"-only-testing:Todo-iOS-UITests/{name}" for name in item["only"]]
        else:
            prefix = item["script"].rsplit("-", 1)[1].removesuffix(".sh")
            key = {"assignments": "TODO_ASSIGN_OUT", "selection": "TODO_SELECTION_OUT", "accounts": "TODO_ACCOUNTS_OUT"}[prefix]
            env[key] = str(scratch / "out")
            args = ["CODE_SIGN_IDENTITY=-"]  # ad hoc, no certificate
        if device := env.get("TODO_UITEST_DEVICE"):  # shared simulator: every run starts without app and session
            for command in (["uninstall", device, "de.linolaske.todo"], ["keychain", device, "reset"]):
                subprocess.run(["xcrun", "simctl", *command], check=False, capture_output=True)
        print(f"::group::{item['name']}", flush=True)
        log = scratch / "run.log"
        with log.open("w") as handle:
            process = subprocess.Popen([str(ROOT / item["script"]), *args], cwd=ROOT, env=env,
                                       stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors="replace")
            for line in process.stdout:
                handle.write(line)
                if re.search(r"Test Case .*(passed|failed|skipped)|error:|^ui-tests|Executed \d+ test|\*\* TEST", line):
                    print(line, end="", flush=True)
            code = process.wait()
        print("::endgroup::", flush=True)
        # The helper scripts keep their xcodebuild output in their own log files.
        text = "".join(p.read_text(errors="replace") for p in [log, *scratch.glob("out/tests/ui-*.log")])
        results = {}
        # Serial runs print "Test Case '-[Module.Class method]'", parallel ones "Test case 'Class.method()'".
        found_states = re.findall(r"Test Case '-\[[\w-]+\.(\w+) (\w+)\]' (passed|failed|skipped)", text) \
            + re.findall(r"Test case '(\w+)\.(\w+)\(\)' (passed|failed|skipped)", text)
        for cls, method, state in found_states:
            if results.get((cls, method)) != "passed":  # a retry that passes wins
                results[(cls, method)] = state
        count = {state: sum(1 for s in results.values() if s == state) for state in ("passed", "failed", "skipped")}
        # Exit 0 without a single test would hide an empty selection.
        ok = code == 0 and results
        failed = failed or not ok
        rows.append((item["name"], len(results), count["passed"], count["failed"], count["skipped"], code))
        for (cls, method), state in results.items():
            if state == "failed":
                print(f"::error title=UI test failed::{cls}.{method} ({item['name']})", flush=True)
        if not ok:
            print(f"::error title=UI run failed::{item['name']}: exit {code}, {len(results)} tests", flush=True)
            print("".join(text.splitlines(keepends=True)[-40:]), flush=True)
    totals = [sum(row[i] for row in rows) for i in range(1, 5)]
    table = [f"### UI tests {shard}: {totals[0]} tests, {totals[1]} passed, {totals[2]} failed, {totals[3]} skipped", "",
             "| run | tests | passed | failed | skipped | exit |", "|---|---|---|---|---|---|"]
    table += ["| " + " | ".join(str(v) for v in row) + " |" for row in rows]
    print("\n".join(table))
    if summary := os.environ.get("GITHUB_STEP_SUMMARY"):
        with open(summary, "a") as handle:
            handle.write("\n".join(table) + "\n")
    return 1 if failed else 0


def main():
    found, plan = shards()
    if sys.argv[1:] == ["--list"]:
        for shard, runs in plan.items():
            tests = sum(len(found[o]) if "/" not in o else 1 for r in runs for o in r["only"])
            print(f"{shard}: {tests} tests, {len(runs)} runs")
            for item in runs:
                print(f"  {item['name']}: {' '.join(item['only'])}")
        print(f"not on CI: {', '.join(f'{c} ({len(found[c])})' for c in sorted(NOT_ON_CI))}")
        print(f"all: {sum(map(len, found.values()))} tests in {len(found)} classes")
        return 0
    if len(sys.argv) != 2 or sys.argv[1] not in plan:
        sys.exit(__doc__)
    return execute(sys.argv[1], plan[sys.argv[1]])


if __name__ == "__main__":
    sys.exit(main())
