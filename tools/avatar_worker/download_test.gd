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
		choices.get_node("TestKun").pressed.emit()
		if pc.LocalPlayer.scene_file_path != Players._TEST_KUN or xr._busy:
			return _fail("Offline switch failed")
	else:
		if not choices.get_node("TaliVali").visible or xr.NetworkGateway.visible or ResourceLoader.exists(Players._TEST_KUN):
			return _fail("Network gate or initial pack state incorrect")
		var previous: Node = pc.LocalPlayer
		choices.get_node("TaliVali").pressed.emit()
		while xr._busy:
			await process_frame
		if mode == "reject":
			if pc.LocalPlayer != previous or FileAccess.file_exists(Players._PROFILE):
				return _fail("Bad download changed player or saved profile")
			var connect_button := xr.get_node("GoodUI/Control/VBoxTop/HBox/WebRTCConnect") as Button
			connect_button.button_pressed = true
			while xr._busy:
				await process_frame
			if connect_button.button_pressed or xr.NetworkGateway.visible or xr.NetworkGateway.simple_webrtc_status() != "unconnected":
				return _fail("Joined without both packs")
		else:
			if pc.LocalPlayer.scene_file_path != Players._TALIVALI or ResourceLoader.exists(Players._TEST_KUN):
				return _fail("Selection did not fetch just TaliVali: " + xr._status.text)
			if not await xr._prepare_multiplayer() or not xr.NetworkGateway.visible or not ResourceLoader.exists(Players._TEST_KUN):
				return _fail("Multiplayer cache preparation failed")
			if pc.LocalPlayer.scene_file_path != Players._TALIVALI:
				return _fail("Preparing multiplayer changed avatar")
	print("PASS desktop downloads ", mode)
	quit()
