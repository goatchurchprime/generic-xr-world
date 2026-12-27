extends "res://addons/xr-networking/communicator/camera_session.gd"

@export var plan_scene: PackedScene
@export var app_scene: PackedScene
@export var desktop_mode := false
var follow_target: Node3D:
	get:
		if _follow_self:
			return _pc.LocalPlayer
		if is_instance_valid(_peer_target) and _peer_target in _pc.RemotePlayers:
			return _peer_target
		return null

var _dragging := false
var _inset_fraction := Vector2(1, 0)

# Both players use the same live display. Only desktop can maximize it.
@onready var _rig := $"../XRSystem"
@onready var _origin := _rig.get_node("XROrigin3D") as XROrigin3D
@onready var _sim := _origin.get_node("XRSimulator")
@onready var _tablet := $"Tablet"
@onready var _display := $"Tablet/Viewport" as SubViewport
@onready var _full := $"Maximized" as TextureRect
@onready var _listener := $"Listener" as AudioListener3D
@onready var _panels := {
	&"Network": $"../XRMultiplayerSystem/Viewport",
	&"Profile": $"../XRMultiplayerSystem/GoodUI",
	&"World": $"../XRSystem/BaseXRPanel",
}
const _TILE := preload("res://addons/xr-networking/communicator/CallTile.tscn")
const _VOICE_MARGIN := 0.15
var _speaker_eq := AudioEffectEQ6.new()
var _overdrive := AudioEffectDistortion.new()
var _high_pass := AudioEffectHighPassFilter.new()
var _low_pass := AudioEffectLowPassFilter.new()
var _speaker_effects: Array[AudioEffect] = [_speaker_eq, _overdrive, _high_pass, _low_pass]
var _radio := false
var _mouth_transforms: Dictionary[Node3D, Transform3D] = {}
var _tiles := {}
var _promoted: Node3D
var _follow_self := true
var _peer_target: Node3D
var _next_thumb_us := 0
var _thumb_index := 0
var _app := &"Plan"
var _panel: SubViewport
var _maximized := false
var _body: Node3D
var _scroll_positions := {}

func _ready() -> void:
	_overdrive.mode = AudioEffectDistortion.MODE_OVERDRIVE
	_overdrive.keep_hf_hz = 20500.0
	_set_speaker_tone(%SpeakerTone.value)
	%SpeakerTone.value_changed.connect(_set_speaker_tone)
	process_priority = 80
	$"../XRMultiplayerSystem".set_process_input(false)
	# The original component viewports stay in their owners. Their wrist
	# presenter must not cycle them or change their update modes here.
	var presenter := _rig.get_node("ViewportUIPanels")
	presenter.toggle_button = &""
	presenter.alternate_toggle_button = &""
	presenter.show_panel(-1)
	presenter.set_physics_process(false)
	_rig.camera.make_current()
	_rig.camera.set_cull_mask_value(20, false)
	_listener.make_current()
	_pc.PlayersNode.child_entered_tree.connect(_set_voice_range)
	for player in _pc.RemotePlayers:
		_set_voice_range(player)
	for visual in _origin.find_children("*", "GeometryInstance3D", true, false):
		if visual.layers == 1:
			visual.layers = 2
	if _sim.enabled:
		# Raise the whole simulated rig together so the wrist stays in reach.
		var lift := 1.55 - float(_rig.camera.position.y)
		_rig.camera.position.y += lift
		for hand in [_rig.left_controller, _rig.right_controller]:
			hand.position.y += lift - 0.10
			var tracker := XRServer.get_tracker(hand.tracker) as XRControllerTracker
			if tracker:
				tracker.set_pose(hand.pose, hand.transform, Vector3.ZERO, Vector3.ZERO, XRPose.XR_TRACKING_CONFIDENCE_HIGH)
	_tablet._recall()
	var plan := plan_scene.instantiate() as Control
	%Plan.add_child(plan)
	%Plan.move_child(plan, 0)
	plan.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	%Drag.gui_input.connect(_drag_inset)
	%Plan.resized.connect(_place_inset)
	%Inset.resized.connect(_place_inset)
	_place_inset.call_deferred()
	_full.texture = _display.get_texture()
	_full.resized.connect(_resize)
	_full.gui_input.connect(_forward)
	_full.mouse_entered.connect(_display.notify_mouse_entered)
	_full.mouse_exited.connect(_display.notify_mouse_exited)
	multiplayer.peer_disconnected.connect(_remove_feed)
	%ShareCamera.button_pressed = not desktop_mode
	%ShareCamera.toggled.connect(_camera_changed)
	_camera_changed(not desktop_mode)
	_tablet.visibility_changed.connect(_update_rendering)
	%Minimize.pressed.connect(_toggle)
	%Minimize.visible = desktop_mode
	if app_scene:
		var app := app_scene.instantiate() as Control
		%Extra.add_child(app)
		app.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		%Apps.get_node("Extra").text = String(app.name).capitalize()
		%Apps.get_node("Extra").show()
	for button in %Apps.get_children():
		button.pressed.connect(_open.bind(button.name))
	%FollowPlan.pressed.connect(_toggle_follow)
	%CloseInset.pressed.connect(_clear_focus)
	var clients := $"../XRMultiplayerSystem/GoodUI/Control/VBoxTop/VBoxClients"
	clients.child_entered_tree.connect(_hide_profile_jump)
	for row in clients.get_children():
		_hide_profile_jump(row)
	%PanelSurface.gui_input.connect(_panel_input)
	%PanelSurface.mouse_entered.connect(func():
		if _panel:
			_panel.notify_mouse_entered())
	%PanelSurface.mouse_exited.connect(func():
		if _panel:
			_panel.notify_mouse_exited())
	get_window().focus_exited.connect(_release_mouse)
	_open(&"Call" if not desktop_mode else &"Plan")
	_set_maximized(desktop_mode)

func _hide_profile_jump(row: Node) -> void:
	if row.has_node("JumpTo"):
		row.get_node("JumpTo").hide()

func _place_inset() -> void:
	var room: Vector2 = (%Plan.size - %Inset.size).max(Vector2.ZERO)
	%Inset.position = room * _inset_fraction

func _drag_inset(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_dragging = event.pressed
	elif event is InputEventMouseMotion and _dragging:
		var room: Vector2 = (%Plan.size - %Inset.size).max(Vector2.ONE)
		_inset_fraction = ((%Inset.position + event.relative) / room).clamp(Vector2.ZERO, Vector2.ONE)
		_place_inset()
	%Drag.accept_event()

func _release_mouse() -> void:
	_dragging = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _resize() -> void:
	_display.size = Vector2i(_full.size).maxi(2) if _maximized else Vector2i(1152, 648)

func _forward(event: InputEvent) -> void:
	if event is InputEventMouse:
		_display.push_input(event, true)
		_full.accept_event()

func _toggle() -> void:
	if desktop_mode:
		_set_maximized(not _maximized)

func _set_maximized(enabled: bool) -> void:
	_maximized = enabled
	_full.visible = enabled
	# Suppress the covered camera pass, leaving the app cameras and network live.
	get_viewport().disable_3d = enabled
	for device in [_tablet, $"Wrist"]:
		device.visible = not enabled
		device.get_node("Pointer/CollisionShape3D").set_deferred("disabled", enabled)
	if not enabled:
		_tablet._set_visible_on_wrist(true)
	_update_rendering()
	%Minimize.text = "To tablet  ·  Tab" if enabled else "Maximize  ·  Tab"
	_resize()
	if _sim.enabled:
		_sim.set_process(not enabled)
		_sim.set_process_input(not enabled)
		if enabled:
			for tracker in [_sim.left_tracker, _sim.right_tracker]:
				tracker.set_input("primary", Vector2.ZERO)
				tracker.set_input("grip", 0.0)
				tracker.set_input("trigger", 0.0)
				tracker.set_input("grip_click", false)
				tracker.set_input("trigger_click", false)
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if enabled else Input.MOUSE_MODE_CAPTURED

func _open(app: StringName) -> void:
	if _panel:
		_scroll_positions[_app] = Vector2i(%Scroll.scroll_horizontal, %Scroll.scroll_vertical)
		_panel.gui_release_focus()
		_panel.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_app = app
	%Apps.get_node(NodePath(app)).button_pressed = true
	%Plan.visible = app == &"Plan"
	%Extra.visible = app == &"Extra"
	%CallPage.visible = app == &"Call"
	_panel = _panels.get(app)
	%Scroll.visible = _panel != null
	%Hint.text = {
		&"Plan": "",
		&"Extra": %Apps.get_node("Extra").text,
		&"Call": "Select a tile to enlarge or restore   •   Hide view affects only you",
		&"Network": "Connection, microphone and voice controls",
		&"Profile": "Change your name or avatar   •   Changes save to your local profile",
		&"World": "Locomotion, tracking and rendering   •   Scroll for more controls",
	}[app]
	if _panel:
		_panel.gui_embed_subwindows = true
		if app == &"Profile":
			_panel.size = Vector2i(740, 520)
		%PanelSurface.texture = _panel.get_texture()
		var saved: Vector2i = _scroll_positions.get(app, Vector2i.ZERO)
		%Scroll.set_deferred("scroll_horizontal", saved.x)
		%Scroll.set_deferred("scroll_vertical", saved.y)

	_update_rendering()

func _update_rendering() -> void:
	var active: bool = _maximized or _tablet.visible
	if not active:
		_restore_voices()
	var mode := SubViewport.UPDATE_WHEN_VISIBLE if active else SubViewport.UPDATE_DISABLED
	_display.render_target_update_mode = mode
	%Plan.visible = active and _app == &"Plan"
	if _panel:
		_panel.render_target_update_mode = mode
	if not active or _app != &"Call":
		for tile in _tiles.values():
			tile.get_node("View").render_target_update_mode = SubViewport.UPDATE_DISABLED

func _panel_input(event: InputEvent) -> void:
	if _panel and event is InputEventMouse:
		_panel.push_input(event, true)
		if not event is InputEventMouseButton or event.button_index < MOUSE_BUTTON_WHEEL_UP:
			%PanelSurface.accept_event()

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_TAB and desktop_mode:
			_toggle()
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_HOME and not _maximized:
			_tablet._recall()
			get_viewport().set_input_as_handled()
			return
	if _maximized and (event is InputEventKey or event is InputEventShortcut):
		if _panel:
			_panel.push_input(event, true)
		else:
			_display.push_input(event, true)
		get_viewport().set_input_as_handled()

func _process(_delta: float) -> void:
	if not is_instance_valid(_body) or _body != _pc.LocalPlayer:
		_body = _pc.LocalPlayer
		# The overhead and call views can see our head. First person cannot.
		for part in ["HeadCam", "Model/Armature/GeneralSkeleton/Head", "Model/Armature/GeneralSkeleton/HeadMesh", "Model/Armature/GeneralSkeleton/HeadDetail"]:
			var mesh := _body.get_node_or_null(part) as VisualInstance3D
			if mesh:
				mesh.layers = 1 << 19
				for child in mesh.find_children("*", "VisualInstance3D", true, false):
					child.layers = mesh.layers
				mesh.show()
	_listener.global_transform = _rig.camera.global_transform
	var pose: Transform3D = _tablet._pose.rotated_local(Vector3.UP, PI)
	if %ShareCamera.button_pressed and _pc.LocalPlayerFrame.networkID > 0 and _pc.RemotePlayers:
		_broadcast_camera(pose)
	if not _maximized and not _tablet.visible:
		return
	if not is_instance_valid(_promoted) or (_promoted != _body and _promoted not in _pc.RemotePlayers):
		_clear_focus()
	if _app == &"Plan":
		%Inset.visible = _promoted != null
		%FollowPlan.text = _follow_text(_promoted)
		var target := follow_target
		var status := "Free view"
		if target:
			status = "Following you" if target == _body else "Following %s" % target.playername()
		%Hint.text = status + "   •   Home to recall tablet"
	if _app == &"Call" or (_app == &"Plan" and _promoted):
		_update_call(pose)
	_update_voices()
	%Status.text = "%s   •   %s" % [_body.playername(), "%d remote" % _pc.RemotePlayers.size() if _pc.RemotePlayers else "Solo"]

func _set_voice_range(player: Node) -> void:
	# Set this once per avatar, even if the tablet is stowed when they join.
	var frame := player.get_node_or_null("PlayerFrame")
	if frame and frame.has_method("findaudioplayer"):
		var source := frame.findaudioplayer() as AudioStreamQPlayer3D
		if source:
			source.unit_size = 20.0

func _voice_tile_visible(player: Node3D) -> bool:
	if _app != &"Call" and not (_app == &"Plan" and player == _promoted):
		return false
	# A camera-off participant still has a name and a voice on the call.
	var tile: Button = _tiles.get(player)
	return tile != null and tile.is_visible_in_tree() and tile.get_global_rect().intersects(
			Rect2(Vector2.ZERO, Vector2(_display.size)))

func _voice_position() -> Vector3:
	if _maximized:
		return _listener.to_global(Vector3(0, 0, -0.76))
	# Centre of the bottom bezel, between the 450 mm screen and 475 mm case.
	return _tablet.to_global(Vector3(0, -0.231, 0))

func _set_speaker_tone(percent: float) -> void:
	# Keep the original 25% sound and narrow the passband towards 100%.
	# EQ6 bands are 32, 100, 320, 1000, 3200 and 10000 Hz.
	const NORMAL := [-9.0, -7.0, -2.0, 0.0, 1.0, -3.5]
	const STRONG := [-36.0, -30.0, -17.0, 0.0, 3.0, -24.0]
	var strength := maxf(0.0, (percent - 25.0) / 75.0)
	var gains := PackedFloat32Array()
	for i in NORMAL.size():
		gains.append(NORMAL[i] * (percent / 25.0) if percent <= 25.0 else
				lerpf(NORMAL[i], STRONG[i], strength))
	# Drive the speaker harder, then filter its harmonics and DC offset.
	var pre_gain := 24.0 * strength
	var post_gain := -18.0 * strength
	var low_cut := lerpf(160.0, 500.0, strength)
	var high_cut := 10000.0 * pow(0.25, strength)
	# All routed speakers share the settings. Publish them between mixes.
	AudioServer.lock()
	for i in gains.size():
		_speaker_eq.set_band_gain_db(i, gains[i])
	_overdrive.pre_gain = pre_gain
	_overdrive.post_gain = post_gain
	_high_pass.cutoff_hz = low_cut
	_low_pass.cutoff_hz = high_cut
	if _radio != (strength > 0.0):
		_radio = strength > 0.0
		for source in _mouth_transforms:
			_set_speaker_effects(source, true)
	AudioServer.unlock()
	%ToneValue.text = "%d%%" % int(percent)

# Called under the audio lock. Always leave Steam Audio last so the speaker
# colours the signal before the direct path and binaural processing.
func _set_speaker_effects(source: Node3D, enabled: bool) -> void:
	var player := source as AudioStreamQPlayer3D
	if not player or not player.owns_effect_bus:
		return
	var bus := AudioServer.get_bus_index(player.effect_bus_name)
	if bus <= 0:
		return
	# Install once per dedicated bus. Bypass the chain on return to the mouth.
	if AudioServer.get_bus_effect_count(bus) == 0 or AudioServer.get_bus_effect(bus, 0) != _speaker_eq:
		if not enabled:
			return
		for i in _speaker_effects.size():
			AudioServer.add_bus_effect(bus, _speaker_effects[i], i)
	for i in _speaker_effects.size():
		AudioServer.set_bus_effect_enabled(bus, i, enabled and (i == 0 or _radio))

func _update_voices() -> void:
	for player in _pc.RemotePlayers:
		var speaker: Node = player.get_node("PlayerFrame/TwoVoipSpeaker")
		var source := speaker.audioplayeropus as Node3D
		if not source:
			continue
		var on_screen := _voice_tile_visible(player)
		_route_voice(source, on_screen)
		if _tiles.has(player):
			_speech(_tiles[player], speaker, on_screen and _mouth_transforms.has(source))

func _route_voice(source: Node3D, on_screen: bool) -> void:
	var routed := _mouth_transforms.has(source)
	# Only a maximized desktop plan substitutes for the whole 3D view.
	if not on_screen and not (_maximized and _app == &"Plan"):
		if routed:
			_restore_voice(source)
		return
	var mouth: Transform3D = _mouth_transforms.get(source, source.transform)
	var head := source.get_parent() as Node3D
	var target := _voice_position()
	var ear := _listener.global_position
	var advantage := ear.distance_to(head.to_global(mouth.origin)) - ear.distance_to(target)
	if routed and advantage < -_VOICE_MARGIN:
		_restore_voice(source)
	elif routed or advantage > _VOICE_MARGIN:
		if not routed:
			# Follow the tablet independently of the moving head bone.
			_mouth_transforms[source] = mouth
			source.tree_exiting.connect(_restore_voice.bind(source))
			source.top_level = true
			AudioServer.lock()
			_set_speaker_effects(source, true)
			AudioServer.unlock()
		source.global_position = target

func _restore_voice(source: Node3D) -> void:
	source.tree_exiting.disconnect(_restore_voice.bind(source))
	AudioServer.lock()
	_set_speaker_effects(source, false)
	AudioServer.unlock()
	source.top_level = false
	source.transform = _mouth_transforms[source]
	_mouth_transforms.erase(source)

func _restore_voices() -> void:
	for source in _mouth_transforms.keys():
		_restore_voice(source)

func _exit_tree() -> void:
	_restore_voices()

func _camera_changed(enabled: bool) -> void:
	%ShareCamera.text = "Camera on  ·  Turn off" if enabled else "Camera off  ·  Turn on"
	_last_sent = -1000

func _promote(player: Node3D) -> void:
	if _promoted == player:
		_clear_focus()
	else:
		_promoted = player

func stop_following() -> void:
	_follow_self = false
	_peer_target = null

func _toggle_follow() -> void:
	if not is_instance_valid(_promoted):
		return
	if follow_target == _promoted:
		stop_following()
	else:
		_follow_self = _promoted == _body
		_peer_target = null if _follow_self else _promoted

func _follow_text(player: Node3D) -> String:
	return "Following ✓" if player and player == follow_target else "Follow"

func _clear_focus() -> void:
	if is_instance_valid(_promoted) and _tiles.has(_promoted):
		_tiles[_promoted].get_node("View").render_target_update_mode = SubViewport.UPDATE_DISABLED
	_promoted = null

func _jump(player: Node3D) -> void:
	if is_instance_valid(player) and player == _promoted and player in _pc.RemotePlayers:
		$"../XRMultiplayerSystem".jumpto(player.name)

func _schedule_thumbnails(views: Array[SubViewport]) -> void:
	if views.is_empty():
		_next_thumb_us = 0
		return
	var now := Time.get_ticks_usec()
	if now < _next_thumb_us:
		return
	# Spread one round over 100 ms. Never catch up with multiple draws in one frame.
	_thumb_index %= views.size()
	views[_thumb_index].render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	_thumb_index += 1
	var interval := roundi(100000.0 / views.size())
	_next_thumb_us = maxi(_next_thumb_us + interval, now + 1) if _next_thumb_us else now + interval

func _update_call(pose: Transform3D) -> void:
	# The roster includes peers who have never sent a camera.
	var players := [_body]
	players.append_array(_pc.RemotePlayers)
	for player in _tiles.keys():
		if not is_instance_valid(player) or player not in players:
			_tiles[player].queue_free()
			_tiles.erase(player)
	var thumbnails: Array[SubViewport] = []
	var inset := _app == &"Plan"
	var count := players.size()
	var thumb := 0
	var columns := ceili(sqrt(count))
	var rows := ceili(float(count) / columns)
	var cell: Vector2 = (%Tiles.size + Vector2(8, 8)) / Vector2(columns, rows)
	var now := Time.get_ticks_msec()
	for i in players.size():
		var player: Node3D = players[i]
		if not _tiles.has(player):
			var new_tile := _TILE.instantiate()
			%Tiles.add_child(new_tile)
			new_tile.get_node("Picture").texture = new_tile.get_node("View").get_texture()
			new_tile.pressed.connect(_promote.bind(player))
			new_tile.get_node("Follow").pressed.connect(_toggle_follow)
			new_tile.get_node("Jump").pressed.connect(_jump.bind(player))
			_tiles[player] = new_tile
		var tile: Button = _tiles[player]
		var view := tile.get_node("View") as SubViewport
		if inset and player != _promoted:
			view.render_target_update_mode = SubViewport.UPDATE_DISABLED
			continue
		var parent: Control = %FocusSlot if inset else %Tiles
		if tile.get_parent() != parent:
			tile.reparent(parent, false)
		var thumbnail := _promoted != null and player != _promoted
		var space: Vector2 = %Tiles.size
		if inset:
			tile.position = Vector2.ZERO
			tile.size = %FocusSlot.size
		elif _promoted and count > 1:
			var strip := floorf(space.x * 0.25)
			var height := (space.y + 8) / (count - 1)
			if thumbnail:
				tile.position = Vector2(space.x - strip, height * thumb)
				tile.size = Vector2(strip, height - 8)
				thumb += 1
			else:
				tile.position = Vector2.ZERO
				tile.size = Vector2(space.x - strip - 8, space.y)
		else:
			tile.position = Vector2(i % columns, floori(float(i) / columns)) * cell
			tile.size = (cell - Vector2(8, 8)).max(Vector2.ONE)
		var local := player == _body
		var live: bool = %ShareCamera.button_pressed
		var camera_pose := _origin.global_transform * pose
		if not local:
			var feed: Dictionary = _feeds.get(player.get_node("PlayerFrame").networkID, {})
			live = not feed.is_empty() and feed.player == player and now - feed.received < 1500
			if live:
				camera_pose = player.global_transform * feed.pose
		var hide := tile.get_node("Hide") as Button
		tile.get_node("Jump").visible = player == _promoted and not local
		var follow := tile.get_node("Follow") as Button
		follow.visible = not inset and player == _promoted
		follow.text = _follow_text(player)
		hide.visible = live
		hide.text = "Show view" if hide.button_pressed else "Hide view"
		live = live and not hide.button_pressed
		tile.get_node("Picture").visible = live
		view.render_target_update_mode = SubViewport.UPDATE_DISABLED
		if live and player == _promoted:
			view.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
		elif live:
			thumbnails.append(view)
		if live:
			var width := clampi(ceili(minf(tile.size.x, tile.size.y * 16.0 / 9.0) / 16), 10, 60)
			view.size = Vector2i(16, 9) * width
			view.get_node("Camera").global_transform = camera_pose
		var caption := tile.get_node("Caption") as Label
		var font_size := 16 if thumbnail or inset else 22
		if caption.get_theme_font_size("font_size") != font_size:
			caption.add_theme_font_size_override("font_size", font_size)
		caption.text = player.playername() + ("  (you)" if local else "")
		caption.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM if live else VERTICAL_ALIGNMENT_CENTER
	_schedule_thumbnails(thumbnails)

func _speech(tile: Button, speaker: Node, routed_tile: bool) -> void:
	# The border identifies the speaking participant. Silence never changes routing.
	var rim := tile.get_node("Speaking") as Panel
	var now := Time.get_ticks_msec()
	# TwoVoIP finalises outputrms only at the end of a talk burst.
	var energy: float = speaker.outputsumsquares
	var frames: int = speaker.tailframenumber
	var samples := frames - int(tile.get_meta("frames", 0))
	var audible := energy - float(tile.get_meta("energy", 0.0)) > samples * 0.0001
	tile.set_meta("frames", frames)
	tile.set_meta("energy", energy)
	if not routed_tile:
		tile.set_meta("until", 0)
	elif speaker.inopusstream and samples > 0 and audible:
		tile.set_meta("until", now + 240)
	rim.visible = now < int(tile.get_meta("until", 0))
	if rim.visible:
		rim.modulate.a = 0.75 + 0.25 * sin(now * 0.014)
