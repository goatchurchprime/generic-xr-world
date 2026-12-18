extends SceneTree

const OpenXRBodyInput = preload("res://addons/xr-system/tracking/openxr_body_input.gd")
const LEFT_HAND_SCENE := preload("res://addons/godot-xr-tools/hands/model/Hand_Nails_low_L.gltf")
const RIGHT_HAND_SCENE := preload("res://addons/godot-xr-tools/hands/model/Hand_Nails_low_R.gltf")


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
		camera, left_controller, right_controller,
		func() -> bool: return true
	)
	var body := XRBodyTracker.new()
	var auxiliary: Dictionary = input.capture_into(body, Time.get_ticks_usec())
	var expected_head := camera.transform * Transform3D(
		Basis(Quaternion(0.000203, 0.999999, -0.001117, 0.000167)),
		Vector3(-0.000864, -0.091684, 0.070848)
	)
	var expected_neck := camera.transform * Transform3D(
		Basis(Quaternion(0.000223, 0.991428, -0.130651, 0.000139)),
		Vector3(-0.000897, -0.159028, 0.088910)
	)
	if not body.get_joint_transform(XRBodyTracker.JOINT_HEAD).is_equal_approx(expected_head):
		_fail("simulator XRCamera was not projected to the captured XRBody head")
		return
	if not body.get_joint_transform(XRBodyTracker.JOINT_NECK).is_equal_approx(expected_neck):
		_fail("simulator XRCamera was not projected down to the captured XRBody neck")
		return
	if not _is_valid_but_inferred(body, XRBodyTracker.JOINT_HEAD) \
			or not _is_valid_but_inferred(body, XRBodyTracker.JOINT_NECK):
		_fail("camera-derived anatomical joints falsely claim direct tracking")
		return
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

	var source_skeleton := left_controller.get_child(0).get_node("Armature/Skeleton3D") as Skeleton3D
	var right_source_skeleton := right_controller.get_child(0).get_node(
		"Armature/Skeleton3D") as Skeleton3D
	for item in [
		[source_skeleton, "Wrist_L", XRBodyTracker.JOINT_LEFT_WRIST],
		[source_skeleton, "Index_Proximal_L",
			XRBodyTracker.JOINT_LEFT_INDEX_FINGER_PHALANX_PROXIMAL],
		[right_source_skeleton, "Wrist_R", XRBodyTracker.JOINT_RIGHT_WRIST],
		[right_source_skeleton, "Index_Proximal_R",
			XRBodyTracker.JOINT_RIGHT_INDEX_FINGER_PHALANX_PROXIMAL],
	]:
		var item_skeleton: Skeleton3D = item[0]
		var source_bone := item_skeleton.find_bone(item[1])
		var source_transform: Transform3D = (
			origin.global_transform.affine_inverse()
			* item_skeleton.global_transform
			* item_skeleton.get_bone_global_pose(source_bone)
		)
		var actual := body.get_joint_transform(item[2])
		if not actual.origin.is_equal_approx(source_transform.origin):
			_fail("simulator hand conversion changed %s position" % item[1])
			return

	# Do not assert the implementation's post-rotation back at itself. Check the
	# resulting XRBody frame against geometric convention instead: +Y follows
	# the hand, and the palm normal is -Z on the left and +Z on the right.
	if not _hand_has_xrbody_axes(body, true):
		return
	if not _hand_has_xrbody_axes(body, false):
		return
	for chain: Array in [
		[
			XRBodyTracker.JOINT_LEFT_INDEX_FINGER_PHALANX_PROXIMAL,
			XRBodyTracker.JOINT_LEFT_INDEX_FINGER_PHALANX_INTERMEDIATE,
			XRBodyTracker.JOINT_LEFT_INDEX_FINGER_PHALANX_DISTAL,
			XRBodyTracker.JOINT_LEFT_INDEX_FINGER_TIP,
		],
		[
			XRBodyTracker.JOINT_RIGHT_INDEX_FINGER_PHALANX_PROXIMAL,
			XRBodyTracker.JOINT_RIGHT_INDEX_FINGER_PHALANX_INTERMEDIATE,
			XRBodyTracker.JOINT_RIGHT_INDEX_FINGER_PHALANX_DISTAL,
			XRBodyTracker.JOINT_RIGHT_INDEX_FINGER_TIP,
		],
	]:
		for index in range(chain.size() - 1):
			var parent := body.get_joint_transform(chain[index])
			var child := body.get_joint_transform(chain[index + 1])
			var alignment := parent.basis.y.normalized().dot(
				parent.origin.direction_to(child.origin)
			)
			if alignment < 0.999:
				_fail("simulator finger +Y misses child: %d -> %d, dot=%.6f" % [
					chain[index], chain[index + 1], alignment,
				])
				return

	# Godot has already rotated native OpenXR joints to humanoid axes.
	# A forward-pointing finger must still point down -Z after capture.
	var left_tracker := _make_hand_tracker(&"/user/hand_tracker/left", true)
	var right_tracker := _make_hand_tracker(&"/user/hand_tracker/right", false)
	XRServer.add_tracker(left_tracker)
	XRServer.add_tracker(right_tracker)
	var tracked_body := XRBodyTracker.new()
	input.capture_into(tracked_body, Time.get_ticks_usec())
	for wrist in [XRBodyTracker.JOINT_LEFT_WRIST, XRBodyTracker.JOINT_RIGHT_WRIST]:
		if not tracked_body.get_joint_transform(wrist).basis.is_equal_approx(Basis.IDENTITY):
			_fail("Native wrist orientation changed during capture")
			return
	for joint in [XRBodyTracker.JOINT_LEFT_INDEX_FINGER_PHALANX_PROXIMAL,
			XRBodyTracker.JOINT_RIGHT_INDEX_FINGER_PHALANX_PROXIMAL]:
		var proximal := tracked_body.get_joint_transform(joint)
		var child := tracked_body.get_joint_transform(joint + 1)
		if proximal.basis.y.dot(proximal.origin.direction_to(child.origin)) < 0.999:
			_fail("Native finger +Y no longer points to the next joint")
			return

	XRServer.remove_tracker(left_tracker)
	XRServer.remove_tracker(right_tracker)

	# A bare grip remains auxiliary data. Without the XR Tools anatomical hand
	# model, it must not masquerade as HAND, PALM, WRIST, or finger data.
	left_controller.get_child(0).free()
	right_controller.get_child(0).free()
	var grips_only_body := XRBodyTracker.new()
	var grips_only_auxiliary := input.capture_into(
		grips_only_body, Time.get_ticks_usec())
	for joint in [
		XRBodyTracker.JOINT_LEFT_HAND,
		XRBodyTracker.JOINT_LEFT_PALM,
		XRBodyTracker.JOINT_LEFT_WRIST,
		XRBodyTracker.JOINT_RIGHT_HAND,
		XRBodyTracker.JOINT_RIGHT_PALM,
		XRBodyTracker.JOINT_RIGHT_WRIST,
	]:
		if int(grips_only_body.get_joint_flags(joint)) != 0:
			_fail("controller grip leaked into anatomical XRBody joint %d" % joint)
			return
	if grips_only_auxiliary["left_controller"].is_empty() \
			or grips_only_auxiliary["right_controller"].is_empty():
		_fail("bare controller grips were not retained as auxiliary observations")
		return
	print("XR simulator hand smoke passed: %d inferred joints" % valid_hand_joints)
	main.free()
	quit(0)


func _hand_has_xrbody_axes(body: XRBodyTracker, left: bool) -> bool:
	var wrist_joint := (
		XRBodyTracker.JOINT_LEFT_WRIST if left else XRBodyTracker.JOINT_RIGHT_WRIST
	)
	var middle_joint := (
		XRBodyTracker.JOINT_LEFT_MIDDLE_FINGER_PHALANX_PROXIMAL
		if left else XRBodyTracker.JOINT_RIGHT_MIDDLE_FINGER_PHALANX_PROXIMAL
	)
	var index_joint := (
		XRBodyTracker.JOINT_LEFT_INDEX_FINGER_PHALANX_PROXIMAL
		if left else XRBodyTracker.JOINT_RIGHT_INDEX_FINGER_PHALANX_PROXIMAL
	)
	var pinky_joint := (
		XRBodyTracker.JOINT_LEFT_PINKY_FINGER_PHALANX_PROXIMAL
		if left else XRBodyTracker.JOINT_RIGHT_PINKY_FINGER_PHALANX_PROXIMAL
	)
	var wrist := body.get_joint_transform(wrist_joint)
	var along := wrist.origin.direction_to(
		body.get_joint_transform(middle_joint).origin
	)
	var across := (
		body.get_joint_transform(pinky_joint).origin
		- body.get_joint_transform(index_joint).origin
	)
	var geometric_normal := along.cross(across).normalized()
	var along_dot := wrist.basis.y.normalized().dot(along)
	var normal_dot := geometric_normal.dot(
		-wrist.basis.z.normalized() if left else wrist.basis.z.normalized()
	)
	if along_dot < 0.94 or normal_dot < 0.94:
		_fail("%s simulator wrist violates XRBody axes: along=%.6f normal=%.6f" % [
			"left" if left else "right", along_dot, normal_dot,
		])
		return false
	return true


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


func _make_hand_tracker(name: StringName, left: bool) -> XRHandTracker:
	var tracker := XRHandTracker.new()
	tracker.set_tracker_name(name)
	tracker.set_tracker_hand(
		XRPositionalTracker.TRACKER_HAND_LEFT
		if left else XRPositionalTracker.TRACKER_HAND_RIGHT
	)
	tracker.set_has_tracking_data(true)
	tracker.set_hand_tracking_source(XRHandTracker.HAND_TRACKING_SOURCE_UNOBSTRUCTED)
	tracker.set_hand_joint_transform(
		XRHandTracker.HAND_JOINT_WRIST,
		Transform3D(Basis.IDENTITY, Vector3(-0.2 if left else 0.2, 1.0, -0.4))
	)
	tracker.set_hand_joint_flags(XRHandTracker.HAND_JOINT_WRIST, 0x0f)
	for i in 2:
		var finger := XRHandTracker.HAND_JOINT_INDEX_FINGER_PHALANX_PROXIMAL + i
		tracker.set_hand_joint_transform(finger, Transform3D(Basis(Vector3.RIGHT, -PI / 2),
				Vector3(-0.2 if left else 0.2, 1.0, -0.5 - 0.04 * i)))
		tracker.set_hand_joint_flags(finger, 0x0f)
	return tracker


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
