# XR system

`BodyPipeline` captures input once at process priority −100. Its
`observed_body` holds the raw tracking-space joints for input, diagnostics
and recording. There is no completed-body signal or second tracker.

`PF_initlocalplayer()` prepares the local Test-Kun skeleton once.
`_reset_renik()` creates a fresh solver from those dimensions at startup,
after a network spawn or when the user presses **Reset RenIK**. The solver
is top-level so moving the player cannot move its planted targets.

In solo mode `PlayerAvatars` calls `PF_processlocalavatarposition(delta)`.
In networking mode `PlayerFrameLocal` calls it before sampling the existing
animation tracks. The local avatar passes world-space head and wrist
transforms to RenIK. It copies the pose directly to the skin, separates
player motion from local hip motion and fits finger joint offsets once and applies their rotations each frame.
Missing head or hand inputs leave the previous pose in place. The three-point
avatar reads the observations directly. Remote players replay animation tracks.

`tracking/openxr_body_input.gd` reads the headset and standard OpenXR
hand tracking. When hand tracking is unavailable, the controller-mounted
XR Tools hand models supply inferred wrist and finger poses. Their animation
trees run before capture. The controller grips remain auxiliary observations.

## XRBody transform convention

Every `XRBodyTracker` entering or leaving xr-system uses one stable,
Godot-normalized convention. Joint transforms are rigid, right-handed global
transforms in XR-origin space, not transforms relative to their parent. Local
`+Y` points from a joint toward its canonical child, local `+Z` is anatomical
front, local `+X` is anatomical left, and local `-X` is anatomical right. The
root therefore has `+Y` up, `+Z` user-forward, and `+X` user-left. Terminal
joints retain their supplied orientation even though they have no child.

Source-specific OpenXR axis corrections happen exactly once at the producer
boundary. Recorders, avatar retargeters and diagnostic
views consume this normalized data without applying another source correction.
Branch links describe positional topology only because one basis cannot point
at multiple children.

`XRBodyStickView` displays this contract literally. Its flat cube faces are
orange for `+Y`/toward-child, blue for `+Z`/front, red for `+X`/anatomical
left (port), green for `-X`/anatomical right (starboard), dark gray for
`-Z`/back, and light gray for `-Y`/toward-parent. It must expose malformed
input rather than rotate it into a visually pleasing pose.

`BodyDebugViews/ObservedBody` shows the captured joints. The avatar
shows the solved pose. The panel exports only the observed joints.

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
`test_kun_avatar.tscn` owns the animation track template used by both
main scenes. A local instance creates a manual RenIK solver. Remote
instances apply the avatar configuration and replay the transmitted tracks.
The original arm and leg lengths stay fixed. Each hand fits its 15 mapped
finger joint offsets on the first complete observation.
