#!/usr/bin/env python3
"""Self-check of ci-areas.py: python3 scripts/ci-areas-test.py"""
import importlib.util
import os
import pathlib
import threading
import types

spec = importlib.util.spec_from_file_location("ci_areas", pathlib.Path(__file__).with_name("ci-areas.py"))
areas = importlib.util.module_from_spec(spec)
spec.loader.exec_module(areas)

every = areas.ALL
assert areas.affected(["docs/STATUS.md", "App/Tests/ForMeTests.swift", "README.md"]) == set()
assert areas.affected(["App/Shared/ChatMessageContent.swift"]) == {"chat", "main"}
assert areas.affected(["App/Shared/OverviewFilterBar.swift"]) == {"overview", "main"}
assert areas.affected(["App/Shared/ForMeSection.swift"]) == {"for-you", "pairs", "chat", "main"}
assert areas.affected(["App/Shared/ChatForYouSection.swift"]) == {"for-you", "pairs", "chat", "main"}
assert areas.affected(["App/Shared/BrainView.swift"]) == {"system", "main"}
assert areas.affected(["App/Shared/AssistantView.swift"]) == {"assistant", "main"}
assert areas.affected(["TodoRunner/Sources/todo-runner/Main.swift"]) == {"assistant"}
assert areas.affected(["App/UITests/InstantUITests.swift"]) == {"speed"}
assert areas.affected(["App/UITests/OverviewFilterUITests.swift"]) == {"overview"}
assert areas.affected(["App/UITests/PushDeepLinkUITests.swift"]) == {"push"}
assert areas.affected(["App/Icon/AppIcon.png", "scripts/testflight-archive.sh"]) == set()
# Shared or unknown files take the core areas before a merge; the nightly run covers the rest.
for path in ["App/Shared/Theme.swift", "App/Shared/SomethingNew.swift", "TodoCore/Sources/TodoCore/Models.swift",
             "project.yml", "scripts/ui-tests.sh", ".github/workflows/tests.yml", "App/UITests/InkGaps.swift"]:
    assert areas.affected([path]) == areas.CORE == {"main", "overview"}, path

# No UI test class is left out: each one is in a nightly group or listed with the reason why GitHub cannot run it.
ui = pathlib.Path(__file__).parents[1] / "App/UITests"
classes = {f.stem for f in ui.glob("*.swift") if "func test" in f.read_text()}
grouped = {name for g in areas.GROUPS for run in g["runs"] for name in areas.classes_of(run)}
missing = classes - grouped - set(areas.NOT_ON_CI)
assert not missing, f"no CI group: {sorted(missing)}"
assert not grouped & set(areas.NOT_ON_CI)
assert not set(areas.NOT_ON_CI) - classes, "stale NOT_ON_CI entry"
# "Nur an mich" of the For-you pictures and tests needs own entries (seed MINE, card 59C7CAC4).
for group in areas.GROUPS:
    for run in group["runs"]:
        if any(name.startswith("PhoneForYouUITests") for name in run["tests"].split()):
            assert "MINE" in run["env"]["TODO_UITEST_SEEDS"].split(), group["group"]
# Groups whose test classes are not in the checkout are left out.
names = [g["group"] for g in areas.matrix(areas.ALL, classes={"TodoUITests", "InstantUITests"})]
assert names == ["main", "speed"], names
# A nightly run takes every group.
assert [g["group"] for g in areas.matrix(areas.ALL, classes)] == [g["group"] for g in areas.GROUPS]

# The overview job takes its two parts from the test class the matrix leaves out.
workflow = pathlib.Path(__file__).parents[1].joinpath(".github/workflows/tests.yml").read_text()
for needed in ["- part: filtering and saving\n", "- part: states\n", "scripts/ci-ui-run.py"]:
    assert needed in workflow, needed
# The runner: one call per test method where each one needs a fresh backend.
spec = importlib.util.spec_from_file_location("ci_ui_run", pathlib.Path(__file__).with_name("ci-ui-run.py"))
runner = importlib.util.module_from_spec(spec)
spec.loader.exec_module(runner)
calls = runner.calls({"tests": "ChatForYouUITests", "each": True, "env": {"TODO_UITEST_SEEDS": "FORYOU"}}, ui)
assert len(calls) == 4, calls
assert calls[0][0] == ["scripts/ui-tests.sh", "-only-testing:Todo-iOS-UITests/ChatForYouUITests/testLight"], calls[0]
assert calls[0][1] == {"TODO_UITEST_SEEDS": "FORYOU"}
assert runner.calls({"script": "scripts/ui-tests-accounts.sh", "tests": "AccountSwitchUITests"}, ui)[0][0] == ["scripts/ui-tests-accounts.sh"]
assert runner.calls({"script": "scripts/ui-tests-assignments.sh", "tests": "AssignmentUITests", "only_env": "TODO_ASSIGN_ONLY"}, ui)[0][1] == {"TODO_ASSIGN_ONLY": "AssignmentUITests"}

# Simulators: a job with several test calls boots one template and gives every call its own clone of it, so only the
# template pays for the slow first boot. A single call gets a fresh device as before.
log = []


def fake_simctl(*args):
    log.append(args)
    return f"udid{len(log)}"


os.environ.update(TODO_UITEST_TYPE="iPhone", TODO_UITEST_RUNTIME="iOS")
devices = runner.Simulators(2, fake_simctl)
first, second = devices.take(), devices.take()
assert first != second
assert [entry[0] for entry in log] == ["create", "bootstatus", "shutdown", "clone", "bootstatus", "clone", "bootstatus"], log
assert [entry[1] for entry in log if entry[0] == "clone"] == ["udid1", "udid1"], log
devices.drop(first)
assert log[-2:] == [("shutdown", first), ("delete", first)], log
devices.close()
assert log[-1] == ("delete", "udid1"), log
log.clear()
single = runner.Simulators(1, fake_simctl)
single.take()
single.close()
assert [entry[0] for entry in log] == ["create", "bootstatus"], log
# Prebuild: the first device boots while the app and the seed tool build, so a job pays only the longer of the two.
booting = threading.Event()
log.clear()


def booting_device(*args):
    if args[0] == "bootstatus":
        booting.set()
    return fake_simctl(*args)


def fake_build(command, env):
    assert command == ["scripts/ui-tests.sh"], command
    assert env["TODO_UITEST_BUILD_ONLY"] == "1"
    assert booting.wait(5), "the device does not boot while the build runs"
    return types.SimpleNamespace(returncode=1)


ready = runner.prebuild(runner.Simulators(2, booting_device), fake_build)
assert ready.startswith("udid") and log[-1] == ("bootstatus", ready, "-b"), (ready, log)  # a red build does not stop the calls
print("ok")
