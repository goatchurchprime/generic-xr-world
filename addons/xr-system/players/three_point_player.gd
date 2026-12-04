extends Node3D

## Minimal networking player representation driven by an incomplete or
## completed XRBodyTracker. It deliberately has no camera/controller sampling
## responsibility; the XR system pushes local observations into it.

@onready var arvrorigin = XRHelpers.get_xr_origin(get_node("/root/Main/XRSystem/XROrigin3D"))

var nextframeisfirst = false

const TRACKING_CONFIDENCE_HIGH = 2
const TRACKING_CONFIDENCE_NOT_APPLICABLE = -1
const TRACKING_CONFIDENCE_NONE = 0
const _PLAYER_ROOT_POSITION_TRACK := 0
const _PLAYER_ROOT_ROTATION_TRACK := 1

var shrinkavatartransform = Transform3D()

@onready var handl = $hand_l
@onready var handr = $hand_r

var projectedhands = false
var local_body_observation: XRBodyTracker
var local_body_auxiliary: Dictionary = {}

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

func PF_setlocalbodyobservation(body: XRBodyTracker, root_transform: Transform3D, auxiliary: Dictionary) -> void:
	local_body_observation = body
	local_body_auxiliary = auxiliary
	transform = shrinkavatartransform * root_transform
	_apply_joint_transform($HeadCam, XRBodyTracker.JOINT_HEAD)
	_apply_first_valid_joint(handl, [XRBodyTracker.JOINT_LEFT_HAND,
		XRBodyTracker.JOINT_LEFT_PALM, XRBodyTracker.JOINT_LEFT_WRIST])
	_apply_first_valid_joint(handr, [XRBodyTracker.JOINT_RIGHT_HAND,
		XRBodyTracker.JOINT_RIGHT_PALM, XRBodyTracker.JOINT_RIGHT_WRIST])
	if projectedhands:
		var headface = Vector3($HeadCam.transform.basis.z.x, 0, $HeadCam.transform.basis.z.z).normalized()
		handl.transform.origin += Vector3(headface.x * 0.2, 0.2, headface.z * 0.2)
		handr.transform.origin += Vector3(headface.x * 0.2, 0.2, headface.z * 0.2)


func PF_processlocalavatarposition(_delta: float) -> void:
	# Compatibility hook for PlayerFrameLocal. Body observations are pushed and
	# applied before the networking recorder samples the animation tracks.
	pass


func _apply_first_valid_joint(target: Node3D, joints: Array) -> void:
	for joint: int in joints:
		if _apply_joint_transform(target, joint):
			return


func _apply_joint_transform(target: Node3D, joint: int) -> bool:
	if local_body_observation == null:
		return false
	var flags := int(local_body_observation.get_joint_flags(joint))
	if not flags & XRBodyTracker.JOINT_FLAG_POSITION_VALID:
		return false
	target.transform = local_body_observation.get_joint_transform(joint)
	return true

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


func PF_getvoicestream():
	return $HeadCam/AudioStreamPlayer.stream

func PF_setvoicestream(lstream):
	$HeadCam/AudioStreamPlayer.stream = lstream

func PF_playvoicestream():
	$HeadCam/AudioStreamPlayer.play()
	
func PF_setvoicespeedup(fac):
	$HeadCam/AudioStreamPlayer.pitch_scale = fac
