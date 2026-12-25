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
assert areas.affected(["App/Shared/BrainView.swift"]) == {"main"}
assert areas.affected(["App/UITests/InstantUITests.swift"]) == {"speed"}
assert areas.affected(["App/UITests/OverviewFilterUITests.swift"]) == {"overview"}
# Anything shared or unknown runs everything.
for path in ["App/Shared/Theme.swift", "App/Shared/SomethingNew.swift", "TodoCore/Sources/TodoCore/Models.swift",
             "project.yml", "scripts/ui-tests.sh", ".github/workflows/app.yml", "App/UITests/InkGaps.swift"]:
    assert areas.affected([path]) == every, path

# Groups whose test classes are not in the checkout are left out; an explicit list wins over the changed files.
names = [g["group"] for g in areas.matrix(every, classes={"TodoUITests", "InstantUITests"})]
assert names == ["chat", "main", "speed", "assignments", "accounts"], names
assert [g["group"] for g in areas.matrix({"speed", "overview"}, classes={"InstantUITests"})] == ["speed"]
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
# A newer push to main cancels the superseded short Mac job, while every merge keeps its run for the simulator jobs.
mac_job = workflow.split("\n  mac:\n")[1].split("\n  overview-filter:\n")[0]
assert "group: app-mac-${{ github.ref }}\n      cancel-in-progress: true" in mac_job
print("ok")
