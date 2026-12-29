extends Node3D

@onready var NetworkGateway = $Viewport/NetworkGateway 


const _FALLBACK := "Fallback · TunnelVR"
const _Players = preload("res://addons/xr-system/players/xr_player_avatars.gd")
@onready var _pin: LineEdit = $GoodUI/Control/VBoxTop/AvatarPIN/Code
@onready var _status: Label = $GoodUI/Control/VBoxTop/AvatarStatus


var _players: _Players
var _busy := false
var _local_scene := ""
var _show_startup := false
var _client_labels := {}
# A peer can replace its own avatar without changing what it sees of ours.
var _seen_by := {}
var _shift: Button
@onready var _panel := $GoodUI/Control/VBoxTop
@onready var _name_field: LineEdit = _panel.get_node("Identity/Name")
@onready var _code: LineEdit = _panel.get_node("Unlock/Code")
@onready var _keyboard: GridContainer = _panel.get_node("Keyboard")


func _setup_profile(players: Node) -> void:
	var selectable: bool = players is _Players and players._selectable
	_panel.get_node("Identity").visible = players is _Players
	_panel.get_node("Avatars").visible = selectable
	_pin.get_parent().visible = selectable
	_status.visible = players is _Players
	if not players is _Players:
		return
	_name_field.text = NetworkGateway.PlayerConnections.LocalPlayer.playername()
	_name_field.caret_column = _name_field.text.length()
	_name_field.text_submitted.connect(_save_name)
	_panel.get_node("Identity/Save").pressed.connect(func(): _save_name(_name_field.text))
	_panel.get_node("Identity/Keys").toggled.connect(_keyboard.set_visible)
	for character in "1234567890qwertyuiopasdfghjkl-zxcvbnm":
		_key(character).pressed.connect(_type_character.bind(character))
	_shift = _key("Aa")
	_shift.toggled.connect(func(upper: bool):
		for key in _keyboard.get_children():
			if key.text.length() == 1:
				key.text = key.text.to_upper() if upper else key.text.to_lower())
	_key("Space").pressed.connect(_type_character.bind(" "))
	_key("Del").pressed.connect(func():
		var field := _code if _code.get_parent().visible else _name_field
		if field.has_selection():
			field.delete_text(field.get_selection_from_column(), field.get_selection_to_column())
		elif field.caret_column > 0:
			field.delete_char_at_caret())
	if not selectable:
		_status.text = ""
		return
	_players = players
	var choices := _panel.get_node("Avatars")
	var unlock := choices.get_node("Unlock") as Button
	unlock.visible = _players._downloads._packs.get(_Players._FREAKHOUND, {}).get("sha256") == _Players._FREAKHOUND_HASH
	unlock.pressed.connect(_show_unlock.bind(true))
	_panel.get_node("Unlock/Cancel").pressed.connect(_show_unlock.bind(false))
	_panel.get_node("Unlock/Submit").pressed.connect(_submit_unlock)
	_code.text_submitted.connect(func(_text: String): _submit_unlock())
	choices.get_node("TestKun").visible = ResourceLoader.exists(_Players._TEST_KUN) or _players._downloads._packs.has(_Players._TEST_KUN)
	choices.get_node("TaliVali").visible = ResourceLoader.exists(_Players._TALIVALI) or _players._downloads._packs.has(_Players._TALIVALI)
	choices.get_node("TunnelVR").pressed.connect(_on_pin_changed.bind("0000"))
	choices.get_node("TestKun").pressed.connect(_on_pin_changed.bind("0001"))
	choices.get_node("TaliVali").pressed.connect(_on_pin_changed.bind("0002"))
	_show_startup = players._waiting_for_avatar
	match players.local_player.scene_file_path:
		_Players._TUNNEL: _status.text = "Avatar • TunnelVR"
		_Players._TEST_KUN: _status.text = "Avatar • Test-Kun"
		_Players._TALIVALI: _status.text = "Avatar • TaliVali"
		_: _status.text = "Private avatar"


func _key(caption: String) -> Button:
	var key := Button.new()
	key.text = caption
	key.toggle_mode = caption == "Aa"
	key.custom_minimum_size = Vector2(40, 36)
	key.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	key.focus_mode = Control.FOCUS_NONE
	_keyboard.add_child(key)
	return key


func _show_unlock(enabled: bool) -> void:
	_code.clear()
	_panel.get_node("Identity").visible = not enabled
	_panel.get_node("Avatars").visible = not enabled
	_pin.get_parent().visible = not enabled
	_code.get_parent().visible = enabled
	_panel.get_node("Identity/Keys").button_pressed = enabled
	_keyboard.visible = enabled
	if enabled:
		_code.grab_focus()


func _submit_unlock() -> void:
	var code := _code.text.strip_edges().to_upper()
	if code.length() != 16:
		_status.text = "Enter all 16 characters"
		return
	_show_unlock(false)
	_status.text = "Checking code…"
	_choose({"id": "freakhound", "label": "Freakhound", "scene": _Players._FREAKHOUND}, code)


func _type_character(character: String) -> void:
	var field := _code if _code.get_parent().visible else _name_field
	if _shift.button_pressed:
		character = character.to_upper()
	if field.has_selection():
		field.delete_text(field.get_selection_from_column(), field.get_selection_to_column())
	field.insert_text_at_caret(character)


func _save_name(value: String) -> void:
	var chosen := value.strip_edges()
	if chosen.is_empty():
		_status.text = "Enter a player name"
		return
	if not _Players._save_setting("name", chosen):
		_status.text = "Could not save player name"
		return
	var pc: Node = NetworkGateway.PlayerConnections
	_Players._apply_name(pc.LocalPlayer, chosen)
	pc.updateplayerlist()
	_panel.get_node("HBox/YourName").text = chosen
	_name_field.text = chosen
	_name_field.release_focus()
	_panel.get_node("Identity/Keys").button_pressed = false
	_status.text = "Name saved"


func _append_digit(digit: String) -> void:
	_pin.text += digit
	_pin.caret_column = _pin.text.length()
	_on_pin_changed(_pin.text)


func _on_pin_changed(code: String) -> void:
	if code.length() != 4 or not _players:
		return
	_pin.clear()
	var choice := _Players._pin_choice(code)
	if choice.is_empty():
		_status.text = "Unknown PIN"
		return
	_choose(choice)


func _choose(choice: Dictionary, code := "") -> void:
	_show_startup = false
	_local_scene = choice.scene
	_busy = true
	var result := await _players._switch(choice, NetworkGateway.PlayerConnections, code)
	if result.is_empty():
		return
	_status.text = result
	_busy = false


func _all_mounted() -> bool:
	return ResourceLoader.exists(_Players._TEST_KUN) and ResourceLoader.exists(_Players._TALIVALI)


func _ready() -> void:
	multiplayer.peer_connected.connect(_forget_view)
	multiplayer.peer_disconnected.connect(_forget_view)
	multiplayer.server_disconnected.connect(func(): _seen_by.clear())
	_pin.text_changed.connect(_on_pin_changed)
	var row := _pin.get_parent()
	row.get_node("Clear").pressed.connect(_pin.clear)
	for digit in 10:
		var button := row.get_node("Digit" + str(digit)) as Button
		button.pressed.connect(_append_digit.bind(button.text))
	var players_node := NetworkGateway.get_node_or_null(NetworkGateway.playersnodepath)
	_setup_profile(players_node)
	if players_node and not players_node.child_order_changed.is_connected(_on_player_avatars_child_order_changed):
		players_node.child_order_changed.connect(_on_player_avatars_child_order_changed)
		_on_player_avatars_child_order_changed()

func _on_web_rtc_connect_toggled(toggled_on):
	if toggled_on and NetworkGateway.ProtocolOptions.selected != NetworkGateway.NETWORK_PROTOCOL.WEBRTC_MQTTSIGNAL:
		$GoodUI/Control/VBoxTop/HBox/WebRTCConnect.set_pressed_no_signal(false)
		return
	assert (NetworkGateway.ProtocolOptions.selected == NetworkGateway.NETWORK_PROTOCOL.WEBRTC_MQTTSIGNAL)
	NetworkGateway.simple_webrtc_connect($GoodUI/Control/VBoxTop/HBox/RoomName.text if toggled_on else null)

func _input(event):
	if is_instance_of(event, InputEventKey) and event.is_pressed() and event.keycode == KEY_P:
		if $GoodUI.gui_get_focus_owner() is LineEdit:
			return
		$GoodUI/Control/VBoxTop/HBox/WebRTCConnect.button_pressed = true

func jumpto(playernodename):
	print("JJump to ", playernodename)
	var remoteplayer = NetworkGateway.PlayerConnections.PlayersNode.get_node_or_null(String(playernodename))
	if remoteplayer:
		var sfd = remoteplayer.PF_spawninfo_fornewplayer()
		print("Jump to ", sfd)
		NetworkGateway.PlayerConnections.LocalPlayer.PF_spawninfo_receivedfromserver(sfd, null)

func _on_network_gateway_xclientstatusesupdate():
	print("_on_network_gateway_xclientstatusesupdate")
	
func _forget_view(peer_id: int) -> void:
	_seen_by.erase(peer_id)


@rpc("any_peer", "call_remote", "reliable", 0)
func _avatar_seen(token: int, loaded_scene: String) -> void:
	var sender := multiplayer.get_remote_sender_id()
	var local: Node = NetworkGateway.PlayerConnections.LocalPlayer
	if sender <= 0 or not is_instance_valid(local) or token != local.get_instance_id():
		return
	# Never use a reported path to load content or display arbitrary peer text.
	var label := "View unknown"
	if loaded_scene == local.scene_file_path:
		match loaded_scene:
			_Players._TUNNEL: label = "TunnelVR"
			_Players._TALIVALI: label = "TaliVali"
			_Players._TEST_KUN: label = "Test-Kun"
			_: label = loaded_scene.get_base_dir().get_file().capitalize()
		label = "Sees me as " + label
	elif loaded_scene == _Players._TUNNEL:
		label = _FALLBACK
	var previous = _seen_by.get(sender)
	if previous == null or previous.token != token or previous.label != label:
		_seen_by[sender] = {"token": token, "label": label, "offered": false}


func _remote(id: int) -> Node:
	for player in NetworkGateway.PlayerConnections.RemotePlayers:
		if player.get_node("PlayerFrame").networkID == id:
			return player
	return null


func _offer_private(id: int, path: String, report: Dictionary) -> void:
	var downloads := _players._downloads
	if not path.begins_with(downloads._PRIVATE_PREFIX) or not downloads._packs.has(path):
		return
	var session := multiplayer.multiplayer_peer
	var digest: String = downloads._packs[path].sha256
	var ticket := await downloads._issue(self, digest)
	# A switch, reconnect or replacement can happen while Cloudflare responds.
	if ticket.is_empty() or session != multiplayer.multiplayer_peer or id not in multiplayer.get_peers():
		return
	if not is_same(_seen_by.get(id), report) or _remote(id) == null:
		return
	if is_instance_valid(_players.local_player) and _players.local_player.get_instance_id() == report.token:
		rpc_id(id, &"_avatar_grant", report.token, digest, ticket)


@rpc("any_peer", "call_remote", "reliable", 0)
func _avatar_grant(token: int, sha256: String, ticket: String) -> void:
	if not _players or not multiplayer.multiplayer_peer is WebRTCMultiplayerPeer:
		return
	var peer := _remote(multiplayer.get_remote_sender_id())
	if not peer or peer.scene_file_path != _Players._TUNNEL or token <= 0 or peer.get_meta(&"_avatar_token", 0) != token:
		return
	if ticket.length() != 108 or not ticket.replace(".", "").is_valid_hex_number(false):
		return
	var downloads := _players._downloads
	for path: String in downloads._packs:
		if path.begins_with(downloads._PRIVATE_PREFIX) and downloads._packs[path].sha256 == sha256:
			if not ResourceLoader.exists(path) and not _players._remote_pending.has(path):
				_players._remote_pending[path] = true
				peer.set_meta(&"_receiving_pack", path)
				_players._fetch_remote(path, ticket)
			return


func _peer_view(player: Node) -> String:
	var pc: Node = NetworkGateway.PlayerConnections
	var id: int = player.get_node("PlayerFrame").networkID
	var token: int = player.get_meta(&"_avatar_token", 0)
	if not token:
		return "View unknown"
	# A downloaded replacement has a fresh node. A switch between missing
	# models can reuse the same TunnelVR node with a new token.
	if player.get_meta(&"_reported_token", 0) != token and id in multiplayer.get_peers():
		if rpc_id(id, &"_avatar_seen", token, player.scene_file_path) == OK:
			player.set_meta(&"_reported_token", token)
	var report = _seen_by.get(id)
	if report == null or report.token != pc.LocalPlayer.get_instance_id():
		return "Awaiting reply"
	# The viewer can report fallback before its own avatar arrives here.
	# Mark the report itself to issue only once even across duplicate ACKs.
	if (report.label == _FALLBACK and not report.offered and _players
			and player.get_meta(&"_supports_grant", false)
			and multiplayer.multiplayer_peer is WebRTCMultiplayerPeer):
		report.offered = true
		_offer_private(id, pc.LocalPlayer.scene_file_path, report)
	return report.label


func _process(_delta: float) -> void:
	if _show_startup:
		var progress := _players._downloads._progress(_players._startup_scene)
		if not progress.is_empty():
			_status.text = progress
		elif _players.local_player.scene_file_path == _players._startup_scene:
			_status.text = "Avatar • " + str(_players._downloads._packs[_players._startup_scene].name)
			_show_startup = false
		elif not _players._waiting_for_avatar:
			_status.text = "TunnelVR • Select %s to retry" % _players._downloads._packs[_players._startup_scene].name
			_show_startup = false
	if _busy:
		var progress := _players._downloads._progress(_local_scene)
		if not progress.is_empty():
			_status.text = progress
	for player in _client_labels:
		if not is_instance_valid(player):
			continue
		var row: Node = _client_labels[player]
		var label := row.get_node("PlayerName") as Label
		var status := row.get_node("ClientStatus") as Label
		var version: String = player.get_meta(&"_genericxr_status", "Version unknown")
		var fallback := false
		if player == NetworkGateway.PlayerConnections.LocalPlayer:
			version = "You · v%s P%d" % [_Players._VERSION, _Players._PROTOCOL]
		elif player in NetworkGateway.PlayerConnections.RemotePlayers:
			var view := _peer_view(player)
			fallback = view == _FALLBACK
			version += "\n" + view
			if _players and player.has_meta(&"_receiving_pack"):
				var progress := _players._downloads._progress(player.get_meta(&"_receiving_pack"))
				if not progress.is_empty():
					version = progress + "\n" + view
		if status.text != version:
			status.text = version
			var marker := player.find_child("FallbackDot", true, false) as Label3D
			if marker:
				marker.visible = fallback
			if version.begins_with("Incompatible"):
				status.modulate = Color.SALMON
			elif fallback:
				status.modulate = Color.GOLD
			else:
				status.modulate = Color.WHITE
		var current: String = player.playername()
		if label.text != current:
			label.text = current


func _on_player_avatars_child_order_changed():
	if not has_node("GoodUI/Control/VBoxTop/VBoxClients"):
		return
	_client_labels.clear()
	for x in $GoodUI/Control/VBoxTop/VBoxClients.get_children():
		$GoodUI/Control/VBoxTop/VBoxClients.remove_child(x)
		x.queue_free()
	$GoodUI/Control/VBoxTop/HBox/YourName.text = NetworkGateway.PlayerConnections.LocalPlayer.playername()
	for player in NetworkGateway.PlayerConnections.PlayersNode.get_children():
		var l = load("res://addons/xr-networking/clientinfoui.tscn").instantiate()
		l.get_node("ClientID").text = player.get_name()
		var label := l.get_node("PlayerName") as Label
		label.text = player.playername()
		label.custom_minimum_size.x = 115
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		# Renaming leaves the player node and the pose queue in place.
		_client_labels[player] = l
		l.get_node("JumpTo").pressed.connect(func gg(): jumpto(player.get_name()))
		$GoodUI/Control/VBoxTop/VBoxClients.add_child(l)
