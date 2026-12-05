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

Install Godot 4.7.2, the .NET 8 SDK, Git, and an unzip utility. From a fresh
clone:

```sh
git clone https://github.com/goatchurchprime/generic-xr-world.git
cd generic-xr-world
dotnet tool restore
dotnet tool run godotenv addons install
nix build --out-link .addons/xrhuman-result \
  path:../../xr-human#xrhuman-godot
mkdir -p .addons/xrhuman-runtime/bin
ln -s ../xrhuman-result/addons/xrhuman/xrhuman.gdextension \
  .addons/xrhuman-runtime/xrhuman.gdextension
ln -s ../../xrhuman-result/addons/xrhuman/bin/libxrhuman_godot.so \
  .addons/xrhuman-runtime/bin/libxrhuman_godot.so
ln -s ../.addons/xrhuman-runtime addons/xrhuman
godot4 --editor --path .
```

The XR Human commands are the temporary tandem-development arrangement for a
sibling `xr-human` checkout on Linux. XR Human owns its estimator, native
extension, tests and release artifacts; GenericXRWorld owns only the adapter
from its canonical output into the application's `XRBodyTracker` pipeline.
The narrow `xrhuman-runtime` view deliberately exposes only the extension
descriptor and native library to Godot. XR Human's Observatory, MuJoCo export,
articulated-rig experiments and other research tools are not GenericXRWorld
resources and must not be linked into this project.
Once XR Human publishes Linux x86_64/ARM64 and Windows artifacts, it should be
an ordinary pinned `addons.jsonc` dependency and this temporary setup can be
removed. A clean clone without that package can still parse the XR system, but
it cannot produce the completed human body.

The Godot executable may have a versioned filename on systems where `godot4`
is not installed as a command. With no working OpenXR runtime, `StartXR` falls
back to XRSimulator so the same `MainSolo.tscn` can be exercised with keyboard
and mouse in a desktop window.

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

GodotEnv installs XR Tools, XR Simulator, Steam Audio, MQTT, TwoVoIP, WebRTC,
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
  XR-human should be able to consume the same XRServer observation path for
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
opening the editor or exporting. Steam Frame exports are Linux ARM64; Meta Quest
exports are Android ARM64. Device addresses, signing material, SDK locations,
and SSH keys are local deployment configuration and are not stored here.

## License

Generic XR World's own source is available under the [MIT License](LICENSE).
Dependencies installed by GodotEnv remain under their respective licenses and
are not relicensed by this project. Binary releases must preserve the notices
required by those dependencies.
