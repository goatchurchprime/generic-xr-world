extends SceneTree

const Players = preload("res://addons/xr-system/players/xr_player_avatars.gd")


func _initialize() -> void:
	_run.call_deferred()


func _fail(reason: String) -> void:
	push_error(reason)
	quit(1)


func _run() -> void:
	if OS.get_environment("GENERICXR_TEST_PROFILE") != OS.get_user_data_dir():
		return _fail("Use an isolated test profile")
	var kun := OS.get_environment("GENERICXR_TEST_AVATAR") == "Test-Kun"
	var requested := Players._TEST_KUN if kun else Players._TALIVALI
	var other := Players._TALIVALI if kun else Players._TEST_KUN
	var button := "TestKun" if kun else "TaliVali"
	var mode := OS.get_cmdline_user_args()[0]
	if mode in ["saved", "cancel", "unavailable"]:
		var profile := ConfigFile.new()
		profile.set_value("player", "avatar", "test_kun" if kun else "talivali")
		assert(profile.save(Players._PROFILE) == OK)
	var original := FileAccess.get_sha256(Players._PROFILE) if FileAccess.file_exists(Players._PROFILE) else ""
	var main := (load("res://MainNetworking.tscn") as PackedScene).instantiate()
	var players := main.get_node("PlayerAvatars") as Players
	if mode == "unavailable":
		players._downloads._server = "http://127.0.0.1:1"
	root.add_child(main)
	if mode in ["saved", "cancel", "unavailable"]:
		assert(players.local_player.scene_file_path == Players._TUNNEL and players._waiting_for_avatar)
	for i in 10:
		await process_frame
	var xr := main.get_node("XRMultiplayerSystem")
	var pc: Node = xr.NetworkGateway.PlayerConnections
	var choices := xr.get_node("GoodUI/Control/VBoxTop/Avatars")
	if mode in ["saved", "cancel", "unavailable", "supersede"]:
		if mode == "supersede":
			choices.get_node(button).pressed.emit()
		if mode in ["cancel", "supersede"]:
			assert(players._downloads._requests.has(requested))
			choices.get_node("TunnelVR").pressed.emit()
		while players._waiting_for_avatar or xr._busy or not players._downloads._requests.is_empty():
			await process_frame
		await process_frame
		assert(pc.LocalPlayer.scene_file_path == (requested if mode == "saved" else Players._TUNNEL))
		assert(ResourceLoader.exists(requested) == (mode != "unavailable"))
		if mode in ["saved", "unavailable"]:
			assert(original == FileAccess.get_sha256(Players._PROFILE))
		else:
			assert(Players._saved_scene().is_empty())
	elif mode == "offline":
		if pc.LocalPlayer.scene_file_path != requested or not xr.NetworkGateway.visible:
			return _fail("Saved scene or cache missing")
		choices.get_node("TunnelVR").pressed.emit()
		assert(pc.LocalPlayer.scene_file_path == Players._TUNNEL)
		choices.get_node(button).pressed.emit()
		if pc.LocalPlayer.scene_file_path != requested or xr._busy or ResourceLoader.exists(other):
			return _fail("Offline switch failed")
	else:
		if not choices.get_node(button).visible or not xr.NetworkGateway.visible or ResourceLoader.exists(other):
			return _fail("Network panel or initial pack state incorrect")
		var previous: Node = pc.LocalPlayer
		choices.get_node(button).pressed.emit()
		while xr._busy:
			await process_frame
		if mode == "reject":
			if pc.LocalPlayer != previous or FileAccess.file_exists(Players._PROFILE):
				return _fail("Bad download changed player or saved profile")
			if not xr.NetworkGateway.visible:
				return _fail("Failed download hid connection controls")
		else:
			if pc.LocalPlayer.scene_file_path != requested or ResourceLoader.exists(other):
				return _fail("Selection did not fetch just the requested pack: " + xr._status.text)
	print("PASS desktop downloads ", mode)
	quit()
