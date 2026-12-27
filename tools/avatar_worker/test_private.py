"""Run an opt-in private desktop pack against the live Worker using loopback signalling."""
import hashlib
import os
from pathlib import Path
import shutil
import socket
import subprocess
import sys
import tempfile
import time

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
CLIENT, MODEL, ISSUER = [Path(arg).resolve() for arg in sys.argv[1:]]
digest = hashlib.sha256(MODEL.read_bytes()).hexdigest()


def start(role, mode):
    profile = work / (role if mode != "denied" else role + "-denied")
    data = profile / "godot/app_userdata/Generic XR World"
    if not profile.exists():
        (profile / "addons").mkdir(parents=True)
        for addon in ("steam_spatial", "twovoip", "webrtc"):
            (profile / "addons" / addon).symlink_to(ROOT / "addons" / addon, target_is_directory=True)
        if role == "host":
            cache = data / "avatar_packs"
            cache.mkdir(parents=True)
            shutil.copyfile(MODEL, cache / (digest + ".pck"))
    env = dict(os.environ, XDG_DATA_HOME=str(profile), GENERICXR_TEST_PROFILE=str(data))
    env.pop("GENERICXR_AVATAR_ISSUER", None)
    if role == "host" and mode != "cached":
        env["GENERICXR_AVATAR_ISSUER"] = ISSUER.read_text().strip() if mode == "cold" else "invalid"
    args = [env.get("GODOT", "godot4"), "--headless", "--audio-driver", "Dummy",
            "--xr-mode", "off", "--max-fps", "60", "--main-pack", CLIENT,
            "--script", HERE / "private_peer.gd", "--", role, mode, str(port)]
    with (work / role).with_suffix(".log").open("w") as out:
        return subprocess.Popen(args, env=env, cwd=profile, stdout=out, stderr=subprocess.STDOUT)


def pair(mode):
    peers = {}
    try:
        peers["host"] = start("host", mode)
        time.sleep(2)
        peers["join"] = start("join", mode)
        for role, peer in peers.items():
            code = peer.wait(timeout=40)
            log = (work / (role + ".log")).read_text()
            if code or "SCRIPT ERROR" in log or f"PASS private {role} {mode}" not in log:
                raise RuntimeError(log)
            for line in log.splitlines():
                if line.startswith(("VIEW ", "PASS private")):
                    print(role, line, flush=True)
    finally:
        for peer in peers.values():
            if peer.poll() is None:
                peer.kill()
                peer.wait()


with tempfile.TemporaryDirectory() as tmp:
    work = Path(tmp)
    with socket.socket() as sock:
        sock.bind(("127.0.0.1", 0))
        port = sock.getsockname()[1]
    config = work / "broker.conf"
    config.write_text(f"listener {port} 127.0.0.1\nallow_anonymous true\n")
    broker = subprocess.Popen(["mosquitto", "-c", config], stderr=subprocess.DEVNULL)
    try:
        time.sleep(0.3)
        assert broker.poll() is None
        for mode in ("cold", "cached", "denied"):
            pair(mode)
    finally:
        broker.terminate()
        broker.wait(timeout=5)
