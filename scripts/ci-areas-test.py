#!/usr/bin/env python3
"""Self-check of ci-areas.py: python3 scripts/ci-areas-test.py"""
import importlib.util
import pathlib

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
assert areas.affected(["App/Icon/AppIcon.png", ".github/workflows/runner.yml", "scripts/testflight-archive.sh"]) == set()
# Shared or unknown files take the core areas before a merge; the nightly run covers the rest.
for path in ["App/Shared/Theme.swift", "App/Shared/SomethingNew.swift", "TodoCore/Sources/TodoCore/Models.swift",
             "project.yml", "scripts/ui-tests.sh", ".github/workflows/app.yml", "App/UITests/InkGaps.swift"]:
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

# After a merge the simulator jobs run again unless every part already passed on the merged pull request head.
def run(part, conclusion):
    return {"name": f"Overview filter on the iPhone simulator ({part})", "conclusion": conclusion}


passed = [run(part, "success") for part in areas.OVERVIEW_PARTS]
assert areas.tested(passed)
# "Ready for review" repeats a run; a cancelled repeat next to the green one does not undo it.
assert areas.tested(passed + [run("states", "cancelled")])
assert not areas.tested(passed[:1])
assert not areas.tested(passed[:1] + [run("states", None)])
assert not areas.tested(passed[:1] + [run("states", "failure")])
assert not areas.tested([run("${{ matrix.part }}", "skipped")])
assert not areas.tested([])
# The part names are the ones app.yml gives its jobs.
workflow = pathlib.Path(__file__).parents[1].joinpath(".github/workflows/app.yml").read_text()
for part in areas.OVERVIEW_PARTS:
    assert f"- part: {part}\n" in workflow, part
# Before a merge only the changed areas run; every area runs each night.
assert "--all" not in workflow
nightly = pathlib.Path(__file__).parents[1].joinpath(".github/workflows/ios-ui.yml").read_text()
for needed in ["schedule:", "- cron:", "pull_request:", "--skip overview", "scripts/ci-nightly-report.sh", "scripts/ci-ui-run.py"]:
    assert needed in nightly, needed
# A newer push to main cancels the superseded short Mac job, while every merge keeps its run for the simulator jobs.
mac_job = workflow.split("\n  mac:\n")[1].split("\n  overview-filter:\n")[0]
assert "group: app-mac-${{ github.ref }}\n      cancel-in-progress: true" in mac_job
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
print("ok")
