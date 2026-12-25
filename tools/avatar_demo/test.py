"""Run the exported demo once online and twice offline, in a fresh profile."""
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
import os
from pathlib import Path
import subprocess
import tempfile
import threading

HERE = Path(__file__).resolve().parent
OUT = HERE.parents[1] / "exports/avatar_demo"


def run(data, avatar, expected):
    profile = data / "godot/app_userdata/GenericXR Avatar Demo"
    profile.mkdir(parents=True, exist_ok=True)
    (profile / "avatar.cfg").write_text(f'[player]\navatar="{avatar}"\n')
    cmd = ["./GenericXR", "--headless", "--xr-mode", "off", "--verbose",
           "--max-fps", "60", "--quit-after", "150"]
    if Path("/etc/NIXOS").exists():
        cmd.insert(0, "steam-run")
    result = subprocess.run(cmd, cwd=OUT / "client", env=dict(os.environ, XDG_DATA_HOME=str(data)),
                            capture_output=True, text=True, timeout=30)
    log = result.stdout + result.stderr
    errors = ("SCRIPT ERROR", "invalid UID", "Failed loading resource", "Parent node is busy",
              "Cannot mount", "Cannot fetch", "Incorrect download hash")
    if (result.returncode or f"Completed load for: '{expected}'" not in log
            or "Completed load for: 'res://addons/xr-system/players/renik_player.gd'" not in log
            or any(error in log for error in errors)):
        raise RuntimeError(log)
    for line in log.splitlines():
        if line.startswith(("PASS ", "Avatar ")):
            print(line)
    print("PASS", avatar)
    return log


test_kun = "res://addons/xr-system/players/assets/test_kun/test_kun_avatar.tscn"
talivali = "res://avatars/public/talivali/avatar.tscn"
with tempfile.TemporaryDirectory(dir=OUT) as tmp:
    data = Path(tmp)
    handler = partial(SimpleHTTPRequestHandler, directory=OUT / "http")
    with ThreadingHTTPServer(("127.0.0.1", 8765), handler) as server:
        threading.Thread(target=server.serve_forever, daemon=True).start()
        try:
            first = run(data, "test_kun", test_kun)
            assert first.count("Avatar downloaded:") == 2
        finally:
            server.shutdown()
    print("HTTP server stopped")
    for avatar, expected in [("talivali", talivali), ("test_kun", test_kun)]:
        offline = run(data, avatar, expected)
        assert offline.count("Avatar cached:") == 2
