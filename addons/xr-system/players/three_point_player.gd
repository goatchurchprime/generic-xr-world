extends Node3D

const _Rotations = preload("res://addons/xr-system/players/pose_rotations.gd")

@onready var arvrorigin = XRHelpers.get_xr_origin(get_node("/root/Main/XRSystem/XROrigin3D"))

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

const _Inputs = preload("res://addons/xr-system/tracking/tracking_inputs.gd")

const _HAND_PARENTS := [
	-1, -1,
	1, 2, 3, 4,
	1, 6, 7, 8, 9,
	1, 11, 12, 13, 14,
	1, 16, 17, 18, 19,
	1, 21, 22, 23, 24,
]

var possibleusernames = ["Alice", "Beth", "Cath", "Dan", "Earl", "Fred", "George", "Harry", "Ivan", "John", "Kevin", "Larry", "Martin", "Oliver", "Peter", "Quentin", "Robert", "Samuel", "Thomas", "Ulrik", "Victor", "Wayne", "Xavier", "Youngs", "Zephir"]


@onready var _left := _Rotations.new(handlskel, _finger_names(_Inputs._LEFT_HAND_BONES))
@onready var _right := _Rotations.new(handrskel, _finger_names(_Inputs._RIGHT_HAND_BONES))


static func _finger_names(joints: Array) -> Array:
	# The hand transform carries the wrist. Tips have no articulated children.
	return joints.slice(2).filter(func(joint): return "_Tip_" not in joint)


func PF_initlocalplayer():
	var saved := preload("res://addons/xr-system/players/xr_player_avatars.gd")._saved_name()
	$HeadCam/NameplateLabel3D.text = saved if saved else possibleusernames.pick_random()
	
func playername():
	return $HeadCam/NameplateLabel3D.text

func PF_getavatarconfiguration(only_if_updated: bool) -> Variant:
	var current: String = playername()
	# A full read for a joining peer must leave any pending rename intact.
	if only_if_updated:
		if current == _last_sent_name:
			return null
		_last_sent_name = current
	return {"playername": current}


func PF_applyavatarconfiguration(configuration: Dictionary) -> void:
	$HeadCam/NameplateLabel3D.text = configuration["playername"]


func PF_spawninfo_fornewplayer():
	var spawnpos = transform.origin + Vector3(1,0,-1.5)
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
	if pipeline != null:
		var inputs: _Inputs = pipeline._tracking
		var playspace: Transform3D = get_parent_node_3d().global_transform.affine_inverse() * arvrorigin.global_transform
		transform = shrinkavatartransform * playspace
		if inputs._view != null:
			$HeadCam.transform = inputs._view * $HeadCam/EyeCentre.transform.affine_inverse()
		_apply_hand(inputs._hands[0], handl, handlskel, _Inputs._LEFT_HAND_BONES, _Inputs._XR_TOOLS_LEFT_HAND_TO_BODY)
		_apply_hand(inputs._hands[1], handr, handrskel, _Inputs._RIGHT_HAND_BONES, _Inputs._XR_TOOLS_RIGHT_HAND_TO_BODY)
	var twovoipmic = get_node_or_null("/root/Main/XRMultiplayerSystem/Viewport/NetworkGateway/VBox/PlayerConnections/VBox/RecordingFeature/TwoVoipMic")
	if twovoipmic:
		$HeadCam/AudioStreamPlayer/MouthSign.scale.z = twovoipmic.last_chunkmax


func _apply_hand(sample: XRHandTracker, hand: Node3D, skeleton: Skeleton3D,
		bone_names: Array, axes: Quaternion) -> void:
	const WRIST := XRHandTracker.HAND_JOINT_WRIST
	if skeleton == null or not _Inputs._valid_joint(sample, WRIST):
		return
	var mesh_to_body := Basis(axes)
	var body_to_mesh := mesh_to_body.inverse()
	for hand_joint in range(XRHandTracker.HAND_JOINT_THUMB_METACARPAL, XRHandTracker.HAND_JOINT_MAX):
		var parent_hand_joint: int = _HAND_PARENTS[hand_joint]
		if not _joint_has_orientation(sample, hand_joint) or not _joint_has_orientation(sample, parent_hand_joint):
			continue
		var bone := skeleton.find_bone(bone_names[hand_joint])
		if bone < 0:
			continue
		var parent_basis := sample.get_hand_joint_transform(parent_hand_joint).basis
		var joint_basis := sample.get_hand_joint_transform(hand_joint).basis
		var local_basis := mesh_to_body * parent_basis.inverse() * joint_basis * body_to_mesh
		skeleton.set_bone_pose_rotation(bone, local_basis.orthonormalized().get_rotation_quaternion())

	# A body wrist is a bone transform, not the root transform of the imported
	# hand scene. Preserve the model's authored root-to-wrist offset while
	# placing that wrist exactly on the observed body wrist.
	var wrist_bone := skeleton.find_bone(bone_names[XRHandTracker.HAND_JOINT_WRIST])
	if wrist_bone < 0:
		return
	var wrist_in_hand := (
		hand.global_transform.affine_inverse()
		* skeleton.global_transform
		* skeleton.get_bone_global_pose(wrist_bone)
	)
	hand.transform = (
		sample.get_hand_joint_transform(WRIST)
		* Transform3D(body_to_mesh, Vector3.ZERO)
		* wrist_in_hand.affine_inverse()
	)


func _joint_has_orientation(sample: XRHandTracker, joint: int) -> bool:
	return bool(int(sample.get_hand_joint_flags(joint)) & XRHandTracker.HAND_JOINT_FLAG_ORIENTATION_VALID)

func _process(_delta):
		# since we cannot animate fading of the mouth sign
	var v = $HeadCam/AudioStreamPlayer/MouthSign.scale.z
	$HeadCam/AudioStreamPlayer/MouthSign.visible = (v != 0.0)
	$HeadCam/AudioStreamPlayer/MouthSign.get_surface_override_material(0).albedo_color.a = v


func PF_capturepose() -> Dictionary:
	return {
		"playspace": transform,
		"visible": visible,
		"head": $HeadCam.transform,
		"left": handl.transform,
		"right": handr.transform,
		"left_fingers": _left._capture(),
		"right_fingers": _right._capture(),
		"mouth": $HeadCam/AudioStreamPlayer/MouthSign.scale.z,
	}


# Four transforms, mouth opening, visibility byte, then left and right fingers.
const _TRANSFORM_KEYS := ["playspace", "head", "left", "right"]
const _MOUTH_OFFSET := 4 * _Rotations._TRANSFORM_BYTES
const _VISIBLE_OFFSET := _MOUTH_OFFSET + 4
const _FINGERS_OFFSET := _VISIBLE_OFFSET + 1


func PF_encodepose(pose: Dictionary, _force_keyframe := false) -> PackedByteArray:
	var packet := PackedByteArray()
	var right_offset := _FINGERS_OFFSET + _left._byte_count()
	packet.resize(right_offset + _right._byte_count())
	for i in _TRANSFORM_KEYS.size():
		_Rotations._write_transform(packet, i * _Rotations._TRANSFORM_BYTES, pose[_TRANSFORM_KEYS[i]])
	packet.encode_float(_MOUTH_OFFSET, pose.mouth)
	packet[_VISIBLE_OFFSET] = int(pose.visible)
	_Rotations._pack(packet, _FINGERS_OFFSET, pose.left_fingers)
	_Rotations._pack(packet, right_offset, pose.right_fingers)
	return packet


func PF_decodepose(packet: Variant) -> Variant:
	var right_offset := _FINGERS_OFFSET + _left._byte_count()
	if not packet is PackedByteArray or packet.size() != right_offset + _right._byte_count():
		return null
	var mouth: float = packet.decode_float(_MOUTH_OFFSET)
	if not is_finite(mouth) or packet[_VISIBLE_OFFSET] > 1:
		return null
	var pose := {"visible": bool(packet[_VISIBLE_OFFSET]), "mouth": mouth}
	for i in _TRANSFORM_KEYS.size():
		var value := _Rotations._read_transform(packet, i * _Rotations._TRANSFORM_BYTES)
		if not value.is_finite():
			return null
		pose[_TRANSFORM_KEYS[i]] = value
	pose.left_fingers = _left._unpack(packet, _FINGERS_OFFSET)
	pose.right_fingers = _right._unpack(packet, right_offset)
	if pose.left_fingers == null or pose.right_fingers == null:
		return null
	return pose


func PF_interpolatepose(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	return {
		"playspace": a.playspace.interpolate_with(b.playspace, t),
		"visible": a.visible if t < 1.0 else b.visible,
		"head": a.head.interpolate_with(b.head, t),
		"left": a.left.interpolate_with(b.left, t),
		"right": a.right.interpolate_with(b.right, t),
		"left_fingers": _Rotations._interpolate(a.left_fingers, b.left_fingers, t),
		"right_fingers": _Rotations._interpolate(a.right_fingers, b.right_fingers, t),
		"mouth": lerpf(a.mouth, b.mouth, t),
	}


func PF_applypose(pose: Dictionary) -> void:
	transform = pose.playspace
	visible = pose.visible
	$HeadCam.transform = pose.head
	handl.transform = pose.left
	handr.transform = pose.right
	_left._apply(pose.left_fingers)
	_right._apply(pose.right_fingers)
	$HeadCam/AudioStreamPlayer/MouthSign.scale.z = pose.mouth


func PF_doppelgangerpose(pose: Dictionary, initial_pose: Dictionary) -> Dictionary:
	return preload("res://addons/xr-system/players/xr_player_avatars.gd")._place_doppelganger(pose, initial_pose)
