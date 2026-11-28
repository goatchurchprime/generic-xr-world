extends Node3D

## Minimal physical-player representation sourced directly from the XR origin,
## camera and controllers. This is deliberately distinct from the future
## FullBodyPlayer, whose tracks will be copied from FullBodySolver output.

@onready var arvrorigin = XRHelpers.get_xr_origin(get_node("/root/Main/XRSystem/XROrigin3D"))

@onready var LeftHandController = XRHelpers.get_left_controller(arvrorigin)
@onready var RightHandController = XRHelpers.get_right_controller(arvrorigin)

var nextframeisfirst = false

const TRACKING_CONFIDENCE_HIGH = 2
const TRACKING_CONFIDENCE_NOT_APPLICABLE = -1
const TRACKING_CONFIDENCE_NONE = 0
const _PLAYER_ROOT_POSITION_TRACK := 0
const _PLAYER_ROOT_ROTATION_TRACK := 1

var shrinkavatartransform = Transform3D()

@onready var handl = $hand_l
@onready var handlskel = handl.find_child("Skeleton3D")
@onready var chandl
@onready var chandlskel
@onready var handr = $hand_r
@onready var handrskel = handr.find_child("Skeleton3D")
@onready var chandr;
@onready var chandrskel;

var projectedhands = false

func _ready():
	chandl = LeftHandController.get_node("LeftHand").get_child(0)
	chandlskel = chandl.find_child("Skeleton3D")
	chandr = RightHandController.get_node("RightHand/Hand_Glove_R")
	chandrskel = chandr.find_child("Skeleton3D")

	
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

func skelbonescopy(skela, skelb):
	for i in range(skela.get_bone_count()):
		skela.set_bone_pose_rotation(i, skelb.get_bone_pose_rotation(i))

func PF_processlocalavatarposition(delta):
	transform = shrinkavatartransform*arvrorigin.transform
	$HeadCam.transform = arvrorigin.get_node("XRCamera3D").transform

	handl.transform = arvrorigin.global_transform.inverse()*chandl.global_transform
	skelbonescopy(handlskel, chandlskel)
	handr.transform = arvrorigin.global_transform.inverse()*chandr.global_transform
	skelbonescopy(handrskel, chandrskel)

	if projectedhands:
		var headface = Vector3($HeadCam.transform.basis.z.x, 0, $HeadCam.transform.basis.z.z).normalized()
		var headup = Vector3(headface.x, 0.8, headface.z)*0.25
		handl.transform.origin += Vector3(headface.x*0.2, 0.2, headface.z*0.2)
		handr.transform.origin += Vector3(headface.x*0.2, 0.2, headface.z*0.2)

func _process(_delta):
		# since we cannot animate fading of the mouth sign
	var v = $HeadCam/AudioStreamPlayer/MouthSign.scale.z
	$HeadCam/AudioStreamPlayer/MouthSign.visible = (v != 0.0)
	$HeadCam/AudioStreamPlayer/MouthSign.get_surface_override_material(0).albedo_color.a = v


static func PF_changethinnedframedatafordoppelganger(
		frame: Dictionary,
		offset: float,
) -> void:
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
