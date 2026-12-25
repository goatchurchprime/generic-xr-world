extends Node3D

## Owns networking player representations independently of XR acquisition.
@export var body_pipeline_path := NodePath("../XRSystem/BodyPipeline")

@onready var local_player: Node = get_child(0) if get_child_count() > 0 else null
@onready var body_pipeline: Node = get_node_or_null(body_pipeline_path)


const _TEST_KUN := "res://addons/xr-system/players/assets/test_kun/test_kun_avatar.tscn"
const _TALIVALI := "res://avatars/public/talivali/avatar.tscn"
const _PROFILE := "user://avatar.cfg"
const _PINS := "res://avatars/private/pins.tres"


var _startup_scene := _saved_scene()
@onready var _selectable := local_player != null and local_player.name == &"TunnelVR"


static func _saved_name() -> String:
	var profile := ConfigFile.new()
	if profile.load(_PROFILE) != OK:
		return ""
	var value = profile.get_value("player", "name", "")
	return value.strip_edges() if value is String else ""


static func _save_setting(key: String, value: String) -> bool:
	var profile := ConfigFile.new()
	if FileAccess.file_exists(_PROFILE) and profile.load(_PROFILE) != OK:
		return false
	profile.set_value("player", key, value)
	return profile.save(_PROFILE) == OK


static func _apply_name(player: Node, value: String) -> void:
	if value.is_empty():
		return
	if not player.has_node("HeadCam"):
		player.set_meta(&"avatar_name", value)
	var tag := player.find_child("NameplateLabel3D") as Label3D
	if tag:
		tag.text = value


static func _saved_scene() -> String:
	var profile := ConfigFile.new()
	if profile.load(_PROFILE) != OK:
		return ""
	var id := str(profile.get_value("player", "avatar", "tunnelvr"))
	match id:
		"tunnelvr": return ""
		"test_kun": return _TEST_KUN if ResourceLoader.exists(_TEST_KUN) else ""
		"talivali": return _TALIVALI if ResourceLoader.exists(_TALIVALI) else ""
		_: return _private_scene(id)


static func _private_scene(id: String) -> String:
	if not id.is_valid_identifier() or not ResourceLoader.exists(_PINS):
		return ""
	var pins := load(_PINS) as Resource
	if pins == null or not pins.has_meta(id):
		return ""
	var path := "res://avatars/private/%s/avatar.tscn" % id
	return path if ResourceLoader.exists(path) else ""


static func _remember_pin(pin: String) -> String:
	var selected := "tunnelvr"
	var label := "TunnelVR"
	if pin == "0001":
		if not ResourceLoader.exists(_TEST_KUN):
			return "Avatar unavailable"
		selected = "test_kun"
		label = "Test-Kun"
	elif pin == "0002":
		if not ResourceLoader.exists(_TALIVALI):
			return "Avatar unavailable"
		selected = "talivali"
		label = "TaliVali"
	elif pin != "0000":
		if pin.length() != 4 or not pin.is_valid_int() or not ResourceLoader.exists(_PINS):
			return "Unknown PIN"
		var pins := load(_PINS) as Resource
		selected = ""
		if pins == null:
			return "Avatar unavailable"
		for id in pins.get_meta_list():
			var entry = pins.get_meta(id)
			if entry is Dictionary and entry.get("pin_sha256") == pin.sha256_text():
				selected = String(id)
				label = entry.get("label", selected)
				break
		if selected.is_empty():
			return "Unknown PIN"
		if _private_scene(selected).is_empty():
			return "Avatar unavailable"
	if not _save_setting("avatar", selected):
		return "Could not save avatar"
	return "Next launch: " + label


func _select_at_startup() -> void:
	if not _selectable:
		return
	var mirror := get_parent().has_node("LocalPoseMirror")
	if not _startup_scene.is_empty() and ResourceLoader.exists(_startup_scene):
		var scene := load(_startup_scene) as PackedScene
		if scene and scene.can_instantiate():
			var selected := scene.instantiate()
			if selected:
				local_player.free()
				local_player = selected
				add_child(selected)
				move_child(selected, 0)

	# The local head is only visible to the local mirror. Remote scenes keep
	# their original visibility and layers.
	var head := local_player.get_node_or_null("HeadCam") as VisualInstance3D
	if not head:
		var mesh := "Head" if _startup_scene == _TEST_KUN else "HeadMesh"
		head = local_player.get_node("Model/Armature/GeneralSkeleton/" + mesh)
	if mirror:
		head.layers = 1 << 19
		for visual in head.find_children("*", "VisualInstance3D", true, false):
			visual.layers = head.layers
	else:
		head.visible = false
	# The full-body tag is on the head bone attachment, outside the mesh.
	var tag := local_player.find_child("NameplateLabel3D") as Label3D
	if tag:
		tag.layers = head.layers
		tag.visible = head.visible
	# The stationary portion of a split head follows the same visibility rules.
	var detail := head.get_node_or_null("../HeadDetail") as VisualInstance3D
	if detail:
		detail.layers = head.layers
		detail.visible = head.visible


func _ready() -> void:
	_select_at_startup()
	process_priority = -50
	if local_player and local_player.has_method("PF_initlocalplayer"):
		local_player.PF_initlocalplayer()


func _process(delta: float) -> void:
	# PlayerFrameLocal owns the pre-snapshot compatibility call in networking
	# mode. Solo mode calls the same hook once per frame.
	if local_player and not local_player.has_node("PlayerFrame") \
			and local_player.has_method("PF_processlocalavatarposition"):
		local_player.PF_processlocalavatarposition(delta)


# Anchor locomotion once. Room-scale motion remains in the head, hands or hips.
static func _place_doppelganger(pose: Dictionary, initial_pose: Dictionary) -> Dictionary:
	var placed := pose.duplicate()
	var origin: Transform3D = initial_pose.playspace
	placed.playspace = origin * Transform3D(Basis(Vector3.UP, PI), Vector3.FORWARD)
	return placed
