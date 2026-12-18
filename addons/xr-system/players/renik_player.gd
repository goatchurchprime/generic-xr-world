extends Node3D

## Local RenIK solve and networked humanoid pose.
const _BONE_JOINTS := {
	&"Root": XRBodyTracker.JOINT_ROOT,
	&"Hips": XRBodyTracker.JOINT_HIPS,
	&"Spine": XRBodyTracker.JOINT_SPINE,
	&"Chest": XRBodyTracker.JOINT_CHEST,
	&"UpperChest": XRBodyTracker.JOINT_UPPER_CHEST,
	&"Neck": XRBodyTracker.JOINT_NECK,
	&"Head": XRBodyTracker.JOINT_HEAD,
	&"LeftShoulder": XRBodyTracker.JOINT_LEFT_SHOULDER,
	&"LeftUpperArm": XRBodyTracker.JOINT_LEFT_UPPER_ARM,
	&"LeftLowerArm": XRBodyTracker.JOINT_LEFT_LOWER_ARM,
	&"LeftHand": XRBodyTracker.JOINT_LEFT_HAND,
	&"LeftThumbMetacarpal": XRBodyTracker.JOINT_LEFT_THUMB_METACARPAL,
	&"LeftThumbProximal": XRBodyTracker.JOINT_LEFT_THUMB_PHALANX_PROXIMAL,
	&"LeftThumbDistal": XRBodyTracker.JOINT_LEFT_THUMB_PHALANX_DISTAL,
	&"LeftIndexProximal": XRBodyTracker.JOINT_LEFT_INDEX_FINGER_PHALANX_PROXIMAL,
	&"LeftIndexIntermediate": XRBodyTracker.JOINT_LEFT_INDEX_FINGER_PHALANX_INTERMEDIATE,
	&"LeftIndexDistal": XRBodyTracker.JOINT_LEFT_INDEX_FINGER_PHALANX_DISTAL,
	&"LeftMiddleProximal": XRBodyTracker.JOINT_LEFT_MIDDLE_FINGER_PHALANX_PROXIMAL,
	&"LeftMiddleIntermediate": XRBodyTracker.JOINT_LEFT_MIDDLE_FINGER_PHALANX_INTERMEDIATE,
	&"LeftMiddleDistal": XRBodyTracker.JOINT_LEFT_MIDDLE_FINGER_PHALANX_DISTAL,
	&"LeftRingProximal": XRBodyTracker.JOINT_LEFT_RING_FINGER_PHALANX_PROXIMAL,
	&"LeftRingIntermediate": XRBodyTracker.JOINT_LEFT_RING_FINGER_PHALANX_INTERMEDIATE,
	&"LeftRingDistal": XRBodyTracker.JOINT_LEFT_RING_FINGER_PHALANX_DISTAL,
	&"LeftLittleProximal": XRBodyTracker.JOINT_LEFT_PINKY_FINGER_PHALANX_PROXIMAL,
	&"LeftLittleIntermediate": XRBodyTracker.JOINT_LEFT_PINKY_FINGER_PHALANX_INTERMEDIATE,
	&"LeftLittleDistal": XRBodyTracker.JOINT_LEFT_PINKY_FINGER_PHALANX_DISTAL,
	&"RightShoulder": XRBodyTracker.JOINT_RIGHT_SHOULDER,
	&"RightUpperArm": XRBodyTracker.JOINT_RIGHT_UPPER_ARM,
	&"RightLowerArm": XRBodyTracker.JOINT_RIGHT_LOWER_ARM,
	&"RightHand": XRBodyTracker.JOINT_RIGHT_HAND,
	&"RightThumbMetacarpal": XRBodyTracker.JOINT_RIGHT_THUMB_METACARPAL,
	&"RightThumbProximal": XRBodyTracker.JOINT_RIGHT_THUMB_PHALANX_PROXIMAL,
	&"RightThumbDistal": XRBodyTracker.JOINT_RIGHT_THUMB_PHALANX_DISTAL,
	&"RightIndexProximal": XRBodyTracker.JOINT_RIGHT_INDEX_FINGER_PHALANX_PROXIMAL,
	&"RightIndexIntermediate": XRBodyTracker.JOINT_RIGHT_INDEX_FINGER_PHALANX_INTERMEDIATE,
	&"RightIndexDistal": XRBodyTracker.JOINT_RIGHT_INDEX_FINGER_PHALANX_DISTAL,
	&"RightMiddleProximal": XRBodyTracker.JOINT_RIGHT_MIDDLE_FINGER_PHALANX_PROXIMAL,
	&"RightMiddleIntermediate": XRBodyTracker.JOINT_RIGHT_MIDDLE_FINGER_PHALANX_INTERMEDIATE,
	&"RightMiddleDistal": XRBodyTracker.JOINT_RIGHT_MIDDLE_FINGER_PHALANX_DISTAL,
	&"RightRingProximal": XRBodyTracker.JOINT_RIGHT_RING_FINGER_PHALANX_PROXIMAL,
	&"RightRingIntermediate": XRBodyTracker.JOINT_RIGHT_RING_FINGER_PHALANX_INTERMEDIATE,
	&"RightRingDistal": XRBodyTracker.JOINT_RIGHT_RING_FINGER_PHALANX_DISTAL,
	&"RightLittleProximal": XRBodyTracker.JOINT_RIGHT_PINKY_FINGER_PHALANX_PROXIMAL,
	&"RightLittleIntermediate": XRBodyTracker.JOINT_RIGHT_PINKY_FINGER_PHALANX_INTERMEDIATE,
	&"RightLittleDistal": XRBodyTracker.JOINT_RIGHT_PINKY_FINGER_PHALANX_DISTAL,
	&"LeftUpperLeg": XRBodyTracker.JOINT_LEFT_UPPER_LEG,
	&"LeftLowerLeg": XRBodyTracker.JOINT_LEFT_LOWER_LEG,
	&"LeftFoot": XRBodyTracker.JOINT_LEFT_FOOT,
	&"LeftToes": XRBodyTracker.JOINT_LEFT_TOES,
	&"RightUpperLeg": XRBodyTracker.JOINT_RIGHT_UPPER_LEG,
	&"RightLowerLeg": XRBodyTracker.JOINT_RIGHT_LOWER_LEG,
	&"RightFoot": XRBodyTracker.JOINT_RIGHT_FOOT,
	&"RightToes": XRBodyTracker.JOINT_RIGHT_TOES,
}

@onready var _skeleton: Skeleton3D = $Armature/GeneralSkeleton
var _joint_bones: Dictionary = {}
var _joint_parents: Dictionary = {}
var _sized_bones: Dictionary = {}
var _dimensions_initialized := false
var _applied_body_scale := 1.0
var _avatar_configuration_revision := 0


const _RenIKAvatar = preload("res://addons/renik/RenIKAvatar.gd")
const _RenIKSolver = preload("res://addons/renik/RenIKSolver.tscn")
var _avatar: _RenIKAvatar
var _solver: Node3D
var arvrorigin: Node3D
var _pipeline: Node


func _ready() -> void:
	_build_joint_table()


func PF_initlocalplayer():
	# Solo and PlayerConnections both initialize the local player.
	if is_instance_valid(_solver):
		return
	_pipeline = get_parent().get("body_pipeline")
	if _pipeline == null:
		return
	arvrorigin = _pipeline.get_parent().get_node("XROrigin3D")
	_avatar = _RenIKAvatar.new()
	# TaliVali has an extra hock between the lower leg and foot.
	var ankle_parent := _skeleton.get_bone_parent(_skeleton.find_bone("LeftFoot"))
	var skip_hocks := _skeleton.get_bone_parent(ankle_parent) == _skeleton.find_bone("LeftLowerLeg")
	_avatar._prepare(_skeleton, {}, skip_hocks)
	_reset_renik()


func _reset_renik() -> void:
	if _avatar == null:
		return
	if is_instance_valid(_solver):
		_solver.free()
	var prepared := _avatar._make_skeleton()
	prepared.rotation.y = PI
	_solver = _RenIKSolver.instantiate()
	_solver.initialize(prepared)
	prepared.free()
	# Keep planted feet in world space as the avatar follows the solve.
	_solver.top_level = true
	add_child(_solver)
	var placement := _solver.get_node("CalculationSkeleton/Placement")
	var ankle := _skeleton.get_bone_global_rest(_skeleton.find_bone("LeftFoot")).origin.y
	placement.floor_offset = ankle / placement.left_leg_length


func playername():
	return get_meta(&"avatar_name", "Testkun")


func _target(body: XRBodyTracker, joint: int, space: Transform3D) -> Variant:
	if not _joint_has_transform(body, joint):
		return null
	var pose := body.get_joint_transform(joint)
	return space * pose if pose.is_finite() else null


func PF_processlocalavatarposition(delta: float) -> void:
	if not is_instance_valid(_solver):
		return
	var body: XRBodyTracker = _pipeline.observed_body
	var space := arvrorigin.global_transform.orthonormalized()
	var head: Variant = _target(body, XRBodyTracker.JOINT_HEAD, space)
	var left: Variant = _target(body, XRBodyTracker.JOINT_LEFT_WRIST, space)
	var right: Variant = _target(body, XRBodyTracker.JOINT_RIGHT_WRIST, space)
	if left == null:
		left = _target(body, XRBodyTracker.JOINT_LEFT_HAND, space)
	if right == null:
		right = _target(body, XRBodyTracker.JOINT_RIGHT_HAND, space)
	if head == null or left == null or right == null:
		return

	var pose: Skeleton3D = _solver.solve(delta, head, left, right,
		_target(body, XRBodyTracker.JOINT_LEFT_FOOT, space),
		_target(body, XRBodyTracker.JOINT_RIGHT_FOOT, space))
	_avatar._apply_pose(pose, _skeleton)

	# Split world motion between the networked player root and local hips.
	# Preserve the applied skin axes and keep pitch and roll on the hips.
	var hips := _skeleton.find_bone("Hips")
	var world_hips := pose.global_transform * _skeleton.get_bone_global_pose(hips)
	var local := space.affine_inverse() * world_hips
	var anchor := Transform3D(Basis(Vector3.UP, local.basis.get_euler().y),
		Vector3(local.origin.x, 0.0, local.origin.z))
	global_transform = space * anchor
	var parent := _skeleton.global_transform * _skeleton.get_bone_global_pose(_skeleton.get_bone_parent(hips))
	_skeleton.set_bone_pose(hips, parent.affine_inverse() * world_hips)
	_apply_fingers(body)


func _apply_fingers(body: XRBodyTracker) -> void:
	# Fit each hand once from a complete observation. Keep the solver's wrist
	# and the authored arm lengths. Animation then changes rotations only.
	var offsets := {}
	var complete := [true, true]
	for joint: int in _joint_bones:
		if joint < XRBodyTracker.JOINT_LEFT_PALM or joint == XRBodyTracker.JOINT_RIGHT_HAND:
			continue
		var parent: int = _joint_parents[joint]
		if parent == XRBodyTracker.JOINT_LEFT_HAND:
			parent = XRBodyTracker.JOINT_LEFT_WRIST
		elif parent == XRBodyTracker.JOINT_RIGHT_HAND:
			parent = XRBodyTracker.JOINT_RIGHT_WRIST
		var side := 0 if joint < XRBodyTracker.JOINT_RIGHT_HAND else 1
		if parent < 0 or not _joint_has_transform(body, joint) or not _joint_has_transform(body, parent):
			complete[side] = false
			continue
		var relative := body.get_joint_transform(parent).affine_inverse() * body.get_joint_transform(joint)
		if not relative.is_finite() or relative.origin.is_zero_approx():
			complete[side] = false
			continue
		var bone: int = _joint_bones[joint]
		_skeleton.set_bone_pose_rotation(bone, relative.basis.get_rotation_quaternion())
		if not _sized_bones.has(bone):
			offsets[joint] = relative.origin

	var changed := false
	for joint: int in offsets:
		if not complete[0 if joint < XRBodyTracker.JOINT_RIGHT_HAND else 1]:
			continue
		var bone: int = _joint_bones[joint]
		_skeleton.set_bone_pose_position(bone, offsets[joint])
		_sized_bones[bone] = true
		changed = true
	if changed:
		_dimensions_initialized = true
		_avatar_configuration_revision += 1


func PF_getavatarconfiguration() -> Dictionary:
	if not _dimensions_initialized:
		return {}
	var bone_positions := {}
	for joint: int in _joint_bones:
		var bone: int = _joint_bones[joint]
		bone_positions[String(_skeleton.get_bone_name(bone))] = (
			_skeleton.get_bone_pose_position(bone)
		)
	return {
		"schema_version": 1,
		"revision": _avatar_configuration_revision,
		"body_scale": _applied_body_scale,
		"bone_positions": bone_positions,
	}


func PF_applyavatarconfiguration(configuration: Dictionary) -> void:
	assert(int(configuration.get("schema_version", 0)) == 1)
	var body_scale := float(configuration["body_scale"])
	assert(body_scale > 0.0)
	var root_bone: int = _joint_bones[XRBodyTracker.JOINT_ROOT]
	_skeleton.set_bone_pose_scale(root_bone, Vector3.ONE * body_scale)
	var bone_positions: Dictionary = configuration["bone_positions"]
	_sized_bones.clear()
	for bone_name: String in bone_positions:
		var bone := _skeleton.find_bone(bone_name)
		assert(bone != -1)
		_skeleton.set_bone_pose_position(bone, bone_positions[bone_name])
		_sized_bones[bone] = true
	_applied_body_scale = body_scale
	_dimensions_initialized = true
	_avatar_configuration_revision = int(configuration["revision"])


func _joint_has_transform(body: XRBodyTracker, joint: int) -> bool:
	var flags := int(body.get_joint_flags(joint))
	var required := (
		XRBodyTracker.JOINT_FLAG_POSITION_VALID
		| XRBodyTracker.JOINT_FLAG_ORIENTATION_VALID
	)
	return flags > 0 and flags & required == required


func _build_joint_table() -> void:
	var bone_joints: Dictionary = {}
	for bone_name: StringName in _BONE_JOINTS:
		var bone := _skeleton.find_bone(bone_name)
		if bone == -1:
			continue
		var joint: int = _BONE_JOINTS[bone_name]
		_joint_bones[joint] = bone
		bone_joints[bone] = joint

	for joint: int in _joint_bones:
		var parent_bone := _skeleton.get_bone_parent(_joint_bones[joint])
		_joint_parents[joint] = (
			XRBodyTracker.JOINT_ROOT
			if parent_bone == -1
			else bone_joints.get(parent_bone, -1)
		)


const _PLAYER_ROOT_POSITION_TRACK := 0
const _PLAYER_ROOT_ROTATION_TRACK := 1

static func PF_changethinnedframedatafordoppelganger(frame: Dictionary, offset: float) -> void:
	if frame.has(NCONSTANTS.CFI_TIMESTAMP):
		frame[NCONSTANTS.CFI_TIMESTAMP] += offset
	if frame.has(NCONSTANTS.CFI_TIMESTAMPPREV):
		frame[NCONSTANTS.CFI_TIMESTAMPPREV] += offset
	var position_key: int = NCONSTANTS.CFI_ANIMTRACKS + _PLAYER_ROOT_POSITION_TRACK
	var rotation_key: int = NCONSTANTS.CFI_ANIMTRACKS + _PLAYER_ROOT_ROTATION_TRACK
	if frame.has(position_key):
		frame[position_key].z -= 1.0
	if frame.has(rotation_key):
		frame[rotation_key] *= Quaternion(Vector3.UP, deg_to_rad(180.0))

func PF_spawninfo_fornewplayer():
	var spawnpos = transform.origin + Vector3(1,0,-1.5)
	var spawnrot = transform.basis.get_rotation_quaternion()*Quaternion(Vector3(0,1,0), deg_to_rad(45))
	return { "spawnpointtransform":Transform3D(spawnrot, spawnpos) }

func set_fade(p_value : float):
	XRToolsFade.set_fade("spawnpoint", Color(0, 0, 0, p_value))

func PF_spawninfo_receivedfromserver(sfd, PlayerConnection):
	if arvrorigin == null:
		return
	var tween = get_tree().create_tween()
	tween.tween_method(set_fade, 0.0, 1.0, 0.34)
	await tween.finished
	arvrorigin.transform = sfd["spawnpointtransform"]
	_reset_renik()
	tween = get_tree().create_tween()
	tween.tween_method(set_fade, 1.0, 0.0, 0.34)
	if PlayerConnection != null:
		PlayerConnection.spawninfoforclientprocessed()
	await tween.finished
