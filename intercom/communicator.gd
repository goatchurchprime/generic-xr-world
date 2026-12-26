extends "res://intercom/session.gd"

# The desktop shares the intercom camera receiver, never the drone pose.
@onready var _rig := $"../XRSystem"
@onready var _origin := _rig.get_node("XROrigin3D") as XROrigin3D
@onready var _sim := _origin.get_node("XRSimulator")
@onready var _shell := $"../Communicator"
@onready var _walk := $"../WalkCamera" as Camera3D
@onready var _listener := $"../Listener" as AudioListener3D
@onready var _panels := {
	&"Network": $"../XRMultiplayerSystem/Viewport",
	&"Profile": $"../XRMultiplayerSystem/GoodUI",
	&"World": $"../XRSystem/BaseXRPanel",
}
var _app := &"Plan"
var _panel: SubViewport
var _pitch := -0.18
var _body: Node3D
var _scroll_positions := {}

func _ready() -> void:
	process_priority = 80
	$"../XRMultiplayerSystem".set_process_input(false)
	_sim.set_process(false)
	_sim.set_process_input(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_walk.make_current()
	_listener.make_current()
	# Hide controller models and rays, keeping the tracked hand poses.
	_rig.left_controller.hide()
	_rig.right_controller.hide()
	_rig.camera.position = Vector3(0, 1.55, 0)
	for controller in [_rig.left_controller, _rig.right_controller]:
		controller.position = Vector3(signf(controller.position.x) * 0.31, 0.98, -0.24)
		var tracker := XRServer.get_tracker(controller.tracker) as XRControllerTracker
		if tracker:
			tracker.set_pose(controller.pose, controller.transform, Vector3.ZERO, Vector3.ZERO, XRPose.XR_TRACKING_CONFIDENCE_HIGH)
	multiplayer.peer_disconnected.connect(_remove_feed)
	%Feeds.item_selected.connect(func(i: int): _selected = %Feeds.get_item_id(i))
	%Picture.texture = %View.get_texture()
	%Minimize.pressed.connect(_toggle)
	%Restore.pressed.connect(_toggle)
	for button in %Apps.get_children():
		button.pressed.connect(_open.bind(button.name))
	%Plan.gui_input.connect(_zoom)
	%PanelSurface.gui_input.connect(_panel_input)
	%PanelSurface.mouse_entered.connect(func():
		if _panel:
			_panel.notify_mouse_entered())
	%PanelSurface.mouse_exited.connect(func():
		if _panel:
			_panel.notify_mouse_exited())
	get_window().focus_exited.connect(_release_mouse)
	_open(&"Plan")

func _toggle() -> void:
	_release_mouse()
	_shell.visible = not _shell.visible
	%Restore.visible = not _shell.visible
	$"../WalkHint".visible = %Restore.visible
	_open(_app)

func _open(app: StringName) -> void:
	if _panel:
		_scroll_positions[_app] = Vector2i(%Scroll.scroll_horizontal, %Scroll.scroll_vertical)
		_panel.gui_release_focus()
		_panel.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_app = app
	%Apps.get_node(NodePath(app)).button_pressed = true
	%Plan.visible = app == &"Plan"
	%CallPage.visible = app == &"Call"
	%View.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE if _shell.visible and %CallPage.visible else SubViewport.UPDATE_DISABLED
	_panel = _panels.get(app)
	%Scroll.visible = _panel != null
	%Hint.text = {
		&"Plan": "Centred on you   •   Wheel to zoom   •   Minimize to walk",
		&"Call": "Live view from the VR player's intercom",
		&"Network": "Connection, microphone and voice controls",
		&"Profile": "Change your name or avatar   •   Changes save to your local profile",
		&"World": "Locomotion, tracking and rendering   •   Scroll for more controls",
	}[app]
	if _panel and _shell.visible:
		_panel.gui_embed_subwindows = true
		if app == &"Profile":
			_panel.size = Vector2i(740, 520)
		%PanelSurface.texture = _panel.get_texture()
		_panel.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		var saved: Vector2i = _scroll_positions.get(app, Vector2i.ZERO)
		%Scroll.set_deferred("scroll_horizontal", saved.x)
		%Scroll.set_deferred("scroll_vertical", saved.y)

func _panel_input(event: InputEvent) -> void:
	if _panel and event is InputEventMouse:
		_panel.push_input(event, true)
		if not event is InputEventMouseButton or event.button_index < MOUSE_BUTTON_WHEEL_UP:
			%PanelSurface.accept_event()

func _zoom(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			%Overhead.size = clampf(%Overhead.size * (0.8 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.25), 2, 50)

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.keycode == KEY_TAB and event.pressed and not event.echo:
		_toggle()
		get_viewport().set_input_as_handled()
	elif not _shell.visible:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
			_looking = event.pressed
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if _looking else Input.MOUSE_MODE_VISIBLE
		if _looking and event is InputEventMouseMotion:
			_origin.rotate_y(-event.relative.x * 0.003)
			_pitch = clampf(_pitch - event.relative.y * 0.003, -1.0, 0.18)
	elif _panel and (event is InputEventKey or event is InputEventShortcut):
		_panel.push_input(event, true)
		get_viewport().set_input_as_handled()

func _physics_process(_delta: float) -> void:
	var move := Vector2.ZERO
	var rise := 0.0
	if not _shell.visible and get_window().has_focus():
		move = Vector2(_axis(KEY_D, KEY_A), _axis(KEY_W, KEY_S)).limit_length()
		rise = _axis(KEY_E, KEY_Q)
	if _sim.left_tracker and _sim.right_tracker:
		_sim.left_tracker.set_input("primary", move)
		_sim.right_tracker.set_input("primary", Vector2(0, rise))

func _process(_delta: float) -> void:
	if not is_instance_valid(_body) or _body != _pc.LocalPlayer:
		_body = _pc.LocalPlayer
		# Third-person cameras need the head normally hidden in first person.
		for part in ["HeadCam", "Model/Armature/GeneralSkeleton/Head", "Model/Armature/GeneralSkeleton/HeadMesh", "Model/Armature/GeneralSkeleton/HeadDetail"]:
			var mesh := _body.get_node_or_null(part) as Node3D
			if mesh:
				mesh.show()
	var focus := _origin.global_position + Vector3.UP * 1.0
	%Overhead.position = focus + Vector3.UP * 60.0
	_walk.global_basis = _origin.global_basis * Basis(Vector3.RIGHT, _pitch)
	_walk.global_position = focus + _walk.global_basis.z * 3.2
	_listener.global_transform = _rig.camera.global_transform
	var live := _feeds.has(_selected)
	%Picture.visible = live
	%Waiting.visible = not live
	%Feeds.visible = live
	if live:
		var feed: Dictionary = _feeds[_selected]
		if is_instance_valid(feed.player):
			_camera.global_transform = feed.player.global_transform * feed.pose
	%Status.text = "%s   •   %s" % [_body.playername(), "%d remote" % _pc.RemotePlayers.size() if _pc.RemotePlayers else "Solo"]
