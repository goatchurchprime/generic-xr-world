# XR players

`xr_player_avatars.tscn` uses its first child as the local player.
`PF_initlocalplayer()` prepares the local representation. Solo mode calls
`PF_processlocalavatarposition(delta)` once per frame. Networking delegates
that call to `PlayerFrameLocal` immediately before recording animation tracks.

- [Test-Kun](assets/test_kun/README.md) is the default. Its local solver
  follows head and hand targets and generates foot placement. World motion
  is split between the player root and the hips. Finger offsets are sent
  through the existing avatar configuration.
- `three_point_player.tscn` follows the observed head and hands directly.
- `full_body_player.tscn` is a standalone diagnostic player used by
  `tests/full_body_player_spatial_smoke.gd`.

Remote avatars replay tracks without initializing a local solver.
