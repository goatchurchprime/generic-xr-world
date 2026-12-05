# XR system

The base XR composition owns the XR origin, locomotion, controller/device
presentation, conversion of runtime observations into an incomplete
`XRBodyTracker`, and the application-side bridge into XR Human's completed
`XRBodyTracker` output.

It deliberately has no dependency on NetworkGateway, MQTT, WebRTC, TwoVoIP,
participant sessions, or a transport. Player representations are siblings of
`XRSystem`, not children of its XR origin. `BodyPipeline` publishes
`body_observation_ready` after each raw runtime observation update and
`human_body_ready` after XR Human completes that same timestamp. `PlayerAvatars`
applies the completed body immediately to its local representation, before an
optional `PlayerFrameLocal` snapshots the representation's animation tracks.
The historical `PF_setlocalbodyobservation()` signature remains the narrow
networking compatibility surface; it accepts incomplete or completed bodies.

`tracking/openxr_body_input.gd` copies a native body tracker, detailed hand
trackers, head pose, and controller fallback poses into one partial body. It
does not infer missing anatomy. In XRSimulator it copies the wrist and finger
poses from the visible XR Tools hand models and marks them valid but inferred;
the models' non-anatomical palm helpers are deliberately omitted. If those
models are unavailable, the controller grip becomes one valid-but-inferred
generic hand pose instead. Grip attachment information remains in the
auxiliary observation dictionary. Native hand trackers can provide tracked
palm, wrist, and complete finger joint sets.
`tracking/xr_body_stick_view.tscn` renders only valid joints as oriented cubes
and explicitly connected valid endpoints. XRSimulator moves scene nodes without
continuously republishing its XRServer poses, so this adapter reads the
simulator camera and controller nodes while simulator mode is active; native
OpenXR observations continue to come from XRServer.

`BodyDebugViews/ObservedBody` displays the literal input while
`BodyDebugViews/HumanBody` displays XR Human's output. The bridge preserves
detailed observed finger joints because XR Human's current canonical estimator
completes the body but does not replace finger tracking. Inferred body joints
are valid but not marked tracked.

XR Human remains a separate mathematical-engine repository. During tandem
development this project uses an ignored `addons/xrhuman` symlink to its built
addon. A clean clone will use a pinned XR Human addon package once that
repository publishes cross-platform release artifacts.

Optional UI-producing components expose `SubViewport` nodes through the
`xr_hand_panels` group. The controller-mounted presenter discovers that group,
so this addon does not need to know which optional components are installed.

The XR system publishes its own base panel through the same mechanism. It
shows live FPS and frame time and provides project-default, performance,
balanced, and quality rendering modes. These modes adjust only the root
viewport's 3D render scale and MSAA; selecting project default restores the
world application's authored settings.

The panel also selects walking or fly locomotion. Walking uses XR Tools ground
movement and gravity. Fly mode keeps left-stick motion horizontal relative to
the player's view and maps right-stick forward/back directly to world up/down.

The panel controls are the authoritative settings. A world composition can
author its initial state by overriding the existing controls below the
`XRSystem/BaseXRPanel/Background/Margin/Rows` scene path. In particular,
`LocomotionOption.selected` is `0` for walking and `1` for flying, while
`QualityOption.selected` chooses the rendering preset. Runtime changes to
those selected values are applied by the panel without a separate settings
object to synchronize.
