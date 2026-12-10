#!/usr/bin/env python3
"""Round trip through the actual two app executables, without creating any windows."""
import argparse
import base64
import datetime
import json
from pathlib import Path
import plistlib
import subprocess
import tempfile
import time

TEAM = "J2DU2P47XW"
GROUP = TEAM + ".todo.ipctest"


def checked_executable(bundle, identifier, sandboxed):
    info = plistlib.loads((bundle / "Contents/Info.plist").read_bytes())
    if info["CFBundleIdentifier"] != identifier or info.get("WatchdogAppGroup") != GROUP:
        raise ValueError(f"{bundle}: expected the isolated test bundle and app group")
    subprocess.run(["codesign", "--verify", "--strict", str(bundle)], check=True)
    identity = subprocess.run(
        ["codesign", "-dv", str(bundle)], capture_output=True, text=True, check=True
    ).stderr
    if f"TeamIdentifier={TEAM}" not in identity.splitlines():
        raise ValueError(f"{bundle}: genuine same-team signature required")
    entitlements = plistlib.loads(subprocess.check_output(
        ["codesign", "-d", "--entitlements", "-", "--xml", str(bundle)], stderr=subprocess.DEVNULL
    ))
    if (entitlements.get("com.apple.security.app-sandbox", False) != sandboxed
            or entitlements.get("com.apple.security.application-groups") != [GROUP]):
        raise ValueError(f"{bundle}: unexpected sandbox or app group entitlements")
    return bundle / "Contents/MacOS" / info["CFBundleExecutable"]


def fixture(path, timestamp, disk):
    payload = {
        "zeit": datetime.datetime.fromtimestamp(timestamp, datetime.timezone.utc).isoformat(),
        "claude_ampel": "gruen", "claude_frei_fuer_brain": 1, "claude_nutzbare_konten": [],
        "codex": {"freigabe": True}, "platte_ampel": disk, "platte_frei_gb": 60,
    }
    pending = path.with_suffix(".tmp")
    pending.write_text(json.dumps(payload))
    pending.replace(path)


def request(todo, command, *args):
    return subprocess.run(
        [str(todo), "--watchdog-probe", command, *map(str, args)],
        capture_output=True, text=True, timeout=8,
    )


def expect(result, expected):
    if (result.returncode, result.stdout.strip()) != (0, expected):
        raise AssertionError(
            f"expected {expected!r}, got exit {result.returncode}: "
            f"{result.stdout.strip()} {result.stderr.strip()}"
        )
    print(result.stdout.strip(), flush=True)


def save_images(result, images, scheme, states):
    if result.returncode != 0:
        raise AssertionError(f"offscreen render failed: {result.stderr}")
    frames = result.stdout.splitlines()
    if len(frames) != len(states):
        raise AssertionError(f"offscreen render expected {len(states)} frames, got {len(frames)}")
    images.mkdir(parents=True, exist_ok=True)
    for state, frame in zip(states, frames):
        png = base64.b64decode(frame, validate=True)
        if not png.startswith(b"\x89PNG\r\n\x1a\n"):
            raise AssertionError(f"{state}: app did not return a PNG")
        (images / f"{scheme}-{state}.png").write_bytes(png)


def capture(todo, status, first, second, images):
    for scheme in ("light", "dark"):
        fixture(status, first, "gruen")
        expect(request(todo, "refresh", status), f"green {first}")
        fixture(status, second, "rot")
        save_images(request(todo, "capture", status, scheme), images, scheme, ("before", "loading", "after"))


def exchange(todo, watchdog, status, first, second, images=None):
    with subprocess.Popen(
        [str(watchdog), "--watchdog-probe", str(status)], stdout=subprocess.DEVNULL
    ) as listener:
        try:
            until = time.monotonic() + 10
            while True:
                result = request(todo, "status", status)
                if result.returncode == 0:
                    expect(result, f"green {first}")
                    break
                if listener.poll() is not None or time.monotonic() >= until:
                    raise AssertionError(
                        f"watchdog did not answer; server exit {listener.poll()}, "
                        f"client exit {result.returncode}: {result.stdout} {result.stderr}"
                    )
                time.sleep(0.15)
            fixture(status, second, "rot")
            # The stock status remains until the command reaches the other process.
            expect(request(todo, "status", status), f"green {first}")
            expect(request(todo, "refresh", status), f"red {second}")
            expect(request(todo, "status", status), f"red {second}")
            stale = first - 3600
            fixture(status, stale, "gruen")
            expect(request(todo, "refresh", status), f"unknown {stale}")
            if images:
                capture(todo, status, first, second, images)
        finally:
            if listener.poll() is None:
                listener.terminate()
                listener.wait(timeout=5)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("todo", type=Path)
    parser.add_argument("watchdog", type=Path)
    parser.add_argument("--images", type=Path)
    args = parser.parse_args()
    todo = checked_executable(args.todo.resolve(), "de.linolaske.todo.ipctest", True)
    watchdog = checked_executable(args.watchdog.resolve(), "de.linolaske.waechter.ipctest", False)
    second = int(time.time()) - 2
    first = second - 120
    # In the user's home but outside both app containers and outside TCC-protected folders.
    with tempfile.TemporaryDirectory(prefix=".todolino-ipctest-", dir=Path.home()) as scratch:
        status = Path(scratch) / "fixture.json"
        fixture(status, first, "gruen")
        exchange(todo, watchdog, status, first, second, args.images)
        unavailable = request(todo, "status", status)
        if (unavailable.returncode, unavailable.stdout.strip()) != (75, "unavailable"):
            raise AssertionError(f"stopped watchdog should be unavailable: {unavailable}")
        print("unavailable after watchdog exits", flush=True)
        if args.images:
            for scheme in ("light", "dark"):
                save_images(request(todo, "capture-unavailable", status, scheme), args.images, scheme, ("unavailable",))
        fixture(status, first, "gruen")
        exchange(todo, watchdog, status, first, second)
        if args.images:
            print("Panel settles on success, unchanged status, cancellation and unavailable watcher", flush=True)
        print("PASS: signed sandbox, live status, acknowledged refresh, stale status, unavailable, restart")


if __name__ == "__main__":
    main()
