# XR players

`xr_player_avatars.tscn` uses its first child as the local player.
`PF_initlocalplayer()` prepares the local representation. Solo mode calls
`PF_processlocalavatarposition(delta)` once per frame. Networking delegates
that call to `PlayerFrameLocal` before sampling a complete pose.

- [Test-Kun](../../../credits/Test-Kun.md) is a full-body option. Its local solver
  follows head and hand targets and generates foot placement. RenIK solves
  in world space. The hips carry the result relative to the playspace. Finger offsets are sent
  through the existing avatar configuration.
- [TaliVali](../../../credits/TaliVali.md) uses the same RenIK player with an extra hock on each leg.
- `three_point_player.tscn` is the default TunnelVR avatar and follows the head camera and controllers. Local hands use the sampled wrist and finger joints.

Each full-body scene has a plain Node3D root, an editable imported Model child
and a head audio attachment. TunnelVR keeps its own camera and hand hierarchy.

## Pose playback

- Every join snapshot and live sample starts with the same 74-byte core.
  The four rigid transforms are playspace relative to PlayerAvatars, then
  camera, left controller and right controller relative to playspace. Each
  uses three float32 position components and a six-byte compressed quaternion.
  Byte 72 is 0xA0 with visibility in bit 0, humanoid data in bit 1 and the
  optional facial channel in bit 2. Byte 73 is mouth opening from 0 to 255.
  Controller-to-mesh offsets belong to the renderer.
- RenIK appends the hips position (three float32 values) and six bytes per
  bone rotation in SkeletonProfileHumanoid order, skipping absent bones and
  eyes, then the optional lowercase jaw. Spring bones stay local. TaliVali
  appends one byte for the `aa` blend shape. Matching full-body rigs must
  use the same bone order.
- The receiver resolves a missing scene to TunnelVR on join and replacement.
  TunnelVR reads the core and skips the body extension. An installed model
  uses the full pose. All peers must use the new format. Play older recordings
  with the matching older build.
- The networking addon timestamps and queues complete poses.
  `PF_interpolatepose(a, b, t)` uses one fraction for the entire pose, linear
  positions and shortest-arc quaternion interpolation. Visibility steps at b.
- `PF_applypose(pose)` writes the result directly to the remote scene.
  Bone indices are resolved once per instance. Remote players do not run IK.
- `PF_doppelgangerpose(pose, initial_pose)` replaces only the playspace
  transform. The double stays one metre forward of the original playspace,
  turned 180 degrees. Walk around it with the stick. Physical movement within
  the playspace still animates it. Toggle it off and on to place it again.

## Network setup and movement

The scene path stays in the outer setup record. When the scene is missing,
the resolver returns TunnelVR immediately. The desktop download build uses
the local catalogue to fetch a known public pack, then calls
`PlayerConnections.retry_remote_avatar_scene(path)` after mounting it.
The workbench retains the advertised setup and latest pose for each live
fallback. A later setup supersedes the previous request.

Both avatar types put
`playername` in the configuration. Full-body scenes also include `body_scale`
and the complete set of fitted bone positions that differ from the imported
rests. Removing an override restores that bone to rest. Hips position is
animated separately. `PF_getavatarconfiguration(true)` consumes a pending
change or returns null. A full read with `false` leaves changes pending for
other peers. Use matching addon and avatar versions on both peers. Older
animation-track peers and recordings are incompatible with pose playback.

The following full-body tests require optional packs. In each isolated test
profile, select both avatars once or copy the two reviewed hash-named PCKs
into `user://avatar_packs/`. The default `tests/tunnelvr_input_smoke.gd`
needs neither. The local skin and its mirror image use the same joints as the diagnostic
skeleton. Tracking loss restores the static controller pose. The 74-byte
core still carries controller transforms, so remote fingers remain static.

To test a late join, run Godot twice from the project directory with
`--headless --xr-mode off --audio-driver Dummy --max-fps 60 --script res://tests/avatar_join.gd`.
Append `-- host 34001` to the first command and `-- join 34001` to the second
when the host prints READY. Both instances use loopback ENet and a local
doppelgänger. Add `--talivali` after the port on both instances to check
AA during speech, on join and after returning to silence.

To measure the serialized pose stream, run Godot with
`--headless --xr-mode off --audio-driver Dummy --max-fps 90 --script res://tests/pose_bandwidth.gd`.
Append `-- res://avatars/public/talivali/avatar.tscn` to select a scene.
The doppelganger receives the stream at 10, 15 and 30 Hz for four seconds each.
The payload size counts only the avatar bytes. The workbench measures the
serialized frame including the timestamp, sequence and dictionary wrapper.
Voice, setup messages and network transport overhead are excluded.

## Local player profile

In the networking scene, type a name of up to 32 characters and press
**Save name** or Enter. **ABC** opens the controller keyboard. Use **Aa**
to switch case. A saved name applies immediately to the nameplate and
existing network configuration. Empty names are rejected.

Choose **TunnelVR**, **Test-Kun** or **TaliVali** to switch after loading
and save the selection for the next launch. Only available choices appear. The keypad still accepts
`0000`, `0001` or `0002` respectively and any installed private PIN.
An unknown PIN leaves the previous choice intact. Fixed-role scenes keep
their assigned avatars.

One local profile per application lives in `user://avatar.cfg`. The
`[player]` section stores `avatar` and optional `name`. Existing avatar-only
files keep their normal default names. Remove the name key while the app
is closed to restore that behaviour. Older builds may discard the name
when saving a PIN. Anyone with access to the files can inspect or change
these preferences. The PIN is a shortcut and does not authenticate a player.

To check legacy settings and relaunch on Linux, run from the project root.

```sh
export XDG_DATA_HOME="$(mktemp -d)"
export GENERICXR_TEST_PROFILE="$XDG_DATA_HOME/godot/app_userdata/Generic XR World"
mkdir -p "$GENERICXR_TEST_PROFILE/avatar_packs"
cp "$GENERICXR_AVATAR_MASTERS"/packs/*.pck "$GENERICXR_TEST_PROFILE/avatar_packs/"
for step in save reload override; do
    godot4 --headless --xr-mode off --audio-driver Dummy --script res://tests/player_profile.gd -- "$step" || break
done
```

The two main scenes start with TunnelVR. Before networking reads the first
child, the player container replaces that default if a local avatar is
available. Missing private assets leave TunnelVR in place.

Optional scenes and their PIN list live in the Git-ignored
`res://avatars/private/` directory. Each entry on the `pins.tres` Resource
uses the directory ID as its metadata key and a dictionary with `label`
and `pin_sha256` as its value. Only install assets you have permission to
use. Git exclusions do not exclude files from Godot exports.

A private `<id>/avatar.tscn` uses `renik_player.gd`, a humanoid
`Model/Armature/GeneralSkeleton`, a separate `HeadMesh` for local hiding, a
head audio attachment and humanoid bone names matching the profile above.
Peers without the private scene see TunnelVR. The scene path is visible to
peers, but the model and PIN stay local. There is no private model transfer
or account authentication.
