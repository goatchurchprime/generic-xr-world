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
	for side in ["Left", "Right"]:
		var hand := origin.get_node("XRController3D_" + side.to_lower() + "/" + side + "Hand")
		var skin: Skeleton3D = local.handlskel if side == "Left" else local.handrskel
		var mesh: Node3D = skin.get_parent().get_parent()
		var controller: Node3D = hand.get_parent()
		var offset := Vector3(-0.01 if side == "Left" else 0.01, 0, 0.05)
		var fingers := []
		for bone in skin.get_bone_count():
			fingers.append(skin.get_bone_pose(bone))
		for amount in [0.0, 1.0]:
			hand.force_grip_trigger(amount, amount)
			controller.position.x += 0.03
			await process_frame
			await process_frame
			if not mesh.global_transform.is_equal_approx(controller.global_transform.translated_local(offset)):
				push_error("Static hand did not follow " + side + " controller")
				quit(1)
				return
			for bone in skin.get_bone_count():
				if not skin.get_bone_pose(bone).is_equal_approx(fingers[bone]):
					push_error("TunnelVR fingers moved with grip")
					quit(1)
					return

	var xr := main.get_node("XRMultiplayerSystem")
	var panel := main.get_node("XRSystem/ViewportUIPanels")
	var viewport := xr.get_node("GoodUI")
	var surface := panel.get_node("StaticBody3D") as StaticBody3D
	for index in panel._panels.size():
		panel.show_next_panel()
		await physics_frame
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
	print("TunnelVR hand poses and close-range network panel trigger clicks passed")
	quit(0)
