# GenericXR local avatar packs

Run these commands from the GenericXRWorld root. This opt-in Linux x86-64
demo uses the normal installed add-ons, Python 3.11+, Godot 4.8 stable and its Linux
export template. Set GODOT to the editor executable if it isn't named godot4.
This optional rebuild requires `GENERICXR_AVATAR_MASTERS` set to the separate
archive root containing the original `addons/xr-system/players/assets/test_kun`
and `avatars/public/talivali` folders. F5, standard exports and the desktop
Worker client use the reviewed catalogue and require no model sources.

```sh
python3 tools/avatar_demo/build.py
python3 tools/avatar_demo/test.py
```

The test needs port 8765 free. It starts a loopback server, launches the actual
headless export in an isolated profile, stops the server and launches once per
saved avatar offline. It checks the scene and RenIK script loads. On NixOS the
test runs the export with steam-run.

## Try it manually

In one terminal run

```sh
python3 -m http.server 8765 --bind 127.0.0.1 --directory exports/avatar_demo/http
```

In another terminal run

```sh
cd exports/avatar_demo/client
steam-run ./GenericXR
```

On regular Linux use `./GenericXR`. The first launch downloads both packs
so either avatar is ready before networking starts. The default is TunnelVR.
Save PIN 0001 for Test-Kun or 0002 for TaliVali in the networking panel and
quit. Stop the HTTP server with Ctrl+C. Launch again to use the cached avatar.
The demo has its own profile under
`~/.local/share/godot/app_userdata/GenericXR Avatar Demo/` by default.

## What is in each build

The build stages a separate project and excludes the two avatar directories
from GenericXR.pck. Shared scripts stay in the base. Each avatar pack contains
its scene, materials, import mappings and desktop model/texture resources.
The base includes a trusted catalogue with SHA-256 hashes and resource IDs.
Only serve the http directory. Keep the avatar credits with the client.

The loader verifies each file in user://avatar_packs/ before mounting it.
It downloads missing or damaged packs to a temporary file and verifies them
before renaming. If the server is unavailable, restart it and click Retry.
Only publish packs you trust. Rebuild the client when the catalogue changes.
Godot's import cache in exports/avatar_demo/imported keeps hashes stable
between local builds. A fresh import may generate different scene IDs.
Old hash-named files are retained. This demo has no automatic eviction.
