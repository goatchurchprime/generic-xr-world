"""Run an asymmetric desktop join, switch and reconnect over loopback ENet."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import time

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
PRIVATE, AVATAR, CACHE = sys.argv[1:]
PUBLIC = ROOT / "exports/desktop_avatars/client/GenericXR.pck"
assert AVATAR.isidentifier()


def start(work, role, pack, log):
    profile = work / role
    data = profile / "godot/app_userdata/Generic XR World"
    if not profile.exists():
        (profile / "addons").mkdir(parents=True)
        for addon in ["steam_spatial", "twovoip", "webrtc"]:
            (profile / "addons" / addon).symlink_to(ROOT / "addons" / addon, target_is_directory=True)
        (data / "avatar_packs").mkdir(parents=True)
        for entry in json.loads((HERE / "packs.json").read_text()):
            shutil.copyfile(Path(CACHE) / (entry["sha256"] + ".pck"),
                            data / "avatar_packs" / (entry["sha256"] + ".pck"))
        if role == "host":
            (data / "avatar.cfg").write_text(f'[player]\nname="Host"\navatar="{AVATAR}"\n')
    env = dict(os.environ, XDG_DATA_HOME=str(profile), GENERICXR_TEST_PROFILE=str(data))
    cmd = [os.environ.get("GODOT", "godot4"), "--main-pack", Path(pack).resolve(),
           "--headless", "--xr-mode", "off", "--audio-driver", "Dummy", "--max-fps", "60",
           "--script", HERE / "fallback_test.gd", "--", role, "34536", AVATAR]
    with log.open("w") as output:
        return subprocess.Popen(cmd, cwd=profile, env=env, stdout=output, stderr=subprocess.STDOUT)


def check(process, log, marker):
    try:
        result = process.wait(timeout=25)
    finally:
        if process.poll() is None:
            process.kill()
            process.wait()
    text = log.read_text()
    if result or marker not in text or "SCRIPT ERROR" in text:
        raise RuntimeError(text)
    print(*(line for line in text.splitlines() if line.startswith(("PASS", "Host step"))), sep="\n")


with tempfile.TemporaryDirectory() as tmp:
    work = Path(tmp)
    host_log = work / "host.log"
    host = start(work, "host", PRIVATE, host_log)
    try:
        for _ in range(150):
            if "READY private host" in host_log.read_text():
                break
            if host.poll() is not None:
                raise RuntimeError(host_log.read_text())
            time.sleep(0.1)
        else:
            raise TimeoutError(host_log.read_text())
        for _ in range(2):
            log = work / "join.log"
            check(start(work, "join", PUBLIC, log), log, "PASS remote camera, controllers, name and audio 3")
        check(host, host_log, "PASS connection 2")
    finally:
        if host.poll() is None:
            host.kill()
            host.wait()
