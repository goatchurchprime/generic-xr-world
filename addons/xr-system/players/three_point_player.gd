extends Node3D

const _Version = preload("res://addons/xr-system/players/xr_player_avatars.gd")
const _Tracking = preload("res://addons/xr-system/tracking/tracking_inputs.gd")
const _Rotations = preload("res://addons/xr-system/players/pose_rotations.gd")

@onready var arvrorigin = get_node_or_null("/root/Main/XRSystem/XROrigin3D") as XROrigin3D

@onready var _mouth_sign := get_node_or_null("HeadCam/MouthSign") as MeshInstance3D
var _mouth := 0.0

var _hand_bones: Array[PackedInt32Array] = []
var _spawn_slot := 0
var nextframeisfirst = false
var _last_sent_name: Variant = null

const TRACKING_CONFIDENCE_HIGH = 2
const TRACKING_CONFIDENCE_NOT_APPLICABLE = -1
const TRACKING_CONFIDENCE_NONE = 0

var shrinkavatartransform = Transform3D()

@onready var handl = $hand_l
@onready var handlskel: Skeleton3D = $hand_l/Armature/Skeleton3D
@onready var handr = $hand_r
@onready var handrskel: Skeleton3D = $hand_r/Armature/Skeleton3D

# Fixed controller-to-mesh offsets for the XR Tools hand models.
const _LEFT_OFFSET := Transform3D(Basis.IDENTITY, Vector3(-0.01, 0.0, 0.05))
const _RIGHT_OFFSET := Transform3D(Basis.IDENTITY, Vector3(0.01, 0.0, 0.05))

var possibleusernames = ["Alice", "Beth", "Cath", "Dan", "Earl", "Fred", "George", "Harry", "Ivan", "John", "Kevin", "Larry", "Martin", "Oliver", "Peter", "Quentin", "Robert", "Samuel", "Thomas", "Ulrik", "Victor", "Wayne", "Xavier", "Youngs", "Zephir"]


func PF_initlocalplayer():
	_hand_bones.clear()
	for side in 2:
		var skin := handlskel if side == 0 else handrskel
		var names := _Tracking._LEFT_HAND_BONES if side == 0 else _Tracking._RIGHT_HAND_BONES
		var bones := PackedInt32Array()
		for bone_name in names:
			bones.append(skin.find_bone(bone_name))
		_hand_bones.append(bones)
	var saved := preload("res://addons/xr-system/players/xr_player_avatars.gd")._saved_name()
	$HeadCam/NameplateLabel3D.text = saved if saved else possibleusernames.pick_random()
	PF_processlocalavatarposition(0.0)

func playername():
	return $HeadCam/NameplateLabel3D.text

func PF_getavatarconfiguration(only_if_updated: bool) -> Variant:
	var current: String = playername()
	# A full read for a joining peer must leave any pending rename intact.
	if only_if_updated:
		if current == _last_sent_name:
			return null
		_last_sent_name = current
	return {
		"playername": current,
		"genericxr_version": _Version._VERSION,
		"genericxr_protocol": _Version._PROTOCOL,
		"genericxr_avatar_token": get_instance_id(),
	}


func PF_applyavatarconfiguration(configuration: Dictionary) -> void:
	_Version._apply_peer_info(self, configuration)
	$HeadCam/NameplateLabel3D.text = configuration["playername"]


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
	var tween = get_tree().create_tween()
	tween.tween_method(set_fade, 0.0, 1.0, 0.34)
	await tween.finished
	arvrorigin.transform = sfd["spawnpointtransform"]
	tween = get_tree().create_tween()
	tween.tween_method(set_fade, 1.0, 0.0, 0.34)
	if PlayerConnection != null:
		PlayerConnection.spawninfoforclientprocessed()
	await tween.finished

func PF_processlocalavatarposition(_delta: float) -> void:
	var pipeline: Node = get_parent().body_pipeline
	if pipeline == null:
		return
	var space: Transform3D = get_parent_node_3d().global_transform.affine_inverse() * arvrorigin.global_transform
	var mic := get_node_or_null("/root/Main/XRMultiplayerSystem/Viewport/NetworkGateway/VBox/PlayerConnections/VBox/RecordingFeature/TwoVoipMic")
	PF_applypose(_Rotations._sample_core(pipeline._tracking, shrinkavatartransform * space,
			visible, mic.last_chunkmax if mic else 0.0))

	# Keep the roots at the core controller poses for capture and remote playback.
	_pose_skin(handlskel, pipeline._tracking._hands[0], 0)
	_pose_skin(handrskel, pipeline._tracking._hands[1], 1)


func _pose_skin(skin: Skeleton3D, hand: XRHandTracker, side: int) -> void:
	const WRIST := XRHandTracker.HAND_JOINT_WRIST
	if not hand.get_has_tracking_data() or not _Tracking._valid_joint(hand, WRIST):
		skin.reset_bone_poses()
		return
	var bones := _hand_bones[side]
	var axes := _Tracking._XR_TOOLS_LEFT_HAND_TO_BODY if side == 0 else _Tracking._XR_TOOLS_RIGHT_HAND_TO_BODY
	var to_skin := skin.global_transform.affine_inverse() * global_transform
	# Undo the axis conversion used by the diagnostic skeleton. The wrist
	# is the root of the XR Tools mesh, with the palm and fingers below it.
	var basis_fix := Basis(axes.inverse())
	for joint in range(WRIST, XRHandTracker.HAND_JOINT_MAX):
		var bone := bones[joint]
		if bone < 0:
			continue
		if not _Tracking._valid_joint(hand, joint):
			skin.reset_bone_pose(bone)
			continue
		var target := hand.get_hand_joint_transform(joint)
		target.basis *= basis_fix
		skin.set_bone_global_pose(bone, to_skin * target)


func PF_capturepose() -> Dictionary:
	return {
		"playspace": transform, "visible": visible,
		"head": $HeadCam.transform * $HeadCam/EyeCentre.transform,
		"left": handl.transform * _LEFT_OFFSET.affine_inverse(),
		"right": handr.transform * _RIGHT_OFFSET.affine_inverse(),
		"mouth": _mouth,
	}


func PF_encodepose(pose: Dictionary, _force_keyframe := false) -> PackedByteArray:
	return _Rotations._encode_core(pose)


func PF_decodepose(packet: Variant) -> Variant:
	return _Rotations._decode_core(packet)


func PF_interpolatepose(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	return _Rotations._interpolate_core(a, b, t)


func PF_applypose(pose: Dictionary) -> void:
	transform = pose.playspace
	visible = pose.visible
	$HeadCam.transform = pose.head * $HeadCam/EyeCentre.transform.affine_inverse()
	handl.transform = pose.left * _LEFT_OFFSET
	handr.transform = pose.right * _RIGHT_OFFSET
	_mouth = pose.mouth
	if _mouth_sign:
		_mouth_sign.scale.z = _mouth
		_mouth_sign.visible = _mouth != 0.0
		_mouth_sign.get_surface_override_material(0).albedo_color.a = _mouth


func PF_doppelgangerpose(pose: Dictionary, initial_pose: Dictionary) -> Dictionary:
	return preload("res://addons/xr-system/players/xr_player_avatars.gd")._place_doppelganger(pose, initial_pose)
