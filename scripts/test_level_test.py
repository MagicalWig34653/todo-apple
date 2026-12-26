#!/usr/bin/env python3
"""Tests for the selection of the three test levels (scripts/test_level.py): python3 -I scripts/test_level_test.py"""
import importlib.util
import pathlib
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parent.parent

spec = importlib.util.spec_from_file_location("test_level", ROOT / "scripts/test_level.py")
tl = importlib.util.module_from_spec(spec)
spec.loader.exec_module(tl)


def select(*paths, **options):
    return tl.select(list(paths), **options)


def groups(outputs):
    return [job["group"] for job in tl.json.loads(outputs["matrix"])]


class Selection(unittest.TestCase):
    def test_docs_only_takes_no_mac(self):
        for paths in (["README.md"], ["docs/STATUS.md", "docs/screenshots/a.png"], [".claude/skills/x/SKILL.md", "AGENTS.md"]):
            got = select(*paths)
            self.assertEqual(got["level"], "docs", paths)
            self.assertEqual(tl.expected(got), ["docs"], paths)

    def test_every_risk_area_is_full(self):
        risk = {
            "login": "App/Shared/LoginView.swift",
            "passkeys": "TodoCore/Sources/TodoCore/Passkey.swift",
            "account switch": "App/Shared/AssistantAccountsSection.swift",
            "rights": "App/Shared/ResponsibilityViews.swift",
            "roles": "App/Shared/ChatRoleRequest.swift",
            "secrets": "TodoCore/Sources/TodoCore/TokenStore.swift",
            "runner secrets": "TodoRunner/Sources/TodoRunner/Secrets.swift",
            "encryption": "App/Config/Todo.entitlements",
            "migration": "TodoCore/Sources/TodoCore/SQLiteSyncStore.swift",
            "deleting": "App/Shared/CalendarDeleteConfirmation.swift",
            "deploy": "App/Shared/DeployView.swift",
            "served to Apple": "docs/aasa/apple-app-site-association",
            "installation": "scripts/install-runner.sh",
            "release": "scripts/testflight-archive.sh",
            "CI file": ".github/workflows/tests.yml",
            "test tool": "scripts/ui-tests.sh",
            "test helper": "App/UITests/InkGaps.swift",
            "test seed": "TodoCore/Tests/TodoCoreTests/LiveBundleSeed.swift",
            "runner test support": "TodoRunner/Tests/TodoRunnerTests/Support.swift",
            "dependency": "TodoCore/Package.swift",
            "project": "project.yml",
            "shared core": "App/Shared/AppModel.swift",
            "shared look": "App/Shared/Theme.swift",
            "app text": "App/Shared/Localizable.xcstrings",
            "unknown feature": "App/Shared/SomethingNew.swift",
            "unknown file": "somewhere/new.thing",
        }
        for why, path in risk.items():
            got = select(path)
            self.assertEqual(got["level"], "full", f"{why}: {path}")
            for job in ("core", "runner", "office"):
                self.assertEqual(got[job], "true", f"{why}: {job}")
            self.assertEqual(got["mac"], "all", why)
            self.assertIn("scripts", tl.expected(got), why)

    def test_one_risky_file_makes_the_whole_change_full(self):
        self.assertEqual(select("App/Shared/BrainView.swift", "README.md", "project.yml")["level"], "full")

    def test_full_takes_the_changed_iphone_areas_before_a_merge(self):
        # Card 582B1D5A: shared files take the core areas, every area runs at night.
        got = select("project.yml")
        self.assertEqual((got["overview"], groups(got)), ("true", ["main"]))

    def test_forced_nightly_and_unreadable_changes_run_everything(self):
        for got in (select("README.md", force=True), select()):
            self.assertEqual((got["level"], got["overview"]), ("full", "true"))
            self.assertIn("speed", groups(got))
            self.assertNotIn("overview", groups(got))  # it has its own two jobs

    def test_small_feature_change_runs_only_its_area(self):
        got = select("App/Shared/BrainView.swift", "docs/STATUS.md")
        self.assertEqual((got["level"], got["core"], got["runner"], got["office"], got["overview"]),
                         ("small", "false", "false", "false", "false"))
        self.assertEqual(got["mac"], "all")  # no Mac test class of its own: the app still has to build and pass
        self.assertEqual(groups(got), ["main", "system"])
        self.assertEqual(tl.expected(got), ["docs", "mac", "ui"])

    def test_small_change_runs_the_mac_tests_of_its_feature(self):
        got = select("App/Shared/ChatMessageContent.swift")
        self.assertIn("ChatStatesMacTests", got["mac"].split())
        self.assertNotIn("ForMeTests", got["mac"].split())

    def test_a_changed_test_runs_that_test(self):
        got = select("App/Tests/FlowLayoutTests.swift")
        self.assertEqual((got["level"], got["mac"], got["matrix"]), ("small", "FlowLayoutTests", "[]"))
        self.assertEqual(tl.expected(got), ["docs", "mac"])
        got = select("App/UITests/InstantUITests.swift")
        self.assertEqual((got["level"], got["mac"], groups(got)), ("small", "", ["speed"]))
        self.assertEqual(tl.expected(got), ["docs", "ui"])
        got = select("TodoCore/Tests/TodoCoreTests/OfficeTests.swift")
        self.assertEqual((got["level"], got["core"], got["mac"]), ("small", "true", ""))
        got = select("TodoRunner/Tests/TodoRunnerTests/DateRuleTests.swift")
        self.assertEqual((got["level"], got["runner"], tl.expected(got)), ("small", "true", ["docs", "runner"]))

    def test_office_runs_its_end_to_end_test(self):
        got = select("App/Shared/OfficeView.swift")
        self.assertEqual((got["level"], got["office"]), ("small", "true"))

    def test_hand_picked_iphone_areas(self):
        got = tl.manual("chat speed")
        self.assertEqual((got["level"], got["mac"], groups(got)), ("small", "", ["chat", "speed"]))
        self.assertEqual(tl.expected(got), ["docs", "ui"])
        with self.assertRaises(SystemExit):
            tl.manual("nonsense")


class Gate(unittest.TestCase):
    def needs(self, outputs, **results):
        needs = {job: {"result": "skipped", "outputs": {}} for job in tl.JOBS}
        needs["level"] = {"result": "success", "outputs": outputs}
        for job in tl.expected(outputs):
            needs[job] = {"result": "success"}
        needs.update({job: {"result": result} for job, result in results.items()})
        return needs

    def test_skipped_on_purpose_is_fine(self):
        for paths in (["README.md"], ["App/Tests/FlowLayoutTests.swift"], ["project.yml"]):
            self.assertEqual(tl.gate(self.needs(select(*paths))), [], paths)

    def test_required_jobs_must_succeed(self):
        for result in ("failure", "cancelled", "skipped"):
            self.assertEqual(len(tl.gate(self.needs(select("project.yml"), mac=result))), 1, result)

    def test_a_failed_or_cancelled_extra_job_is_not_green(self):
        self.assertTrue(tl.gate(self.needs(select("README.md"), ui="failure")))
        self.assertTrue(tl.gate(self.needs(select("README.md"), mac="cancelled")))

    def test_failed_selection_is_not_green(self):
        needs = self.needs(select("project.yml"))
        needs["level"] = {"result": "failure", "outputs": {}}
        self.assertTrue(tl.gate(needs))


class Nightly(unittest.TestCase):
    def test_only_without_a_green_full_run(self):
        green = [{"name": "test-scope (full)", "conclusion": "success"}]
        self.assertTrue(tl.has_full_run([green]))
        self.assertFalse(tl.has_full_run([]))
        self.assertFalse(tl.has_full_run([[{"name": "test-scope (small)", "conclusion": "success"}]]))
        self.assertFalse(tl.has_full_run([[{"name": "test-scope (full)", "conclusion": "failure"}]]))


class Docs(unittest.TestCase):
    def problems(self, text):
        with tempfile.TemporaryDirectory() as folder:
            root = pathlib.Path(folder)
            (root / "docs").mkdir()
            (root / "docs/there.md").write_text("x")
            (root / "docs/a.md").write_text(text)
            return tl.docs_problems(["docs/a.md", "docs/deleted.md"], root)

    def test_links_and_secrets(self):
        self.assertEqual(self.problems("[a](there.md#x) [b](https://example.org/x) [c](#here)"), [])
        self.assertIn("missing.md", self.problems("[a](missing.md)")[0])
        self.assertTrue(self.problems("-----BEGIN " + "PRIVATE KEY-----"))
        self.assertTrue(self.problems("token ghp_" + "a" * 36))


class Workflow(unittest.TestCase):
    def test_every_job_exists_and_the_gate_is_named(self):
        workflow = (ROOT / ".github/workflows/tests.yml").read_text()
        self.assertIn("name: test-scope (${{", workflow)
        for job in tl.JOBS:
            self.assertRegex(workflow, rf"(?m)^  {job}:$")
        gate = workflow.split("\n  gate:\n")[1].split("\n  report:\n")[0]
        self.assertIn(f"needs: [{', '.join(tl.JOBS)}]", gate)

    def test_the_nightly_run_is_scheduled_and_reports(self):
        nightly = (ROOT / ".github/workflows/nightly.yml").read_text()
        for needed in ("schedule:", "- cron:", "workflow_dispatch:", "scripts/test_level.py nightly"):
            self.assertIn(needed, nightly)
        workflow = (ROOT / ".github/workflows/tests.yml").read_text()
        self.assertIn("scripts/ci-nightly-report.sh", workflow)


if __name__ == "__main__":
    unittest.main()
