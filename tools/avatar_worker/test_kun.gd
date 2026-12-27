extends SceneTree

# Run against an exported PCK, outside the source tree, in an isolated profile.
func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	assert(OS.get_environment("GENERICXR_TEST_PROFILE") == OS.get_user_data_dir())
	var mode := OS.get_cmdline_user_args()[0]
	var intercom := mode == "intercom"
	var scene := "res://IntercomDesktop.tscn" if intercom else "res://MainNetworking.tscn"
	if mode in ["saved", "cancel", "offline"]:
		var profile := ConfigFile.new()
		profile.set_value("player", "avatar", "test_kun")
		profile.set_value("player", "name", "Test user")
		assert(profile.save("user://avatar.cfg") == OK)
	var original := FileAccess.get_sha256("user://avatar.cfg") if FileAccess.file_exists("user://avatar.cfg") else ""
	var main := (load(scene) as PackedScene).instantiate()
	var players := main.get_node("PlayerAvatars")
	assert(not ResourceLoader.exists(players._TEST_KUN))
	if mode in ["offline", "cached"]:
		players._downloads._server = "http://127.0.0.1:1"
	root.add_child(main)
	var xr := main.get_node("XRMultiplayerSystem")
	var pc: Node = xr.NetworkGateway.PlayerConnections
	if mode != "cached":
		assert(pc.LocalPlayer.scene_file_path == players._TUNNEL)
	if mode == "select":
		xr._panel.get_node("Avatars/TestKun").pressed.emit()
	elif mode == "cancel":
		while players._downloads._requests.is_empty():
			await process_frame
		xr._panel.get_node("Avatars/TunnelVR").pressed.emit()
	while players._waiting_for_test_kun or xr._busy or not players._downloads._requests.is_empty():
		await process_frame
	for i in 12:
		await process_frame
	if mode in ["cancel", "offline"]:
		assert(pc.LocalPlayer.scene_file_path == players._TUNNEL)
		assert(ResourceLoader.exists(players._TEST_KUN) == (mode == "cancel"))
	else:
		assert(pc.LocalPlayer.scene_file_path == players._TEST_KUN)
		var skeleton: Skeleton3D = pc.LocalPlayer.get_node("Model/Armature/GeneralSkeleton")
		assert(skeleton.get_bone_count() == 111 and pc.LocalPlayer._solver)
		assert(skeleton.get_node("Head").mesh.get_blend_shape_count() == 10)
		for part in ["Body", "Head", "LeftHand", "RightHand"]:
			var mesh: Mesh = skeleton.get_node(part).mesh
			for i in mesh.get_surface_count():
				assert(mesh.surface_get_material(i).albedo_texture != null)
	if mode not in ["select", "cancel"]:
		assert(original == (FileAccess.get_sha256("user://avatar.cfg") if FileAccess.file_exists("user://avatar.cfg") else ""))
	print("PASS Test-Kun ", mode)
	quit()
