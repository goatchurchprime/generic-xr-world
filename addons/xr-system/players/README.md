# XR System player representations

These scenes are physical-player structures with stable animation tracks. They
are deliberately not retargeted cosmetic avatars and do not own a recorder,
transport, voice capture, or session implementation.

- `three_point_player.tscn` copies the XR origin, head and controller/hand data
  directly. It is the minimal three-point representation and fallback.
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

`FullBodySolver` owns observation ingestion, canonical joints, physical-human
inference, constraints, contacts, uncertainty and provenance. `FullBodyPlayer`
maps the completed result onto stable standard humanoid bone tracks. Remote
players replay those tracks and do not rerun the local solver.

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
