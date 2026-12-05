extends RefCounted

## Private bridge between XR Human's canonical dictionary and Godot's
## XRBodyTracker. The estimator remains manually clocked and independent of
## XRServer; this adapter owns one stable output tracker for XRSystem.

const _VALID_FLAGS := (
	XRBodyTracker.JOINT_FLAG_ORIENTATION_VALID
	| XRBodyTracker.JOINT_FLAG_POSITION_VALID
)
const _TRACKED_FLAGS := (
	_VALID_FLAGS
	| XRBodyTracker.JOINT_FLAG_ORIENTATION_TRACKED
	| XRBodyTracker.JOINT_FLAG_POSITION_TRACKED
)

# The aliases match XR Human's existing Godot humanoid mapping. In particular,
# its canonical wrist is the origin of Godot's LeftHand/RightHand bone.
const _CANONICAL_TO_BODY := {
	XRBodyTracker.JOINT_ROOT: [&"root"],
	XRBodyTracker.JOINT_HIPS: [&"hips"],
	XRBodyTracker.JOINT_SPINE: [&"spine_lower"],
	XRBodyTracker.JOINT_CHEST: [&"spine_upper"],
	XRBodyTracker.JOINT_UPPER_CHEST: [&"chest"],
	XRBodyTracker.JOINT_NECK: [&"neck_lower", &"neck_upper"],
	XRBodyTracker.JOINT_HEAD: [&"head"],
	XRBodyTracker.JOINT_LEFT_SHOULDER: [&"left_clavicle"],
	XRBodyTracker.JOINT_LEFT_UPPER_ARM: [&"left_shoulder"],
	XRBodyTracker.JOINT_LEFT_LOWER_ARM: [&"left_elbow"],
	XRBodyTracker.JOINT_LEFT_HAND: [&"left_wrist", &"left_hand"],
	XRBodyTracker.JOINT_RIGHT_SHOULDER: [&"right_clavicle"],
	XRBodyTracker.JOINT_RIGHT_UPPER_ARM: [&"right_shoulder"],
	XRBodyTracker.JOINT_RIGHT_LOWER_ARM: [&"right_elbow"],
	XRBodyTracker.JOINT_RIGHT_HAND: [&"right_wrist", &"right_hand"],
	XRBodyTracker.JOINT_LEFT_UPPER_LEG: [&"left_hip"],
	XRBodyTracker.JOINT_LEFT_LOWER_LEG: [&"left_knee"],
	XRBodyTracker.JOINT_LEFT_FOOT: [&"left_ankle"],
	XRBodyTracker.JOINT_LEFT_TOES: [&"left_foot", &"left_toes"],
	XRBodyTracker.JOINT_RIGHT_UPPER_LEG: [&"right_hip"],
	XRBodyTracker.JOINT_RIGHT_LOWER_LEG: [&"right_knee"],
	XRBodyTracker.JOINT_RIGHT_FOOT: [&"right_ankle"],
	XRBodyTracker.JOINT_RIGHT_TOES: [&"right_foot", &"right_toes"],
}

# XR Human currently derives many joint positions before it derives their
# OpenXR/Godot-compatible orientations. Aim each inferred joint's +Y axis at
# the primary child. Branch joints deliberately follow the humanoid trunk;
# shoulder and hip branch origins retain their own child directions.
const _PRIMARY_CHILD := {
	XRBodyTracker.JOINT_ROOT: XRBodyTracker.JOINT_HIPS,
	XRBodyTracker.JOINT_HIPS: XRBodyTracker.JOINT_SPINE,
	XRBodyTracker.JOINT_SPINE: XRBodyTracker.JOINT_CHEST,
	XRBodyTracker.JOINT_CHEST: XRBodyTracker.JOINT_UPPER_CHEST,
	XRBodyTracker.JOINT_UPPER_CHEST: XRBodyTracker.JOINT_NECK,
	XRBodyTracker.JOINT_NECK: XRBodyTracker.JOINT_HEAD,
	XRBodyTracker.JOINT_LEFT_SHOULDER: XRBodyTracker.JOINT_LEFT_UPPER_ARM,
	XRBodyTracker.JOINT_LEFT_UPPER_ARM: XRBodyTracker.JOINT_LEFT_LOWER_ARM,
	XRBodyTracker.JOINT_LEFT_LOWER_ARM: XRBodyTracker.JOINT_LEFT_HAND,
	XRBodyTracker.JOINT_RIGHT_SHOULDER: XRBodyTracker.JOINT_RIGHT_UPPER_ARM,
	XRBodyTracker.JOINT_RIGHT_UPPER_ARM: XRBodyTracker.JOINT_RIGHT_LOWER_ARM,
	XRBodyTracker.JOINT_RIGHT_LOWER_ARM: XRBodyTracker.JOINT_RIGHT_HAND,
	XRBodyTracker.JOINT_LEFT_UPPER_LEG: XRBodyTracker.JOINT_LEFT_LOWER_LEG,
	XRBodyTracker.JOINT_LEFT_LOWER_LEG: XRBodyTracker.JOINT_LEFT_FOOT,
	XRBodyTracker.JOINT_LEFT_FOOT: XRBodyTracker.JOINT_LEFT_TOES,
	XRBodyTracker.JOINT_RIGHT_UPPER_LEG: XRBodyTracker.JOINT_RIGHT_LOWER_LEG,
	XRBodyTracker.JOINT_RIGHT_LOWER_LEG: XRBodyTracker.JOINT_RIGHT_FOOT,
	XRBodyTracker.JOINT_RIGHT_FOOT: XRBodyTracker.JOINT_RIGHT_TOES,
}

var output_body := XRBodyTracker.new()
var _estimator: Node
var _last_error := ""


func initialize(owner: Node) -> bool:
	if not ClassDB.class_exists(&"XRHumanEstimator"):
		_last_error = "XRHumanEstimator is unavailable; install the xrhuman addon"
		return false
	_estimator = ClassDB.instantiate(&"XRHumanEstimator") as Node
	if _estimator == null:
		_last_error = "XRHumanEstimator could not be instantiated"
		return false
	owner.add_child(_estimator)
	_last_error = ""
	return true


func update(observed: XRBodyTracker, timestamp_usec: int, _auxiliary: Dictionary) -> XRBodyTracker:
	_copy_observation(observed)
	if _estimator == null:
		return output_body

	var head := _first_valid_transform(observed, [XRBodyTracker.JOINT_HEAD])
	var left_hand := _first_valid_transform(observed, [
		XRBodyTracker.JOINT_LEFT_HAND,
		XRBodyTracker.JOINT_LEFT_PALM,
		XRBodyTracker.JOINT_LEFT_WRIST,
	])
	var right_hand := _first_valid_transform(observed, [
		XRBodyTracker.JOINT_RIGHT_HAND,
		XRBodyTracker.JOINT_RIGHT_PALM,
		XRBodyTracker.JOINT_RIGHT_WRIST,
	])
	if head == null or left_hand == null or right_hand == null:
		_last_error = "XR Human three-point input requires head and both hands"
		return output_body

	var human_state: Dictionary = _estimator.call(
		"update_three_point", timestamp_usec, head, left_hand, right_hand
	)
	if human_state.is_empty():
		_last_error = str(_estimator.call("get_last_error"))
		return output_body
	_apply_human_state(human_state)
	_last_error = ""
	return output_body


func get_last_error() -> String:
	return _last_error


func _copy_observation(source: XRBodyTracker) -> void:
	output_body.set_has_tracking_data(source.get_has_tracking_data())
	output_body.set_body_flags(source.get_body_flags())
	for joint in range(XRBodyTracker.JOINT_MAX):
		output_body.set_joint_flags(joint, source.get_joint_flags(joint))
		output_body.set_joint_transform(joint, source.get_joint_transform(joint))


func _apply_human_state(human_state: Dictionary) -> void:
	var joints: Dictionary = human_state.get("joints", {})
	var inferred_joints: Array[int] = []
	for body_joint: int in _CANONICAL_TO_BODY:
		var item := _first_canonical_joint(joints, _CANONICAL_TO_BODY[body_joint])
		if item.is_empty():
			continue
		var transform_value: Variant = item.get("transform")
		if not transform_value is Transform3D:
			continue
		var provenance := str(item.get("provenance", "inferred"))
		output_body.set_joint_transform(body_joint, transform_value)
		output_body.set_joint_flags(
			body_joint,
			_TRACKED_FLAGS if provenance == "observed" else _VALID_FLAGS
		)
		if provenance != "observed":
			inferred_joints.append(body_joint)

	for joint: int in inferred_joints:
		_aim_at_primary_child(joint)

	var body_flags := (
		XRBodyTracker.BODY_FLAG_UPPER_BODY_SUPPORTED
		| XRBodyTracker.BODY_FLAG_LOWER_BODY_SUPPORTED
	)
	if int(output_body.get_body_flags()) & XRBodyTracker.BODY_FLAG_HANDS_SUPPORTED:
		body_flags |= XRBodyTracker.BODY_FLAG_HANDS_SUPPORTED
	output_body.set_body_flags(body_flags)
	output_body.set_has_tracking_data(not joints.is_empty())


func _first_canonical_joint(joints: Dictionary, names: Array) -> Dictionary:
	for name: StringName in names:
		var value: Variant = joints.get(name)
		if value is Dictionary:
			return value
	return {}


func _aim_at_primary_child(joint: int) -> void:
	if not _PRIMARY_CHILD.has(joint):
		return
	var child: int = _PRIMARY_CHILD[joint]
	if not _has_valid_position(output_body, child):
		return
	var transform_value := output_body.get_joint_transform(joint)
	var delta := output_body.get_joint_transform(child).origin - transform_value.origin
	if delta.length_squared() <= 0.00000001:
		return
	transform_value.basis = Basis(Quaternion(Vector3.UP, delta.normalized()))
	output_body.set_joint_transform(joint, transform_value)


func _first_valid_transform(body: XRBodyTracker, joints: Array) -> Variant:
	for joint: int in joints:
		if _has_valid_position(body, joint):
			return body.get_joint_transform(joint)
	return null


func _has_valid_position(body: XRBodyTracker, joint: int) -> bool:
	return bool(int(body.get_joint_flags(joint)) & XRBodyTracker.JOINT_FLAG_POSITION_VALID)
