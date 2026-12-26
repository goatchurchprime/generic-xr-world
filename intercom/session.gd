extends Node

const _PORT := 35493
const _AVATAR := "res://avatars/public/talivali/avatar.tscn"
@onready var _screen := get_node_or_null("../XRSystem/XROrigin3D/Screen") as MeshInstance3D
@onready var _gateway := $"../XRMultiplayerSystem/Viewport/NetworkGateway"
@onready var _pc: Node = _gateway.PlayerConnections
@onready var _camera := get_node_or_null("%Camera") as Camera3D
var _sequence := 0
var _last_pose := Transform3D.IDENTITY
var _last_sent := -1000
var _feeds := {}
var _selected := 0
var _looking := false
var _small_view := Rect2i()
var _status := "Start IntercomVR and press H"

func _ready() -> void:
	process_priority = 80
	$"../XRMultiplayerSystem".set_process_input(false)
	multiplayer.peer_disconnected.connect(_remove_feed)
	if _screen:
		# Controller rays, tracking diagnostics and hand panels are local UI.
		for visual in $"../XRSystem/XROrigin3D".find_children("*", "GeometryInstance3D", true, false):
			if not _screen.is_ancestor_of(visual) and visual != _screen and visual.layers == 1:
				visual.layers = 2
		# Only the screen camera sees the local head. The headset excludes layer 20.
		var skeleton: Node = _pc.LocalPlayer.get_node("Model/Armature/GeneralSkeleton")
		for part in ["HeadMesh", "HeadDetail", "BoneAttachment3D/NameplateLabel3D"]:
			var visual := skeleton.get_node_or_null(part) as VisualInstance3D
			if visual:
				visual.layers = 1 << 19
	else:
		_setup_windows()
		%Connect.pressed.connect(_local_link)
		%Fork.pressed.connect(_fly.bind(true))
		%Follow.pressed.connect(_fly.bind(false))
		%Feeds.item_selected.connect(func(index: int):
			_selected = %Feeds.get_item_id(index)
			_fly(false))
		multiplayer.connection_failed.connect(_lost, CONNECT_DEFERRED)
		multiplayer.server_disconnected.connect(_lost, CONNECT_DEFERRED)

func _setup_windows() -> void:
	var view: Window = %IntercomWindow
	var network: Window = %NetworkWindow
	var panel := _gateway.get_parent() as SubViewport
	%Surface.texture = %View.get_texture()
	%Surface.resized.connect(func():
		%View.size = Vector2i(%Surface.size).maxi(2))
	view.close_requested.connect(view.hide)
	view.focus_exited.connect(_release_mouse)
	view.window_input.connect(_view_input)
	%ShowView.pressed.connect(_show_view)
	%NetworkSurface.texture = panel.get_texture()
	panel.gui_embed_subwindows = true
	network.close_requested.connect(network.hide)
	network.mouse_entered.connect(panel.notify_mouse_entered)
	network.mouse_exited.connect(panel.notify_mouse_exited)
	network.window_input.connect(func(event: InputEvent): panel.push_input(event, true))
	network.size_changed.connect(func():
		panel.size = network.size
		_gateway.size = Vector2(network.size))
	_gateway.size = Vector2(network.size)
	%Network.pressed.connect(func():
		network.show()
		network.grab_focus())
	_show_view.call_deferred()

func _show_view() -> void:
	var view: Window = %IntercomWindow
	if not view.visible:
		var bounds := get_window().size
		view.position = Vector2i(maxi(0, bounds.x - view.size.x - 14), 88)
		view.show()
	view.grab_focus()

func _release_mouse() -> void:
	_looking = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _local_link() -> void:
	if not multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		return
	_gateway.initialstatenormal(_gateway.NETWORK_PROTOCOL.ENET, _gateway.NETWORK_OPTIONS.NETWORK_OFF)
	_pc.ensure_multiplayersignals_connected()
	var host := _screen != null or get_parent().is_in_group("communicator_host")
	var link := ENetMultiplayerPeer.new()
	var error: Error
	if host:
		link.set_bind_ip("127.0.0.1")
		error = link.create_server(_PORT)
	else:
		error = link.create_client("127.0.0.1", _PORT)
	if error != OK:
		_status = error_string(error)
		if _screen:
			_screen.get_node("Status").text = _status
		return
	if not host:
		_pc.premature_peerconnections = []
		if has_node("%Connect"):
			%Connect.disabled = true
		# This loopback link bypasses the gateway's own connection controls.
		_gateway.ProtocolOptions.disabled = true
		_gateway.NetworkOptions.visible = false
		_gateway.NetworkOptions_portnumber.visible = false
		if has_node("%NetworkWindow"):
			%NetworkWindow.title = "Network and voice  •  Local ENet 127.0.0.1:%d" % _PORT
		_status = "Joining local XR…"
	multiplayer.multiplayer_peer = link
	if host:
		_pc._connected_to_server()

func _lost() -> void:
	_feeds.clear()
	_rebuild_picker()
	_fly(false)
	%Connect.disabled = false
	_gateway.ProtocolOptions.disabled = false
	_gateway.NetworkOptions.visible = true
	_gateway.NetworkOptions_portnumber.visible = true
	%NetworkWindow.title = "Network and voice"
	_status = "No local host • Press H in VR, then join again"
	if multiplayer.multiplayer_peer is ENetMultiplayerPeer and _pc.LocalPlayerFrame.networkID == 0:
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()

func _remove_feed(id: int) -> void:
	if _feeds.erase(id):
		_rebuild_picker()

func _rebuild_picker() -> void:
	if not has_node("%Feeds"):
		return
	%Feeds.clear()
	if not _feeds.has(_selected):
		_selected = 0
	for id in _feeds:
		if _selected == 0:
			_selected = id
		%Feeds.add_item(_feeds[id].player.playername() + " · " + str(id), id)
		if id == _selected:
			%Feeds.select(%Feeds.item_count - 1)

func _accept_camera(player: Node3D) -> bool:
	return player.scene_file_path == _AVATAR

@rpc("any_peer", "call_remote", "unreliable")
func rpc_camera(sequence: int, local_pose: Transform3D) -> void:
	if _screen or sequence <= 0 or not local_pose.is_finite() or local_pose.origin.length() > 100.0 \
			or not is_equal_approx(local_pose.basis.determinant(), 1.0) \
			or not local_pose.basis.orthonormalized().is_equal_approx(local_pose.basis):
		return
	var id := multiplayer.get_remote_sender_id()
	var player: Node3D = _pc.PlayersNode.get_node_or_null(_pc.playernamefromnetworkid(id))
	if not player or not _accept_camera(player):
		return
	var fresh := not _feeds.has(id)
	if not fresh and sequence <= _feeds[id].sequence:
		return
	_feeds[id] = {"player": player, "sequence": sequence, "pose": local_pose, "received": Time.get_ticks_msec()}
	if fresh:
		_rebuild_picker()

func _process(delta: float) -> void:
	if _screen:
		# This experiment has one VR intercom. Follow its current local pose
		# after screen movement and remote playback, even between camera sends.
		for peer in _pc.RemotePlayers:
			if peer.scene_file_path == "res://addons/xr-networking/intercom/DesktopPlayer.tscn" and not peer._flying:
				peer.global_transform = _screen.get_node("Preview/Camera").global_transform
		_send_camera()
		return
	var player: Node3D = _pc.LocalPlayer
	var following := _feeds.has(_selected)
	%Fork.disabled = not following or player._flying
	%Follow.disabled = not following or not player._flying
	if player._flying:
		var motion := Vector3(_axis(KEY_D, KEY_A), _axis(KEY_E, KEY_Q), _axis(KEY_S, KEY_W))
		if not %NetworkWindow.has_focus() and (get_window().has_focus() or %IntercomWindow.has_focus()):
			_camera.position += _camera.basis * motion.limit_length() * delta * (6.0 if Input.is_key_pressed(KEY_SHIFT) else 2.0)
		%Status.text = "Flying independently"
	elif following:
		var feed: Dictionary = _feeds[_selected]
		_camera.global_transform = feed.player.global_transform * feed.pose
		%Status.text = "Following " + feed.player.playername()
	else:
		%Status.text = _status
	player.global_transform = _camera.global_transform

func _send_camera() -> void:
	if _pc.LocalPlayerFrame.networkID < 1:
		return
	var count: int = _pc.RemotePlayers.size()
	_screen.get_node("Status").text = "LOCAL   /   %d connected   •   Grip to move" % count
	if not count:
		return
	_broadcast_camera(_screen.get_parent().global_transform.affine_inverse() * _screen.get_node("Preview/Camera").global_transform)

func _broadcast_camera(pose: Transform3D) -> void:
	var now := Time.get_ticks_msec()
	if now - _last_sent < (500 if pose.is_equal_approx(_last_pose) else 34):
		return
	_sequence += 1
	_last_sent = now
	_last_pose = pose
	rpc_camera.rpc(_sequence, pose)

func _fly(enabled: bool) -> void:
	_pc.LocalPlayer._flying = enabled
	_release_mouse()
	%IntercomWindow.title = "Drone" if enabled else "Intercom"
	if enabled:
		_show_view()
	%Hint.text = "Hold right mouse to look   •   WASD move   •   Q / E descend / rise   •   Shift fast" if enabled else "Drag plan to pan   •   Wheel to zoom   •   Fork drone to explore"

static func _axis(positive: Key, negative: Key) -> float:
	return float(Input.is_physical_key_pressed(positive)) - float(Input.is_physical_key_pressed(negative))

func _input(event: InputEvent) -> void:
	if _screen:
		if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_H:
			_local_link()
		return

func _view_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed and event.double_click:
		var view: Window = %IntercomWindow
		if _small_view.has_area():
			view.size = _small_view.size
			view.position = _small_view.position
			_small_view = Rect2i()
		else:
			_small_view = Rect2i(view.position, view.size)
			view.position = Vector2i(10, 78)
			view.size = get_window().size - Vector2i(20, 110)
		return
	if not _pc.LocalPlayer._flying:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		_looking = event.pressed
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if _looking else Input.MOUSE_MODE_VISIBLE
	if event is InputEventMouseMotion and _looking:
		_camera.rotate_y(-event.relative.x * 0.003)
		_camera.rotate_object_local(Vector3.RIGHT, -event.relative.y * 0.003)
