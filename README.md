# Generic XR World

## Luminescence PCVR experiment

Open [WorldFrame](World/WorldFrame.tscn) and select **Luminescence** to inspect
the shader parameters under **Material Override**. Run **MainSolo** to try it
without networking. Both main scenes use the same world.

To reuse the effect in another Godot 4 Forward+ project, copy
[Luminescence.gdshader](World/Luminescence.gdshader) and its `.uid` file into
the project. Attach the shader to a ShaderMaterial on a 2 × 2 QuadMesh in a
MeshInstance3D. Disable shadow casting and set Extra Cull Margin to 16384.
The shader reconstructs each eye's rays and writes depth. No script is needed.

The shader is a Godot adaptation of [Luminescence by Martijn Steinrucken
(BigWings)](https://www.shadertoy.com/view/4sXBRn) via the
[Sparks GLSL port](https://github.com/itsmeterada/sparks/blob/main/shared/shaders/jellyfish.frag.glsl).
It retains the separate [CC BY-NC-SA 3.0](https://creativecommons.org/licenses/by-nc-sa/3.0/)
licence, which requires attribution, noncommercial use and share-alike terms
for adaptations. Keep its credit header when copying it.

This is a small, reusable Godot XR application shell. It owns the local XR and
player implementation as tracked source:

- `addons/xr-system`: XR origin, locomotion, player representations and local
  observation bridge, with no networking dependencies
- `addons/xr-networking`: the optional adapter/UI which connects those players
  to the multiplayer workbench
- `MainSolo.tscn`: XR locomotion, local player representations and a world
- `MainNetworking.tscn`: the same composition plus multiplayer and voice

Runtime dependencies are declared in `addons.jsonc` and installed with
[GodotEnv](https://github.com/chickensoft-games/GodotEnv). The repository pins
the GodotEnv version and every addon release or commit.

## Desktop clone and run

Install Godot 4.7.2, the .NET 8 SDK, Git, and an unzip utility. From a fresh
clone:

```sh
git clone https://github.com/goatchurchprime/generic-xr-world.git
cd generic-xr-world
dotnet tool restore
dotnet tool run godotenv addons install
godot4 --editor --path .
```

## Local avatar and tracking

The pinned RenIK addon supplies the calculation skeleton and solver. Both
`MainSolo.tscn` and `MainNetworking.tscn` default to the TunnelVR head and hands.
On the easy networking panel, enter `0000` for TunnelVR, `0001` for Test-Kun or `0002` for TaliVali,
then restart either scene.
With no working OpenXR runtime, StartXR falls back to XRSimulator.

The shared RenIK player uses head and wrist targets from OpenXR or the desktop simulator.
RenIK generates the hips and feet. The player fits finger dimensions once per
hand and then copies the observed finger rotations. Stand upright and press
**Reset RenIK** to fit the avatar to the tracked eye height and clear gait history.
Fly mode keeps the body upright while retaining headset tilt. In either scene,
use the local mirror to review the pose.

The [player guide](addons/xr-system/players/README.md) describes packed pose
playback, the doppelganger, bandwidth measurements and late-join tests.
Use matching player versions on all peers. The packed format is incompatible
with earlier animation-track and dictionary recordings.

The RenIK tests use Test-Kun when TunnelVR is selected, without saving a new preference.
Run the walking checks at 60 Hz. Both move the XR origin and check that the
player root follows, each foot lifts and the skin follows the solved joints.

```sh
godot4 --headless --fixed-fps 60 --script res://tests/renik_walking_smoke.gd
godot4 --headless --fixed-fps 60 --script res://tests/renik_walking_smoke.gd -- --networking
```

For automated validation, first let Godot perform the same initial import that
an editor launch performs. The native Steam Audio dependency can then be
checked without an XR runtime or physical audio device:

```sh
godot4 --headless --editor --path . --import
godot4 --headless --xr-mode off --audio-driver Dummy --path . \
  --script res://tests/steam_audio_dependency_smoke.gd
godot4 --headless --xr-mode off --audio-driver Dummy --path . \
  --script res://tests/desktop_fallback_smoke.gd
```

The generic world deliberately contains no demonstration sounds. To audition
Steam Audio in a world, instantiate
`res://addons/steam_spatial/audio_stream_q_player_3d.tscn` beneath that
world's `WorldFrame`, assign its stream, and run `MainSolo.tscn`. The active
desktop camera or XR camera supplies the listener transform normally.

On NixOS the prerequisites and commands may instead be entered through a
temporary shell:

```sh
nix shell nixpkgs#dotnet-sdk_8 nixpkgs#unzip
```

GodotEnv installs RenIK, XR Tools, XR Simulator, Steam Audio, MQTT, TwoVoIP, WebRTC,
and the multiplayer workbench. Generated addon directories and the `.addons`
download cache are ignored by Git. Do not edit installed dependencies: change
and test them in their owning repositories, publish a commit or release, then
update `addons.jsonc`.

During coordinated local development, GodotEnv entries may temporarily use its
`symlink` source mode to point at sibling checkouts. Public commits must retain
reproducible remote releases or exact commit pins.

A sibling world can reuse the complete installed assembly with one development
link:

```text
MusicSoundWorld/addons -> ../GenericXRWorld/addons
```

The sibling remains a separate Godot project and repository. Its `World/`
directory contains its unique content; all shared implementation continues to
resolve through the same `res://addons/...` paths.

`xr-system` was initially developed inside TunnelXR. GenericXRWorld is now its
owner; application worlds should consume this copy rather than carrying a
Tunnel-specific duplicate.

The shared locomotion layer uses a Resonite-style two-sticks-forward boost. It
temporarily boosts either active mode: fast flight in Fly or running in
Walking. In Fly, the left stick follows the complete head-camera direction,
including pitch, while right-stick forward/back independently adds world-up or
world-down motion after an axis-specific dead zone that prevents vertical drift
while turning. During the both-forward boost chord, right-forward becomes the
boost modifier and does not add an upward component. The jump action remains
the normal Walking jump control.

## Deferred dependency work

- Improve the XR Simulator in its owning repository so simulated head and
  controller poses are continuously published as XRServer trackers. Controller
  buttons and axes already use `XRControllerTracker.set_input()`, but simulated
  pose motion currently manipulates `XRCamera3D` and `XRController3D` scene
  nodes directly after initial tracker setup. Once fixed and pinned here,
  the input adapter can consume the same XRServer observation path for
  simulator, OpenXR hardware, and other tracking providers.

## Composition contract

The generic world deliberately keeps its own `World/WorldFrame.tscn` visually
uninteresting. The reusable assembly points live above it:

- `MainSolo.tscn` mounts `XRSystem`, `PlayerAvatars`, and `WorldFrame`.
- `MainNetworking.tscn` mounts the same nodes plus `XRMultiplayerSystem`.
- A sibling application replaces only `World/WorldFrame.tscn`; it may contain
  arbitrary world-specific scenes and scripts without being known by the XR,
  avatar, or networking addons.
- Shared capabilities and world-facing hooks belong in addons. Application
  content and policy remain in the sibling world's `World/` directory.

## Deployment

The project defaults to `MainSolo.tscn`. Install the dependencies before
opening the editor or exporting. Steam Frame exports target Linux ARM64. Device addresses, signing material, SDK locations,
and SSH keys are local deployment configuration and are not stored here.

## License

Generic XR World's own source is available under the [MIT License](LICENSE).
Dependencies installed by GodotEnv remain under their respective licenses and
are not relicensed by this project. Binary releases must preserve the notices
required by those dependencies.

[TaliVali by Mero and Talii](https://featherpile.awawi.nexus/talivali/) is
licensed under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).
The [adaptation notes](avatars/public/talivali/README.md) cover the
reworked skeleton, mesh split, visemes, texture atlas and redistribution credits.
