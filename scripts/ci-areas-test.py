#!/usr/bin/env python3
"""Self-check of ci-areas.py: python3 scripts/ci-areas-test.py"""
import importlib.util
import os
import pathlib
import plistlib
import tempfile
import time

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
# Stage 2: every screen names a source file and tests that exist in that group, so a renamed test cannot drop out silently.
for screen, wanted in areas.SCREENS.items():
    assert (ui.parent / "Shared" / f"{screen}.swift").is_file(), screen
    for group, entries in wanted.items():
        here = [run for g in areas.GROUPS if g["group"] == group for run in g["runs"]]
        for entry in entries.split():
            name, _, method = entry.partition("/")
            assert any(name in areas.classes_of(run) for run in here), (screen, group, entry)
            assert not method or f"func {method}(" in (ui / f"{name}.swift").read_text(), (screen, entry)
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

# A single method under `each` stays one call, it is not looked up as a class.
assert runner.calls({"tests": "ChatForYouUITests/testLight", "each": True}, ui)[0][0] == \
    ["scripts/ui-tests.sh", "-only-testing:Todo-iOS-UITests/ChatForYouUITests/testLight"]

# Simulators: a job with several test calls boots one template and gives every call its own clone of it, so only the
# template pays for the slow first boot. A single call gets a fresh device as before.
log = []


def fake_simctl(*args):
    log.append(args)
    if args[0] == "bootstatus":  # the services are off before the boot, for the template as for a clone
        off = plistlib.loads((runner.Simulators.state(args[1]) / "disabled.plist").read_bytes())
        assert off["com.apple.geod"] is True and "com.apple.apsd" not in off, off
    return f"udid{len(log)}"


runner.STATE = pathlib.Path(tempfile.mkdtemp())


os.environ.update(TODO_UITEST_TYPE="iPhone", TODO_UITEST_RUNTIME="iOS")
devices = runner.Simulators(2, fake_simctl)
first, second = devices.take(), devices.take()
assert first != second
assert [entry[0] for entry in log] == ["create", "bootstatus", "spawn", "shutdown", "clone", "bootstatus", "spawn", "clone", "bootstatus", "spawn"], log
assert [entry[1] for entry in log if entry[0] == "clone"] == ["udid1", "udid1"], log
devices.drop(first)
assert log[-2:] == [("shutdown", first), ("delete", first)], log
devices.close()
assert log[-1] == ("delete", "udid1"), log
log.clear()
single = runner.Simulators(1, fake_simctl)
single.take()
single.close()
assert [entry[0] for entry in log] == ["create", "bootstatus", "spawn"], log
# A hung call is ended and red; a normal one keeps its exit code.
assert runner.bounded(["sleep", "30"], dict(os.environ), limit=1) == 124
assert runner.bounded(["false"], dict(os.environ)) == 1
# So is a silent one, long before its limit; a call that keeps talking goes on, however long it takes.
start = time.monotonic()
assert runner.bounded(["sh", "-c", "echo red; sleep 30"], dict(os.environ), silence=1) == 124
assert time.monotonic() - start < 15
assert runner.bounded(["sh", "-c", "for i in 1 2 3 4 5 6; do echo $i; sleep 0.5; done; exit 3"], dict(os.environ), silence=2) == 3
print("ok")
