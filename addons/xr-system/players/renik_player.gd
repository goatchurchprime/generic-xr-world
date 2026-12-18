extends Node3D

## Local RenIK solve and networked humanoid pose.
const _Inputs = preload("res://addons/xr-system/tracking/tracking_inputs.gd")
const _FINGERS := {
	"ThumbMetacarpal": XRHandTracker.HAND_JOINT_THUMB_METACARPAL,
	"ThumbProximal": XRHandTracker.HAND_JOINT_THUMB_PHALANX_PROXIMAL,
	"ThumbDistal": XRHandTracker.HAND_JOINT_THUMB_PHALANX_DISTAL,
	"IndexProximal": XRHandTracker.HAND_JOINT_INDEX_FINGER_PHALANX_PROXIMAL,
	"IndexIntermediate": XRHandTracker.HAND_JOINT_INDEX_FINGER_PHALANX_INTERMEDIATE,
	"IndexDistal": XRHandTracker.HAND_JOINT_INDEX_FINGER_PHALANX_DISTAL,
	"MiddleProximal": XRHandTracker.HAND_JOINT_MIDDLE_FINGER_PHALANX_PROXIMAL,
	"MiddleIntermediate": XRHandTracker.HAND_JOINT_MIDDLE_FINGER_PHALANX_INTERMEDIATE,
	"MiddleDistal": XRHandTracker.HAND_JOINT_MIDDLE_FINGER_PHALANX_DISTAL,
	"RingProximal": XRHandTracker.HAND_JOINT_RING_FINGER_PHALANX_PROXIMAL,
	"RingIntermediate": XRHandTracker.HAND_JOINT_RING_FINGER_PHALANX_INTERMEDIATE,
	"RingDistal": XRHandTracker.HAND_JOINT_RING_FINGER_PHALANX_DISTAL,
	"LittleProximal": XRHandTracker.HAND_JOINT_PINKY_FINGER_PHALANX_PROXIMAL,
	"LittleIntermediate": XRHandTracker.HAND_JOINT_PINKY_FINGER_PHALANX_INTERMEDIATE,
	"LittleDistal": XRHandTracker.HAND_JOINT_PINKY_FINGER_PHALANX_DISTAL,
}

@onready var _skeleton: Skeleton3D = $Model/Armature/GeneralSkeleton
var _finger_links: Array[Dictionary] = [{}, {}]
var _sized_bones: Dictionary = {}
var _configuration_changed := true
var _applied_body_scale := 1.0
var _last_sent_name: Variant = null


const _RenIKAvatar = preload("res://addons/renik/RenIKAvatar.gd")
const _RenIKSolver = preload("res://addons/renik/RenIKSolver.tscn")
var _avatar: _RenIKAvatar
var _solver: Node3D
var arvrorigin: Node3D
var _inputs: _Inputs


func _ready() -> void:
	_build_finger_links()


func PF_initlocalplayer():
	# Solo and PlayerConnections both initialize the local player.
	if is_instance_valid(_solver):
		return
	var pipeline: Node = get_parent().get("body_pipeline")
	if pipeline == null:
		return
	_inputs = pipeline._tracking
	arvrorigin = pipeline.get_parent().get_node("XROrigin3D")
	_avatar = _RenIKAvatar.new()
	# TaliVali has an extra hock between the lower leg and foot.
	var ankle_parent := _skeleton.get_bone_parent(_skeleton.find_bone("LeftFoot"))
	var skip_hocks := _skeleton.get_bone_parent(ankle_parent) == _skeleton.find_bone("LeftLowerLeg")
	_avatar._prepare(_skeleton, {}, skip_hocks)
	_rebuild_solver()


# Only the panel reset samples height. Spawning must not fit a seated pose.
func _reset_renik() -> void:
	if _avatar == null:
		return
	_fit_standing_height()
	_rebuild_solver()


func _fit_standing_height() -> void:
	var head: Variant = _head_target()
	var rest_height := _skeleton.get_bone_global_rest(_skeleton.find_bone("Head")).origin.y
	if head == null or head.origin.y <= 0.0 or rest_height <= 0.0:
		return
	var fit: float = head.origin.y / rest_height
	if not is_finite(fit) or is_equal_approx(fit, _applied_body_scale):
		return
	# Already fitted finger links are measurements in playspace metres.
	for bone: int in _sized_bones:
		var link := _skeleton.get_bone_pose_position(bone)
		_skeleton.set_bone_pose_position(bone, link * (_applied_body_scale / fit))
	$Model.scale = Vector3.ONE * fit
	_applied_body_scale = fit
	_configuration_changed = true


func _rebuild_solver() -> void:
	if _avatar == null:
		return
	if is_instance_valid(_solver):
		_solver.free()
	var prepared := _avatar._make_skeleton()
	# RenIK measures bone rests on entry. Always start from the authored rig.
	for bone in prepared.get_bone_count():
		var rest := prepared.get_bone_rest(bone)
		rest.origin *= _applied_body_scale
		prepared.set_bone_rest(bone, rest)
	prepared.rotation.y = PI
	_solver = _RenIKSolver.instantiate()
	_solver.initialize(prepared)
	prepared.free()
	# Keep planted feet in world space as the avatar follows the solve.
	_solver.top_level = true
	add_child(_solver)
	var placement := _solver.get_node("CalculationSkeleton/Placement")
	var ankle := _skeleton.get_bone_global_rest(_skeleton.find_bone("LeftFoot")).origin.y
	placement.floor_offset = ankle * _applied_body_scale / placement.left_leg_length


func playername():
	return get_meta(&"avatar_name", "Testkun")


func _head_target() -> Variant:
	if _inputs._view == null or not _inputs._view.is_finite():
		return null
	return _inputs._view * _Inputs._VIEW_TO_HEAD


func _wrist_target(hand: XRHandTracker) -> Variant:
	const WRIST := XRHandTracker.HAND_JOINT_WRIST
	if not _Inputs._valid_joint(hand, WRIST):
		return null
	var wrist := hand.get_hand_joint_transform(WRIST)
	return wrist if wrist.is_finite() else null


func PF_processlocalavatarposition(delta: float) -> void:
	if not is_instance_valid(_solver):
		return
	var space := arvrorigin.global_transform.orthonormalized()
	global_transform = space
	var head: Variant = _head_target()
	var left: Variant = _wrist_target(_inputs._hands[0])
	var right: Variant = _wrist_target(_inputs._hands[1])
	if head == null or left == null or right == null:
		return

	var pose: Skeleton3D = _solver.solve(delta, space * head, space * left, space * right)
	_avatar._apply_pose(pose, _skeleton)

	# Preserve the world solve in the skin's axes. The player carries only
	# locomotion, so the existing hips tracks carry all room-scale motion.
	var hips := _skeleton.find_bone("Hips")
	var world_hips := pose.global_transform * _skeleton.get_bone_global_pose(hips)
	var parent := _skeleton.global_transform * _skeleton.get_bone_global_pose(_skeleton.get_bone_parent(hips))
	# The inverse parent converts metres to model units. Do not cancel the
	# model scale by writing its reciprocal into the hips basis.
	_skeleton.set_bone_pose(hips, (parent.affine_inverse() * world_hips).orthonormalized())
	_apply_fingers(_inputs._hands[0], _finger_links[0])
	_apply_fingers(_inputs._hands[1], _finger_links[1])

	var twovoipmic = get_node_or_null("/root/Main/XRMultiplayerSystem/Viewport/NetworkGateway/VBox/PlayerConnections/VBox/RecordingFeature/TwoVoipMic")
	if twovoipmic:
		var jaw := _skeleton.find_bone("jaw")
		if jaw >= 0:
			_skeleton.set_bone_pose_rotation(jaw, Quaternion.from_euler(Vector3(min(twovoipmic.last_chunkmax*2.0, deg_to_rad(30)), 0.0, 0.0)))


func _apply_fingers(hand: XRHandTracker, links: Dictionary) -> void:
	# Fit offsets once per complete hand. Partial samples still drive rotations.
	var offsets := {}
	var complete := true
	for bone: int in links:
		var link: Vector2i = links[bone]
		if not _Inputs._valid_joint(hand, link.x) or not _Inputs._valid_joint(hand, link.y):
			complete = false
			continue
		var relative := hand.get_hand_joint_transform(link.x).affine_inverse() * hand.get_hand_joint_transform(link.y)
		if not relative.is_finite() or relative.origin.is_zero_approx():
			complete = false
			continue
		_skeleton.set_bone_pose_rotation(bone, relative.basis.get_rotation_quaternion())
		if not _sized_bones.has(bone):
			offsets[bone] = relative.origin / _applied_body_scale
	if complete and not offsets.is_empty():
		for bone: int in offsets:
			_skeleton.set_bone_pose_position(bone, offsets[bone])
			_sized_bones[bone] = true
		_configuration_changed = true


func PF_getavatarconfiguration(only_if_updated: bool) -> Variant:
	var current: String = playername()
	if only_if_updated:
		if not _configuration_changed and _last_sent_name == current:
			return null
		_configuration_changed = false
		_last_sent_name = current

	# A complete set of overrides relative to this model, never animated hips.
	var bone_positions := {}
	for bone: int in _sized_bones:
		var offset := _skeleton.get_bone_pose_position(bone)
		if not offset.is_equal_approx(_skeleton.get_bone_rest(bone).origin):
			bone_positions[String(_skeleton.get_bone_name(bone))] = offset
	return {
		"schema_version": 1,
		"playername": current,
		"body_scale": _applied_body_scale,
		"bone_positions": bone_positions,
	}


func PF_applyavatarconfiguration(configuration: Dictionary) -> void:
	assert(int(configuration.get("schema_version", 0)) == 1)
	var body_scale := float(configuration["body_scale"])
	assert(body_scale > 0.0)
	$Model.scale = Vector3.ONE * body_scale
	set_meta(&"avatar_name", configuration["playername"])
	var bone_positions: Dictionary = configuration["bone_positions"]
	# Dropping a previous override restores that link to its authored length.
	for bone: int in _sized_bones:
		_skeleton.set_bone_pose_position(bone, _skeleton.get_bone_rest(bone).origin)
	_sized_bones.clear()
	for bone_name: String in bone_positions:
		var bone := _skeleton.find_bone(bone_name)
		assert(bone != -1)
		_skeleton.set_bone_pose_position(bone, bone_positions[bone_name])
		_sized_bones[bone] = true
	_applied_body_scale = body_scale


func _build_finger_links() -> void:
	for side in 2:
		var prefix := "Left" if side == 0 else "Right"
		var wrist := _skeleton.find_bone(prefix + "Hand")
		var joints := {wrist: XRHandTracker.HAND_JOINT_WRIST}
		for suffix: String in _FINGERS:
			var bone := _skeleton.find_bone(prefix + suffix)
			if bone >= 0:
				joints[bone] = _FINGERS[suffix]
		for bone: int in joints:
			var parent := _skeleton.get_bone_parent(bone)
			if bone != wrist and joints.has(parent):
				_finger_links[side][bone] = Vector2i(joints[parent], joints[bone])


static func PF_changethinnedframedatafordoppelganger(frame: Dictionary, offset: float) -> void:
	preload("res://addons/xr-system/players/xr_player_avatars.gd")._place_doppelganger(frame, offset)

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
	_rebuild_solver()
	tween = get_tree().create_tween()
	tween.tween_method(set_fade, 1.0, 0.0, 0.34)
	if PlayerConnection != null:
		PlayerConnection.spawninfoforclientprocessed()
	await tween.finished
