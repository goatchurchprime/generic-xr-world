# GenericXR avatar downloads

The Linux x86-64 download build opens MainNetworking with TunnelVR included.
Select a public avatar on the network panel to download and wear it. Selecting
the same button retries a failed download. Joining requires no downloads.
A remote player appears as TunnelVR while a missing public pack downloads.
A worker verifies the completed file before the main thread renames and
mounts it. Godot loads the scene in the background. A mounted file alone
does not make the avatar ready. The networking addon retries each waiting
player with their latest pose once the prepared scene is available. A failed download
or unavailable private avatar leaves TunnelVR in place. Switching away or
disconnecting cancels the replacement. The download can still fill the cache.
Simultaneous requests for one avatar share the download, verification and
scene load. Already-cached startup still verifies and mounts synchronously
so saved avatars remain available when the world starts.

The build shares the normal Generic XR World profile. It verifies cached packs
against the embedded SHA-256 catalogue on launch and uses TunnelVR if the saved
pack is missing or corrupt. Both public avatars load in the background when requested by a profile
or explicitly selected by a world. An explicit selection wins over
a pending startup request. This automatic replacement leaves the profile
unchanged. On failure, select the avatar again to retry. Cache files live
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
content, disconnects and shared requests for both models. A second connection uses the cached pack.

For the deployed build use `https://genericxr-avatars.julian-586.workers.dev`
in place of the loopback URL and
run `python3 tools/avatar_worker/test.py --live`. On NixOS launch from
`exports/desktop_avatars/client` with `steam-run ./GenericXR`.
Keep both avatar credit files alongside the client. To exercise multiplayer
in the editor, run `tests/avatar_join.gd` in two isolated profiles with
`-- host 34497 --talivali --switch` and `-- join 34497 --talivali --switch`.

## Reduced Test-Kun

Only pack maintainers need the separate archive. Set `GENERICXR_AVATAR_MASTERS`
to its root, keeping both original source paths as described in the
[local demo](../avatar_demo/README.md). The archive's `packs/` contains the
reviewed bytes for the local fixture. Standard builds need only the catalogue
and files in `credits/`. With Godot 4.8 run
`python3 tools/avatar_worker/build_test_kun.py` from the project root.
The script stages the textures separately, keeps the face colour map at 1024
and caps the rest at 512. The PCK contains both S3TC and ETC2 variants.
It preserves the source skeleton and the jaw, five vowels, two blinks, joy
and sorrow targets. It checks their decoded arrays against the master.
These targets are available to the rig but are not animated by the pack.

The generated PCK goes in `exports/avatar_demo/http/` and its candidate
catalogue entry in `exports/avatar_demo/test_kun.json`. Review and publish
the exact file before updating `packs.json` and each consumer's
`desktop_avatars.json`. The builder does not deploy anything. Rebuilds can
produce new hashes. The Frame and Quest presets exclude
both public model folders while keeping the shared scripts.

Use `test_kun.gd` with the same isolated launch setup as `test.py`, outside
the checkout. Run `select` followed by `cached` in one profile. Run `saved`,
`cancel`, and `offline` in separate empty profiles. The `intercom` case uses
the exported TunnelXR pack and its own application data directory.

## Publishing

Deploy worker.mjs with the R2 binding in wrangler.toml. Only exact reviewed keys are
public, including the original desktop Test-Kun for older releases. The bucket stays private. Never put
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

## Unlocking Freakhound

In the network panel choose **Unlock…**. Enter the 16-character code on
the masked keyboard and press **Unlock**. Letters are case insensitive.
Successful verification selects Freakhound. Use PIN `0003` to return to it
on the same installation. It can also start from the saved profile offline.
If the cache is cleared, enter the unlock code again to download the model.

The normal client includes the reviewed metadata in `desktop_avatars.json`.
The model, code, issuer credential and private PIN manifest stay out of
the public package. The private Worker accepts `POST /unlock` with the
upper-case code as a bearer credential and the reviewed pack SHA-256 as
the request body. It compares the digest of the code with its secret
`UNLOCK_SHA256` binding and returns the same five-minute ticket as
`/grant`. No issuer privileges are granted. Keep codes out of logs and
URLs. A code is reusable until the operator rotates its digest.

After a successful load the client writes only the pack digest to
`user://freakhound-unlocked`. Receiving the model from a peer does not
create this marker. It controls the local picker and is editable by the
owner of the device. Anyone with the model can retain or extract it.
Deleting the marker removes the shortcut in a public build. Removing
the cached pack as well removes the model from that installation.

## Private WebRTC test

The private test uses matching GenericXR 0.2.4 desktop clients. Only the
wearer starts with the reviewed Freakhound runtime pack. Both clients need
its trusted catalogue entry. The public catalogue and Worker remain separate.
The normal editor, desktop and Frame builds include the trusted entry.
Only the private Worker can issue tickets for that pack.

The wearer's process opts in with `GENERICXR_AVATAR_ISSUER`. This authorises
automatic grants to **all connected matching WebRTC viewers** reporting
TunnelVR fallback for the current avatar. Use an isolated room with trusted
participants. Room names and avatar PINs do not authenticate viewers.

The existing fallback acknowledgement can arrive before the viewer's avatar
setup. Once both are available, the wearer sends the reviewed SHA-256 as the
plain text body of an authenticated `POST /grant`. The private Worker returns a
five-minute bearer ticket. The reliable `_avatar_grant(token, sha256, ticket)`
RPC goes only to that viewer. It checks the sender and active avatar token and
can only fetch a locally trusted private digest from the fixed Worker origin.
The viewer sends the ticket in the Authorization header of `GET /packs/<sha256>`.
The existing downloader verifies the pack before mounting and retries only
avatars still waiting for that scene. Switching or reconnecting can retry a
failed grant. The viewer's connection row shows download percentage.

Anyone holding a ticket can reuse it until expiry. Recipients can retain or
copy cached files indefinitely. Removing issuer access prevents future grants.
Rotating the signing key invalidates outstanding tickets. Neither action
removes previously downloaded models.

### Preparing the fixture

Use the existing `tools/avatar_demo/pack.gd` with the private scene and a
private output path. Review the scene, imports and redistribution permissions.
Upload only that runtime pack to `private/<sha256>.pck` in private R2. Deploy
`private.mjs` separately as `genericxr-private` with an AVATARS binding to
the bucket, PACK_HASH set to the reviewed digest and two independent random
secrets named ISSUER and SIGNING_KEY. Keep both outside the project. The
wearer needs only ISSUER. The public Worker has no access route for this key.

Use `build.py` for an isolated desktop export. Keep the reviewed private
entry in the client catalogue only. Verify its size, SHA-256 and UIDs
against the exact pack and its JSON sidecar. Never add it to the public
Worker allowlist in `packs.json`.
Reimporting assets may require a new review and a new digest.

Run the local Worker tests and the live two-process test with Godot 4.8,
Mosquitto and the installed desktop add-ons.

```sh
node tools/avatar_worker/test_private.mjs
GODOT=godot4 python3 tools/avatar_worker/test_private.py \
  exports/fh-test/client/GenericXR.pck exports/fh-test/fh.pck \
  "$HOME/.config/genericxr/freakhound-issuer"
```

The test creates temporary profiles and a loopback MQTT broker. It seeds the
wearer's cache, verifies live WebRTC fallback, progress, skeleton, cache hash
and acknowledgement, then switches away and back. It restarts without issuer
access to check the cache and tries a fresh viewer with invalid authorisation.
The test selects the wearer's model directly without distributing a PIN.

### Personal Quest wearer

Use the same GenericXR version on both sides. The personal Quest export
includes the installed Freakhound scene, its PIN entry and a
`desktop_avatars.json` containing just the reviewed Freakhound entry.
Its SHA-256 identifies the **desktop** runtime pack the viewer will fetch.
Leave the public server field empty in this private-only catalogue.

On Android, if the process has no issuer environment variable, the wearer
reads `user://freakhound-issuer` only when requesting a grant for that
catalogue entry. Provision the existing issuer separately over authorised USB
into the app's internal files directory with mode 0600. Keep backups disabled.
Never include the secret in the APK, profile, command line or project.
An authorised debugging computer can access this file on a debug build.
Any matching WebRTC viewer in a room you join can request the pack while
you wear it. Use a dedicated room and check who joined.

Remove the file to stop future grants from this installation. Existing
tickets remain usable until expiry and recipients can retain cached copies.
For the debug installation on a single connected Quest, run

```sh
adb shell run-as org.goatchurchprime.genericxrworld rm files/freakhound-issuer
```
