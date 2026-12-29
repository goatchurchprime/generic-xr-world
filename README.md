# Generic XR World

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

Use Godot 4.8 stable, the .NET 8 SDK, Git and an unzip utility. For exports,
install matching 4.8 templates and check any custom template paths in your
local export presets. On NixOS, select `godot_4_8` and
`godot_4_8-export-templates-bin` explicitly if `godot_4` still selects 4.7.

GenericXR 0.2.4 uses network protocol 1. The reduced Test-Kun pack works with
the existing avatar scene path and network pose.

```sh
git clone https://github.com/goatchurchprime/generic-xr-world.git
cd generic-xr-world
dotnet tool restore
dotnet tool run godotenv addons install
godot4 --editor --path .
```

## Diagnosing frame stalls

Search the Godot log for `XR_STALL`. The [XR system guide](addons/xr-system/README.md#frame-stalls)
explains the timings and how to label work in a consuming world. Run
`GODOT=godot4 python3 tests/test_frame_stalls.py` after importing the project
to check detection, recovery and shutdown with an isolated desktop profile.

## Local avatar and tracking

The pinned RenIK addon supplies the calculation skeleton and solver. Both
`MainSolo.tscn` and `MainNetworking.tscn` default to the TunnelVR head and hands.
On the easy networking panel, enter a display name and press **Save name**.
Use **ABC** for the controller keyboard. Other players see the change immediately.
Choose TunnelVR, Test-Kun or TaliVali by button or PIN to switch while playing.
TunnelVR is the only bundled wearable avatar. Editor and export builds use the
[reviewed catalogue](desktop_avatars.json) to fetch either public model on
selection, when restoring a saved choice or when a peer wears it. New users
can join offline or online without fetching a model. TunnelVR stands in during
downloads. Choose another avatar at any time to cancel the pending switch.
See [pack and cache details](tools/avatar_worker/README.md).
Both settings are saved locally for this app.

Use [Unlock…](tools/avatar_worker/README.md#unlocking-freakhound) for a private Freakhound code. After unlocking, select it again with `0003`.

The [private WebRTC test](tools/avatar_worker/README.md#private-webrtc-test)
uses an isolated desktop catalogue and short-lived Cloudflare grants for Freakhound.

The client list shows the GenericXR version and protocol number (P). A different
protocol displays **Incompatible**. A peer without version information shows
**Version unknown**. These are warnings after avatar setup, and do not block a
connection. Update `_VERSION` in `xr_player_avatars.gd` for new builds and bump
`_PROTOCOL` when changing network compatibility.

Each remote row also reports how that peer sees you. **Sees me as**
names the loaded model. **Fallback · TunnelVR** means they loaded TunnelVR
in place of your chosen avatar. This can change when a download completes.
**Awaiting reply** means the current choice is unconfirmed. **View unknown**
covers older peers and unrecognised replies. The report describes the scene
the peer loaded and cannot confirm what is on their screen.

An amber dot beside another player's name means they see you as the TunnelVR
fallback. It clears when they load your avatar. Choosing TunnelVR yourself
doesn't trigger the dot.

In MainNetworking, **Jellyfish** toggles a local stereo effect for this session.
It starts off. The [Luminescence shader](World/Luminescence.gdshader) is adapted
from [Martijn Steinrucken’s original](https://www.shadertoy.com/view/4sXBRn)
via the [Sparks port](https://github.com/itsmeterada/sparks/blob/main/shared/shaders/jellyfish.frag.glsl)
and retains its separate [CC BY-NC-SA 3.0 licence](https://creativecommons.org/licenses/by-nc-sa/3.0/).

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
with earlier pose recordings, including the previous packed format.
A peer without the selected model sees TunnelVR with static hands driven by
the two controller transforms. The remote camera drives the head.

For optional full-body tests, first select each model once in the test profile
or seed its cache as described in the player guide. The RenIK tests use Test-Kun when TunnelVR is selected, without saving a new preference.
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

The project defaults to `MainNetworking.tscn`. Install the dependencies before
opening the editor or exporting. Steam Frame exports target Linux ARM64. Device addresses, signing material, SDK locations,
and SSH keys are local deployment configuration and are not stored here.

## License

Generic XR World's own source is available under the [MIT License](LICENSE).
Dependencies installed by GodotEnv remain under their respective licenses and
are not relicensed by this project. Binary releases must preserve the notices
required by those dependencies.

[TaliVali by Mero and Talii](https://featherpile.awawi.nexus/talivali/) is
licensed under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).
The [adaptation notes](credits/TaliVali.md) cover the
reworked skeleton, mesh split, visemes, texture atlas and redistribution credits.
