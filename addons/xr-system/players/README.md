# XR players

`xr_player_avatars.tscn` uses its first child as the local player.
`PF_initlocalplayer()` prepares the local representation. Solo mode calls
`PF_processlocalavatarposition(delta)` once per frame. Networking delegates
that call to `PlayerFrameLocal` immediately before recording animation tracks.

- [Test-Kun](assets/test_kun/README.md) is a built-in full-body option. Its local solver
  follows head and hand targets and generates foot placement. World motion
  is split between the player root and the hips. Finger offsets are sent
  through the existing avatar configuration.
- [TaliVali](../../../avatars/public/talivali/README.md) uses the same RenIK player with an extra hock on each leg.
- `three_point_player.tscn` is the default TunnelVR avatar and follows the observed head and hands directly.

Remote avatars replay tracks without initializing a local solver.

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
`Armature/GeneralSkeleton`, a separate `HeadMesh` for local hiding, a
head audio attachment and a `PlayerAnimation` template matching its bones.
Remote players load the same scene path and apply its own animation tracks.
All peers must have the same version of each participating avatar installed
before connecting. There is no model transfer or account authentication.
