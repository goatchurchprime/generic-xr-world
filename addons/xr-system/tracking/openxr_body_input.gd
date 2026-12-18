extends "res://addons/xr-system/tracking/tracking_inputs.gd"

## Diagnostic projection for the stick view and frame export.
const _VIEW_TO_XRBODY_NECK := Transform3D(
	Basis(Quaternion(0.000223, 0.991428, -0.130651, 0.000139)),
	Vector3(-0.000897, -0.159028, 0.088910)
)


func capture_into(body: XRBodyTracker, timestamp_usec: int) -> Dictionary:
	_sample()
	return _write_diagnostics(body, timestamp_usec)


func _write_diagnostics(body: XRBodyTracker, timestamp_usec: int) -> Dictionary:
	_clear(body)
	var auxiliary := {
		"timestamp_usec": timestamp_usec,
		"left_hand_source": XRHandTracker.HAND_TRACKING_SOURCE_NOT_TRACKED,
		"right_hand_source": XRHandTracker.HAND_TRACKING_SOURCE_NOT_TRACKED,
		"left_controller": {},
		"right_controller": {},
	}
	_copy_head_and_neck(body)
	_copy_hand(body, true, auxiliary)
	_copy_hand(body, false, auxiliary)
	body.set_has_tracking_data(_has_valid_position(body))
	return auxiliary


func _clear(body: XRBodyTracker) -> void:
	body.set_has_tracking_data(false)
	body.set_body_flags(0)
	for joint in range(XRBodyTracker.JOINT_MAX):
		body.set_joint_flags(joint, 0)


func _copy_head_and_neck(body: XRBodyTracker) -> void:
	if _view == null:
		return
	body.set_joint_transform(XRBodyTracker.JOINT_HEAD, _view * _VIEW_TO_HEAD)
	body.set_joint_flags(XRBodyTracker.JOINT_HEAD, _VALID_INFERRED_FLAGS)
	body.set_joint_transform(XRBodyTracker.JOINT_NECK, _view * _VIEW_TO_XRBODY_NECK)
	body.set_joint_flags(XRBodyTracker.JOINT_NECK, _VALID_INFERRED_FLAGS)


func _copy_hand(body: XRBodyTracker, left: bool, auxiliary: Dictionary) -> void:
	var hand := _hands[0 if left else 1]
	var source_key := "left_hand_source" if left else "right_hand_source"
	var controller_key := "left_controller" if left else "right_controller"
	var controller := _left_controller if left else _right_controller
	var first_body_joint := (
		XRBodyTracker.JOINT_LEFT_PALM if left else XRBodyTracker.JOINT_RIGHT_PALM
	)
	auxiliary[source_key] = hand.get_hand_tracking_source()
	if hand.get_has_tracking_data():
		for joint in XRHandTracker.HAND_JOINT_MAX:
			var flags := hand.get_hand_joint_flags(joint)
			if flags:
				body.set_joint_flags(first_body_joint + joint, flags)
				body.set_joint_transform(first_body_joint + joint, hand.get_hand_joint_transform(joint))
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
		# The grip is an external object pose, not an anatomical XRBody joint.
		# A controller-specific hand model may infer a wrist and fingers around
		# it upstream; never write the grip transform into XRBody itself.


func _has_valid_position(body: XRBodyTracker) -> bool:
	for joint in range(XRBodyTracker.JOINT_MAX):
		if int(body.get_joint_flags(joint)) & XRBodyTracker.JOINT_FLAG_POSITION_VALID:
			return true
	return false
