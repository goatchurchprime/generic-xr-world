extends SceneTree


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var main := (load("res://MainNetworking.tscn") as PackedScene).instantiate()
	var players := main.get_node("PlayerAvatars")
	players._startup_scene = ""
	root.add_child(main)
	for frame in 12:
		await process_frame

	var origin := main.get_node("XRSystem/XROrigin3D")
	var local: Node = players.local_player
	assert(players._downloads._requests.is_empty())
	var first: Transform3D = local.PF_spawninfo_fornewplayer().spawnpointtransform
	assert(first == local.PF_spawninfo_fornewplayer().spawnpointtransform)
	local.add_to_group(&"three_spawn_spots")
	for offset in [0.0, -2.0, 2.0, 0.0]:
		var spawn: Transform3D = local.PF_spawninfo_fornewplayer().spawnpointtransform
		assert(spawn.is_equal_approx(first.translated(Vector3.RIGHT * offset)))
	local.remove_from_group(&"three_spawn_spots")
	for side in ["Left", "Right"]:
		var hand := origin.get_node("XRController3D_" + side.to_lower() + "/" + side + "Hand")
		var skin: Skeleton3D = local.handlskel if side == "Left" else local.handrskel
		var mesh: Node3D = skin.get_parent().get_parent()
		var controller: Node3D = hand.get_parent()
		var offset := Vector3(-0.01 if side == "Left" else 0.01, 0, 0.05)
		var index := 0 if side == "Left" else 1
		var sample_hand: XRHandTracker = players.body_pipeline._tracking._hands[index]
		var tip := skin.find_bone("Index_Tip_" + side.left(1))
		var open_tip := Vector3.ZERO
		for amount in [0.0, 1.0]:
			hand.force_grip_trigger(amount, amount)
			controller.position.x += 0.03
			for frame in 12:
				await process_frame
			assert(mesh.global_transform.is_equal_approx(controller.global_transform.translated_local(offset)))
			assert(local.PF_capturepose()[side.to_lower()].is_equal_approx(controller.transform))
			for joint in range(XRHandTracker.HAND_JOINT_WRIST, XRHandTracker.HAND_JOINT_MAX):
				var bone: int = local._hand_bones[index][joint]
				var shown := skin.global_transform * skin.get_bone_global_pose(bone)
				var expected: Transform3D = origin.global_transform * sample_hand.get_hand_joint_transform(joint)
				assert(shown.origin.distance_to(expected.origin) < 0.001)
			if amount == 0.0:
				open_tip = skin.get_bone_global_pose(tip).origin
		var closed_tip := skin.get_bone_global_pose(tip)
		assert(closed_tip.origin.distance_to(open_tip) > 0.02)
		var packet: PackedByteArray = local.PF_encodepose(local.PF_capturepose(), false)
		sample_hand.set_has_tracking_data(false)
		local.PF_processlocalavatarposition(0.0)
		assert(skin.get_bone_global_pose(tip).is_equal_approx(skin.get_bone_global_rest(tip)))
		sample_hand.set_has_tracking_data(true)
		local.PF_processlocalavatarposition(0.0)
		assert(skin.get_bone_global_pose(tip).is_equal_approx(closed_tip))
		assert(packet.size() == 74 and packet == local.PF_encodepose(local.PF_capturepose(), false))

	# Each speaker owns its indicator. A missing visual must still relay audio amplitude.
	var sample: Dictionary = local.PF_capturepose()
	var peers: Array[Node] = []
	for level in [0.4, 0.8, 0.6]:
		var peer := (load(players._TUNNEL) as PackedScene).instantiate()
		if level == 0.6:
			peer.get_node("HeadCam/MouthSign").name = "Unused"
		players.add_child(peer)
		sample.mouth = level
		var packet: PackedByteArray = local.PF_encodepose(sample, false)
		assert(packet.size() == 74)
		peer.PF_applypose(peer.PF_decodepose(packet))
		for skin: Skeleton3D in [peer.handlskel, peer.handrskel]:
			for bone in skin.get_bone_count():
				assert(skin.get_bone_pose(bone).is_equal_approx(skin.get_bone_rest(bone)))
		assert(is_equal_approx(peer.PF_capturepose().mouth, level))
		peers.append(peer)
	for i in 2:
		var sign := peers[i].get_node("HeadCam/MouthSign") as MeshInstance3D
		assert(sign.visible and is_equal_approx(sign.get_surface_override_material(0).albedo_color.a, [0.4, 0.8][i]))
		sample.mouth = 0.0
		peers[i].PF_applypose(sample)
		assert(not sign.visible)
	for peer in peers:
		peer.free()

	var xr := main.get_node("XRMultiplayerSystem")
	var panel := main.get_node("XRSystem/ViewportUIPanels")
	var viewport := xr.get_node("GoodUI") as SubViewport
	var surface := panel.get_node("StaticBody3D") as StaticBody3D
	var visuals := main.get_node("XRSystem/BaseXRPanel/Background/Margin/Rows/Visuals")
	var debug := origin.get_node("BodyDebugViews") as Node3D
	var right := origin.get_node("XRController3D_right/RightHand") as Node3D
	# The controller and diagnostic joints remain active with the skin hidden.
	assert(not right.visible and not right.is_visible_in_tree())
	assert(not visuals.get_node("Hands").button_pressed)
	assert(origin.get_node("XRController3D_right").visible and debug.visible)
	visuals.get_node("Hands").button_pressed = true
	assert(right.is_visible_in_tree())
	visuals.get_node("Hands").button_pressed = false
	assert(not right.visible and debug.visible)
	visuals.get_node("Skeleton").button_pressed = false
	assert(not debug.visible and not right.visible)
	visuals.get_node("Hands").button_pressed = true
	assert(right.visible and not debug.visible)
	visuals.get_node("Hands").button_pressed = false
	visuals.get_node("Skeleton").button_pressed = true
	panel.show_panel(-1)
	for item in panel._panels:
		assert(item.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	for index in panel._panels.size():
		panel.show_next_panel()
		await physics_frame
		for item in panel._panels:
			var active: bool = item == panel._viewport
			assert(item.render_target_update_mode == (SubViewport.UPDATE_ALWAYS if active else SubViewport.UPDATE_DISABLED))
		if panel._viewport == viewport:
			break
	var controller := origin.get_node("XRController3D_right")
	var laser := controller.get_node("FunctionPointer") as Node3D
	laser.top_level = true
	laser.set("hand_offset_mode", 4)
	var ui := viewport.get_node("Control/VBoxTop")
	var connect_button := ui.get_node("HBox/WebRTCConnect") as Button
	# Verify the real trigger event without opening a connection or saving a PIN.
	connect_button.toggled.disconnect(xr._on_web_rtc_connect_toggled)
	for path in ["AvatarPIN/Digit2", "AvatarPIN/Digit6", "HBox/WebRTCConnect"]:
		var button := ui.get_node(path) as Button
		var uv := button.get_global_rect().get_center() / Vector2(viewport.size)
		var offset := Vector3((uv.x - 0.5) * panel.screen_size.x, (0.5 - uv.y) * panel.screen_size.y, 0.12)
		laser.global_transform = surface.global_transform * Transform3D(Basis.IDENTITY,
				offset - laser.get_node("RayCast").position)
		for frame in 5:
			await process_frame
			await physics_frame
		if laser.get("last_target") != surface or viewport.gui_get_hovered_control() != button:
			push_error("Pointer missed " + path)
			quit(1)
			return
		controller.button_pressed.emit(&"trigger_click")
		await physics_frame
		controller.button_released.emit(&"trigger_click")
		await process_frame

	var code := ui.get_node("AvatarPIN/Code") as LineEdit
	if code.secret or code.text != "26" or not connect_button.button_pressed:
		push_error("Network panel did not receive the clicks")
		quit(1)
		return
	if DisplayServer.get_name() != "headless":
		# Compare the field pixels, since the LineEdit can accept input even
		# when its texture has stopped updating.
		var region := Rect2i(code.get_global_rect())
		await RenderingServer.frame_post_draw
		var digits := viewport.get_texture().get_image().get_region(region).get_data()
		panel.show_panel(-1)
		code.clear()
		for i in 3:
			await RenderingServer.frame_post_draw
		assert(digits == viewport.get_texture().get_image().get_region(region).get_data())
		panel.show_panel(panel._panels.find(viewport))
		for i in 3:
			await RenderingServer.frame_post_draw
		assert(digits != viewport.get_texture().get_image().get_region(region).get_data())
		code.text = "26"
	var jelly := ui.get_node("Avatars/Jellyfish") as Button
	jelly.button_pressed = true
	jelly.pressed.emit()
	assert(code.text == "26" and players.local_player == local)
	assert(main.get_node("Luminescence").visible)
	panel.show_panel(-1)
	for item in panel._panels:
		assert(item.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	panel.show_panel(panel._panels.find(viewport))
	assert(viewport.render_target_update_mode == SubViewport.UPDATE_ALWAYS)
	panel.hide()
	assert(viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	panel.show()
	assert(viewport.render_target_update_mode == SubViewport.UPDATE_ALWAYS)
	print("TunnelVR hand poses and close-range network panel trigger clicks passed")
	quit(0)
