"""Build the desktop client against the two published, content-addressed packs."""
import importlib.util
import json
from pathlib import Path
import re
import shutil
import sys
import tempfile

HERE = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location("avatar_demo", HERE.parent / "avatar_demo/build.py")
demo = importlib.util.module_from_spec(spec)
spec.loader.exec_module(demo)
OUT = demo.ROOT / "exports/desktop_avatars"


def build(server):
    if not re.fullmatch(r"https://genericxr-avatars\.[a-z0-9-]+\.workers\.dev|http://127\.0\.0\.1:\d+", server):
        raise ValueError("Expected the GenericXR Worker origin or a loopback test server")
    packs = json.loads((HERE / "packs.json").read_text())
    client = OUT / "client"
    client.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        stage = Path(tmp) / "project"
        godot = demo._stage(stage, OUT, cloud=True)
        for pack in packs:
            scene = demo.AVATARS[pack["name"]]
            assert pack["scene"] == "res://" + scene
            shutil.copyfile(stage / "credits" / (pack["name"] + ".md"), client / (pack["name"] + ".md"))
        catalogue = json.loads((demo.ROOT / "desktop_avatars.json").read_text())
        catalogue["server"] = server
        (stage / "desktop_avatars.json").write_text(json.dumps(catalogue))
        godot("--export-debug", "Demo", client / "GenericXR")


if __name__ == "__main__":
    build(sys.argv[1].rstrip("/"))
