# XR networking composition

This addon adapts the generic XR player assembly to the separately owned
`player-networking` workbench. It owns the NetworkGateway, its MQTT/WebRTC
controls, and the networking viewports exposed to the hand-menu presenter.

The base `xr-system` addon does not import this addon or any transport, broker,
voice, or session implementation. Worlds opt into networking by instantiating
`xr_multiplayer_system.tscn` beside `XRSystem` and `PlayerAvatars`.

## Avatar acknowledgements

GenericXR 0.2.1 adds an optional integer `genericxr_avatar_token` to the
existing avatar configuration. It identifies a worn instance, so a rename
keeps the token and switching away and back produces a fresh one. Receivers
with the same XRMultiplayerSystem path send the wearer a reliable
`_avatar_seen(token: int, loaded_scene: String)` on first setup, a new token
or a replacement scene. This includes a pending download replacing TunnelVR.
Older peers omit the token and receive no acknowledgement RPC.

Only the transport sender's row can change. The wearer compares the reply
with the current local instance and scene. The reported path is never loaded.
The workbench, pose stream and protocol number are unchanged.

## Communicator

Instance `communicator/Communicator.tscn` as `Main/Intercom` after the
standard XRSystem, PlayerAvatars and XRMultiplayerSystem siblings. Both
peers need this node at the same path for the camera pose RPC. Supply a
`plan_scene` PackedScene rooted in a Control. The communicator instantiates
it once and fits it to the Plan page. The host application owns its camera,
input, document lifetime and conversion from world to drawing coordinates.
The read-only `follow_target` is the local player or the selected remote
avatar while following. It is null in free view or before a player is ready.
Plans call `stop_following()` on manual pan. Camera selection is independent.
An optional `app_scene` Control fills a separate page. Its root node name
supplies the app button caption.

Set `desktop_mode` before entering the tree to start maximized on Plan with
camera sharing off. Otherwise the tablet starts in Call with the camera on.
Drag the Camera title bar to move the inset. Its relative position survives
resizing and switching between tablet and desktop. No setting is saved.
The communicator takes over the wrist UI and the local audio listener.
Transport setup and example plans stay in the consuming project.
