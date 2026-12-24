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
print("ok")
