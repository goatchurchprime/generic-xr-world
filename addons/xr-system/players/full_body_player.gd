extends Node3D

## Standard, animation-ready physical-player representation. FullBodySolver
## owns observations, IK, contacts, uncertainty and provenance; this node owns
## only the resulting SkeletonProfileHumanoid pose and its presentation.
## Face, eye and tongue animation are deliberately separate layers.

signal humanoid_pose_applied(pose: Dictionary)
signal humanoid_pose_rejected(message: String)

const HUMANOID_TO_CANONICAL := {
	"Root": ["root"],
	"Hips": ["hips"],
	"Spine": ["spine_lower"],
	"Chest": ["spine_upper"],
	"UpperChest": ["chest"],
	"Neck": ["neck_lower"],
	"Head": ["head"],
	"LeftShoulder": ["left_clavicle"],
	"LeftUpperArm": ["left_shoulder"],
	"LeftLowerArm": ["left_elbow"],
	"LeftHand": ["left_wrist", "left_hand"],
	"RightShoulder": ["right_clavicle"],
	"RightUpperArm": ["right_shoulder"],
	"RightLowerArm": ["right_elbow"],
	"RightHand": ["right_wrist", "right_hand"],
	"LeftUpperLeg": ["left_hip"],
	"LeftLowerLeg": ["left_knee"],
	"LeftFoot": ["left_ankle"],
	"LeftToes": ["left_toes", "left_foot"],
	"RightUpperLeg": ["right_hip"],
	"RightLowerLeg": ["right_knee"],
	"RightFoot": ["right_ankle"],
	"RightToes": ["right_toes", "right_foot"],
}

## These standard bones remain available for a separate face module, but this
## physical-body player neither writes nor transmits them.
const NON_BODY_BONES := ["LeftEye", "RightEye", "Jaw"]
const TRACK_LIBRARY := &"playeral"
const TRACK_TEMPLATE := &"trackstemplate"
const _PLAYER_ROOT_POSITION_TRACK := 0
const _PLAYER_ROOT_ROTATION_TRACK := 1

@export_node_path("Node") var solver_path: NodePath
@export var pull_solver_state := true
@export var hide_local_head := true
## Optional calibrated local rest origins, keyed by SkeletonProfileHumanoid
## bone name. These are body dimensions, not animation tracks: they are read
## once while initialising the standard skeleton. The reusable scene already
## serialises its SkeletonProfileHumanoid bones, so these overrides must also
## be applied to an existing skeleton rather than only during bone creation.
@export var bone_rest_origins: Dictionary = {}

var _solver: Node
var _profile: SkeletonProfileHumanoid
var _body_bone_names: Array[String] = []
var _last_error := ""
var _is_local_player := false

@onready var _skeleton: Skeleton3D = $Skeleton3D
@onready var _body_mesh: MeshInstance3D = $LollipopBody
@onready var _head_mesh: MeshInstance3D = $LollipopHead
@onready var _animation_player: AnimationPlayer = $PlayerAnimation
@onready var _nameplate: Label3D = $NameplateLabel3D
@onready var _voice: AudioStreamPlayer3D = $AudioStreamPlayer


func _ready() -> void:
	_ensure_standard_skeleton()
	_ensure_track_template()
	_ensure_lollipop_skin()
	if not solver_path.is_empty():
		_solver = get_node_or_null(solver_path)
		if _solver == null:
			_reject("FullBodyPlayer solver_path does not resolve: %s" % solver_path)
	_update_head_attachments()


func set_solver(solver: Node) -> void:
	_solver = solver


func get_solver() -> Node:
	return _solver


func get_skeleton() -> Skeleton3D:
	return _skeleton


func get_last_error() -> String:
	return _last_error


func get_body_bone_names() -> Array[String]:
	return _body_bone_names.duplicate()


## Primary processed-pose interface. Values are global skeleton-space
## transforms keyed by SkeletonProfileHumanoid bone name.
func apply_humanoid_pose(pose: Dictionary) -> bool:
	_last_error = ""
	for bone_name_value: Variant in pose:
		var bone_name := str(bone_name_value)
		if not _body_bone_names.has(bone_name):
			continue
		var bone_transform := _parse_transform(pose[bone_name_value])
		if not bone_transform is Transform3D:
			return _reject("humanoid bone %s has no finite transform" % bone_name)
		_skeleton.set_bone_global_pose(_skeleton.find_bone(bone_name), bone_transform)
	_skeleton.force_update_all_bone_transforms()
	_update_head_attachments()
	humanoid_pose_applied.emit(pose)
	return true


## Adapter for XR Human's canonical-state schema. This maps semantics into the
## standard skeleton; it does not perform IK or avatar retargeting.
func apply_human_state(state: Dictionary) -> bool:
	if int(state.get("schema_version", 1)) != 1:
		return _reject("FullBodyPlayer requires canonical human-state schema 1")
	var joints_value: Variant = state.get("joints")
	if not joints_value is Dictionary:
		return _reject("FullBodyPlayer state requires a joints Dictionary")
	var joints: Dictionary = joints_value
	var pose := {}
	for bone_name: String in HUMANOID_TO_CANONICAL:
		for semantic: String in HUMANOID_TO_CANONICAL[bone_name]:
			if joints.has(semantic):
				pose[bone_name] = joints[semantic]
				break
	return apply_humanoid_pose(pose)


func current_humanoid_pose() -> Dictionary:
	var pose := {}
	for bone_name: String in _body_bone_names:
		pose[bone_name] = _skeleton.get_bone_global_pose(_skeleton.find_bone(bone_name))
	return pose


func PF_processlocalavatarposition(_delta: float) -> void:
	if pull_solver_state and _solver != null:
		if _solver.has_method("get_player_root_transform"):
			var root_value: Variant = _solver.call("get_player_root_transform")
			if root_value is Transform3D and root_value.is_finite():
				transform = root_value
		if _solver.has_method("current_humanoid_pose"):
			var pose: Variant = _solver.call("current_humanoid_pose")
			if pose is Dictionary and not pose.is_empty():
				apply_humanoid_pose(pose)
		elif _solver.has_method("current_human_state"):
			var state: Variant = _solver.call("current_human_state")
			if state is Dictionary and not state.is_empty():
				apply_human_state(state)


func PF_initlocalplayer() -> void:
	_is_local_player = true
	_head_mesh.visible = not hide_local_head
	randomize()
	_nameplate.text = _random_player_name()


func playername() -> String:
	return _nameplate.text


func PF_spawninfo_fornewplayer() -> Dictionary:
	var spawn_position := transform.origin + Vector3(1.0, 0.0, -1.5)
	var spawn_rotation := transform.basis.get_rotation_quaternion() \
		* Quaternion(Vector3.UP, deg_to_rad(45.0))
	return {"spawnpointtransform": Transform3D(spawn_rotation, spawn_position)}


func PF_spawninfo_receivedfromserver(spawn_data: Dictionary, player_connection: Node) -> void:
	var xr_origin := get_node_or_null("/root/Main/XRSystem/XROrigin3D") as Node3D
	if xr_origin == null or not spawn_data.has("spawnpointtransform"):
		return
	var tween := get_tree().create_tween()
	tween.tween_method(_set_fade, 0.0, 1.0, 0.34)
	await tween.finished
	xr_origin.transform = spawn_data.spawnpointtransform
	tween = get_tree().create_tween()
	tween.tween_method(_set_fade, 1.0, 0.0, 0.34)
	if player_connection != null and player_connection.has_method("spawninfoforclientprocessed"):
		player_connection.call("spawninfoforclientprocessed")
	await tween.finished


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


func PF_getvoicestream() -> AudioStream:
	return _voice.stream


func PF_setvoicestream(stream: AudioStream) -> void:
	_voice.stream = stream


func PF_playvoicestream() -> void:
	_voice.play()


func PF_setvoicespeedup(factor: float) -> void:
	_voice.pitch_scale = factor


func _ensure_standard_skeleton() -> void:
	_profile = SkeletonProfileHumanoid.new()
	_skeleton.set_meta("xr_system_profile", "SkeletonProfileHumanoid")
	if _skeleton.get_bone_count() == 0:
		for profile_index in range(_profile.get_bone_size()):
			_skeleton.add_bone(str(_profile.get_bone_name(profile_index)))
	for profile_index in range(_profile.get_bone_size()):
		var bone_name := str(_profile.get_bone_name(profile_index))
		var bone_index := _skeleton.find_bone(bone_name)
		if bone_index < 0:
			continue
		var parent_name := str(_profile.get_bone_parent(profile_index))
		if not parent_name.is_empty():
			_skeleton.set_bone_parent(bone_index, _skeleton.find_bone(parent_name))
		var reference_pose := _skeleton.get_bone_rest(bone_index)
		if bone_rest_origins.has(bone_name):
			var calibrated_origin: Variant = bone_rest_origins[bone_name]
			if calibrated_origin is Vector3 and calibrated_origin.is_finite():
				reference_pose.origin = calibrated_origin
		_skeleton.set_bone_rest(bone_index, reference_pose)
		# A Skeleton3D's active pose does not inherit its rest transform. This is
		# also the position sampled by rotation-only imported animation tracks.
		_skeleton.set_bone_pose_position(bone_index, reference_pose.origin)
		_skeleton.set_bone_pose_rotation(
			bone_index, reference_pose.basis.get_rotation_quaternion()
		)
		_skeleton.set_bone_pose_scale(bone_index, reference_pose.basis.get_scale())
	for bone_index in range(_skeleton.get_bone_count()):
		var bone_name := _skeleton.get_bone_name(bone_index)
		if not NON_BODY_BONES.has(bone_name):
			_body_bone_names.append(bone_name)


func _ensure_track_template() -> void:
	var library: AnimationLibrary
	if _animation_player.has_animation_library(TRACK_LIBRARY):
		library = _animation_player.get_animation_library(TRACK_LIBRARY)
	else:
		library = AnimationLibrary.new()
		library.resource_local_to_scene = true
		_animation_player.add_animation_library(TRACK_LIBRARY, library)
	if library.has_animation(TRACK_TEMPLATE):
		return
	var animation := Animation.new()
	_add_transform_tracks(animation, NodePath("."))
	for bone_name: String in _body_bone_names:
		_add_transform_tracks(animation, NodePath("Skeleton3D:%s" % bone_name))
	library.add_animation(TRACK_TEMPLATE, animation)


func _add_transform_tracks(animation: Animation, path: NodePath) -> void:
	var position_track := animation.add_track(Animation.TYPE_POSITION_3D)
	animation.track_set_path(position_track, path)
	var rotation_track := animation.add_track(Animation.TYPE_ROTATION_3D)
	animation.track_set_path(rotation_track, path)


func _ensure_lollipop_skin() -> void:
	var builder := preload("res://addons/xr-system/players/full_body_lollipop_mesh.gd")
	if _body_mesh.mesh == null:
		var body_bones := _body_bone_names.duplicate()
		body_bones.erase("Head")
		_body_mesh.mesh = builder.build_mesh(_skeleton, body_bones)
	if _head_mesh.mesh == null:
		var head_bones: Array[String] = ["Head", "LeftEye", "RightEye", "Jaw"]
		_head_mesh.mesh = builder.build_mesh(_skeleton, head_bones)
	if _body_mesh.skin == null:
		_body_mesh.skin = builder.build_skin(_skeleton)
	if _head_mesh.skin == null:
		_head_mesh.skin = builder.build_skin(_skeleton)
	_body_mesh.skeleton = _body_mesh.get_path_to(_skeleton)
	_head_mesh.skeleton = _head_mesh.get_path_to(_skeleton)


func _update_head_attachments() -> void:
	var head_index := _skeleton.find_bone("Head")
	if head_index < 0:
		return
	var head_pose := _skeleton.get_bone_global_pose(head_index)
	_nameplate.position = head_pose.origin + Vector3(0.0, 0.22, 0.0)
	_voice.position = head_pose.origin


func _parse_transform(value: Variant) -> Variant:
	var result: Transform3D
	if value is Transform3D:
		result = value
	elif value is Dictionary and value.get("transform") is Transform3D:
		result = value.transform
	elif value is Dictionary and value.get("position_m") is Vector3:
		var orientation := Quaternion.IDENTITY
		if value.has("orientation"):
			if not value.orientation is Quaternion:
				return null
			orientation = value.orientation
		result = Transform3D(Basis(orientation), value.position_m)
	else:
		return null
	return result if result.is_finite() else null


func _set_fade(value: float) -> void:
	XRToolsFade.set_fade("spawnpoint", Color(0.0, 0.0, 0.0, value))


func _reject(message: String) -> bool:
	_last_error = message
	humanoid_pose_rejected.emit(message)
	return false


func _random_player_name() -> String:
	const NAMES := ["Alice", "Beth", "Cath", "Dan", "Earl", "Fred", "George", "Harry",
		"Ivan", "John", "Kevin", "Larry", "Martin", "Oliver", "Peter", "Quentin",
		"Robert", "Samuel", "Thomas", "Ulrik", "Victor", "Wayne", "Xavier", "Youngs", "Zephir"]
	return NAMES[randi() % NAMES.size()]
