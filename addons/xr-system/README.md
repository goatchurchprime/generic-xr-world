# XR system

`BodyPipeline` samples the view and both hands once at process priority −100.
The players read the camera pose and two private XRHandTracker snapshots
from `tracking/tracking_inputs.gd`. TunnelVR uses the view directly. RenIK
converts the view to an anatomical head target and uses the wrist targets.
Finger links are mapped by hand joint and actual parent bone on each rig.

The stick view uses the XRBodyTracker diagnostic copy.
Editing that copy has no effect on player poses. The old three-point
`PF_setlocalbodyobservation` hook has been removed.

`PF_initlocalplayer()` prepares the selected local humanoid skeleton once.
Stand upright and press **Reset RenIK** to fit the model and solver to the
tracked eye height above the playspace floor. Each reset uses the unscaled
rest midpoint of the avatar’s eye bones. For rigs without a recognized pair,
place a Marker3D named `EyeCentre` under the Head bone’s `BoneAttachment3D`.
The offset from the eyes to the Head target rotates with the view and scales
with the model. The solved head can still deviate from that target. Reset preserves measured finger lengths and
leaves XR world scale unchanged. Missing head tracking keeps the previous
fit. The fit lasts for the session and survives network spawning. The
existing avatar configuration sends it to peers and the live doppelgänger.
The solver is top-level so moving the player cannot move its planted targets.

In solo mode `PlayerAvatars` calls `PF_processlocalavatarposition(delta)`.
In networking mode `PlayerFrameLocal` calls it before sampling the complete
pose. Full-body avatars pass world-space head and wrist
transforms to RenIK. Each copies the pose directly to the skin, separates
player motion from local hip motion and fits finger joint offsets once and applies their rotations each frame.
Missing head or hand inputs leave the previous pose in place. The three-point
avatar reads the observations directly. Remote players interpolate complete poses.

`tracking/tracking_inputs.gd` reads the headset and standard OpenXR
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

Godot already supplies humanoid hand axes through XRHandTracker. Only the
XR Tools fallback needs a hand-axis conversion at capture. TunnelVR reverses
that conversion when rendering the XR Tools meshes. Recorders and diagnostic
views consume this normalized data without applying another source correction.
Branch links describe positional topology only because one basis cannot point
at multiple children.

`XRBodyStickView` displays this contract literally. Its flat cube faces are
orange for `+Y`/toward-child, blue for `+Z`/front, red for `+X`/anatomical
left (port), green for `-X`/anatomical right (starboard), dark gray for
`-Z`/back, and light gray for `-Y`/toward-parent. It must expose malformed
input rather than rotate it into a visually pleasing pose.

`BodyDebugViews/ObservedBody` shows the captured joints. The avatar
shows the solved pose. The base panel switches **Tracking skeleton** and
**XR Tools hands** independently. Hiding either visual keeps the input skeleton,
controller pointer and avatar pose active. The diagnostic joints may come from
the controller hand model when measured optical joints are unavailable.

Optional UI-producing components expose `SubViewport` nodes through the
`xr_hand_panels` group. The controller-mounted presenter discovers that group,
so this addon does not need to know which optional components are installed.
The presenter renders only the selected viewport while visible. Hidden panels
keep processing input-independent state such as network connections.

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
