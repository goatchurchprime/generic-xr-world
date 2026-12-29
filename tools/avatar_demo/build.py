"""Build the local Linux avatar demo from a clean staging copy of GenericXR."""
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
OUT = ROOT / "exports/avatar_demo"
GODOT = os.environ.get("GODOT", "godot4")
AVATARS = {
    "Test-Kun": "addons/xr-system/players/assets/test_kun/test_kun_avatar.tscn",
    "TaliVali": "avatars/public/talivali/avatar.tscn",
}


def _stage(stage, out, cloud=False):
    def godot(*args):
        subprocess.run([GODOT, "--headless", "--xr-mode", "off", "--path", stage, *args],
                       check=True)

    for name in ["World", "addons", "credits"]:
        shutil.copytree(ROOT / name, stage / name)
    for name in ["MainNetworking.tscn", "openxr_action_map.tres"]:
        shutil.copy2(ROOT / name, stage)
    project = (ROOT / "project.godot").read_text().replace(
        "textures/vram_compression/import_etc2_astc=true",
        "textures/vram_compression/import_etc2_astc=false")
    lines = project.splitlines()
    if not cloud:
        masters = Path(os.environ["GENERICXR_AVATAR_MASTERS"])
        for scene in AVATARS.values():
            folder = Path(scene).parent
            shutil.copytree(masters / folder, stage / folder)
        lines = ['run/main_scene="res://boot.tscn"' if line.startswith("run/main_scene=")
                 else 'config/name="GenericXR Avatar Demo"' if line.startswith("config/name=")
                 else line for line in lines]
        for name in ["boot.gd", "boot.tscn"]:
            shutil.copy2(HERE / name, stage)
    (stage / "project.godot").write_text("\n".join(lines) + "\n")
    excludes = ",".join(str(Path(p).parent) + "/*" for p in AVATARS.values())
    (stage / "export_presets.cfg").write_text(f'''[preset.0]
name="Demo"
platform="Linux"
export_filter="all_resources"
exclude_filter="{excludes}"
include_filter="credits/*.md,credits/*.txt,{'desktop_avatars.json' if cloud else 'packs.json'}"

[preset.0.options]
binary_format/architecture="x86_64"
binary_format/embed_pck=false
''')
    # Reuse Godot's import cache. A fresh scene import can assign new internal
    # IDs, changing the hash even if the avatar source is unchanged.
    imported = out / "imported"
    imported.mkdir(parents=True, exist_ok=True)
    (out / ".gdignore").touch()
    (stage / ".godot").mkdir()
    (stage / ".godot/imported").symlink_to(imported, target_is_directory=True)
    godot("--editor", "--import")
    return godot


def build(stage):
    godot = _stage(stage, OUT)
    server = OUT / "http"
    client = OUT / "client"
    for directory in [server, client]:
        directory.mkdir(parents=True, exist_ok=True)
    packs = []
    for name, scene in AVATARS.items():
        target = stage.parent / (name + ".pck")
        godot("--script", HERE / "pack.gd", "--", "res://" + scene, target)
        with target.open("rb") as stream:
            digest = hashlib.file_digest(stream, "sha256").hexdigest()
        packs.append(dict(name=name, scene="res://" + scene, sha256=digest,
                          size=target.stat().st_size,
                          uids=json.loads(target.with_suffix(".pck.json").read_text())))
        shutil.copyfile(target, server / (digest + ".pck"))
        shutil.copyfile(stage / Path(scene).parent / "README.md", client / (name + ".md"))
    (stage / "packs.json").write_text(json.dumps(packs, indent=2))
    godot("--export-debug", "Demo", client / "GenericXR")
    for pack in packs:
        print(pack["name"], pack["size"], pack["sha256"])


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as tmp:
        build(Path(tmp) / "project")
