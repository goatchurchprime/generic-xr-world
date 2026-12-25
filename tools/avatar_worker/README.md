# GenericXR desktop avatar downloads

The Linux x86-64 download build opens MainNetworking with TunnelVR included.
Select a public avatar on the network panel to download and wear it. Selecting
the same button retries a failed download. Joining requires no downloads.
A remote player appears as TunnelVR while a missing public pack downloads.
Once verified, the pack is mounted and the networking addon retries each
player still waiting for that scene with their latest pose. A failed download
or unavailable private avatar leaves TunnelVR in place. Switching away or
disconnecting cancels the replacement. The download can still fill the cache.
Simultaneous requests for one avatar share a single transfer.

The build shares the normal Generic XR World profile. It verifies cached packs
against the embedded SHA-256 catalogue on launch and uses TunnelVR if the saved
pack is missing or corrupt. Reselect the avatar to repair it. Cache files live
in `user://avatar_packs/`. Close the game before clearing that directory.
Packages stay mounted for the process lifetime. There is no automatic eviction.

## Build and test

Use the same dependencies as the [pack demo](../avatar_demo/README.md), plus
Node.js 22 or newer. Set GODOT to the Godot 4.8 stable executable. From the repo root
run the following commands for the local fixture. The two matching hash-named
PCKs need to be in `exports/avatar_demo/http/`.

```sh
node tools/avatar_worker/test.mjs
python3 tools/avatar_worker/build.py http://127.0.0.1:18765
python3 tools/avatar_worker/test.py
```

The test runs two headless players on loopback ENet. It delays the Worker
response to check movement, a switch during download, rejection of corrupt
content and shared requests. A second connection uses the cached pack.

For the deployed build use `https://genericxr-avatars.julian-586.workers.dev`
in place of the loopback URL and
run `python3 tools/avatar_worker/test.py --live`. On NixOS launch from
`exports/desktop_avatars/client` with `steam-run ./GenericXR`.
Keep both avatar credit files alongside the client. To exercise multiplayer
in the editor, run `tests/avatar_join.gd` in two isolated profiles with
`-- host 34497 --talivali --switch` and `-- join 34497 --talivali --switch`.

## Publishing

Deploy worker.mjs with the R2 binding in wrangler.toml. Only the two exact
object keys in its allowlist are public. The bucket stays private. Never put
a token, private PIN manifest or private avatar in the public build.
Use the reviewed catalogue from the same pack build as the published objects.
Reimporting may change IDs and hashes. Review new assets, their redistribution
terms, scene dependencies and hashes before updating the catalogue and Worker
together. A PCK is trusted game content. A remote peer cannot supply a pack URL.

## Missing avatar test

Run `python3 tools/avatar_worker/test_fallback.py PRIVATE_PCK AVATAR_ID CACHE_DIR`
with a personal build, its local avatar directory ID, and a directory containing
the two verified public PCKs. Keep private files outside the public build.
The test runs the private host and public guest from separate temporary
profiles on loopback port 34536. It checks the join snapshot, movement,
voice attachment and names through live changes and a second guest connection.
