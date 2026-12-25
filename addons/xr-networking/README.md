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
