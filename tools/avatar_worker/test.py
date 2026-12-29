"""Exercise the exported desktop pack with the matching Godot editor and native addons."""
from contextlib import contextmanager
import os
import re
from pathlib import Path
import subprocess
import sys
import tempfile
import time

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
OUT = ROOT / "exports/desktop_avatars"


@contextmanager
def fixture(reject, delay=False):
    args = ["node", HERE / "fixture.mjs"]
    if reject:
        args.append("--reject")
    if delay:
        args.append("--delay")
    server = subprocess.Popen(args, stdout=subprocess.PIPE, text=True)
    try:
        assert server.stdout.readline().strip() == "READY"
        yield server
    finally:
        server.terminate()
        server.wait(timeout=5)


def command(profile, mode, script):
    env = dict(os.environ, XDG_DATA_HOME=str(profile),
               GENERICXR_TEST_PROFILE=str(profile / "godot/app_userdata/Generic XR World"))
    cmd = [os.environ.get("GODOT", "godot4"), "--headless", "--xr-mode", "off",
           "--max-fps", "60", "--audio-driver", "Dummy", "--main-pack", OUT / "client/GenericXR.pck",
           "--script", HERE / script, "--", mode]
    return dict(args=cmd, cwd=profile, env=env)


def run(profile, mode):
    result = subprocess.run(**command(profile, mode, "download_test.gd"), capture_output=True, text=True, timeout=390)
    log = result.stdout + result.stderr
    if (result.returncode or "PASS desktop downloads " + mode not in log or
            any(msg in log for msg in ("SCRIPT ERROR", "Error loading extension", "Failed loading resource"))):
        raise RuntimeError(log)
    print("PASS", mode, flush=True)


def pair(profile, guest, mode):
    log = profile / "host.log"
    with log.open("w") as output:
        server = command(profile, "host", "remote_test.gd")
        server["args"].append(mode)
        host = subprocess.Popen(**server,
                                stdout=output, stderr=subprocess.STDOUT)
        try:
            for _ in range(200):
                port = re.search(r"READY host ([0-9]+)", log.read_text())
                if port:
                    break
                if host.poll() is not None:
                    raise RuntimeError(log.read_text())
                time.sleep(0.1)
            else:
                raise TimeoutError(log.read_text())
            client = command(guest, mode, "remote_test.gd")
            client["args"].append(port[1])
            result = subprocess.run(**client,
                                    capture_output=True, text=True, timeout=35)
            text = result.stdout + result.stderr
            if result.returncode or "SCRIPT ERROR" in text or "PASS remote " + mode not in text:
                raise RuntimeError(text + log.read_text())
            if host.wait(timeout=10) or "PASS remote host" not in log.read_text() or "SCRIPT ERROR" in log.read_text():
                raise RuntimeError(log.read_text())
            print("PASS remote", mode, flush=True)
        finally:
            if host.poll() is None:
                host.kill()
                host.wait()


def setup(profile):
    # Running in the project directory would expose unpacked source avatars to Godot.
    (profile / "addons").mkdir(parents=True)
    for addon in ["steam_spatial", "twovoip", "webrtc"]:
        (profile / "addons" / addon).symlink_to(ROOT / "addons" / addon, target_is_directory=True)
    return profile


for avatar in ("Test-Kun", "TaliVali"):
    os.environ["GENERICXR_TEST_AVATAR"] = avatar
    print("Testing", avatar, flush=True)
    with tempfile.TemporaryDirectory(dir=OUT) as tmp:
        profile = setup(Path(tmp))
        if "--live" in sys.argv:
            run(profile, "online")
        else:
            with fixture(True):
                run(profile, "reject")
            with fixture(False):
                run(profile, "online")
        run(profile, "offline")

        if "--live" in sys.argv:
            guest = setup(profile / "live")
            pair(profile, guest, "live")
        else:
            run(setup(profile / "unavailable"), "unavailable")
            with fixture(False):
                for mode in ("saved", "cancel", "supersede"):
                    run(setup(profile / mode), mode)
            for mode in ("reject", "switch", "disconnect", "shared"):
                guest = setup(profile / mode)
                with fixture(mode == "reject", delay=True) as server:
                    pair(profile, guest, mode)
                assert len(server.stdout.readlines()) == 1
        pair(profile, guest, "cached")
