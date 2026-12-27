#!/usr/bin/env python3
"""Runs the test calls of one iOS UI group (ci-areas.py) on a GitHub Mac.

    RUNS=<json> OUT=<dir> ci-ui-run.py

Every call of scripts/ui-tests.sh gets a freshly booted simulator. A red call does not stop the next one; the exit
code is 1 if any call failed. The result of each call is appended to $GITHUB_STEP_SUMMARY.
"""
import json
import os
import pathlib
import re
import subprocess
import sys

DEFAULT_SCRIPT = "scripts/ui-tests.sh"


def calls(run, ui_tests):
    """(command, extra environment) for one entry of a group's `runs`."""
    script = run.get("script", DEFAULT_SCRIPT)
    env = dict(run.get("env", {}))
    names = run["tests"].split()
    if "only_env" in run:
        env[run["only_env"]] = " ".join(names)
        return [([script], env)]
    if script != DEFAULT_SCRIPT:
        return [([script], env)]
    if run.get("each"):
        names = [f"{name}/{test}" for name in names
                 for test in re.findall(r"func (test\w+)\(", (ui_tests / f"{name}.swift").read_text())]
        return [([script, f"-only-testing:Todo-iOS-UITests/{name}"], env) for name in names]
    return [([script, *(f"-only-testing:Todo-iOS-UITests/{name}" for name in names)], env)]


def simulator():
    """A booted throw-away simulator: the test runner fails to initialize on one that is still booting."""
    udid = subprocess.run(["xcrun", "simctl", "create", "ci", os.environ["TODO_UITEST_TYPE"],
                           os.environ["TODO_UITEST_RUNTIME"]], check=True, capture_output=True, text=True).stdout.strip()
    subprocess.run(["xcrun", "simctl", "bootstatus", udid, "-b"], check=True)
    return udid


def main():
    out = os.environ["OUT"]
    base = {**os.environ, "TODO_TOUR_OUT": out, "TEST_RUNNER_TODO_TOUR_OUT": out,
            "TODO_ASSIGN_OUT": out, "TODO_ACCOUNTS_OUT": out, "TODO_SELECTION_OUT": out}
    results = []
    for run in json.loads(os.environ["RUNS"]):
        for command, env in calls(run, pathlib.Path("App/UITests")):
            label = " ".join(arg.removeprefix("-only-testing:Todo-iOS-UITests/") for arg in command[1:]) or run["tests"]
            print(f"::group::{label}", flush=True)
            own = command[0] == DEFAULT_SCRIPT
            sim = simulator() if own else ""
            code = subprocess.run(command, env={**base, **env, **({"TODO_UITEST_DEVICE": sim} if own else {})}).returncode
            if sim:
                subprocess.run(["xcrun", "simctl", "shutdown", sim], check=False)
                subprocess.run(["xcrun", "simctl", "delete", sim], check=False)
            print("::endgroup::", flush=True)
            results.append((label, code))
    lines = [f"- {'✅' if code == 0 else '❌'} {label}" for label, code in results]
    print("\n".join(lines))
    if summary := os.environ.get("GITHUB_STEP_SUMMARY"):
        with open(summary, "a") as handle:
            handle.write("\n".join(lines) + "\n")
    sys.exit(0 if results and all(code == 0 for _, code in results) else 1)


if __name__ == "__main__":
    main()
