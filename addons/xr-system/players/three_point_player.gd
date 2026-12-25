extends Node3D

const _Version = preload("res://addons/xr-system/players/xr_player_avatars.gd")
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

# Fixed controller-to-mesh offsets for the XR Tools hand models.
const _LEFT_OFFSET := Transform3D(Basis.IDENTITY, Vector3(-0.01, 0.0, 0.05))
const _RIGHT_OFFSET := Transform3D(Basis.IDENTITY, Vector3(0.01, 0.0, 0.05))

var possibleusernames = ["Alice", "Beth", "Cath", "Dan", "Earl", "Fred", "George", "Harry", "Ivan", "John", "Kevin", "Larry", "Martin", "Oliver", "Peter", "Quentin", "Robert", "Samuel", "Thomas", "Ulrik", "Victor", "Wayne", "Xavier", "Youngs", "Zephir"]


func PF_initlocalplayer():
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


func _process(_delta):
		# since we cannot animate fading of the mouth sign
	var v = $HeadCam/AudioStreamPlayer/MouthSign.scale.z
	$HeadCam/AudioStreamPlayer/MouthSign.visible = (v != 0.0)
	$HeadCam/AudioStreamPlayer/MouthSign.get_surface_override_material(0).albedo_color.a = v


func PF_capturepose() -> Dictionary:
	return {
		"playspace": transform, "visible": visible,
		"head": $HeadCam.transform * $HeadCam/EyeCentre.transform,
		"left": handl.transform * _LEFT_OFFSET.affine_inverse(),
		"right": handr.transform * _RIGHT_OFFSET.affine_inverse(),
		"mouth": $HeadCam/AudioStreamPlayer/MouthSign.scale.z,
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
	$HeadCam/AudioStreamPlayer/MouthSign.scale.z = pose.mouth


func PF_doppelgangerpose(pose: Dictionary, initial_pose: Dictionary) -> Dictionary:
	return preload("res://addons/xr-system/players/xr_player_avatars.gd")._place_doppelganger(pose, initial_pose)
