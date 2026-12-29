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

`test_kun_avatar.tscn` owns the animation track template used by both
main scenes. A local instance creates a manual RenIK solver. Remote
instances apply the avatar configuration and interpolate the transmitted poses.
The original arm and leg lengths stay fixed. Each hand fits its 15 mapped
finger joint offsets on the first complete observation.
