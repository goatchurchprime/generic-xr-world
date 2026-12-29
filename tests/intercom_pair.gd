extends SceneTree

# Run with -- VR first, then -- Desktop in another process. Loopback only.
func _initialize() -> void:
	_run.call_deferred()

func _fail(message: String) -> void:
	push_error(message)
	quit(1)

func _run() -> void:
	var role := OS.get_cmdline_user_args()[0]
	if role not in ["VR", "Desktop"]:
		return _fail("Expected VR or Desktop")
	var main := (load("res://Intercom" + role + ".tscn") as PackedScene).instantiate()
	root.add_child(main)
	for i in 8:
		await process_frame
	var session := main.get_node("Intercom")
	var host := role == "VR"
	if host:
		var key := InputEventKey.new()
		key.keycode = KEY_H
		key.pressed = true
		root.push_input(key, true)
		if not main.multiplayer.multiplayer_peer is ENetMultiplayerPeer:
			return _fail("Could not start loopback host. Close any existing intercom host before running the desktop test.")
		print("HOSTING")
	else:
		main.get_node("%Connect").pressed.emit()
	var deadline := Time.get_ticks_msec() + 15000
	while session._pc.RemotePlayers.is_empty() and Time.get_ticks_msec() < deadline:
		await process_frame
	if session._pc.RemotePlayers.is_empty():
		return _fail("Missing remote player")
	var peer: Node3D = session._pc.RemotePlayers[0]
	if host:
		if peer.has_node("hand_l") or not peer.has_node("HeadCam"):
			return _fail("Expected the head-only player")
		var head := peer.get_node("HeadCam") as Node3D
		var voice := head.get_node("AudioStreamPlayer") as Node3D
		var label := head.get_node("NameplateLabel3D") as Label3D
		var camera := session._screen.get_node("Preview/Camera") as Camera3D
		while not peer.visible and Time.get_ticks_msec() < deadline:
			await process_frame
		if not peer.visible or head.is_visible_in_tree() or label.is_visible_in_tree():
			return _fail("Expected a docked invisible player")
		for offset in [0.17, -0.12, 0.0]:
			session._screen.position.x = offset
			await process_frame
			if not voice.global_transform.is_equal_approx(camera.global_transform) or not is_equal_approx(camera.position.x, offset):
				return _fail("Docked voice missed local camera motion")
		while not peer._flying and Time.get_ticks_msec() < deadline:
			await process_frame
		if not peer._flying or not peer.get_node("HeadCam/Lens").is_visible_in_tree():
			return _fail("Drone not visible in VR")
		while voice.global_position.distance_to(camera.global_position) < 0.9 and Time.get_ticks_msec() < deadline:
			await process_frame
		if not label.is_visible_in_tree() or not voice.global_position.is_equal_approx(peer.global_position) or voice.global_position.distance_to(camera.global_position) < 0.9:
			return _fail("Expected a visible drone carrying its voice away")
		session._screen.position.x += 0.4
		session._screen.rotation.y = -0.32
		while peer._flying and Time.get_ticks_msec() < deadline:
			await process_frame
		if peer._flying or peer.get_node("HeadCam/Lens").visible:
			return _fail("Drone did not return")
		if head.is_visible_in_tree() or label.is_visible_in_tree() or not voice.global_transform.is_equal_approx(camera.global_transform):
			return _fail("Head or voice failed to dock on Follow")
		session._screen.position.y += 0.23
		await process_frame
		if not voice.global_transform.is_equal_approx(camera.global_transform):
			return _fail("Voice lagged after redocking")
		await create_timer(0.65).timeout
	else:
		while session._feeds.is_empty() and Time.get_ticks_msec() < deadline:
			await process_frame
		if session._feeds.is_empty() or peer.scene_file_path != "res://addons/xr-system/players/three_point_player.tscn":
			return _fail("Missing TunnelVR camera")
		await create_timer(0.8).timeout
		var initial: Transform3D = session._camera.global_transform
		main.get_node("%Fork").pressed.emit()
		await process_frame
		if not initial.is_equal_approx(session._camera.global_transform):
			return _fail("Fork jumped")
		session._camera.position.x += 1.2
		var free: Transform3D = session._camera.global_transform
		while session._feeds[session._selected].pose.origin.x < 0.35 and Time.get_ticks_msec() < deadline:
			await process_frame
		if not free.is_equal_approx(session._camera.global_transform):
			return _fail("Drone was dragged by the screen")
		main.get_node("%Follow").pressed.emit()
		for i in 3:
			await process_frame
		var local: Transform3D = peer.global_transform.affine_inverse() * session._camera.global_transform
		if absf(local.origin.x - 0.4) > 0.01 or not local.basis.is_equal_approx(Basis(Vector3.UP, PI - 0.32)):
			return _fail("Did not reacquire the repositioned camera")
		await create_timer(0.45).timeout
	print("PASS intercom ", role)
	main.process_mode = Node.PROCESS_MODE_DISABLED
	main.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	quit()
