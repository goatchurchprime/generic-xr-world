extends SceneTree

# Run alone, or with -- VR and -- Desktop in separate processes.
func _initialize() -> void:
	_run.call_deferred()

func _point(device: Node3D, button: Control) -> void:
	var body := device.get_node("Pointer")
	var pixel := button.get_global_rect().get_center()
	var uv: Vector2 = pixel / body.viewport_size - Vector2(0.5, 0.5)
	var hit := device.to_global(Vector3(uv.x * body.screen_size.x, -uv.y * body.screen_size.y, 0))
	var laser := root.get_node("Main/XRSystem/XROrigin3D/XRController3D_right/FunctionPointer")
	XRToolsPointerEvent.entered(laser, body, hit)
	XRToolsPointerEvent.moved(laser, body, hit, hit)
	XRToolsPointerEvent.pressed(laser, body, hit)
	XRToolsPointerEvent.released(laser, body, hit)
	XRToolsPointerEvent.exited(laser, body, hit)
	await process_frame

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var role := args[0] if args else "Solo"
	var host := role == "VR"
	var main := (load("res://intercom/PairedDesktop.tscn") as PackedScene).instantiate()
	if host:
		main.add_to_group("communicator_host")
		# Use the pair host's startup scene choice without launching a third process.
		main.set_script(null)
		main.get_node("Intercom").desktop_mode = false
		main.get_node("PlayerAvatars")._startup_scene = "res://avatars/public/talivali/avatar.tscn"
	root.add_child(main)
	var session := main.get_node("Intercom")
	var pc: Node = session._pc
	var tablet := session.get_node("Tablet")
	var wrist := session.get_node("Wrist")
	var plan := session.get_node("%Plan").get_child(0).get_node("%Map")
	var share := session.get_node("%ShareCamera") as Button
	var avatar: Node3D = pc.LocalPlayer
	create_timer(20).timeout.connect(func(): push_error("Communicator timeout"); quit(1))
	for i in 6:
		await process_frame
	assert(session._maximized == (not host) and root.disable_3d == (not host))
	if role != "Solo":
		session._local_link()
		while pc.RemotePlayers.is_empty() or (not host and session._feeds.is_empty()):
			await process_frame
		await create_timer(1.0).timeout
	assert(share.button_pressed == host)
	if host:
		assert(avatar.scene_file_path.ends_with("talivali/avatar.tscn"))
		assert(session._tiles[avatar].get_node("Picture").visible)
		var peer: Node3D = pc.RemotePlayers[0]
		assert(peer.scene_file_path.ends_with("test_kun_avatar.tscn") and peer.visible)
		var tile: Button = session._tiles[peer]
		assert(not tile.get_node("Picture").visible)
		var start := peer.position
		while not tile.get_node("Picture").visible:
			await process_frame
		assert(tile.size == session._tiles[avatar].size)
		await _point(tablet, tile)
		assert(session._tiles[avatar].get_node("Picture").visible and tile.get_node("Jump").visible)
		assert(tile.get_node("View").render_target_update_mode == SubViewport.UPDATE_WHEN_VISIBLE)
		var before: Vector3 = session._origin.global_position
		await _point(tablet, session.get_node("%Apps/Plan"))
		for i in 3:
			await process_frame
		assert(tile.get_parent() == session.get_node("%FocusSlot") and tile.is_visible_in_tree())
		assert(session._tiles[avatar].get_node("View").render_target_update_mode == SubViewport.UPDATE_DISABLED)
		var handle := session.get_node("%Drag") as Label
		var corner := handle.global_position
		var pixel := handle.get_global_rect().get_center()
		var press := InputEventMouseButton.new()
		press.position = pixel
		press.button_index = MOUSE_BUTTON_LEFT
		press.pressed = true
		session._display.push_input(press, true)
		var motion := InputEventMouseMotion.new()
		motion.relative = Vector2(-135, 75)
		motion.position = pixel + motion.relative
		motion.button_mask = MOUSE_BUTTON_MASK_LEFT
		session._display.push_input(motion, true)
		press.pressed = false
		press.position = motion.position
		session._display.push_input(press, true)
		await process_frame
		assert(handle.global_position.distance_to(corner + motion.relative) < 2)
		print("PASS dragged camera inset")
		var overhead := plan.get_node("Overhead") as Camera3D
		assert(overhead.position.is_equal_approx(before + Vector3.UP * 60))
		await _point(tablet, session.get_node("%FollowPlan"))
		await process_frame
		assert(overhead.position.distance_to(peer.global_position + Vector3.UP * 60) < 0.05)
		assert(session._origin.global_position.distance_to(before) < 0.05)
		await _point(tablet, session.get_node("%FollowPlan"))
		await process_frame
		assert(session.follow_target == null and session.get_node("%Hint").text.begins_with("Free view"))
		assert(overhead.position.distance_to(peer.global_position + Vector3.UP * 60) < 0.05)
		await _point(tablet, tile.get_node("Jump"))
		await create_timer(0.7).timeout
		assert(session._origin.global_position.distance_to(before) > 0.5)
		print("PASS plan overlay, follow, return and physical jump")
		await _point(tablet, session.get_node("%CloseInset"))
		await process_frame
		assert(not session.get_node("%Inset").visible and session.follow_target == null)
		await _point(tablet, session.get_node("%Apps/Call"))
		await process_frame
		await _point(tablet, tile)
		await _point(tablet, tile)
		assert(session._tiles[avatar].get_node("Picture").visible)
		await _point(tablet, tile.get_node("Hide"))
		assert(not tile.get_node("Picture").visible and share.button_pressed)
		await _point(tablet, tile.get_node("Hide"))
		assert(tile.get_node("Picture").visible)
		await create_timer(1.0).timeout
		assert(tile.get_node("Picture").visible)
		while tile.get_node("Picture").visible:
			await process_frame
		assert(tile.get_node("View").render_target_update_mode == SubViewport.UPDATE_DISABLED)
		print("PASS remote heartbeat while hidden, promotion, camera expiry")
		while peer.position.distance_to(start) < 0.6:
			await process_frame
		print("PASS VR sees Test-Kun moving ", start, " to ", peer.position)
		await create_timer(1.5).timeout
	else:
		assert(avatar.scene_file_path.ends_with("test_kun_avatar.tscn"))
		assert(session.get_node("Maximized").texture == tablet.get_node("Display").material_override.albedo_texture)
		assert(plan.render_target_update_mode != SubViewport.UPDATE_DISABLED)
		assert(session._tiles.is_empty())
		session.get_node("%Minimize").pressed.emit()
		await process_frame
		assert(not root.disable_3d and tablet.visible and wrist.visible)
		assert(root.get_camera_3d() == session._rig.camera)
		var pose: Transform3D = tablet._pose
		tablet._pose.origin.x += 0.5
		await process_frame
		await _point(wrist, session.get_node("%ToggleTablet"))
		assert(not tablet.visible and wrist.visible and not share.button_pressed)
		await _point(wrist, session.get_node("%ToggleTablet"))
		assert(tablet._pose.is_equal_approx(pose))
		for app in ["Network", "Profile", "World", "Call"]:
			await _point(tablet, session.get_node("%Apps/" + app))
			assert(session._app == app)
			assert(plan.render_target_update_mode == SubViewport.UPDATE_DISABLED)
			for key in session._panels:
				assert((session._panels[key].render_target_update_mode != SubViewport.UPDATE_DISABLED) == (key == app))
		print("PASS wrist recall, tablet pointer and inactive panels")
		await process_frame
		var own: Button = session._tiles[avatar]
		assert(not own.get_node("Picture").visible)
		await _point(tablet, own)
		await process_frame
		assert(own.get_node("Follow").text == "Following ✓")
		await _point(tablet, own.get_node("Follow"))
		assert(session.follow_target == null)
		await _point(tablet, own.get_node("Follow"))
		assert(session.follow_target == avatar)
		await _point(tablet, own)
		assert(session.follow_target == avatar)
		if role == "Desktop":
			assert(session._tiles[pc.RemotePlayers[0]].get_node("Picture").visible)
			await create_timer(0.6).timeout
		await _point(tablet, share)
		await process_frame
		assert(own.get_node("Picture").visible)
		await _point(wrist, session.get_node("%ToggleTablet"))
		assert(not tablet.visible and share.button_pressed)
		assert(own.get_node("View").render_target_update_mode == SubViewport.UPDATE_DISABLED)
		if role == "Desktop":
			await create_timer(2.5).timeout
		await _point(wrist, session.get_node("%ToggleTablet"))
		await _point(tablet, share)
		await process_frame
		assert(not share.button_pressed and not own.get_node("Picture").visible)
		print("PASS self preview independent of tablet visibility")
		if role == "Desktop":
			await create_timer(2.0).timeout
		var start := avatar.position
		session._sim.set_process(false)
		session._sim.left_tracker.set_input("primary", Vector2(0, 1))
		for i in 45:
			await physics_frame
		session._sim.left_tracker.set_input("primary", Vector2.ZERO)
		await _point(tablet, session.get_node("%Minimize"))
		assert(root.disable_3d and not tablet.visible and session.get_node("%CallPage").visible)
		session.get_node("%Apps/Plan").pressed.emit()
		await create_timer(0.35).timeout
		var map := plan.get_node("Overhead") as Camera3D
		assert(pc.LocalPlayer == avatar and avatar.position.distance_to(start) > 0.6)
		assert(Vector2(map.position.x, map.position.z).distance_to(Vector2(avatar.position.x, avatar.position.z)) < 0.02)
		print("PASS ", role, " first person, walking and recentring ", avatar.position)
	quit()
