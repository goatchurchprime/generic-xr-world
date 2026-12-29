"""Build a dual-format Test-Kun PCK without changing the original Godot imports."""
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
ASSET = Path("addons/xr-system/players/assets/test_kun")
SCENE = ASSET / "test_kun_avatar.tscn"
OUT = ROOT / "exports/avatar_demo/http"


def godot(project, *args):
    subprocess.run([os.environ.get("GODOT", "godot4"), "--headless", "--xr-mode", "off",
                    "--path", project, *args], check=True, timeout=120)


def build(stage):
    masters = Path(os.environ["GENERICXR_AVATAR_MASTERS"])
    source = stage.parent / "source"
    shutil.copytree(masters / ASSET, source / ASSET)
    (source / "project.godot").write_text("config_version=5\n")
    godot(source, "--import")
    folder = stage / ASSET
    shutil.copytree(masters / ASSET / "Tex", folder / "Tex")
    for path in (folder / "Tex").glob("*.png.import"):
        limit = 1024 if path.name == "Face.png.import" else 512
        path.write_text(path.read_text().replace("process/size_limit=0", f"process/size_limit={limit}"))
    (stage / "project.godot").write_text("config_version=5\n[rendering]\n"
        "textures/vram_compression/import_etc2_astc=true\n"
        "textures/vram_compression/import_s3tc_bptc=true\n")
    godot(stage, "--import")
    # Give the packer the original virtual paths, with the reduced scene at
    # the FBX remap destination. The master FBX never enters the stage.
    shutil.copy2(masters / SCENE, stage / SCENE)
    fbx = ASSET / "Test-Kun-Avatar.fbx"
    mapping = fbx.with_suffix(".fbx.import")
    shutil.copy2(masters / mapping, stage / mapping)
    target = next(line.split('"')[1] for line in (stage / mapping).read_text().splitlines()
                  if line.startswith('path="res://.godot/imported/'))
    godot(source, "--script", HERE / "reduce.gd", "--", "res://" + str(fbx),
          stage / target.removeprefix("res://"))
    out = stage.parent / "Test-Kun.pck"
    godot(stage, "--script", ROOT / "tools/avatar_demo/pack.gd", "--", "res://" + str(SCENE), out)
    digest = hashlib.sha256(out.read_bytes()).hexdigest()
    entry = dict(name="Test-Kun", scene="res://" + str(SCENE), sha256=digest,
                 size=out.stat().st_size, uids=json.loads(out.with_suffix(".pck.json").read_text()))
    # Godot indexed the textures before adding these two remapped files.
    for source, meta in [(SCENE, SCENE), (fbx, mapping)]:
        uid = re.search(r'uid="(uid://[a-z0-9]+)"', (stage / meta).read_text())[1]
        entry["uids"][uid] = "res://" + str(source)
    OUT.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(out, OUT / (digest + ".pck"))
    (OUT.parent / "test_kun.json").write_text(json.dumps(entry, indent=2) + "\n")
    print(digest, entry["size"], len(entry["uids"]))


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as tmp:
        build(Path(tmp) / "project")
