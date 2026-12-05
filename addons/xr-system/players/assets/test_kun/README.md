# Test-Kun XR body reference avatar

This is a project-owned derivative of the public-domain Test-Kun asset used by
the official Godot OpenXR Vendors body-tracking sample:

https://github.com/GodotVR/godot_openxr_vendors/tree/master/samples/body-tracking-sample

The source was taken from upstream commit
`c1ca455a53191a7a726ddbe3834a2effe09b4bd1`. The author's public-domain notice
is preserved in `Thank You.txt`.

The original skinned `Body` mesh was divided without changing the armature,
weights, rest pose, materials or facial targets. The resulting shared skeleton
has four independently switchable `MeshInstance3D` children:

- `Body`
- `Head`
- `LeftHand`
- `RightHand`

`Head` also contains the original hair geometry and retains the source facial,
eye and viseme blend shapes. The non-head meshes do not carry redundant copies
of those blend shapes.

`test_kun_avatar.tscn` uses the same relative-joint, rotation-only calculation
as the official sample's `XRBodyModifier3D`, but receives its body through the
player's existing push function. This avoids registering each local or remote
avatar as a process-global `XRServer` tracker. The reference avatar keeps its
authored proportions. The individual mesh nodes can be hidden using their
normal `visible` property; no parallel visibility API is introduced.

This is the known-working Godot body-tracking reference and a starting point
for later cosmetic avatar retargeting. It is not the canonical XR-human state
and does not belong in the observation or solver layers.
