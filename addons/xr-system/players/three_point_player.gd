extends Node3D

@onready var arvrorigin = XRHelpers.get_xr_origin(get_node("/root/Main/XRSystem/XROrigin3D"))

var nextframeisfirst = false

const TRACKING_CONFIDENCE_HIGH = 2
const TRACKING_CONFIDENCE_NOT_APPLICABLE = -1
const TRACKING_CONFIDENCE_NONE = 0
const _PLAYER_ROOT_POSITION_TRACK := 0
const _PLAYER_ROOT_ROTATION_TRACK := 1

var shrinkavatartransform = Transform3D()

@onready var handl = $hand_l
@onready var handlskel: Skeleton3D = $hand_l/Armature/Skeleton3D
@onready var handr = $hand_r
@onready var handrskel: Skeleton3D = $hand_r/Armature/Skeleton3D

const _InputAxes = preload("res://addons/xr-system/tracking/openxr_body_input.gd")

const _LEFT_HAND_BONES := [
	"Palm_L", "Wrist_L",
	"Thumb_Metacarpal_L", "Thumb_Proximal_L", "Thumb_Distal_L", "Thumb_Tip_L",
	"Index_Metacarpal_L", "Index_Proximal_L", "Index_Intermediate_L", "Index_Distal_L", "Index_Tip_L",
	"Middle_Metacarpal_L", "Middle_Proximal_L", "Middle_Intermediate_L", "Middle_Distal_L", "Middle_Tip_L",
	"Ring_Metacarpal_L", "Ring_Proximal_L", "Ring_Intermediate_L", "Ring_Distal_L", "Ring_Tip_L",
	"Little_Metacarpal_L", "Little_Proximal_L", "Little_Intermediate_L", "Little_Distal_L", "Little_Tip_L",
]
const _RIGHT_HAND_BONES := [
	"Palm_R", "Wrist_R",
	"Thumb_Metacarpal_R", "Thumb_Proximal_R", "Thumb_Distal_R", "Thumb_Tip_R",
	"Index_Metacarpal_R", "Index_Proximal_R", "Index_Intermediate_R", "Index_Distal_R", "Index_Tip_R",
	"Middle_Metacarpal_R", "Middle_Proximal_R", "Middle_Intermediate_R", "Middle_Distal_R", "Middle_Tip_R",
	"Ring_Metacarpal_R", "Ring_Proximal_R", "Ring_Intermediate_R", "Ring_Distal_R", "Ring_Tip_R",
	"Little_Metacarpal_R", "Little_Proximal_R", "Little_Intermediate_R", "Little_Distal_R", "Little_Tip_R",
]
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

func PF_setlocalbodyobservation(body: XRBodyTracker, root_transform: Transform3D, _auxiliary: Dictionary) -> void:
	# auxiliary is intentionally not needed by this three-point representation.
	# This representation needs only observed head and hands.
	transform = shrinkavatartransform * root_transform
	var body_root_inverse := Transform3D.IDENTITY
	if _joint_has_pose(body, XRBodyTracker.JOINT_ROOT):
		body_root_inverse = body.get_joint_transform(
			XRBodyTracker.JOINT_ROOT
		).affine_inverse()
	if _joint_has_pose(body, XRBodyTracker.JOINT_HEAD):
		$HeadCam.transform = body_root_inverse * body.get_joint_transform(
			XRBodyTracker.JOINT_HEAD
		)
	_apply_hand_body(
		body, body_root_inverse, handl, handlskel,
		XRBodyTracker.JOINT_LEFT_PALM, _LEFT_HAND_BONES
	)
	_apply_hand_body(
		body, body_root_inverse, handr, handrskel,
		XRBodyTracker.JOINT_RIGHT_PALM, _RIGHT_HAND_BONES
	)


func PF_processlocalavatarposition(_delta: float) -> void:
	var pipeline: Node = get_parent().body_pipeline
	if pipeline != null:
		var body: XRBodyTracker = pipeline.observed_body
		PF_setlocalbodyobservation(body, pipeline._body_scene_transform(body), pipeline.auxiliary_observations)


func _apply_hand_body(body: XRBodyTracker, body_root_inverse: Transform3D,
		hand: Node3D, skeleton: Skeleton3D, first_joint: int,
		bone_names: Array) -> void:
	var wrist_joint := first_joint + XRHandTracker.HAND_JOINT_WRIST
	if skeleton == null or not _joint_has_pose(body, wrist_joint):
		return

	# Undo the mesh-to-humanoid axis change at both ends of each link.
	# The wrist also needs this conversion when positioning the hand root.
	var mesh_to_body := Basis(
		_InputAxes._XR_TOOLS_LEFT_HAND_TO_BODY if first_joint == XRBodyTracker.JOINT_LEFT_PALM
		else _InputAxes._XR_TOOLS_RIGHT_HAND_TO_BODY
	)
	var body_to_mesh := mesh_to_body.inverse()
	for hand_joint in range(XRHandTracker.HAND_JOINT_THUMB_METACARPAL, XRHandTracker.HAND_JOINT_MAX):
		var parent_hand_joint: int = _HAND_PARENTS[hand_joint]
		var body_joint := first_joint + hand_joint
		var parent_body_joint := first_joint + parent_hand_joint
		if not _joint_has_orientation(body, body_joint) \
				or not _joint_has_orientation(body, parent_body_joint):
			continue
		var bone := skeleton.find_bone(bone_names[hand_joint])
		if bone < 0:
			continue
		var parent_basis := body.get_joint_transform(parent_body_joint).basis
		var joint_basis := body.get_joint_transform(body_joint).basis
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
		body_root_inverse
		* body.get_joint_transform(wrist_joint)
		* Transform3D(body_to_mesh, Vector3.ZERO)
		* wrist_in_hand.affine_inverse()
	)


func _joint_has_pose(body: XRBodyTracker, joint: int) -> bool:
	var required := (
		XRBodyTracker.JOINT_FLAG_POSITION_VALID
		| XRBodyTracker.JOINT_FLAG_ORIENTATION_VALID
	)
	return int(body.get_joint_flags(joint)) & required == required


func _joint_has_orientation(body: XRBodyTracker, joint: int) -> bool:
	return bool(int(body.get_joint_flags(joint)) & XRBodyTracker.JOINT_FLAG_ORIENTATION_VALID)

func _process(_delta):
		# since we cannot animate fading of the mouth sign
	var v = $HeadCam/AudioStreamPlayer/MouthSign.scale.z
	$HeadCam/AudioStreamPlayer/MouthSign.visible = (v != 0.0)
	$HeadCam/AudioStreamPlayer/MouthSign.get_surface_override_material(0).albedo_color.a = v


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
