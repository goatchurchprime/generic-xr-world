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
		var source := hand.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
		var skin: Skeleton3D = local.handlskel if side == "Left" else local.handrskel
		for amount in [0.0, 1.0]:
			hand.force_grip_trigger(amount, amount)
			await process_frame
			for bone in source.get_bone_count():
				var bone_name := source.get_bone_name(bone)
				if bone_name.begins_with("Palm"):
					continue
				var expected := source.global_transform * source.get_bone_global_pose(bone)
				var actual := skin.global_transform * skin.get_bone_global_pose(skin.find_bone(bone_name))
				if expected.origin.distance_to(actual.origin) > 0.0001 or not expected.basis.is_equal_approx(actual.basis):
					push_error("XR Tools hand mismatch at " + bone_name)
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
