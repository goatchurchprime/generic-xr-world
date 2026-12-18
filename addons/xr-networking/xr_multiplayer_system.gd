extends Node3D

@onready var NetworkGateway = $Viewport/NetworkGateway 


const _Players = preload("res://addons/xr-system/players/xr_player_avatars.gd")
@onready var _pin: LineEdit = $GoodUI/Control/VBoxTop/AvatarPIN/Code
@onready var _status: Label = $GoodUI/Control/VBoxTop/AvatarStatus


func _append_digit(digit: String) -> void:
	_pin.text += digit
	_pin.caret_column = _pin.text.length()
	_on_pin_changed(_pin.text)


func _on_pin_changed(code: String) -> void:
	if code.length() == 4:
		_status.text = _Players._remember_pin(code)
		_pin.clear()


func _ready() -> void:
	_pin.text_changed.connect(_on_pin_changed)
	var row := _pin.get_parent()
	row.get_node("Clear").pressed.connect(_pin.clear)
	for digit in 10:
		var button := row.get_node("Digit" + str(digit)) as Button
		button.pressed.connect(_append_digit.bind(button.text))
	var players_node := NetworkGateway.get_node_or_null(NetworkGateway.playersnodepath)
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
	
func _on_player_avatars_child_order_changed():
	if not has_node("GoodUI/Control/VBoxTop/VBoxClients"):
		return
	for x in $GoodUI/Control/VBoxTop/VBoxClients.get_children():
		$GoodUI/Control/VBoxTop/VBoxClients.remove_child(x)
	$GoodUI/Control/VBoxTop/HBox/YourName.text = NetworkGateway.PlayerConnections.LocalPlayer.playername()
	var xclientstatuses = $Viewport/NetworkGateway/VBox/TabContainer/MQTTsignalling.xclientstatuses
	var xclienttreeitems = $Viewport/NetworkGateway/VBox/TabContainer/MQTTsignalling.xclienttreeitems
	for player in NetworkGateway.PlayerConnections.PlayersNode.get_children():
		var l = load("res://addons/xr-networking/clientinfoui.tscn").instantiate()
		l.get_node("ClientID").text = player.get_name()
		l.get_node("PlayerName").text = player.playername()
		l.get_node("JumpTo").pressed.connect(func gg(): jumpto(player.get_name()))
		$GoodUI/Control/VBoxTop/VBoxClients.add_child(l)
