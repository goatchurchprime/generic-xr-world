# XR players

`xr_player_avatars.tscn` uses its first child as the local player.
`PF_initlocalplayer()` prepares the local representation. Solo mode calls
`PF_processlocalavatarposition(delta)` once per frame. Networking delegates
that call to `PlayerFrameLocal` immediately before recording animation tracks.

- [Test-Kun](assets/test_kun/README.md) is a built-in full-body option. Its local solver
  follows head and hand targets and generates foot placement. RenIK solves
  in world space. The hips carry the result relative to the playspace. Finger offsets are sent
  through the existing avatar configuration.
- [TaliVali](../../../avatars/public/talivali/README.md) uses the same RenIK player with an extra hock on each leg.
- `three_point_player.tscn` is the default TunnelVR avatar and follows the observed head and hands directly.

Each full-body scene owns its player script, PlayerAnimation template and head
audio attachment. Its plain Node3D root contains the imported FBX or GLB as
an editable child named Model. Keep the track order specific to each avatar.
TunnelVR keeps its own camera and hand hierarchy.

Both players use tracks 0 and 1 for playspace position and rotation relative
to PlayerAvatars. The tracked skeleton root never moves the player node.
TunnelVR converts the anatomical head back to the camera pose for its mesh.

Remote avatars replay tracks without initializing a local solver. The live
doppelgänger starts one metre forward of the initial playspace origin, turned
180 degrees. It keeps that placement while replaying the other tracks. Stick
movement lets you inspect it from all sides. Physical movement within the
playspace still animates it. Toggle it off and on to place it again.

## Network setup and movement

The scene path stays in the outer setup record. Both avatar types put
`playername` in the configuration. Full-body scenes also include `body_scale`
and the complete set of fitted bone positions that differ from the imported
rests. Removing an override restores that bone to rest. Hips position is
animated separately. `PF_getavatarconfiguration(true)` consumes a pending
change or returns null. A full read with `false` leaves changes pending for
other peers. Use matching TunnelVR scene versions on both peers and for
recording playback because removing the old text track shifted the hand tracks.

To test a late join, run Godot twice from the project directory with
`--headless --xr-mode off --audio-driver Dummy --max-fps 60 --script res://tests/avatar_join.gd`.
Append `-- host 34001` to the first command and `-- join 34001` to the second
when the host prints READY. Both instances use loopback ENet and a local
doppelgänger.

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
head audio attachment and a `PlayerAnimation` template matching its bones.
Remote players load the same scene path and apply its own animation tracks.
All peers must have the same version of each participating avatar installed
before connecting. There is no model transfer or account authentication.
