"""Verify frame diagnostics, including a report before the main thread resumes."""
import os
from pathlib import Path
import re
import subprocess
import tempfile

with tempfile.TemporaryDirectory() as profile:
    result = subprocess.run(
        [os.environ.get("GODOT", "godot4"), "--headless", "--xr-mode", "off",
         "--audio-driver", "Dummy", "--max-fps", "90", "--script", "res://tests/frame_stall_smoke.gd"],
        cwd=Path(__file__).resolve().parents[1], timeout=30, text=True,
        env=dict(os.environ, XDG_DATA_HOME=profile),
        stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
    )
log = result.stdout
print(log)
assert not result.returncode and "PASS frame stall smoke" in log and "SCRIPT ERROR" not in log
normal, short, freeze, resumed, recovery = re.split(
    r"TEST (?:normal|short|freeze|resumed|recovery)\n", log)[1:]
assert "XR_STALL" not in normal + recovery
assert "XR_STALL complete" in short and "XR_STALL live" not in short
assert "drawing=" in short and re.search(r"mesh=[\d.]+ms/3x/max", short)
assert freeze.count("XR_STALL live") == 1 and "XR_STALL complete" not in freeze
assert re.search(r"active=\[page=[\d.]+ms > triangulate=[\d.]+ms\]", freeze)
frame = re.search(r"XR_STALL live .*?frame=(\d+) ", freeze)[1]
assert re.search(rf"XR_STALL complete .*?frame={frame} ", resumed)
assert float(re.search(r"gap_ms=([\d.]+)", resumed)[1]) >= 620
assert "page=" in resumed and "triangulate=" in resumed and "mesh=" not in resumed
