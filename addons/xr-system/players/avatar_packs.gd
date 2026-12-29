extends RefCounted

# Only reviewed local catalogues can enable these paths. No peer-supplied URLs.
const _PRIVATE := "https://genericxr-private.julian-586.workers.dev"
const _PRIVATE_PREFIX := "res://avatars/private/"
const _CACHE := "user://avatar_packs/"
const _CATALOGUE := "res://desktop_avatars.json"
var _server := ""
var _packs := {}
var _requests := {}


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


func _progress(scene: String) -> String:
	var job: Dictionary = _requests.get(scene, {})
	if job.is_empty():
		return ""
	if job.phase != "":
		return "%s %s" % [job.phase, _packs[scene].name]
	var request: HTTPRequest = job.http
	return "Downloading %s  %d%%" % [_packs[scene].name, 100.0 * request.get_downloaded_bytes() / _packs[scene].size]


func _issue(parent: Node, digest: String) -> String:
	var issuer := OS.get_environment("GENERICXR_AVATAR_ISSUER")
	# USB-provisioned on the personal Quest. Read per grant so removing the
	# app-private file also disables sharing during a running session.
	if issuer.is_empty() and OS.has_feature("android"):
		var pack: Dictionary = _packs.get("res://avatars/private/freakhound/avatar.tscn", {})
		if pack.get("sha256") == digest and FileAccess.file_exists("user://freakhound-issuer"):
			issuer = FileAccess.get_file_as_string("user://freakhound-issuer").strip_edges()
	if issuer.is_empty():
		return ""
	return await _ticket(parent, digest, "/grant", issuer)


func _ticket(parent: Node, digest: String, route: String, credential: String) -> String:
	var request := HTTPRequest.new()
	parent.add_child(request)
	request.max_redirects = 0
	request.timeout = 15.0
	request.body_size_limit = 128
	var ticket := ""
	var headers := PackedStringArray(["Authorization: Bearer " + credential, "Content-Type: text/plain"])
	if request.request(_PRIVATE + route, headers, HTTPClient.METHOD_POST, digest) == OK:
		var result: Array = await request.request_completed
		if result[0] == HTTPRequest.RESULT_SUCCESS and result[1] == 200:
			ticket = result[3].get_string_from_ascii()
	request.queue_free()
	return ticket


# The result keeps the threaded load cached through local or remote replacement.
func _ensure(scene: String, parent: Node, ticket := "") -> PackedScene:
	var tree := parent.get_tree()
	# A mounted scene may still be loading. Join that job before testing exists().
	if _requests.has(scene):
		var pending: Dictionary = _requests[scene]
		while not pending.done:
			await tree.process_frame
		return pending.result
	if ResourceLoader.exists(scene):
		return load(scene) as PackedScene
	if not _packs.has(scene):
		return null
	var private_pack := scene.begins_with(_PRIVATE_PREFIX)
	if private_pack and ticket.is_empty():
		return null
	if DirAccess.make_dir_recursive_absolute(_CACHE) != OK:
		return null
	var job := {"http": HTTPRequest.new(), "phase": "", "done": false, "result": null}
	_requests[scene] = job
	job.result = await _download(scene, parent, ticket, job)
	job.done = true
	_requests.erase(scene)
	return job.result


func _download(scene: String, parent: Node, ticket: String, job: Dictionary) -> PackedScene:
	var tree := parent.get_tree()
	var pack: Dictionary = _packs[scene]
	var filename: String = pack.sha256 + ".pck"
	var path := _CACHE + filename
	var temp := path + ".%d.part" % OS.get_process_id()
	var request: HTTPRequest = job.http
	parent.add_child(request)
	request.use_threads = true
	request.timeout = 180.0
	request.accept_gzip = false
	request.max_redirects = 0
	request.download_file = temp
	request.body_size_limit = pack.size
	var ok := false
	var url := _server + "/" + filename
	var headers := PackedStringArray()
	if scene.begins_with(_PRIVATE_PREFIX):
		url = _PRIVATE + "/packs/" + str(pack.sha256)
		headers.append("Authorization: Bearer " + ticket)
	if request.request(url, headers) == OK:
		var response: Array = await request.request_completed
		ok = response[0] == HTTPRequest.RESULT_SUCCESS and response[1] == 200
	request.queue_free()
	if ok:
		job.phase = "Verifying"
		# This worker only reads the completed file. Consume its result after
		# joining, with all resource, cache and scene changes on the main thread.
		var digest := [""]
		var task := WorkerThreadPool.add_task(func(): digest[0] = FileAccess.get_sha256(temp))
		while not WorkerThreadPool.is_task_completed(task):
			await tree.process_frame
		ok = WorkerThreadPool.wait_for_task_completion(task) == OK and digest[0] == pack.sha256
	if not ok or not is_instance_valid(parent) or not parent.is_inside_tree() or DirAccess.rename_absolute(temp, path) != OK:
		DirAccess.remove_absolute(temp)
		return null
	var xr := parent.get_node_or_null("XRSystem")
	if xr and not (xr.has_method(&"begin_stall_section") and xr.has_method(&"end_stall_section")):
		xr = null
	if xr:
		xr.begin_stall_section(&"avatar.mount")
	var mounted := _mount_verified(pack, path)
	if xr:
		xr.end_stall_section()
	if not mounted or ResourceLoader.load_threaded_request(scene, "PackedScene") != OK:
		return null
	job.phase = "Loading"
	while ResourceLoader.load_threaded_get_status(scene) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		await tree.process_frame
	# Drain failed loads too. get() only blocks while the request is in progress.
	return ResourceLoader.load_threaded_get(scene) as PackedScene
