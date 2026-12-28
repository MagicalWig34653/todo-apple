#!/usr/bin/env python3
"""Runs the test calls of one iOS UI group (ci-areas.py) on a GitHub Mac.

    RUNS=<json> OUT=<dir> ci-ui-run.py

Every call of scripts/ui-tests.sh gets its own booted simulator; the first one boots while the app and the seed tool
build. A red call does not stop the next one; the exit
code is 1 if any call failed. The result of each call is appended to $GITHUB_STEP_SUMMARY.
"""
import concurrent.futures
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


def simctl(*args):
    return subprocess.run(["xcrun", "simctl", *args], check=True, capture_output=True, text=True).stdout.strip()


class Simulators:
    """One booted throw-away simulator per test call.

    The first boot of a new device takes about five minutes on a GitHub Mac. With several calls in a job, one template
    pays that once and every call gets a clone of it, which is as empty as a new device.
    """

    def __init__(self, calls_in_job, run=simctl):
        self.run, self.shared, self.template = run, calls_in_job > 1, ""

    def create(self, name):
        return self.run("create", name, os.environ["TODO_UITEST_TYPE"], os.environ["TODO_UITEST_RUNTIME"])

    def boot(self, udid):
        # The test runner fails to initialize on a simulator that is still booting.
        self.run("bootstatus", udid, "-b")

    def take(self):
        if not self.shared:
            udid = self.create("ci")
        else:
            if not self.template:
                self.template = self.create("ci-template")
                self.boot(self.template)
                self.run("shutdown", self.template)  # only a shut down device can be cloned
            udid = self.run("clone", self.template, "ci")
        self.boot(udid)
        return udid

    def drop(self, udid):
        for action in ("shutdown", "delete"):
            try:
                self.run(action, udid)
            except subprocess.CalledProcessError as error:
                print(f"simctl {action} {udid} failed: {error.stderr}", flush=True)

    def close(self):
        if self.template:
            self.run("delete", self.template)


def prebuild(devices, run=subprocess.run):
    """Builds app and seed tool while the first simulator boots; returns that simulator."""
    with concurrent.futures.ThreadPoolExecutor(1) as pool:
        first = pool.submit(devices.take)
        # A red build is not judged here: the first test call builds again and reports it.
        run([DEFAULT_SCRIPT], env={**os.environ, "TODO_UITEST_BUILD_ONLY": "1"})
        return first.result()


def main():
    out = os.environ["OUT"]
    base = {**os.environ, "TODO_TOUR_OUT": out, "TEST_RUNNER_TODO_TOUR_OUT": out,
            "TODO_ASSIGN_OUT": out, "TODO_ACCOUNTS_OUT": out, "TODO_SELECTION_OUT": out}
    planned = [(run, command, env) for run in json.loads(os.environ["RUNS"])
               for command, env in calls(run, pathlib.Path("App/UITests"))]
    devices = Simulators(sum(command[0] == DEFAULT_SCRIPT for _, command, _ in planned))
    results = []
    ready = ""
    if any(command[0] == DEFAULT_SCRIPT for _, command, _ in planned):
        print("::group::Build while the simulator boots", flush=True)
        ready = prebuild(devices)
        print("::endgroup::", flush=True)
    for run, command, env in planned:
        label = " ".join(arg.removeprefix("-only-testing:Todo-iOS-UITests/") for arg in command[1:]) or run["tests"]
        print(f"::group::{label}", flush=True)
        sim = ""
        if command[0] == DEFAULT_SCRIPT:
            sim, ready = ready or devices.take(), ""
        code = subprocess.run(command, env={**base, **env, **({"TODO_UITEST_DEVICE": sim} if sim else {})}).returncode
        if sim:
            devices.drop(sim)
        print("::endgroup::", flush=True)
        results.append((label, code))
    devices.close()
    lines = [f"- {'✅' if code == 0 else '❌'} {label}" for label, code in results]
    print("\n".join(lines))
    if summary := os.environ.get("GITHUB_STEP_SUMMARY"):
        with open(summary, "a") as handle:
            handle.write("\n".join(lines) + "\n")
    sys.exit(0 if results and all(code == 0 for _, code in results) else 1)


if __name__ == "__main__":
    main()
