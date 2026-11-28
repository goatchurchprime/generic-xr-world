# XR networking composition

This addon adapts the generic XR player assembly to the separately owned
`player-networking` workbench. It owns the NetworkGateway, its MQTT/WebRTC
controls, and the networking viewports exposed to the hand-menu presenter.

The base `xr-system` addon does not import this addon or any transport, broker,
voice, or session implementation. Worlds opt into networking by instantiating
`xr_multiplayer_system.tscn` beside `XRSystem` and `PlayerAvatars`.
