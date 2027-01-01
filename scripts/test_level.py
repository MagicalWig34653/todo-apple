#!/usr/bin/env python3
"""Selects the test level of a change and judges the result (.github/workflows/tests.yml).

docs: only texts, no Mac. small: only the tests of the changed area. full: everything that gates a merge; anything that
is not clearly harmless is full (login, rights, secrets, encryption, migrations, deleting, deploy, CI and test tools,
dependencies, shared code, unknown files). Before a merge the iPhone UI tests are those of the changed areas, in a small
change to screens with tests of their own only those (card 670699E0), every night all of them (card 582B1D5A,
scripts/ci-areas.py).

Macs are shared by all repositories: only a started run takes them (a bundle, started by the shared
start queue on bundle/**; the night; before a release; by hand). Pushes and pull requests get the Linux check; where Mac tests
are still owed it is named `linux-check`, not `test-scope`.

    test_level.py select    write the level and the jobs of the current GitHub event to GITHUB_OUTPUT
    test_level.py docs      broken relative links and credentials in the changed files
    test_level.py gate      exit 1 unless every job needed for the level succeeded (env NEEDS = toJSON(needs))
    test_level.py nightly   start a full run when main has a commit without one
"""
import importlib.util
import json
import os
import pathlib
import re
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
_spec = importlib.util.spec_from_file_location("ci_areas", pathlib.Path(__file__).with_name("ci-areas.py"))
areas = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(areas)

JOBS = ("level", "docs", "scripts", "mac", "runner", "office", "overview", "ui")

# App/Shared files of one feature may run alone, unless the name says they touch something risky.
FEATURES = ("Agenda", "AgentContext", "Assistant", "Board", "Brain", "Calendar", "Call", "Chat", "CommandCenter",
            "Conversation", "ForMe", "Office", "OverviewFilter", "OverviewNow", "Phone", "Pipeline", "ProjectChat",
            "QuickAdd", "ReviewVariants", "Search", "Voice", "Watchdog")
RISKY_NAME = re.compile("Login|Auth|Passkey|Account|Token|Secret|Keychain|Session|Role|Access|Permission|Responsib|"
                        "Delet|Confirm|Consent|Deploy|Sync|Store|Migrat|Recover|Update|Install|Crypt|Shar|Team")
SECRET = re.compile(r"-----BEGIN [A-Z ]*PRIVATE KEY-----|gh[pousr]_[A-Za-z0-9]{36}|github_pat_[A-Za-z0-9_]{50}|"
                    r"sk-(ant|proj)-[A-Za-z0-9_-]{32}|AKIA[0-9A-Z]{16}")


def is_docs(path):
    if path.startswith((".github/", "docs/aasa/", "App/Shared/", "TodoCore/Sources/", "TodoRunner/Sources/")):
        return False
    return path.startswith("docs/") or path.endswith(".md")


def _mac_classes():
    return sorted(f.stem for f in (ROOT / "App/Tests").glob("*.swift") if "XCTestCase" in f.read_text())


def _iphone_only(path):
    """The whole file is compiled for iOS alone, so no Mac build or test can see it."""
    file = ROOT / path
    lines = [line.strip() for line in file.read_text().splitlines()] if file.is_file() else []
    lines = [line for line in lines if line and not line.startswith("//")]
    if not lines or lines[0] != "#if os(iOS)":
        return False
    depth = 0
    for number, line in enumerate(lines):
        depth += line.startswith("#if ") - line.startswith("#endif")
        if depth == 1 and line.startswith("#else") or depth == 0:
            return number == len(lines) - 1
    return False


def _small(path):
    """What a harmless file needs ({"mac": classes, "core": bool, "runner": bool, "office": bool}), or None = full."""
    if is_docs(path):
        return {}
    source = re.fullmatch(r"App/Shared/(\w+)(?:\+\w+)?\.swift", path)
    if source and source[1].startswith(FEATURES) and not RISKY_NAME.search(source[1]):
        if _iphone_only(path):
            return {}
        feature = next(f for f in FEATURES if source[1].startswith(f))
        classes = [c for c in _mac_classes() if c.startswith(feature)]
        # Without a Mac test class of its own the whole bundle runs: the app has to build and pass.
        return {"mac": classes or ["all"], "office": feature == "Office"}
    test = re.fullmatch(r"App/Tests/(\w+)\.swift", path)
    if test and test[1] in _mac_classes():
        return {"office": True} if test[1] == "AgentOfficeMacTests" else {"mac": [test[1]]}
    test = re.fullmatch(r"App/UITests/(\w+)\.swift", path)
    ui_tests = {name for g in areas.GROUPS for run in g["runs"] for name in areas.classes_of(run)} | set(areas.NOT_ON_CI)
    if test and test[1] in ui_tests:
        return {}
    if re.fullmatch(r"TodoCore/Tests/TodoCoreTests/(?!Live)\w+Tests\.swift", path):
        return {"core": True}
    if re.fullmatch(r"TodoRunner/Tests/TodoRunnerTests/(?!Live)\w+Tests\.swift", path):
        return {"runner": True}
    return None


def _outputs(level, *, core=False, mac="", runner=False, office=False, names=(), only=None):
    classes = {f.stem for f in (ROOT / "App/UITests").glob("*.swift")}
    flag = {True: "true", False: "false"}
    # The gate job is named by `scope`: `full` is release proof for the brain, so it needs every iPhone area.
    scope = "small" if level == "full" and set(names) < areas.ALL else level
    return {"level": level, "scope": scope, "core": flag[core], "mac": mac, "runner": flag[runner], "office": flag[office],
            "overview": flag["overview" in names],
            # The overview filter has its own jobs, so it is not part of the matrix.
            "matrix": json.dumps(areas.matrix(set(names) - {"overview"}, classes, only), separators=(",", ":"))}


def select(paths):
    """The level of the changed files; no files (= nothing to compare with) is everything."""
    found = [_small(p) for p in paths]
    if not paths or None in found:
        names = areas.ALL if not paths else areas.affected(paths)
        return _outputs("full", core=True, mac="all", runner=True, office=True, names=names)
    if all(is_docs(p) for p in paths):
        return _outputs("docs")
    mac = sorted({c for need in found for c in need.get("mac", [])})
    ui = [p for p in paths if p.startswith(("App/Shared/", "App/UITests/")) and not is_docs(p)]
    only = areas.screen_tests(ui)
    return _outputs("small", core=any(n.get("core") for n in found), mac="all" if "all" in mac else " ".join(mac),
                    runner=any(n.get("runner") for n in found), office=any(n.get("office") for n in found),
                    names=areas.affected(ui) if only is None else set(only), only=only)


def manual(wanted):
    """A run by hand for the named iPhone areas only."""
    names = set(wanted.split())
    if names - areas.ALL:
        sys.exit(f"unknown areas: {' '.join(sorted(names - areas.ALL))}")
    return _outputs("small", names=names)


def takes_macs(event_name):
    return event_name == "workflow_dispatch"


def bundle_change(event_name, ref):
    """A push, a pull request and a started bundle run are judged by their changes; other started runs take everything."""
    return event_name != "workflow_dispatch" or ref.startswith("refs/heads/bundle/")


def event_outputs(event_name, ref, paths, wanted=None):
    """Level, jobs and name of the verdict for one GitHub event."""
    if wanted:
        got = manual(wanted)
    elif bundle_change(event_name, ref) and not paths:
        got = _outputs("docs")                                    # a new branch at main: nothing to test
    else:
        got = select(paths)
    got["check"] = "test-scope"
    if not takes_macs(event_name) and set(expected(got)) - {"docs", "scripts"}:
        got.update(_outputs(got["level"]), scope=got["scope"], check="linux-check")
    return got


def expected(outputs):
    """Jobs that have to succeed for the outputs of the level job."""
    jobs = ["docs"]
    if outputs.get("level") == "docs":
        return jobs
    wanted = {"scripts": outputs.get("level") == "full", "mac": outputs.get("core") == "true" or bool(outputs.get("mac")),
              "runner": outputs.get("runner") == "true", "office": outputs.get("office") == "true",
              "overview": outputs.get("overview") == "true", "ui": outputs.get("matrix") != "[]"}
    return jobs + [job for job, needed in wanted.items() if needed]


def gate(needs):
    """Problems as text; empty = green. Jobs skipped on purpose are fine, failed or cancelled ones never."""
    level = needs.get("level", {})
    if level.get("result") != "success" or level.get("outputs", {}).get("level") not in ("docs", "small", "full"):
        return ["level selection did not succeed"]
    required = expected(level["outputs"])
    return [f"{job}: {info['result']}" for job, info in needs.items()
            if info["result"] != "success" and (job in required or info["result"] != "skipped")]


def docs_problems(paths, root=ROOT):
    problems = []
    for path in paths:
        file = root / path
        if not file.is_file():
            continue
        try:
            text = file.read_text()
        except UnicodeDecodeError:
            continue
        if SECRET.search(text):
            problems.append(f"{path}: looks like a credential")
        if path.endswith(".md"):
            prose = re.sub(r"```.*?```|`[^`\n]*`", "", text, flags=re.S)
            for target in re.findall(r"\]\(<?([^)>\s#]+)[^)]*\)", prose):
                if not re.match(r"[a-z][a-z0-9+.-]*:", target) and not (file.parent / target).exists():
                    problems.append(f"{path}: broken link {target}")
    return problems


def _git_changes(*revisions):
    out = subprocess.run(["git", "diff", "--name-only", "--no-renames", "-z", *revisions], capture_output=True, check=True)
    return [p for p in out.stdout.decode().split("\0") if p]


def changed_paths(event_name, ref):
    """Changed files against main; [] for a started run off the bundle branches, which takes everything."""
    return _git_changes("origin/main...HEAD") if bundle_change(event_name, ref) else []


def has_full_run(runs):
    """`runs`: the job lists of the workflow runs of one commit. Green or red both count, a cancelled run does not."""
    return any(job["name"] == "test-scope (full)" and job["conclusion"] in ("success", "failure")
               for jobs in runs for job in jobs)


def full_runs_query(repo, sha):
    # Only started runs take every iPhone area.
    return f"repos/{repo}/actions/workflows/tests.yml/runs?head_sha={sha}&event=workflow_dispatch&status=completed"


def _gh(*args):
    return subprocess.run(["gh", *args], capture_output=True, text=True, check=True).stdout


def nightly():
    repo, sha = os.environ["GITHUB_REPOSITORY"], os.environ["GITHUB_SHA"]
    runs = json.loads(_gh("api", full_runs_query(repo, sha)))
    jobs = [json.loads(_gh("api", f"repos/{repo}/actions/runs/{run['id']}/jobs?per_page=100"))["jobs"]
            for run in runs["workflow_runs"]]
    if has_full_run(jobs):
        print(f"{sha} already has a full run")
        return
    _gh("workflow", "run", "tests.yml", "--repo", repo, "--ref", "main", "-f", "report=true")
    print(f"full run started for {sha}")


def main(argv):
    command = argv[0] if argv else ""
    if command == "gate":
        problems = gate(json.loads(os.environ["NEEDS"]))
        print("\n".join(problems) or "all required jobs succeeded")
        return 1 if problems else 0
    if command == "nightly":
        nightly()
        return 0
    if command not in ("select", "docs"):
        print(__doc__, file=sys.stderr)
        return 2
    name = os.environ["GITHUB_EVENT_NAME"]
    if command == "docs":
        problems = docs_problems(changed_paths(name, os.environ["GITHUB_REF"]))
        print("\n".join(problems) or "links and credentials: ok")
        return 1 if problems else 0
    with open(os.environ["GITHUB_EVENT_PATH"]) as handle:
        wanted = (json.load(handle).get("inputs") or {}).get("areas")
    got = event_outputs(name, os.environ["GITHUB_REF"], changed_paths(name, os.environ["GITHUB_REF"]), wanted)
    lines = "".join(f"{key}={value}\n" for key, value in got.items())
    print(lines, end="")
    with open(os.environ["GITHUB_OUTPUT"], "a") as handle:
        handle.write(lines)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
