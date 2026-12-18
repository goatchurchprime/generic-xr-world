extends RefCounted

## One playspace sample per frame. The hand snapshots are private and never
## registered with XRServer. Their joint indices and axes match XRHandTracker.
var _view: Variant = null
var _hands: Array[XRHandTracker] = [XRHandTracker.new(), XRHandTracker.new()]

const _VALID_INFERRED_FLAGS := (
	XRHandTracker.HAND_JOINT_FLAG_ORIENTATION_VALID
	| XRHandTracker.HAND_JOINT_FLAG_POSITION_VALID
)
# Rotate each XR Tools palm into the anatomical hand basis.
const _XR_TOOLS_LEFT_HAND_TO_BODY := Quaternion(Vector3.UP, PI * 0.5)
const _XR_TOOLS_RIGHT_HAND_TO_BODY := Quaternion(Vector3.UP, -PI * 0.5)
# The runtime head pose is XR_REFERENCE_SPACE_TYPE_VIEW: the stereo eye
# centroid with camera axes.  It is not an anatomical head joint.
const _VIEW_TO_HEAD := Transform3D(
	Basis(Quaternion(0.000203, 0.999999, -0.001117, 0.000167)),
	Vector3(-0.000864, -0.091684, 0.070848)
)
const _LEFT_HAND_BONES := [
	"Palm_L",
	"Wrist_L",
	"Thumb_Metacarpal_L",
	"Thumb_Proximal_L",
	"Thumb_Distal_L",
	"Thumb_Tip_L",
	"Index_Metacarpal_L",
	"Index_Proximal_L",
	"Index_Intermediate_L",
	"Index_Distal_L",
	"Index_Tip_L",
	"Middle_Metacarpal_L",
	"Middle_Proximal_L",
	"Middle_Intermediate_L",
	"Middle_Distal_L",
	"Middle_Tip_L",
	"Ring_Metacarpal_L",
	"Ring_Proximal_L",
	"Ring_Intermediate_L",
	"Ring_Distal_L",
	"Ring_Tip_L",
	"Little_Metacarpal_L",
	"Little_Proximal_L",
	"Little_Intermediate_L",
	"Little_Distal_L",
	"Little_Tip_L",
]
const _RIGHT_HAND_BONES := [
	"Palm_R",
	"Wrist_R",
	"Thumb_Metacarpal_R",
	"Thumb_Proximal_R",
	"Thumb_Distal_R",
	"Thumb_Tip_R",
	"Index_Metacarpal_R",
	"Index_Proximal_R",
	"Index_Intermediate_R",
	"Index_Distal_R",
	"Index_Tip_R",
	"Middle_Metacarpal_R",
	"Middle_Proximal_R",
	"Middle_Intermediate_R",
	"Middle_Distal_R",
	"Middle_Tip_R",
	"Ring_Metacarpal_R",
	"Ring_Proximal_R",
	"Ring_Intermediate_R",
	"Ring_Distal_R",
	"Ring_Tip_R",
	"Little_Metacarpal_R",
	"Little_Proximal_R",
	"Little_Intermediate_R",
	"Little_Distal_R",
	"Little_Tip_R",
]

var _camera: XRCamera3D
var _left_controller: XRController3D
var _right_controller: XRController3D
var _allow_scene_node_fallback: Callable


func _init(camera: XRCamera3D, left_controller: XRController3D,
		right_controller: XRController3D, allow_scene_node_fallback: Callable) -> void:
	_camera = camera
	_left_controller = left_controller
	_right_controller = right_controller
	_allow_scene_node_fallback = allow_scene_node_fallback


func _sample() -> void:
	if _scene_node_fallback_enabled() and _camera != null:
		_view = _camera.transform
	else:
		_view = _tracker_pose(XRServer.get_tracker(&"head") as XRPositionalTracker, [&"default"])
	_sample_hand(_hands[0], true, _left_controller)
	_sample_hand(_hands[1], false, _right_controller)


func _sample_hand(sample: XRHandTracker, left: bool, controller: XRController3D) -> void:
	var path := &"/user/hand_tracker/left" if left else &"/user/hand_tracker/right"
	var native := XRServer.get_tracker(path) as XRHandTracker
	var tracked := native != null and native.get_has_tracking_data()
	var copied := false
	for joint in XRHandTracker.HAND_JOINT_MAX:
		var flags := int(native.get_hand_joint_flags(joint)) & 0x0f if tracked else 0
		sample.set_hand_joint_flags(joint, flags)
		if flags:
			sample.set_hand_joint_transform(joint, native.get_hand_joint_transform(joint).orthonormalized())
			copied = true
	var source := XRHandTracker.HAND_TRACKING_SOURCE_NOT_TRACKED
	if copied:
		source = native.get_hand_tracking_source()
	elif _scene_node_fallback_enabled() or (controller != null and controller.get_is_active()):
		copied = _copy_scene_hand_skeleton(sample, controller, left)
		if copied:
			source = XRHandTracker.HAND_TRACKING_SOURCE_CONTROLLER
	sample.set_has_tracking_data(copied)
	sample.set_hand_tracking_source(source)


static func _valid_joint(hand: XRHandTracker, joint: int) -> bool:
	return int(hand.get_hand_joint_flags(joint)) & _VALID_INFERRED_FLAGS == _VALID_INFERRED_FLAGS


func _copy_scene_hand_skeleton(sample: XRHandTracker, controller: XRController3D, left: bool) -> bool:
	if controller == null:
		return false
	var skeleton := _find_skeleton(controller)
	var tracking_space := controller.get_parent() as Node3D
	if skeleton == null or tracking_space == null:
		return false
	var bone_names := _LEFT_HAND_BONES if left else _RIGHT_HAND_BONES
	var tracking_space_inverse := tracking_space.global_transform.affine_inverse()
	var copied := false
	# XR Tools' controller-mounted mesh starts at Wrist and supplies finger
	# bones. It has no measured Palm joint; leave PALM invalid rather than
	# manufacturing one from a mesh helper or controller transform.
	for hand_joint in range(XRHandTracker.HAND_JOINT_WRIST, XRHandTracker.HAND_JOINT_MAX):
		var bone := skeleton.find_bone(bone_names[hand_joint])
		if bone < 0:
			continue
		var transform_value := (
			tracking_space_inverse
			* skeleton.global_transform
			* skeleton.get_bone_global_pose(bone)
		)
		var axes_conversion := (
			_XR_TOOLS_LEFT_HAND_TO_BODY
			if left else _XR_TOOLS_RIGHT_HAND_TO_BODY
		)
		transform_value.basis = (
			transform_value.basis * Basis(axes_conversion)
		).orthonormalized()
		sample.set_hand_joint_transform(hand_joint, transform_value)
		sample.set_hand_joint_flags(hand_joint, _VALID_INFERRED_FLAGS)
		copied = true
	return copied


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null


func _tracker_pose(tracker: XRPositionalTracker, pose_names: Array[StringName]) -> Variant:
	if tracker == null:
		return null
	for pose_name in pose_names:
		if not tracker.has_pose(pose_name):
			continue
		var pose := tracker.get_pose(pose_name)
		if pose != null and pose.get_has_tracking_data():
			return pose.get_adjusted_transform()
	return null


func _scene_node_fallback_enabled() -> bool:
	return _allow_scene_node_fallback.is_valid() and bool(_allow_scene_node_fallback.call())
