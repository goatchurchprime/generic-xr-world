extends Node3D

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
func PF_initlocalplayer():
	randomize()
	$HeadCam/NameplateLabel3D.text = possibleusernames[randi()%len(possibleusernames)]
	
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
			$HeadCam.transform = inputs._view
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


static func PF_changethinnedframedatafordoppelganger(frame: Dictionary, offset: float) -> void:
	preload("res://addons/xr-system/players/xr_player_avatars.gd")._place_doppelganger(frame, offset)
