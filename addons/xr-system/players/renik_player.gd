extends Node3D

const _Version = preload("res://addons/xr-system/players/xr_player_avatars.gd")
const _Rotations = preload("res://addons/xr-system/players/pose_rotations.gd")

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

@onready var _nameplate: Label3D = $Model/Armature/GeneralSkeleton/BoneAttachment3D/NameplateLabel3D
@onready var _skeleton: Skeleton3D = $Model/Armature/GeneralSkeleton
var _spawn_slot := 0
var _aa_mesh: MeshInstance3D
var _aa_index := -1
var _jaw := -1
# Protocol 1 reserves the extra byte only for the original TaliVali scene.
@onready var _wire_aa := scene_file_path == _Version._TALIVALI
var _finger_links: Array[Dictionary] = [{}, {}]
var _sized_bones: Dictionary = {}
var _configuration_changed := true
var _applied_body_scale := 1.0
var _rest_eye_height := 0.0
var _view_to_head := Transform3D.IDENTITY
var _last_sent_name: Variant = null


const _RenIKAvatar = preload("res://addons/renik/RenIKAvatar.gd")
const _RenIKSolver = preload("res://addons/renik/RenIKSolver.tscn")
var _avatar: _RenIKAvatar
var _solver: Node3D
var arvrorigin: Node3D
var _inputs: _Inputs
var _flight: XRToolsMovementProvider
var _walking_settings := {}


var _core_pose := {}
var _rotations: _Rotations
@onready var _hips := _skeleton.find_bone("Hips")


func _find_speech_target() -> void:
	_jaw = _skeleton.find_bone("jaw")
	if _jaw >= 0:
		return
	for mesh: MeshInstance3D in _skeleton.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh:
			_aa_index = mesh.find_blend_shape_by_name(&"aa")
			if _aa_index >= 0:
				_aa_mesh = mesh
				return


func _ready() -> void:
	_find_speech_target()
	_nameplate.text = playername()
	# Profile order is independent of imported bone indices. Springs stay local.
	var profile := SkeletonProfileHumanoid.new()
	var names := []
	for i in profile.bone_size:
		var bone := profile.get_bone_name(i)
		if bone != &"LeftEye" and bone != &"RightEye":
			names.append(bone)
	names.append(&"jaw")
	_rotations = _Rotations.new(_skeleton, names)
	_build_finger_links()


func PF_initlocalplayer():
	# Solo and PlayerConnections both initialize the local player.
	if is_instance_valid(_solver):
		return
	const Players = preload("res://addons/xr-system/players/xr_player_avatars.gd")
	Players._apply_name(self, Players._saved_name())
	var pipeline: Node = get_parent().get("body_pipeline")
	if pipeline == null:
		return
	_inputs = pipeline._tracking
	arvrorigin = pipeline.get_parent().get_node("XROrigin3D")
	_flight = arvrorigin.get_node("MovementFly")
	_measure_eyes()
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


func _measure_eyes() -> void:
	var head := _skeleton.get_bone_global_rest(_skeleton.find_bone("Head"))
	var centre := Vector3.ZERO
	for pair in [["LeftEye", "RightEye"], ["L_Eye", "R_Eye"], ["eye.l", "eye.r"], ["Eye_L", "Eye_R"]]:
		var left := _skeleton.find_bone(pair[0])
		var right := _skeleton.find_bone(pair[1])
		if left >= 0 and right >= 0:
			centre = (_skeleton.get_bone_global_rest(left).origin + _skeleton.get_bone_global_rest(right).origin) * 0.5
			break
	if centre == Vector3.ZERO:
		var marker := _skeleton.get_node_or_null("BoneAttachment3D/EyeCentre") as Marker3D
		if not marker:
			push_warning("No eye bones or EyeCentre marker. Using the generic head offset.")
			_view_to_head = _Inputs._VIEW_TO_HEAD
			_rest_eye_height = head.origin.y - _view_to_head.origin.y
			return
		centre = head * marker.position
	# The humanoid looks along +Z in skeleton rest space. The camera looks along -Z.
	_rest_eye_height = centre.y
	_view_to_head = Transform3D(Basis(Vector3.UP, PI), centre).affine_inverse() * head


func _fit_standing_height() -> void:
	var view: Variant = _inputs._view
	if view == null or not view.is_finite() or view.origin.y <= 0.0 or _rest_eye_height <= 0.0:
		return
	var fit: float = view.origin.y / _rest_eye_height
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
	_walking_settings.clear()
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


# RenIK aims the hips from the feet towards the head. Lagging feet therefore
# bank the whole body in flight. Leave its ground detection and gait intact.
func _update_flight_placement() -> void:
	var flying := _flight.enabled and _flight.is_active
	if flying == (not _walking_settings.is_empty()):
		return
	var placement := _solver.get_node("CalculationSkeleton/Placement")
	if flying:
		_walking_settings = {
			"dangle_follow_head": placement.dangle_follow_head,
			"dangle_stiffness": placement.dangle_stiffness,
			"hip_follow_head_influence": placement.hip_follow_head_influence,
		}
		# At 1 the dangle basis fully cancels head tilt. RenIK's logarithmic
		# lag uses reciprocal stiffness, so 10000 keeps the trail near 1 mm.
		placement.dangle_follow_head = 1.0
		placement.dangle_stiffness = 10000.0
		placement.hip_follow_head_influence = 0.0
	else:
		for key in _walking_settings:
			placement.set(key, _walking_settings[key])
		_walking_settings.clear()


func playername():
	return get_meta(&"avatar_name", "Testkun")


func _head_target() -> Variant:
	if _inputs._view == null or not _inputs._view.is_finite():
		return null
	var offset := _view_to_head
	offset.origin *= _applied_body_scale
	return _inputs._view * offset


func _wrist_target(hand: XRHandTracker) -> Variant:
	const WRIST := XRHandTracker.HAND_JOINT_WRIST
	if not _Inputs._valid_joint(hand, WRIST):
		return null
	var wrist := hand.get_hand_joint_transform(WRIST)
	return wrist if wrist.is_finite() else null


func PF_processlocalavatarposition(delta: float) -> void:
	if not is_instance_valid(_solver):
		return
	var twovoipmic = get_node_or_null("/root/Main/XRMultiplayerSystem/Viewport/NetworkGateway/VBox/PlayerConnections/VBox/RecordingFeature/TwoVoipMic")
	if _aa_mesh:
		var amplitude: float = twovoipmic.last_chunkmax if twovoipmic else 0.0
		_aa_mesh.set_blend_shape_value(_aa_index, clampf(amplitude * 2.0, 0.0, 1.0))
	var space := arvrorigin.global_transform.orthonormalized()
	global_transform = space
	_core_pose = _Rotations._sample_core(_inputs, transform, visible,
			twovoipmic.last_chunkmax if twovoipmic else 0.0)
	var head: Variant = _head_target()
	var left: Variant = _wrist_target(_inputs._hands[0])
	var right: Variant = _wrist_target(_inputs._hands[1])
	if head == null or left == null or right == null:
		return

	_update_flight_placement()
	var pose: Skeleton3D = _solver.solve(delta, space * head, space * left, space * right)
	_avatar._apply_pose(pose, _skeleton)

	# Preserve the world solve in the skin's axes. The player carries only
	# locomotion, so the hips carry all room-scale motion.
	var world_hips := pose.global_transform * _skeleton.get_bone_global_pose(_hips)
	var parent := _skeleton.global_transform * _skeleton.get_bone_global_pose(_skeleton.get_bone_parent(_hips))
	# The inverse parent converts metres to model units. Do not cancel the
	# model scale by writing its reciprocal into the hips basis.
	_skeleton.set_bone_pose(_hips, (parent.affine_inverse() * world_hips).orthonormalized())
	_apply_fingers(_inputs._hands[0], _finger_links[0])
	_apply_fingers(_inputs._hands[1], _finger_links[1])

	if twovoipmic and _jaw >= 0:
		_skeleton.set_bone_pose_rotation(_jaw, Quaternion.from_euler(Vector3(min(twovoipmic.last_chunkmax*2.0, deg_to_rad(30)), 0.0, 0.0)))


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
	if _nameplate.text != current:
		_nameplate.text = current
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
		"genericxr_version": _Version._VERSION,
		"genericxr_protocol": _Version._PROTOCOL,
		"genericxr_avatar_token": get_instance_id(),
		"body_scale": _applied_body_scale,
		"bone_positions": bone_positions,
	}


func PF_applyavatarconfiguration(configuration: Dictionary) -> void:
	_Version._apply_peer_info(self, configuration)
	assert(int(configuration.get("schema_version", 0)) == 1)
	var body_scale := float(configuration["body_scale"])
	assert(body_scale > 0.0)
	$Model.scale = Vector3.ONE * body_scale
	set_meta(&"avatar_name", configuration["playername"])
	_nameplate.text = playername()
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


func PF_capturepose() -> Dictionary:
	# A join snapshot can precede the first process tick after replacement.
	if _core_pose.is_empty():
		_core_pose = _Rotations._sample_core(_inputs, arvrorigin.global_transform, visible, 0.0)
	var pose := _core_pose.duplicate()
	pose.visible = visible
	pose.hips = _skeleton.get_bone_pose_position(_hips)
	pose.rotations = _rotations._capture()
	if _wire_aa:
		pose.aa = _aa_mesh.get_blend_shape_value(_aa_index) if _aa_mesh else 0.0
	return pose


# The humanoid extension follows the camera and controller core.
const _HIPS_OFFSET := _Rotations._CORE_BYTES
const _BONES_OFFSET := _HIPS_OFFSET + _Rotations._VECTOR_BYTES


func PF_encodepose(pose: Dictionary, _force_keyframe := false) -> PackedByteArray:
	var size := _Rotations._VECTOR_BYTES + _rotations._byte_count() + int(_wire_aa)
	var packet := _Rotations._encode_core(pose, size)
	_Rotations._write_vector(packet, _HIPS_OFFSET, pose.hips)
	_Rotations._pack(packet, _BONES_OFFSET, pose.rotations)
	if _wire_aa:
		packet[-1] = roundi(clampf(pose.aa, 0.0, 1.0) * 255.0)
	return packet


func PF_decodepose(packet: Variant) -> Variant:
	if not packet is PackedByteArray or packet.size() != _BONES_OFFSET + _rotations._byte_count() + int(_wire_aa):
		return null
	var pose: Variant = _Rotations._decode_core(packet)
	if pose == null:
		return null
	pose.hips = _Rotations._read_vector(packet, _HIPS_OFFSET)
	pose.rotations = _rotations._unpack(packet, _BONES_OFFSET)
	if not pose.hips.is_finite() or pose.rotations == null:
		return null
	if _wire_aa:
		pose.aa = packet[-1] / 255.0
	return pose


func PF_interpolatepose(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	var pose := _Rotations._interpolate_core(a, b, t)
	pose.hips = a.hips.lerp(b.hips, t)
	pose.rotations = _Rotations._interpolate(a.rotations, b.rotations, t)
	if _wire_aa:
		pose.aa = lerpf(a.aa, b.aa, t)
	return pose


func PF_applypose(pose: Dictionary) -> void:
	_core_pose = pose
	transform = pose.playspace
	visible = pose.visible
	_skeleton.set_bone_pose_position(_hips, pose.hips)
	_rotations._apply(pose.rotations)
	if _aa_mesh:
		_aa_mesh.set_blend_shape_value(_aa_index, pose.aa if _wire_aa else clampf(pose.mouth * 2.0, 0.0, 1.0))


func PF_doppelgangerpose(pose: Dictionary, initial_pose: Dictionary) -> Dictionary:
	return preload("res://addons/xr-system/players/xr_player_avatars.gd")._place_doppelganger(pose, initial_pose)

func PF_spawninfo_fornewplayer():
	var spawnpos = transform.origin + Vector3(1,0,-1.5)
	if is_in_group(&"three_spawn_spots"):
		# Joins can arrive before any remote avatar has finished spawning.
		spawnpos.x += [0.0, -2.0, 2.0][_spawn_slot]
		_spawn_slot = (_spawn_slot + 1) % 3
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
