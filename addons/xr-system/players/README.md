# XR players

`xr_player_avatars.tscn` uses its first child as the local player.
`PF_initlocalplayer()` prepares the local representation. Solo mode calls
`PF_processlocalavatarposition(delta)` once per frame. Networking delegates
that call to `PlayerFrameLocal` before sampling a complete pose.

- [Test-Kun](assets/test_kun/README.md) is a built-in full-body option. Its local solver
  follows head and hand targets and generates foot placement. RenIK solves
  in world space. The hips carry the result relative to the playspace. Finger offsets are sent
  through the existing avatar configuration.
- [TaliVali](../../../avatars/public/talivali/README.md) uses the same RenIK player with an extra hock on each leg.
- `three_point_player.tscn` is the default TunnelVR avatar and follows the observed head and hands directly.

Each full-body scene has a plain Node3D root, an editable imported Model child
and a head audio attachment. TunnelVR keeps its own camera and hand hierarchy.

## Pose playback

- `PF_capturepose()` samples the playspace transform relative to PlayerAvatars
  and visibility. TunnelVR adds head and wrist transforms, 19 rotations per
  hand and mouth opening. RenIK players add hips translation and local bone
  rotations in SkeletonProfileHumanoid order, skipping missing bones and eyes,
  then the optional lowercase jaw. Spring bones stay local.
- `PF_encodepose(pose, force_keyframe)` writes a single PackedByteArray.
  Each transform uses 12 float32 values in basis-column and origin order.
  RenIK writes playspace, hips position, a visibility byte and bone rotations.
  TaliVali appends one unsigned byte for the `aa` blend shape (0–255).
  Both peers must use the updated TaliVali format, including for join snapshots.
  TunnelVR writes playspace, head, left and right hands, float32 mouth opening,
  a visibility byte and left then right finger rotations. Each joint still uses
  six bytes. Every sample is independent, including join snapshots.
  `PF_decodepose(packet)` restores the complete pose before interpolation.
  Both peers and recordings must use the same codec and bone order.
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

The scene path stays in the outer setup record. Both avatar types put
`playername` in the configuration. Full-body scenes also include `body_scale`
and the complete set of fitted bone positions that differ from the imported
rests. Removing an override restores that bone to rest. Hips position is
animated separately. `PF_getavatarconfiguration(true)` consumes a pending
change or returns null. A full read with `false` leaves changes pending for
other peers. Use matching addon and avatar versions on both peers. Older
animation-track peers and recordings are incompatible with pose playback.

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

## Local avatar selection

In the networking scene, type four digits or use the keypad on the easy
network panel. The fourth digit saves the choice for the next launch of
either main scene. Enter `0000` for TunnelVR, `0001` for Test-Kun or `0002` for TaliVali. An unknown code leaves
the previous choice intact. Only the selected ID is saved in
`user://avatar.cfg`. The PIN is a local shortcut. Anyone who has the files
can inspect them or change their local preference.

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
All peers must have the same version of each participating avatar installed
before connecting. There is no model transfer or account authentication.
