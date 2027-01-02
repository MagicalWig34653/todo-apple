#!/usr/bin/env python3
"""Runs the test calls of one iOS UI group (ci-areas.py) on a GitHub Mac.

    RUNS=<json> OUT=<dir> ci-ui-run.py

Every call of scripts/ui-tests.sh gets its own booted simulator. A red call does not stop the next one; the exit
code is 1 if any call failed. The result of each call is appended to $GITHUB_STEP_SUMMARY.
"""
import json
import math
import os
import pathlib
import plistlib
import re
import shutil
import signal
import subprocess
import sys
import threading
import time

DEFAULT_SCRIPT = "scripts/ui-tests.sh"
# xcodebuild can hang after a red test; one such call must not use up the whole job.
CALL_LIMIT = 120 * 60
# Such a hang prints nothing more, while a working call of ui-tests.sh was never silent for more than four minutes. A test
# without a longer allowance is ended by xcodebuild after 15 minutes, with a message.
SILENCE_LIMIT = 20 * 60

# Services of the simulated iPhone that neither the app nor a test here uses (health, home, maps, music, mail, news, watch,
# Siri's speech, widgets, search, wallpaper, photo analysis, ...). A GitHub Mac has 7 GB and three cores; with all of them
# running, every boot took four to seven minutes. The list comes from CarbStock, without the services our tests need:
# accessibility audit, push and focus, calls, share sheet, Photos, Safari's bookmarks, shortcuts and passkeys.
UNUSED_SERVICES = """
accessibility.heard activityawardsd activitysharingd amsaccountsd amsengagementd amsondevicestoraged announced ap.adprivacyd
ap.promotedcontentd appstorecomponentsd appstored assetsubscriptiond assistant_cdmd avatarsd bookdatastored businessservicesd
calaccessd carkitd chronod ClipServices.clipserviced cmfsyncagent commandandcontrol corespeechd dataaccess.dataaccessd
diagnosticextensionsd dmd email.maild exchangesyncd familycircled FamilyControlsAgent familynotification fileindexerd financed
findmy.findmylocated finhealthd fitcore fitcore.session fitnesscoachingd fitnessintelligenced generativeexperiencesd geoanalyticsd
geod healthappd healthcontentd healtheventsd healthrecordsd homed homeeventsd hybridsearchd icloudmailagent imageplaygroundd
imcore.imtransferagent ind intelligencecontextd intelligenceflowd intelligencetasksd itunescloudd itunesstored
knowledgeconstructiond liveactivitiesd MapKit.SnapshotService maps.destinationd Maps.geocorrectiond Maps.mapspushd
Maps.mapssyncd mediaanalysisd mediaanalysisd.service mediastream.mstreamd merchantd mlhostd modelcatalogd modelmanagerd musicd
nanobackupd navd newsd parsec-fbf parsecd passd photoanalysisd photosface PosterBoard proactiveeventtrackerd purplebuddy.budd
remindd replicatord routined SafariBookmarksSyncAgent safetycheckd ScreenTimeAgent ScreenTimeSettingsAgent searchd sensorkitd
shazamd shazameventsd siri.context.service siriinferenced siriknowledged sirittsd sociallayerd speechmaintenanced
spotlightknowledged spotlightknowledged.updater StatusKitAgent stickersd synapse.contentlinkingd textunderstandingd tipsd
translationd triald tvremoted UsageTrackingAgent ValidUpdater videosubscriptionsd voicebankingd wcd weatherd
""".split()
STATE = pathlib.Path("/private/var/tmp")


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
        names = [f"{name}/{test}" if test else name for name in names for test in
                 ([""] if "/" in name else re.findall(r"func (test\w+)\(", (ui_tests / f"{name}.swift").read_text()))]
        return [([script, f"-only-testing:Todo-iOS-UITests/{name}"], env) for name in names]
    return [([script, *(f"-only-testing:Todo-iOS-UITests/{name}" for name in names)], env)]


def bounded(command, env, limit=CALL_LIMIT, silence=math.inf):
    """Exit code of one call; a call over its limit, or silent for too long, is ended with everything it started and counts as red."""
    process = subprocess.Popen(command, env=env, start_new_session=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    start = time.monotonic()
    seen = [start]

    def copy():
        for chunk in iter(lambda: os.read(process.stdout.fileno(), 65536), b""):
            seen[0] = time.monotonic()
            sys.stdout.buffer.write(chunk)
            sys.stdout.buffer.flush()

    reader = threading.Thread(target=copy, daemon=True)
    reader.start()
    while (left := min(start + limit, seen[0] + silence) - time.monotonic()) > 0:
        try:
            code = process.wait(left)
        except subprocess.TimeoutExpired:
            continue
        reader.join(10)  # not for ever: something the call left behind may still hold the pipe
        return code
    why = f"over {limit / 60:.0f} min" if time.monotonic() >= start + limit else f"silent for {silence / 60:.0f} min"
    print(f"::error::call {why}, ended: {' '.join(command)}", flush=True)
    for stop in (signal.SIGTERM, signal.SIGKILL):
        try:
            os.killpg(process.pid, stop)
        except ProcessLookupError:
            break
        try:
            process.wait(60)
            break
        except subprocess.TimeoutExpired:
            pass
    return 124


def simctl(*args):
    # The time limit is for a boot that never ends, e.g. because iOS waits for one of UNUSED_SERVICES.
    return subprocess.run(["xcrun", "simctl", *args], check=True, capture_output=True, text=True, timeout=900).stdout.strip()


class Simulators:
    """One booted throw-away simulator per test call.

    With several calls in a job, one template pays the first boot of a new device once and every call gets a clone of it,
    which is as empty as a new device.
    """

    def __init__(self, calls_in_job, run=simctl):
        self.run, self.shared, self.template = run, calls_in_job > 1, ""

    def create(self, name):
        return self.run("create", name, os.environ["TODO_UITEST_TYPE"], os.environ["TODO_UITEST_RUNTIME"])

    @staticmethod
    def state(udid):
        """Folder of the launchd of this simulator; it belongs to the udid, so a clone starts without it."""
        return STATE / f"com.apple.CoreSimulator.SimDevice.{udid}"

    def boot(self, udid):
        # Written before the boot, so the services never start (`simctl boot --disabledJob` has no effect with Xcode 27.3).
        self.state(udid).mkdir(mode=0o700, exist_ok=True)
        (self.state(udid) / "disabled.plist").write_bytes(
            plistlib.dumps({f"com.apple.{name}": True for name in UNUSED_SERVICES}))
        start = time.monotonic()
        # The test runner fails to initialize on a simulator that is still booting.
        self.run("bootstatus", udid, "-b")
        try:
            off = self.run("spawn", udid, "launchctl", "print-disabled", "user/foreground").count("=> disabled")
        except subprocess.CalledProcessError:
            off = "?"  # only slower
        print(f"simulator booted in {time.monotonic() - start:.0f} s, {off} of {len(UNUSED_SERVICES)} unused services off", flush=True)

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
            except subprocess.SubprocessError as error:
                print(f"simctl {action} {udid} failed: {error.stderr}", flush=True)
        shutil.rmtree(self.state(udid), ignore_errors=True)

    def close(self):
        if self.template:
            self.run("delete", self.template)
            shutil.rmtree(self.state(self.template), ignore_errors=True)


def main():
    out = os.environ["OUT"]
    base = {**os.environ, "TODO_TOUR_OUT": out, "TEST_RUNNER_TODO_TOUR_OUT": out,
            "TODO_ASSIGN_OUT": out, "TODO_ACCOUNTS_OUT": out, "TODO_SELECTION_OUT": out}
    planned = [(run, command, env) for run in json.loads(os.environ["RUNS"])
               for command, env in calls(run, pathlib.Path("App/UITests"))]
    devices = Simulators(sum(command[0] == DEFAULT_SCRIPT for _, command, _ in planned))
    results = []
    for run, command, env in planned:
        label = " ".join(arg.removeprefix("-only-testing:Todo-iOS-UITests/") for arg in command[1:]) or run["tests"]
        print(f"::group::{label}", flush=True)
        sim = devices.take() if command[0] == DEFAULT_SCRIPT else ""
        # The other scripts write xcodebuild's output to a file, so their silence says nothing.
        code = bounded(command, {**base, **env, **({"TODO_UITEST_DEVICE": sim} if sim else {})},
                       silence=SILENCE_LIMIT if sim else math.inf)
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
