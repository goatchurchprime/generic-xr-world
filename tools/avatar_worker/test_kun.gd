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
	var last := Time.get_ticks_usec()
	var worst := 0
	var phases := {}
	if mode == "select":
		xr._panel.get_node("Avatars/TestKun").pressed.emit()
	elif mode == "cancel":
		while players._downloads._requests.is_empty():
			await process_frame
		xr._panel.get_node("Avatars/TunnelVR").pressed.emit()
	while players._waiting_for_avatar or xr._busy or not players._downloads._requests.is_empty():
		var status: String = players._downloads._progress(players._TEST_KUN)
		if status.begins_with("Verifying"):
			assert(not ResourceLoader.exists(players._TEST_KUN))
			phases["verify"] = true
		if status.begins_with("Loading"):
			# The pack is mounted but a new peer must still get the fallback.
			assert(ResourceLoader.exists(players._TEST_KUN))
			assert(players.resolve_remote_avatar_scene(players._TEST_KUN) == players._TUNNEL)
			phases["load"] = true
		await process_frame
		var now := Time.get_ticks_usec()
		worst = maxi(worst, now - last)
		last = now
	if mode == "select":
		assert(phases.has("verify") and phases.has("load"))
		print("Test-Kun longest frame during selection (ms) ", worst / 1000.0)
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
