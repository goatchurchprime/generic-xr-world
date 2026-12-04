extends RefCounted

## Copies the current Godot XR observations into a partial XRBodyTracker.
## This adapter performs representation conversion only; it does not complete
## missing anatomy or apply world/locomotion transforms.

const _BODY_JOINT_FLAGS_MASK := 0x0f
const _VALID_TRACKED_FLAGS := (
	XRBodyTracker.JOINT_FLAG_ORIENTATION_VALID
	| XRBodyTracker.JOINT_FLAG_ORIENTATION_TRACKED
	| XRBodyTracker.JOINT_FLAG_POSITION_VALID
	| XRBodyTracker.JOINT_FLAG_POSITION_TRACKED
)
const _VALID_INFERRED_FLAGS := (
	XRBodyTracker.JOINT_FLAG_ORIENTATION_VALID
	| XRBodyTracker.JOINT_FLAG_POSITION_VALID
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


func _init(camera: XRCamera3D, left_controller: XRController3D, right_controller: XRController3D, allow_scene_node_fallback: Callable) -> void:
	_camera = camera
	_left_controller = left_controller
	_right_controller = right_controller
	_allow_scene_node_fallback = allow_scene_node_fallback


func capture_into(body: XRBodyTracker, timestamp_usec: int) -> Dictionary:
	_clear(body)
	var auxiliary := {
		"timestamp_usec": timestamp_usec,
		"left_hand_source": XRHandTracker.HAND_TRACKING_SOURCE_NOT_TRACKED,
		"right_hand_source": XRHandTracker.HAND_TRACKING_SOURCE_NOT_TRACKED,
		"left_controller": {},
		"right_controller": {},
	}
	_copy_runtime_body(body)
	_copy_head(body)
	_copy_hand(body, true, auxiliary)
	_copy_hand(body, false, auxiliary)
	body.set_has_tracking_data(_has_valid_position(body))
	return auxiliary


func _clear(body: XRBodyTracker) -> void:
	body.set_has_tracking_data(false)
	body.set_body_flags(0)
	for joint in range(XRBodyTracker.JOINT_MAX):
		body.set_joint_flags(joint, 0)


func _copy_runtime_body(destination: XRBodyTracker) -> void:
	var source := XRServer.get_tracker(&"/user/body_tracker") as XRBodyTracker
	if source == null or source == destination or not source.get_has_tracking_data():
		return
	destination.set_body_flags(source.get_body_flags())
	for joint in range(XRBodyTracker.JOINT_MAX):
		var flags := int(source.get_joint_flags(joint))
		if flags == 0:
			continue
		destination.set_joint_flags(joint, flags)
		destination.set_joint_transform(joint, source.get_joint_transform(joint))


func _copy_head(body: XRBodyTracker) -> void:
	var head := XRServer.get_tracker(&"head") as XRPositionalTracker
	var transform_value: Variant = null
	if _scene_node_fallback_enabled() and _camera != null:
		transform_value = _camera.transform
	else:
		transform_value = _tracker_pose(head, [&"default"])
	if transform_value is Transform3D:
		body.set_joint_transform(XRBodyTracker.JOINT_HEAD, transform_value)
		body.set_joint_flags(XRBodyTracker.JOINT_HEAD, _VALID_TRACKED_FLAGS)


func _copy_hand(body: XRBodyTracker, left: bool, auxiliary: Dictionary) -> void:
	var tracker_name := &"/user/hand_tracker/left" if left else &"/user/hand_tracker/right"
	var hand := XRServer.get_tracker(tracker_name) as XRHandTracker
	var source_key := "left_hand_source" if left else "right_hand_source"
	var controller_key := "left_controller" if left else "right_controller"
	var controller := _left_controller if left else _right_controller
	var first_body_joint := (
		XRBodyTracker.JOINT_LEFT_PALM if left else XRBodyTracker.JOINT_RIGHT_PALM
	)
	var copied_hand := false
	if hand != null and hand.get_has_tracking_data():
		auxiliary[source_key] = hand.get_hand_tracking_source()
		for hand_joint in range(XRHandTracker.HAND_JOINT_MAX):
			var flags := int(hand.get_hand_joint_flags(hand_joint)) & _BODY_JOINT_FLAGS_MASK
			if flags == 0:
				continue
			var body_joint := first_body_joint + hand_joint
			body.set_joint_flags(body_joint, flags)
			body.set_joint_transform(body_joint, hand.get_hand_joint_transform(hand_joint))
			copied_hand = true
	if not copied_hand and _scene_node_fallback_enabled():
		copied_hand = _copy_scene_hand_skeleton(body, controller, left)
		if copied_hand:
			auxiliary[source_key] = XRHandTracker.HAND_TRACKING_SOURCE_CONTROLLER
	if copied_hand:
		body.set_body_flags(int(body.get_body_flags()) | XRBodyTracker.BODY_FLAG_HANDS_SUPPORTED)

	var controller_transform: Variant = null
	var controller_tracker_name := &"left_hand" if left else &"right_hand"
	var controller_tracker := XRServer.get_tracker(controller_tracker_name) as XRPositionalTracker
	if _scene_node_fallback_enabled() and controller != null:
		controller_transform = controller.transform
	else:
		controller_transform = _tracker_pose(controller_tracker, [&"grip", &"default", &"aim"])
	if controller_transform is Transform3D:
		auxiliary[controller_key] = {
			"transform": controller_transform,
			"attachment": "controller_grip_proxy",
		}
		if not copied_hand:
			# A controller grip is useful as the generic humanoid hand pose, but it
			# is not an anatomical palm, wrist, or finger observation. Keep HAND
			# VALID but deliberately not TRACKED.
			var hand_joint := (
				XRBodyTracker.JOINT_LEFT_HAND if left else XRBodyTracker.JOINT_RIGHT_HAND
			)
			body.set_joint_transform(hand_joint, controller_transform)
			body.set_joint_flags(hand_joint, _VALID_INFERRED_FLAGS)


func _copy_scene_hand_skeleton(body: XRBodyTracker, controller: XRController3D, left: bool) -> bool:
	if controller == null:
		return false
	var skeleton := _find_skeleton(controller)
	var tracking_space := controller.get_parent() as Node3D
	if skeleton == null or tracking_space == null:
		return false
	var bone_names := _LEFT_HAND_BONES if left else _RIGHT_HAND_BONES
	var first_body_joint := (
		XRBodyTracker.JOINT_LEFT_PALM if left else XRBodyTracker.JOINT_RIGHT_PALM
	)
	var tracking_space_inverse := tracking_space.global_transform.affine_inverse()
	var copied := false
	for hand_joint in range(mini(bone_names.size(), XRHandTracker.HAND_JOINT_MAX)):
		# Palm_L/R is a mesh helper with neither a reliable anatomical position
		# nor an OpenXR-compatible basis. Do not fabricate a palm observation.
		if hand_joint == XRHandTracker.HAND_JOINT_PALM:
			continue
		var bone := skeleton.find_bone(bone_names[hand_joint])
		if bone < 0:
			continue
		var transform_value := (
			tracking_space_inverse
			* skeleton.global_transform
			* skeleton.get_bone_global_pose(bone)
		)
		transform_value.basis = transform_value.basis.orthonormalized()
		body.set_joint_transform(first_body_joint + hand_joint, transform_value)
		body.set_joint_flags(first_body_joint + hand_joint, _VALID_INFERRED_FLAGS)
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


func _has_valid_position(body: XRBodyTracker) -> bool:
	for joint in range(XRBodyTracker.JOINT_MAX):
		if int(body.get_joint_flags(joint)) & XRBodyTracker.JOINT_FLAG_POSITION_VALID:
			return true
	return false
