extends SceneTree

const OpenXRBodyInput = preload("res://addons/xr-system/tracking/openxr_body_input.gd")
const LEFT_HAND_SCENE := preload("res://addons/godot-xr-tools/hands/model/Hand_Nails_low_L.gltf")
const RIGHT_HAND_SCENE := preload("res://addons/godot-xr-tools/hands/model/Hand_Nails_low_R.gltf")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var origin := XROrigin3D.new()
	var camera := XRCamera3D.new()
	var left_controller := XRController3D.new()
	var right_controller := XRController3D.new()
	left_controller.tracker = &"left_hand"
	right_controller.tracker = &"right_hand"
	origin.add_child(camera)
	origin.add_child(left_controller)
	origin.add_child(right_controller)
	left_controller.add_child(LEFT_HAND_SCENE.instantiate())
	right_controller.add_child(RIGHT_HAND_SCENE.instantiate())
	root.add_child(origin)

	var input := OpenXRBodyInput.new(
		camera, left_controller, right_controller, func() -> bool: return true
	)
	var body := XRBodyTracker.new()
	var auxiliary: Dictionary = input.capture_into(body, Time.get_ticks_usec())
	var valid_hand_joints := 0
	for joint in range(XRBodyTracker.JOINT_LEFT_WRIST, XRBodyTracker.JOINT_LEFT_PINKY_FINGER_TIP + 1):
		if not _is_valid_but_inferred(body, joint):
			_fail("left simulator hand joint %d was not valid-but-inferred" % joint)
			return
		valid_hand_joints += 1
	for joint in range(XRBodyTracker.JOINT_RIGHT_WRIST, XRBodyTracker.JOINT_RIGHT_PINKY_FINGER_TIP + 1):
		if not _is_valid_but_inferred(body, joint):
			_fail("right simulator hand joint %d was not valid-but-inferred" % joint)
			return
		valid_hand_joints += 1
	if auxiliary["left_hand_source"] != XRHandTracker.HAND_TRACKING_SOURCE_CONTROLLER:
		_fail("left simulator hand source was not controller-derived")
		return
	if auxiliary["right_hand_source"] != XRHandTracker.HAND_TRACKING_SOURCE_CONTROLLER:
		_fail("right simulator hand source was not controller-derived")
		return
	if int(body.get_joint_flags(XRBodyTracker.JOINT_LEFT_PALM)) != 0:
		_fail("left XR Tools helper palm was published as an observation")
		return
	if int(body.get_joint_flags(XRBodyTracker.JOINT_RIGHT_PALM)) != 0:
		_fail("right XR Tools helper palm was published as an observation")
		return
	print("XR simulator hand smoke passed: %d inferred joints" % valid_hand_joints)
	origin.free()
	quit(0)


func _is_valid_but_inferred(body: XRBodyTracker, joint: int) -> bool:
	var flags := int(body.get_joint_flags(joint))
	var required := (
		XRBodyTracker.JOINT_FLAG_ORIENTATION_VALID
		| XRBodyTracker.JOINT_FLAG_POSITION_VALID
	)
	var tracked := (
		XRBodyTracker.JOINT_FLAG_ORIENTATION_TRACKED
		| XRBodyTracker.JOINT_FLAG_POSITION_TRACKED
	)
	return flags & required == required and flags & tracked == 0


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
