extends Node3D

## Owns networking player representations independently of XR acquisition.
@export var body_pipeline_path := NodePath("../XRSystem/BodyPipeline")

@onready var _xr := get_node_or_null("../XRSystem")
@onready var local_player: Node = get_child(0) if get_child_count() > 0 else null
@onready var body_pipeline: Node = get_node_or_null(body_pipeline_path)


const _VERSION := "0.2.4"
const _PROTOCOL := 1


const _TUNNEL := "res://addons/xr-system/players/three_point_player.tscn"
const _TEST_KUN := "res://addons/xr-system/players/assets/test_kun/test_kun_avatar.tscn"
const _TALIVALI := "res://avatars/public/talivali/avatar.tscn"
const _FREAKHOUND := "res://avatars/private/freakhound/avatar.tscn"
const _FREAKHOUND_HASH := "a823491a81b3a9d537b40c745680238e4df73cf87d2625a5308e4e57a99fa5ea"
const _UNLOCK_FILE := "user://freakhound-unlocked"
const _PROFILE := "user://avatar.cfg"
const _PINS := "res://avatars/private/pins.tres"


var _downloads := preload("res://addons/xr-system/players/avatar_packs.gd").new()
var _remote_pending := {}
var _startup_scene := _saved_scene()
var _waiting_for_avatar := false
var _selection := 0
@onready var _selectable := local_player != null and local_player.name == &"TunnelVR"


static func _apply_peer_info(player: Node, configuration: Dictionary) -> void:
	player.set_meta(&"_genericxr_status", _version_label(configuration))
	player.set_meta(&"_supports_grant", configuration.get("genericxr_version") == _VERSION and configuration.get("genericxr_protocol") == _PROTOCOL)
	var token = configuration.get("genericxr_avatar_token")
	player.set_meta(&"_avatar_token", token if token is int and token > 0 else 0)


static func _version_label(configuration: Dictionary) -> String:
	var version = configuration.get("genericxr_version")
	var protocol = configuration.get("genericxr_protocol")
	if not version is String or version.is_empty() or version.length() > 20 or not version.replace(".", "").is_valid_int():
		version = "?"
	if not protocol is int:
		return "Version unknown"
	if protocol != _PROTOCOL:
		return "Incompatible · v%s P%d" % [version, protocol]
	return "Version unknown" if version == "?" else "v%s P%d" % [version, protocol]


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
		"test_kun": return _TEST_KUN
		"talivali": return _TALIVALI
		_: return _private_scene(id)


static func _private_scene(id: String) -> String:
	if id == "freakhound" and _unlocked():
		return _FREAKHOUND
	if not id.is_valid_identifier() or not ResourceLoader.exists(_PINS):
		return ""
	var pins := load(_PINS) as Resource
	if pins == null or not pins.has_meta(id):
		return ""
	var path := "res://avatars/private/%s/avatar.tscn" % id
	return path if ResourceLoader.exists(path) else ""


static func _unlocked() -> bool:
	return ResourceLoader.exists(_FREAKHOUND) and FileAccess.file_exists(_UNLOCK_FILE) \
			and FileAccess.get_file_as_string(_UNLOCK_FILE) == _FREAKHOUND_HASH


static func _pin_choice(pin: String) -> Dictionary:
	if pin == "0000":
		return {"id": "tunnelvr", "label": "TunnelVR", "scene": _TUNNEL}
	if pin == "0001":
		return {"id": "test_kun", "label": "Test-Kun", "scene": _TEST_KUN}
	if pin == "0002":
		return {"id": "talivali", "label": "TaliVali", "scene": _TALIVALI}
	if pin == "0003" and _unlocked():
		return {"id": "freakhound", "label": "Freakhound", "scene": _FREAKHOUND}
	if pin.length() == 4 and pin.is_valid_int() and ResourceLoader.exists(_PINS):
		var pins := load(_PINS) as Resource
		if pins:
			for id in pins.get_meta_list():
				var entry = pins.get_meta(id)
				if entry is Dictionary and entry.get("pin_sha256") == pin.sha256_text():
					return {"id": String(id), "label": entry.get("label", id), "scene": _private_scene(id)}
	return {}


func _switch(choice: Dictionary, pc: Node, code := "") -> String:
	# An explicit choice wins even if the startup transfer finishes later.
	_waiting_for_avatar = false
	var path: String = choice.scene
	_selection += 1
	var selection := _selection
	var ticket := ""
	if not code.is_empty():
		if path != _FREAKHOUND or _downloads._packs.get(path, {}).get("sha256") != _FREAKHOUND_HASH:
			return "Pack unavailable"
		ticket = await _downloads._ticket(get_parent(), _FREAKHOUND_HASH, "/unlock", code)
		if selection != _selection or not is_inside_tree():
			return ""
		if ticket.is_empty():
			return "Unlock failed. Check code or connection."
	var prepared := await _downloads._ensure(path, get_parent(), ticket) if not path.is_empty() else null
	if selection != _selection:
		return ""
	if not prepared or not is_instance_valid(pc) or not is_inside_tree():
		return "Avatar unavailable. Select again to retry."
	if not code.is_empty():
		var marker := FileAccess.open(_UNLOCK_FILE, FileAccess.WRITE)
		if not marker or not marker.store_string(_FREAKHOUND_HASH):
			return "Cannot save unlock"
		marker.close()
	if pc.LocalPlayerFrame.bawaitingspawninfofromserver:
		return "Joining room. Try again after spawning."
	return _wear(choice, pc, true)


func _wear(choice: Dictionary, pc: Node, save: bool) -> String:
	var path: String = choice.scene
	if _xr:
		_xr.begin_stall_section(&"avatar.load")
	var scene := load(path) as PackedScene
	if _xr:
		_xr.end_stall_section()
	if not scene or not scene.can_instantiate():
		return "Cannot load avatar"
	if save and not _save_setting("avatar", choice.id):
		return "Could not save avatar"
	if local_player.scene_file_path != path:
		var current_name: String = local_player.playername()
		if _xr:
			_xr.begin_stall_section(&"avatar.replace_local")
		var spaced := local_player.is_in_group(&"three_spawn_spots")
		var slot: int = local_player._spawn_slot if spaced else 0
		local_player = pc.replace_local_avatar(path)
		if spaced:
			local_player.add_to_group(&"three_spawn_spots")
			local_player._spawn_slot = slot
		if _xr:
			_xr.end_stall_section()
		move_child(local_player, 0)
		_apply_name(local_player, current_name)
		_set_local_visibility()
		# The new frame publishes a complete setup on its first pose sample.
		pc.updateplayerlist()
	return "Avatar • " + str(choice.label)


func resolve_remote_avatar_scene(path: String) -> String:
	if path.begins_with("res://") and not _downloads._requests.has(path) and ResourceLoader.exists(path, "PackedScene"):
		return path
	# Only local catalogue entries may trigger HTTP. Finish spawning before retry.
	if path.begins_with(_downloads._PRIVATE_PREFIX) and not _downloads._requests.has(path):
		return _TUNNEL
	if _downloads._packs.has(path) and not _remote_pending.has(path):
		_remote_pending[path] = true
		_fetch_remote.call_deferred(path)
	return _TUNNEL


func _fetch_remote(path: String, ticket := "") -> void:
	var ready_to_use := await _downloads._ensure(path, get_parent(), ticket)
	_remote_pending.erase(path)
	if ready_to_use and is_inside_tree() and is_instance_valid(local_player):
		var frame := local_player.get_node_or_null("PlayerFrame")
		if frame and frame.PlayerConnections:
			if _xr:
				_xr.begin_stall_section(&"avatar.replace_remote")
			frame.PlayerConnections.retry_remote_avatar_scene(path)
			if _xr:
				_xr.end_stall_section()


func _select_at_startup() -> void:
	if not _downloads._packs.is_empty():
		if _xr:
			_xr.begin_stall_section(&"avatar.mount_cache")
		_downloads._mount_cached()
		if _xr:
			_xr.end_stall_section()
	# The desktop camera can resolve peers but never wears a profile avatar.
	if not _selectable:
		return
	if _startup_scene.is_empty() and not _downloads._packs.is_empty():
		_startup_scene = _saved_scene()
	if _startup_scene in [_TEST_KUN, _TALIVALI] and _downloads._packs.has(_startup_scene) and not ResourceLoader.exists(_startup_scene):
		_waiting_for_avatar = true
		_fetch_startup.call_deferred()
	elif not _startup_scene.is_empty() and ResourceLoader.exists(_startup_scene):
		_install_startup()
	_set_local_visibility()


func _install_startup() -> void:
	var scene := load(_startup_scene) as PackedScene
	if scene and scene.can_instantiate():
		var selected := scene.instantiate()
		if selected:
			local_player.free()
			local_player = selected
			add_child(selected)
			move_child(selected, 0)


func _fetch_startup() -> void:
	if not _waiting_for_avatar:
		return
	var available := await _downloads._ensure(_startup_scene, get_parent())
	if not is_inside_tree() or not _waiting_for_avatar:
		return
	if not available:
		_waiting_for_avatar = false
		return
	var frame := local_player.get_node_or_null("PlayerFrame")
	if frame:
		# A join can finish after HTTP. Preserve the initial spawn pose.
		while _waiting_for_avatar and is_instance_valid(frame) and frame.bawaitingspawninfofromserver:
			await get_tree().process_frame
		if _waiting_for_avatar and is_instance_valid(frame) and frame.PlayerConnections:
			var pack: Dictionary = _downloads._packs[_startup_scene]
			_wear({"scene": pack.scene, "label": pack.name}, frame.PlayerConnections, false)
	else:
		# Solo worlds have no PlayerConnections or network frame.
		_install_startup()
		_set_local_visibility()
		local_player.PF_initlocalplayer()
	_waiting_for_avatar = false


func _set_local_visibility() -> void:
	var mirror := get_parent().has_node("LocalPoseMirror") or get_parent().has_node("XRSystem/XROrigin3D/Screen")
	# The local head is visible to the mirror or intercom camera. Remote scenes keep
	# their original visibility and layers.
	var head := local_player.get_node_or_null("HeadCam") as VisualInstance3D
	if not head:
		for part in ["Head", "HeadMesh"]:
			head = local_player.get_node_or_null("Model/Armature/GeneralSkeleton/" + part) as VisualInstance3D
			if head:
				break
	if not head:
		return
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
	# A desktop host may provide only a tracking origin under XRSystem.
	if _xr and not (_xr.has_method(&"begin_stall_section") and _xr.has_method(&"end_stall_section")):
		_xr = null
	if _xr:
		_xr.begin_stall_section(&"avatar.startup")
	_select_at_startup()
	if _xr:
		_xr.end_stall_section()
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
