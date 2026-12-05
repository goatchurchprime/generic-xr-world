extends Node3D

## Test-Kun's deliberately small XRBodyTracker receiver. It mirrors Godot's
## XRBodyModifier3D rotation-only mode, but consumes the body pushed through
## PF_setlocalbodyobservation() instead of a process-global XRServer tracker.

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
	&"RightShoulder": XRBodyTracker.JOINT_RIGHT_SHOULDER,
	&"RightUpperArm": XRBodyTracker.JOINT_RIGHT_UPPER_ARM,
	&"RightLowerArm": XRBodyTracker.JOINT_RIGHT_LOWER_ARM,
	&"RightHand": XRBodyTracker.JOINT_RIGHT_HAND,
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


func _ready() -> void:
	_build_joint_table()


func PF_setlocalbodyobservation(body: XRBodyTracker, root_transform: Transform3D, _auxiliary: Dictionary) -> void:
	if _skeleton == null or _joint_bones.is_empty():
		return
	var scale_factor := _skeleton.motion_scale
	var transforms: Dictionary = {}
	for joint: int in _joint_bones:
		var flags := int(body.get_joint_flags(joint))
		var required := (
			XRBodyTracker.JOINT_FLAG_POSITION_VALID
			| XRBodyTracker.JOINT_FLAG_ORIENTATION_VALID
		)
		if flags & required != required:
			continue
		var transform_value := body.get_joint_transform(joint)
		transform_value.origin *= scale_factor
		transforms[joint] = transform_value

	for joint: int in transforms:
		var parent_joint: int = _joint_parents[joint]
		if not transforms.has(parent_joint):
			continue
		var relative: Transform3D = transforms[parent_joint].inverse() * transforms[joint]
		var bone: int = _joint_bones[joint]
		if joint == XRBodyTracker.JOINT_HIPS:
			_skeleton.set_bone_pose_position(bone, relative.origin)
		_skeleton.set_bone_pose_rotation(bone, relative.basis.get_rotation_quaternion())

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
		_joint_parents[joint] = bone_joints.get(parent_bone, XRBodyTracker.JOINT_ROOT)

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
@onready var arvrorigin = XRHelpers.get_xr_origin(get_node("/root/Main/XRSystem/XROrigin3D"))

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
