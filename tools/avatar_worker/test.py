"""Exercise the exported desktop pack with the matching Godot editor and native addons."""
from contextlib import contextmanager
import os
from pathlib import Path
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
OUT = ROOT / "exports/desktop_avatars"


@contextmanager
def fixture(reject):
    args = ["node", HERE / "fixture.mjs"]
    if reject:
        args.append("--reject")
    server = subprocess.Popen(args, stdout=subprocess.PIPE, text=True)
    try:
        assert server.stdout.readline().strip() == "READY"
        yield
    finally:
        server.terminate()
        server.wait(timeout=5)


def run(profile, mode):
    env = dict(os.environ, XDG_DATA_HOME=str(profile),
               GENERICXR_TEST_PROFILE=str(profile / "godot/app_userdata/Generic XR World"))
    cmd = [os.environ.get("GODOT", "godot4"), "--headless", "--xr-mode", "off",
           "--max-fps", "60", "--audio-driver", "Dummy", "--main-pack", OUT / "client/GenericXR.pck",
           "--script", HERE / "download_test.gd", "--", mode]
    result = subprocess.run(cmd, cwd=profile, env=env, capture_output=True, text=True, timeout=390)
    log = result.stdout + result.stderr
    if (result.returncode or "PASS desktop downloads " + mode not in log or
            any(msg in log for msg in ("SCRIPT ERROR", "Error loading extension", "Failed loading resource"))):
        raise RuntimeError(log)
    print("PASS", mode, flush=True)


with tempfile.TemporaryDirectory(dir=OUT) as tmp:
    profile = Path(tmp)
    # Running in the project directory would expose unpacked source avatars to Godot.
    (profile / "addons").mkdir()
    for addon in ["steam_spatial", "twovoip", "webrtc"]:
        (profile / "addons" / addon).symlink_to(ROOT / "addons" / addon, target_is_directory=True)
    if "--live" in sys.argv:
        run(profile, "online")
    else:
        with fixture(True):
            run(profile, "reject")
        with fixture(False):
            run(profile, "online")
    run(profile, "offline")
