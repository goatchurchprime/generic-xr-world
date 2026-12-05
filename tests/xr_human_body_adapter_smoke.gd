extends SceneTree

const XRHumanBodyAdapter = preload("res://addons/xr-system/tracking/xr_human_body_adapter.gd")
const TEST_KUN := preload("res://addons/xr-system/players/assets/test_kun/test_kun_avatar.tscn")

const VALID_TRACKED := (
	XRBodyTracker.JOINT_FLAG_ORIENTATION_VALID
	| XRBodyTracker.JOINT_FLAG_ORIENTATION_TRACKED
	| XRBodyTracker.JOINT_FLAG_POSITION_VALID
	| XRBodyTracker.JOINT_FLAG_POSITION_TRACKED
)


func _initialize() -> void:
	var owner := Node.new()
	root.add_child(owner)
	var adapter := XRHumanBodyAdapter.new()
	if not adapter.initialize(owner):
		_fail(adapter.get_last_error())
		return

	var observed := XRBodyTracker.new()
	observed.set_has_tracking_data(true)
	_set_joint(observed, XRBodyTracker.JOINT_HEAD, Vector3(0.0, 1.70, 0.0))
	_set_joint(observed, XRBodyTracker.JOINT_LEFT_HAND, Vector3(-0.42, 1.28, -0.18))
	_set_joint(observed, XRBodyTracker.JOINT_RIGHT_HAND, Vector3(0.42, 1.28, -0.18))
	var finger_transform := Transform3D(Basis.IDENTITY, Vector3(-0.50, 1.26, -0.25))
	observed.set_joint_transform(XRBodyTracker.JOINT_LEFT_INDEX_FINGER_TIP, finger_transform)
	observed.set_joint_flags(XRBodyTracker.JOINT_LEFT_INDEX_FINGER_TIP, VALID_TRACKED)
	observed.set_body_flags(XRBodyTracker.BODY_FLAG_HANDS_SUPPORTED)

	var completed := adapter.update(observed, 1_000_000, {})
	for joint in [
		XRBodyTracker.JOINT_HIPS,
		XRBodyTracker.JOINT_SPINE,
		XRBodyTracker.JOINT_LEFT_UPPER_ARM,
		XRBodyTracker.JOINT_LEFT_LOWER_LEG,
	]:
		if not int(completed.get_joint_flags(joint)) & XRBodyTracker.JOINT_FLAG_POSITION_VALID:
			_fail("XR Human did not complete joint %d" % joint)
			return
	if completed.get_joint_transform(XRBodyTracker.JOINT_LEFT_INDEX_FINGER_TIP) != finger_transform:
		_fail("observed finger joint was not preserved")
		return

	var shoulder := completed.get_joint_transform(XRBodyTracker.JOINT_LEFT_UPPER_ARM)
	var elbow := completed.get_joint_transform(XRBodyTracker.JOINT_LEFT_LOWER_ARM)
	var expected_direction := (elbow.origin - shoulder.origin).normalized()
	if shoulder.basis.y.normalized().dot(expected_direction) < 0.999:
		_fail("completed body orientation does not aim +Y at its child")
		return

	var test_kun := TEST_KUN.instantiate()
	root.add_child(test_kun)
	await process_frame
	test_kun.apply_body(completed)
	var skeleton := test_kun.get_node("Armature/GeneralSkeleton") as Skeleton3D
	if skeleton.find_bone("LeftUpperArm") == -1:
		_fail("Test-Kun humanoid bone mapping is unavailable")
		return
	print("XR_HUMAN_BODY_ADAPTER_OK")
	quit()


func _set_joint(body: XRBodyTracker, joint: int, position: Vector3) -> void:
	body.set_joint_transform(joint, Transform3D(Basis.IDENTITY, position))
	body.set_joint_flags(joint, VALID_TRACKED)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
