extends SceneTree

const OpenXRBodyInput = preload("res://addons/xr-system/tracking/openxr_body_input.gd")
const LEFT_HAND_SCENE := preload("res://addons/godot-xr-tools/hands/model/Hand_Nails_low_L.gltf")
const RIGHT_HAND_SCENE := preload("res://addons/godot-xr-tools/hands/model/Hand_Nails_low_R.gltf")
const THREE_POINT_PLAYER := preload("res://addons/xr-system/players/three_point_player.tscn")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var main := Node3D.new()
	main.name = "Main"
	var xr_system := Node3D.new()
	xr_system.name = "XRSystem"
	var origin := XROrigin3D.new()
	origin.name = "XROrigin3D"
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
	xr_system.add_child(origin)
	main.add_child(xr_system)
	root.add_child(main)
	await process_frame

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

	var player := THREE_POINT_PLAYER.instantiate()
	main.add_child(player)
	await process_frame
	player.PF_setlocalbodyobservation(body, Transform3D.IDENTITY, auxiliary)
	var source_skeleton := left_controller.get_child(0).get_node("Armature/Skeleton3D") as Skeleton3D
	var player_hand := player.get_node("hand_l") as Node3D
	var player_skeleton := player_hand.get_node("Armature/Skeleton3D") as Skeleton3D
	var source_index := source_skeleton.find_bone("Index_Proximal_L")
	var player_index := player_skeleton.find_bone("Index_Proximal_L")
	var source_rotation := source_skeleton.get_bone_pose_rotation(source_index)
	var player_rotation := player_skeleton.get_bone_pose_rotation(player_index)
	if absf(source_rotation.dot(player_rotation)) < 0.9999:
		_fail("three-point player did not copy the body finger orientation")
		return
	var player_wrist := player_skeleton.find_bone("Wrist_L")
	var player_wrist_transform: Transform3D = (
		player.global_transform.affine_inverse()
		* player_skeleton.global_transform
		* player_skeleton.get_bone_global_pose(player_wrist)
	)
	var body_wrist := body.get_joint_transform(XRBodyTracker.JOINT_LEFT_WRIST)
	if not player_wrist_transform.is_equal_approx(body_wrist):
		_fail("three-point player wrist was not aligned to the body wrist")
		return
	print("XR simulator hand smoke passed: %d inferred joints" % valid_hand_joints)
	main.free()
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
