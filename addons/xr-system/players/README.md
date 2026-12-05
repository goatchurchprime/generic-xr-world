# XR System player representations

These scenes are physical-player structures with stable animation tracks. They
are deliberately not retargeted cosmetic avatars and do not own a recorder,
transport, voice capture, or session implementation.

- `xr_player_avatars.tscn` is the networking-facing player assembly. It
  subscribes to `XRSystem/BodyPipeline` and pushes each local observation into
  its first player representation.
- `three_point_player.tscn` is the minimal representation and fallback. Its
  `PF_setlocalbodyobservation()` method immediately copies valid head and hand
  transforms from an incomplete or completed `XRBodyTracker` into its
  animatable nodes. It never samples XR camera or controller nodes.
- `full_body_player.tscn` is the maximal physical-player representation. It is
  an animation-ready `Skeleton3D` built from Godot's
  `SkeletonProfileHumanoid`. It copies the completed pose supplied by a sibling
  `FullBodySolver`. Its flat-shaded box diagnostic skin is weighted directly
  to that skeleton. Every joint and connecting box is rigidly owned by one bone; it
  deliberately separates rather than stretching when bone positions disagree.
  A green face marks semantic forward (`+Z` normally, the oriented `+Y`
  face for Godot's eye and jaw bones). The head presentation is an open rigid
  robot cranium with independently driven cube eyes centred exactly on their
  eye-bone origins, plus a jaw. This makes bends, orientations and solver
  discontinuities visible without becoming a second kinematic model or an
  artistic avatar.
- `assets/test_kun/test_kun_avatar.tscn` is the public-domain, known-working
  Godot OpenXR body-tracking reference avatar. It retains the official
  `SkeletonProfileHumanoid` mapping, while
  exposing `Body`, `Head`, `LeftHand` and `RightHand` as separate skinned mesh
  nodes. The minimal player now contains this avatar and pushes the completed
  body into its private rotation-only retargeter through the existing
  `PF_setlocalbodyobservation()` call. This avoids registering every local and
  remote player as a process-global `XRServer` tracker. Test-Kun keeps its
  authored bone lengths and only its hips receive positional motion;
  proportion calibration and reskinning remain a separate embodiment stage.

XR-human owns physical-human inference, constraints, contacts, uncertainty and
provenance. The current `FullBodyPlayer` dictionary adapter predates the
`XRBodyTracker` boundary and is deliberately not wired into the new pipeline
yet. A full-body or Quaternius representation will consume the completed
tracker while remote players continue replaying transmitted player tracks and
do not rerun the local solver.

`PF_processlocalavatarposition()` remains a no-op compatibility hook on the
migrated three-point player. The observation setter has already changed the
nodes before `PlayerFrameLocal` samples them. In solo mode the assembly retains
the compatibility call for older, pull-based player scenes; in networking mode
`PlayerFrameLocal` remains the sole owner of that pre-snapshot call.

Compression modes and retargeting onto cosmetic avatars are intentionally out
of scope until the complete canonical track path works for recording, replay
and Dance Coach.

Face, eye and tongue state is also outside these body scenes. Those signals
may share player identity and timing later, but they do not participate in the
geometric body solve.

Run the spatial invariant before accepting changes to the full-body scene:

```sh
nix run . -- --headless --xr-mode off --path . \
  --script res://tests/full_body_player_spatial_smoke.gd
```

It checks the active head height and hand span, CPU-deformed skin bounds,
one-hot vertex weights and single-bone triangles. This prevents either an
all-bones-at-the-origin collapse or hidden interpolation between joints.
