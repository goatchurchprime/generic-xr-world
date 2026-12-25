extends RefCounted

# Only the desktop download build contains this trusted catalogue.
const _CACHE := "user://avatar_packs/"
const _CATALOGUE := "res://desktop_avatars.json"
var _server := ""
var _packs := {}
var _request: HTTPRequest
var _current: Dictionary


func _init() -> void:
	if not FileAccess.file_exists(_CATALOGUE):
		return
	var catalogue: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_CATALOGUE))
	_server = catalogue.server
	for pack in catalogue.packs:
		_packs[pack.scene] = pack


func _mount_cached() -> void:
	for pack in _packs.values():
		if not ResourceLoader.exists(pack.scene):
			var path: String = _CACHE + pack.sha256 + ".pck"
			if FileAccess.file_exists(path) and FileAccess.get_sha256(path) == pack.sha256:
				_mount_verified(pack, path)


func _mount_verified(pack: Dictionary, path: String) -> bool:
	if not ProjectSettings.load_resource_pack(path, false):
		return false
	for key in pack.uids:
		var uid := ResourceUID.text_to_id(key)
		if not ResourceUID.has_id(uid):
			ResourceUID.add_id(uid, pack.uids[key])
	return ResourceLoader.exists(pack.scene)


func _progress() -> String:
	if not is_instance_valid(_request):
		return ""
	return "Downloading %s  %d%%" % [_current.name, 100.0 * _request.get_downloaded_bytes() / _current.size]


func _ensure(scene: String, parent: Node) -> bool:
	if ResourceLoader.exists(scene):
		return true
	if not _packs.has(scene) or is_instance_valid(_request):
		return false
	if DirAccess.make_dir_recursive_absolute(_CACHE) != OK:
		return false
	var pack: Dictionary = _packs[scene]
	var filename: String = pack.sha256 + ".pck"
	var path := _CACHE + filename
	var temp := path + ".%d.part" % OS.get_process_id()
	_current = pack
	_request = HTTPRequest.new()
	parent.add_child(_request)
	_request.use_threads = true
	_request.timeout = 180.0
	_request.accept_gzip = false
	_request.max_redirects = 0
	_request.download_file = temp
	_request.body_size_limit = pack.size
	var ok := false
	if _request.request(_server + "/" + filename) == OK:
		var response: Array = await _request.request_completed
		ok = response[0] == HTTPRequest.RESULT_SUCCESS and response[1] == 200
	_request.queue_free()
	_request = null
	# Never replace a cache entry with an incomplete or untrusted response.
	if not ok or FileAccess.get_sha256(temp) != pack.sha256 or DirAccess.rename_absolute(temp, path) != OK:
		DirAccess.remove_absolute(temp)
		return false
	return _mount_verified(pack, path)
