extends Node3D

@onready var NetworkGateway = $Viewport/NetworkGateway 


const _Players = preload("res://addons/xr-system/players/xr_player_avatars.gd")
@onready var _pin: LineEdit = $GoodUI/Control/VBoxTop/AvatarPIN/Code
@onready var _status: Label = $GoodUI/Control/VBoxTop/AvatarStatus


var _players: _Players
var _busy := false
var _prepare: Button
var _client_labels := {}
var _shift: Button
@onready var _panel := $GoodUI/Control/VBoxTop
@onready var _name_field: LineEdit = _panel.get_node("Identity/Name")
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
		if _name_field.has_selection():
			_name_field.delete_text(_name_field.get_selection_from_column(), _name_field.get_selection_to_column())
		elif _name_field.caret_column > 0:
			_name_field.delete_char_at_caret())
	if not selectable:
		_status.text = ""
		return
	_players = players
	if not _players._downloads._packs.is_empty() and not _all_mounted():
		# Advanced protocol controls can connect as well as the WebRTC shortcut.
		NetworkGateway.hide()
		_prepare = Button.new()
		_prepare.text = "Download public avatars for multiplayer"
		_prepare.pressed.connect(_prepare_multiplayer)
		$Viewport.add_child(_prepare)
		_prepare.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	var choices := _panel.get_node("Avatars")
	choices.get_node("TestKun").visible = ResourceLoader.exists(_Players._TEST_KUN) or _players._downloads._packs.has(_Players._TEST_KUN)
	choices.get_node("TaliVali").visible = ResourceLoader.exists(_Players._TALIVALI) or _players._downloads._packs.has(_Players._TALIVALI)
	for i in choices.get_child_count():
		choices.get_child(i).pressed.connect(_on_pin_changed.bind("000%d" % i))
	match players._startup_scene:
		"": _status.text = "Avatar • TunnelVR"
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


func _type_character(character: String) -> void:
	if _shift.button_pressed:
		character = character.to_upper()
	if _name_field.has_selection():
		_name_field.delete_text(_name_field.get_selection_from_column(), _name_field.get_selection_to_column())
	_name_field.insert_text_at_caret(character)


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
	if _busy:
		return
	var choice := _Players._pin_choice(code)
	if choice.is_empty():
		_status.text = "Unknown PIN"
		return
	_busy = true
	_status.text = await _players._switch(choice, NetworkGateway.PlayerConnections)
	_busy = false
	_unlock_gateway()


func _all_mounted() -> bool:
	return ResourceLoader.exists(_Players._TEST_KUN) and ResourceLoader.exists(_Players._TALIVALI)


func _unlock_gateway() -> void:
	if not _prepare:
		return
	if _all_mounted():
		_prepare.queue_free()
		_prepare = null
		NetworkGateway.show()
	else:
		_prepare.text = "Download public avatars for multiplayer"


func _prepare_multiplayer() -> bool:
	if not _prepare:
		return true
	if _busy:
		return false
	_busy = true
	for scene in [_Players._TEST_KUN, _Players._TALIVALI]:
		if not await _players._downloads._ensure(scene, self):
			_busy = false
			_status.text = "Download failed. Connect again to retry."
			_prepare.text = "Download failed. Retry"
			return false
	_busy = false
	_unlock_gateway()
	_status.text = "Public avatars ready"
	return true


func _ready() -> void:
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
	if toggled_on:
		var button := _panel.get_node("HBox/WebRTCConnect") as Button
		if not await _prepare_multiplayer():
			button.set_pressed_no_signal(false)
			return
		if not button.button_pressed:
			return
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
	
func _process(_delta: float) -> void:
	if _busy:
		var progress := _players._downloads._progress()
		if not progress.is_empty():
			_status.text = progress
			if _prepare:
				_prepare.text = progress
	for player in _client_labels:
		if not is_instance_valid(player):
			continue
		var label: Label = _client_labels[player]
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
		_client_labels[player] = label
		l.get_node("JumpTo").pressed.connect(func gg(): jumpto(player.get_name()))
		$GoodUI/Control/VBoxTop/VBoxClients.add_child(l)
