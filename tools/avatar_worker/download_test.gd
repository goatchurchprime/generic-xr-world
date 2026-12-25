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
	var mode := OS.get_cmdline_user_args()[0]
	var main := (load("res://MainNetworking.tscn") as PackedScene).instantiate()
	root.add_child(main)
	for i in 10:
		await process_frame
	var xr := main.get_node("XRMultiplayerSystem")
	var pc: Node = xr.NetworkGateway.PlayerConnections
	var choices := xr.get_node("GoodUI/Control/VBoxTop/Avatars")
	if mode == "offline":
		if pc.LocalPlayer.scene_file_path != Players._TALIVALI or not xr.NetworkGateway.visible:
			return _fail("Saved scene or cache missing")
		choices.get_node("TunnelVR").pressed.emit()
		assert(pc.LocalPlayer.scene_file_path == Players._TUNNEL)
		choices.get_node("TaliVali").pressed.emit()
		if pc.LocalPlayer.scene_file_path != Players._TALIVALI or xr._busy or ResourceLoader.exists(Players._TEST_KUN):
			return _fail("Offline switch failed")
	else:
		if not choices.get_node("TaliVali").visible or not xr.NetworkGateway.visible or ResourceLoader.exists(Players._TEST_KUN):
			return _fail("Network panel or initial pack state incorrect")
		var previous: Node = pc.LocalPlayer
		choices.get_node("TaliVali").pressed.emit()
		while xr._busy:
			await process_frame
		if mode == "reject":
			if pc.LocalPlayer != previous or FileAccess.file_exists(Players._PROFILE):
				return _fail("Bad download changed player or saved profile")
			if not xr.NetworkGateway.visible:
				return _fail("Failed download hid connection controls")
		else:
			if pc.LocalPlayer.scene_file_path != Players._TALIVALI or ResourceLoader.exists(Players._TEST_KUN):
				return _fail("Selection did not fetch just TaliVali: " + xr._status.text)
	print("PASS desktop downloads ", mode)
	quit()
