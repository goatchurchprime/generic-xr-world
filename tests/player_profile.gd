extends SceneTree

# Run only with an isolated user directory, run -- save, -- reload and -- override in order.
const Players = preload("res://addons/xr-system/players/xr_player_avatars.gd")


func _initialize() -> void:
	_run.call_deferred()


func _fail(message: String) -> void:
	push_error(message)
	quit(1)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or args[0] not in ["save", "reload", "override"] or OS.get_environment("GENERICXR_TEST_PROFILE") != OS.get_user_data_dir():
		return _fail("Point GENERICXR_TEST_PROFILE at the isolated test profile")
	var save := args[0] == "save"
	var profile := ConfigFile.new()
	if save:
		if FileAccess.file_exists(Players._PROFILE):
			return _fail("Refusing to overwrite an existing profile")
		profile.set_value("player", "avatar", "test_kun")
		profile.set_value("other", "preserve", true)
		if profile.save(Players._PROFILE) != OK:
			return _fail("Could not create legacy profile")
	var main := (load("res://MainNetworking.tscn") as PackedScene).instantiate()
	var players := main.get_node("PlayerAvatars") as Players
	if args[0] == "override":
		assert(players._startup_scene == Players._TALIVALI)
		players._startup_scene = Players._TEST_KUN
		# An installed catalogue entry exercises cache mounting without HTTP.
		players._downloads._packs[Players._TEST_KUN] = {"scene": Players._TEST_KUN}
	root.add_child(main)
	for i in 10:
		await process_frame
	var local: Node = main.get_node("PlayerAvatars").local_player
	if args[0] == "override":
		if local.scene_file_path != Players._TEST_KUN or Players._saved_scene() != Players._TALIVALI:
			return _fail("Catalogue changed the world selection or saved avatar")
		print("PASS world startup selection with catalogue and saved avatar")
		quit()
		return
	var xr := main.get_node("XRMultiplayerSystem")
	var panel := xr.get_node("GoodUI/Control/VBoxTop") as Control
	var config: Dictionary = local.PF_getavatarconfiguration(false)
	var version := "v%s P%d" % [Players._VERSION, Players._PROTOCOL]
	assert(Players._version_label(config) == version)
	assert(panel.get_node("VBoxClients").get_child(0).get_node("ClientStatus").text == "You · " + version)
	config.genericxr_protocol += 1
	assert(Players._version_label(config).begins_with("Incompatible"))
	assert(Players._version_label({"playername": "Legacy"}) == "Version unknown")
	var jelly := main.get_node("Luminescence") as MeshInstance3D
	assert(not jelly.visible)
	for enabled in [true, false]:
		panel.get_node("Avatars/Jellyfish").button_pressed = enabled
		assert(jelly.visible == enabled)
	var field := panel.get_node("Identity/Name") as LineEdit
	if not save:
		if local.scene_file_path != Players._TALIVALI or local.playername() != "Jo P" or field.text != "Jo P":
			return _fail("Name and avatar did not survive restart")
		if local.PF_getavatarconfiguration(false).playername != "Jo P":
			return _fail("Wrong name in the initial network configuration")
		print("PASS profile reload and name on TaliVali")
		quit()
		return
	if local.scene_file_path != Players._TEST_KUN or local.playername() != "Testkun":
		return _fail("Legacy profile changed default identity")
	panel.get_node("Identity/Keys").button_pressed = true
	for i in 4:
		await process_frame
	print("Panel ", panel.size, " viewport ", panel.get_viewport().size)
	if panel.size.x > panel.get_viewport().size.x or panel.size.y > panel.get_viewport().size.y:
		return _fail("Profile controls overflow the hand panel")
	field.text = ""
	for key in ["Aa", "J", "Aa", "o", "x", "Del", "Space", "Aa", "P"]:
		for button in panel.get_node("Keyboard").get_children():
			if button.text == key:
				if button.toggle_mode:
					button.button_pressed = not button.button_pressed
				else:
					button.pressed.emit()
				break
	panel.get_node("Identity/Save").pressed.emit()
	if local.playername() != "Jo P" or local.find_child("NameplateLabel3D").text != "Jo P":
		return _fail("Keyboard rename failed: " + local.playername())
	field.text = "   "
	panel.get_node("Identity/Save").pressed.emit()
	if local.playername() != "Jo P" or Players._saved_name() != "Jo P":
		return _fail("Blank name overwrote a saved name")
	panel.get_node("Avatars/TaliVali").pressed.emit()
	await process_frame
	local = main.get_node("PlayerAvatars").local_player
	if local != xr.NetworkGateway.PlayerConnections.LocalPlayer or local.playername() != "Jo P":
		return _fail("Live player binding or name lost")
	if local.scene_file_path != Players._TALIVALI or Players._saved_scene() != Players._TALIVALI:
		return _fail("Live avatar selection failed")
	if profile.load(Players._PROFILE) != OK or not profile.get_value("other", "preserve", false) or Players._saved_name() != "Jo P":
		return _fail("Saving the avatar dropped profile data")
	print("PASS old profile, keyboard, blank name rejection and avatar selection")
	quit()
