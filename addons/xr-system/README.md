# XR system

The base XR composition owns the XR origin, locomotion, controller/device
presentation, reusable player representations, and the local XR-to-player
bridge. It can run in `MainSolo.tscn` with XR Tools and XRSimulator only.

It deliberately has no dependency on NetworkGateway, MQTT, WebRTC, TwoVoIP,
participant sessions, or a transport. The historical `PF_*` methods on player
representations are a narrow sampling/serialization compatibility surface;
the networking implementation that consumes them lives in `xr-networking`.

Optional UI-producing components expose `SubViewport` nodes through the
`xr_hand_panels` group. The controller-mounted presenter discovers that group,
so this addon does not need to know which optional components are installed.
