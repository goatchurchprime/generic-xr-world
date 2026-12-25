extends CenterContainer

const CACHE := "user://avatar_packs/"
const SERVER := "http://127.0.0.1:8765/"
@onready var _download: HTTPRequest = $Download
@onready var _status: Label = $Column/Status
@onready var _bar: ProgressBar = $Column/Progress
var _packs: Array
var _next := 0


func _ready() -> void:
	_packs = JSON.parse_string(FileAccess.get_file_as_string("res://packs.json"))
	# A cache hit can reach change_scene_to_file synchronously. Wait until ready finishes.
	_start.call_deferred()


func _process(_delta: float) -> void:
	_bar.value = _download.get_downloaded_bytes()


func _start() -> void:
	$Column/Retry.hide()
	if DirAccess.make_dir_recursive_absolute(CACHE) != OK:
		_fail("Cannot create the avatar cache.")
		return
	while _next < _packs.size():
		var pack: Dictionary = _packs[_next]
		var filename: String = pack.sha256 + ".pck"
		var path := CACHE + filename
		_status.text = "Checking " + pack.name
		if FileAccess.file_exists(path) and FileAccess.get_sha256(path) == pack.sha256:
			print("Avatar cached: ", pack.name)
		else:
			_status.text = "Downloading " + pack.name
			_bar.max_value = pack.size
			var temp := path + ".part"
			_download.download_file = temp
			_download.body_size_limit = pack.size
			if _download.request(SERVER + filename) != OK:
				_fail("Cannot start download for " + pack.name)
				return
			var response: Array = await _download.request_completed
			if response[0] != HTTPRequest.RESULT_SUCCESS or response[1] != 200:
				_fail("Cannot fetch " + pack.name + ". Check the local server.")
				return
			if FileAccess.get_sha256(temp) != pack.sha256:
				DirAccess.remove_absolute(temp)
				_fail("Incorrect download hash for " + pack.name)
				return
			if DirAccess.rename_absolute(temp, path) != OK:
				_fail("Cannot save " + pack.name)
				return
			print("Avatar downloaded: ", pack.name)
		if not ProjectSettings.load_resource_pack(path, false) or not ResourceLoader.exists(pack.scene):
			_fail("Cannot mount " + pack.name)
			return
		# The base export omits the model and material UIDs with their files.
		for key in pack.uids:
			var uid := ResourceUID.text_to_id(key)
			if not ResourceUID.has_id(uid):
				ResourceUID.add_id(uid, pack.uids[key])
		_next += 1
	if get_tree().change_scene_to_file("res://MainNetworking.tscn") != OK:
		_fail("Cannot open MainNetworking.")


func _fail(message: String) -> void:
	push_warning(message)
	_status.text = message
	$Column/Retry.show()
