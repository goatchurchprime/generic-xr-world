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
the GodotEnv version and every addon release or commit. From a fresh clone:

```sh
nix shell nixpkgs#dotnet-sdk_8 nixpkgs#unzip
dotnet tool restore
dotnet tool run godotenv addons install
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
