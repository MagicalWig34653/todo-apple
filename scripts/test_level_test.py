#!/usr/bin/env python3
"""Tests for the selection of the three test levels (scripts/test_level.py): python3 -I scripts/test_level_test.py"""
import importlib.util
import pathlib
import re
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


def runs(outputs):
    """{group: the test names of each call} of the selected iPhone jobs."""
    return {job["group"]: [run["tests"] for run in tl.json.loads(job["runs"])]
            for job in tl.json.loads(outputs["matrix"])}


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

    def test_nightly_and_unreadable_changes_run_everything(self):
        for got in (select(), event("workflow_dispatch", "refs/heads/main")):
            self.assertEqual((got["level"], got["overview"]), ("full", "true"))
            self.assertIn("speed", groups(got))
            self.assertNotIn("overview", groups(got))  # it has its own two jobs

    def test_small_screen_change_runs_only_the_tests_of_that_screen(self):
        # Stage 2 (card 670699E0): before a merge only the tests of the changed screen, not its whole areas.
        got = select("App/Shared/PhoneForYou.swift", "docs/STATUS.md")
        self.assertEqual((got["level"], got["overview"]), ("small", "false"))
        self.assertEqual(runs(got), {"for-you": ["PhoneForYouUITests GeruestUITests/testForYouUsesTheNamesOfThePWA"]})

    def test_a_screen_compiled_only_for_the_iphone_takes_no_mac_tests(self):
        for path in ("App/Shared/PhoneForYou.swift", "App/Shared/PhoneCallView.swift", "App/Shared/PhoneEntry.swift"):
            self.assertEqual(select(path)["mac"], "", path)
        # Partly compiled for the Mac: its tests stay.
        self.assertNotEqual(select("App/Shared/CallLogViews.swift")["mac"], "")
        self.assertNotEqual(select("App/Shared/BrainView.swift")["mac"], "")

    def test_two_screens_and_a_changed_test_add_up(self):
        got = select("App/Shared/BrainView.swift", "App/Shared/PhoneEntry.swift", "App/UITests/InstantUITests.swift")
        self.assertEqual(runs(got), {"for-you": ["PhoneEntryUITests"], "system": ["BrainUITests"],
                                     "speed": ["InstantUITests"]})

    def test_a_screen_without_tests_of_its_own_keeps_its_whole_areas(self):
        got = select("App/Shared/BrainView.swift", "App/Shared/ForMeSection.swift")
        self.assertEqual(groups(got), ["pairs", "for-you", "chat", "main", "system"])
        self.assertIn("PipelineUITests", " ".join(runs(got)["system"]))

    def test_the_full_level_and_started_runs_keep_whole_areas(self):
        got = select("App/Shared/PhoneForYou.swift", "project.yml")
        self.assertEqual(got["level"], "full")
        self.assertIn("main", groups(got))
        nightly = runs(event("workflow_dispatch", "refs/heads/main"))
        whole = {g["group"]: [run["tests"] for run in g["runs"]] for g in tl.areas.GROUPS if g["group"] != "overview"}
        self.assertEqual({group: len(tests) for group, tests in nightly.items()},
                         {group: len(tests) for group, tests in whole.items()})
        self.assertIn("PhoneForYouUITests GeruestUITests TabSwitchUITests PhoneEntryUITests PushNavigationUITests",
                      nightly["for-you"])

    def test_small_feature_change_runs_only_its_area(self):
        got = select("App/Shared/BrainView.swift", "docs/STATUS.md")
        self.assertEqual((got["level"], got["core"], got["runner"], got["office"], got["overview"]),
                         ("small", "false", "false", "false", "false"))
        self.assertEqual(got["mac"], "all")  # no Mac test class of its own: the app still has to build and pass
        self.assertEqual(runs(got), {"system": ["BrainUITests"]})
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


MAC_JOBS = {"mac", "runner", "office", "overview", "ui"}


def event(name, ref, *paths, wanted=None):
    return tl.event_outputs(name, ref, list(paths), wanted)


class Bundling(unittest.TestCase):
    """Macs only for started runs (a bundle, the night, a release, by hand); pushes and pull requests never."""

    def test_a_working_branch_push_takes_no_mac(self):
        for path in ("project.yml", "App/Shared/LoginView.swift", "somewhere/new.thing", "App/Shared/BrainView.swift",
                     "App/Tests/FlowLayoutTests.swift"):
            got = event("push", "refs/heads/brain/x", path)
            self.assertFalse(MAC_JOBS & set(tl.expected(got)), path)
            self.assertEqual((got["core"], got["mac"], got["matrix"]), ("false", "", "[]"), path)
            # The Mac tests are still owed, so the run must not pose as the verdict.
            self.assertEqual(got["check"], "linux-check", path)

    def test_the_level_is_still_named_and_full_keeps_its_linux_tests(self):
        got = event("push", "refs/heads/brain/x", "project.yml")
        self.assertEqual((got["level"], tl.expected(got)), ("full", ["docs", "scripts"]))

    def test_a_change_without_mac_tests_is_judged_on_the_working_branch(self):
        got = event("push", "refs/heads/brain/x", "README.md")
        self.assertEqual((got["level"], got["check"], tl.expected(got)), ("docs", "test-scope", ["docs"]))

    def test_a_bundle_push_or_pull_request_takes_no_mac(self):
        for name, ref in (("push", "refs/heads/bundle/2026-12-26-1"), ("pull_request", "refs/pull/1/merge")):
            got = event(name, ref, "project.yml")
            self.assertFalse(MAC_JOBS & set(tl.expected(got)), name)
            self.assertEqual(got["check"], "linux-check", name)

    def test_a_started_bundle_run_runs_what_the_level_needs(self):
        got = event("workflow_dispatch", "refs/heads/bundle/2026-12-26-1", "project.yml")
        self.assertEqual((got["level"], got["check"]), ("full", "test-scope"))
        self.assertTrue({"mac", "runner", "office", "ui"} <= set(tl.expected(got)))
        got = event("workflow_dispatch", "refs/heads/bundle/2026-12-26-1", "App/Shared/BrainView.swift")
        self.assertEqual((got["level"], got["check"], tl.expected(got)), ("small", "test-scope", ["docs", "mac", "ui"]))

    def test_a_bundle_without_changes_takes_no_mac(self):
        got = event("workflow_dispatch", "refs/heads/bundle/2026-12-27-1")
        self.assertEqual((got["level"], tl.expected(got)), ("docs", ["docs"]))

    def test_a_started_run_takes_everything_or_the_named_areas(self):
        got = event("workflow_dispatch", "refs/heads/main")
        self.assertEqual((got["level"], got["check"]), ("full", "test-scope"))
        got = event("workflow_dispatch", "refs/heads/main", wanted="speed")
        self.assertEqual((got["level"], got["check"], groups(got)), ("small", "test-scope", ["speed"]))


class VerdictName(unittest.TestCase):
    """`test-scope (full)` counts as release proof, so only a run that takes every iPhone area may carry it."""

    def test_a_bundle_with_only_the_changed_areas_is_not_named_full(self):
        got = event("workflow_dispatch", "refs/heads/bundle/x", ".github/workflows/tests.yml")
        self.assertEqual((got["level"], got["scope"]), ("full", "small"))

    def test_a_run_with_every_area_is_named_full(self):
        got = event("workflow_dispatch", "refs/heads/main")
        self.assertEqual((got["level"], got["scope"]), ("full", "full"))

    def test_docs_and_small_keep_their_name(self):
        self.assertEqual(select("README.md")["scope"], "docs")
        self.assertEqual(select("TodoRunner/Tests/TodoRunnerTests/DateRuleTests.swift")["scope"], "small")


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
    def test_only_for_commits_without_a_full_run(self):
        def run(name, conclusion):
            return [{"name": name, "conclusion": conclusion}]

        self.assertTrue(tl.has_full_run([run("test-scope (full)", "success")]))
        # Red is reported in an issue; without a new commit the next night adds nothing.
        self.assertTrue(tl.has_full_run([run("test-scope (full)", "failure")]))
        self.assertFalse(tl.has_full_run([]))
        self.assertFalse(tl.has_full_run([run("test-scope (full)", "cancelled")]))
        self.assertFalse(tl.has_full_run([run("test-scope (small)", "success")]))
        self.assertFalse(tl.has_full_run([run("linux-check (full)", "success")]))

    def test_a_bundle_run_does_not_replace_the_nightly_run(self):
        # A bundle run takes only the changed iPhone areas, even when main is fast-forwarded to its commit.
        self.assertIn("event=workflow_dispatch", tl.full_runs_query("o/r", "abc"))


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


def workflows():
    return {f.name: f.read_text() for f in sorted((ROOT / ".github/workflows").glob("*.yml"))}


def triggers(text):
    """{event: its indented settings} of the `on:` block."""
    block = re.search(r"(?m)^on:\n((?:[ \t].*\n|\n)+)", text)[1]
    return {m[1]: m[2] for m in re.finditer(r"(?m)^  (\w+):.*\n((?:    .*\n)*)", block)}


def jobs(text):
    body = text.split("\njobs:\n")[1]
    return {m[1]: m[2] for m in re.finditer(r"(?ms)^  ([\w-]+):\n(.*?)(?=^  [\w-]+:\n|\Z)", body)}


def takes_mac(job):
    return "runs-on: ubuntu" not in job


class Workflow(unittest.TestCase):
    def test_every_job_exists_and_the_gate_is_named(self):
        text = workflows()["tests.yml"]
        self.assertIn("name: ${{ needs.level.outputs.check || 'test-scope' }} (${{ needs.level.outputs.scope || 'unknown' }})", text)
        for job in tl.JOBS:
            self.assertIn(job, jobs(text))
        self.assertIn(f"needs: [{', '.join(tl.JOBS)}]", jobs(text)["gate"])

    def test_only_one_workflow_answers_a_push_or_pull_request(self):
        found = {name: triggers(text) for name, text in workflows().items()}
        self.assertEqual([n for n, on in found.items() if "push" in on], ["tests.yml"])
        self.assertEqual([n for n, on in found.items() if {"pull_request", "pull_request_target"} & set(on)], ["tests.yml"])
        self.assertNotIn("pull_request_target", found["tests.yml"])
        # Own branches are checked by their push; the pull request event is for forks only.
        self.assertIn("head.repo.full_name != github.repository", jobs(workflows()["tests.yml"])["level"])
        # Every branch but main: one Linux check per push.
        self.assertEqual(found["tests.yml"]["push"].split(), ["branches-ignore:", "[main]"])

    def test_macs_only_behind_the_level_or_by_hand(self):
        for name, text in workflows().items():
            macs = {job: body for job, body in jobs(text).items() if takes_mac(body)}
            if name == "tests.yml":
                self.assertEqual(set(macs), MAC_JOBS)
                for job, body in macs.items():
                    self.assertRegex(body, r"(?m)^    if: needs\.level\.outputs\.", job)
            elif macs:
                self.assertEqual(list(triggers(text)), ["workflow_dispatch"], name)

    def test_started_runs_are_never_cancelled(self):
        block = workflows()["tests.yml"].split("\nconcurrency:\n")[1].split("\njobs:")[0]
        self.assertIn("format('mac-manual-{0}', github.ref)", block)
        self.assertIn("cancel-in-progress: ${{ github.event_name != 'workflow_dispatch' }}", block)
        for name, other in workflows().items():
            if name != "tests.yml" and any(takes_mac(body) for body in jobs(other).values()):
                self.assertIn("cancel-in-progress: false", other, name)

    def test_the_selection_sees_main(self):
        # `x && 0 || 2` is always 2 in a workflow expression, so the depth is written out.
        for job in ("level", "docs"):
            self.assertIn("fetch-depth: 0\n", jobs(workflows()["tests.yml"])[job])

    def test_the_nightly_run_is_started_by_the_queue_and_reports(self):
        nightly = workflows()["nightly.yml"]
        for needed in ("workflow_dispatch:", "scripts/test_level.py nightly"):
            self.assertIn(needed, nightly)
        self.assertNotIn("schedule:", nightly)   # the shared queue starts the nights one after another
        self.assertIn("scripts/ci-nightly-report.sh", workflows()["tests.yml"])


if __name__ == "__main__":
    unittest.main()
