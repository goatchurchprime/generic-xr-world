extends SceneTree

# Run outside the checkout against the public PCK in an isolated profile.
func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	assert(OS.get_environment("GENERICXR_TEST_PROFILE") == OS.get_user_data_dir())
	var mode := OS.get_cmdline_user_args()[0]
	var main := (load("res://MainNetworking.tscn") as PackedScene).instantiate()
	var players := main.get_node("PlayerAvatars")
	var path: String = players._FREAKHOUND
	assert(not ResourceLoader.exists(path))
	root.add_child(main)
	for i in 10:
		await process_frame
	var xr := main.get_node("XRMultiplayerSystem")
	var panel: Node = xr._panel
	var unlock := panel.get_node("Avatars/Unlock") as Button
	assert(unlock.visible)
	if mode == "cached":
		assert(players.local_player.scene_file_path == path)
		xr._on_pin_changed("0000")
		assert(players.local_player.scene_file_path == players._TUNNEL)
		xr._on_pin_changed("0003")
		assert(players.local_player.scene_file_path == path)
	else:
		assert(players.local_player.scene_file_path == players._TUNNEL)
		assert(players._pin_choice("0003").is_empty())
		assert(ResourceLoader.exists(path) == (mode == "peer"))
		var original: String = xr._name_field.text
		unlock.pressed.emit()
		assert(xr._keyboard.visible and xr._code.secret)
		var code := "A".repeat(16)
		if mode in ["unlock", "cancel"]:
			code = FileAccess.get_file_as_string(OS.get_environment("GENERICXR_TEST_CODE_FILE")).strip_edges()
		assert(code.length() == 16)
		for ch in code.to_lower():
			xr._type_character(ch)
		assert(xr._name_field.text == original)
		panel.get_node("Unlock/Submit").pressed.emit()
		assert(xr._code.text.is_empty())
		if mode == "cancel":
			xr._on_pin_changed("0000")
			await create_timer(2.0).timeout
		while xr._busy:
			await process_frame
		if mode == "unlock":
			assert(players.local_player.scene_file_path == path and players._unlocked())
			assert(players.local_player._solver != null)
			assert(not FileAccess.get_file_as_string(players._PROFILE).contains(code))
		else:
			assert(players.local_player.scene_file_path == players._TUNNEL)
			assert(not FileAccess.file_exists(players._UNLOCK_FILE))
			assert(players._pin_choice("0003").is_empty())
			assert(not FileAccess.file_exists(players._PROFILE) or mode == "cancel")
	print("PASS unlock ", mode)
	quit()
