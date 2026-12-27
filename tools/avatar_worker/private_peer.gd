extends SceneTree

# Run with the isolated private test catalogue and a loopback MQTT broker.
func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	assert(OS.get_environment("GENERICXR_TEST_PROFILE") == OS.get_user_data_dir())
	var args := OS.get_cmdline_user_args()
	var host := args[0] == "host"
	var mode := args[1]
	var main := (load("res://MainNetworking.tscn") as PackedScene).instantiate()
	root.add_child(main)
	current_scene = main
	var xr := main.get_node("XRMultiplayerSystem")
	var gateway: Node = xr.NetworkGateway
	var pc: Node = gateway.PlayerConnections
	var players := main.get_node("PlayerAvatars")
	var scene := "res://avatars/private/freakhound/avatar.tscn"
	var pack: Dictionary = players._downloads._packs[scene]
	var cache := "user://avatar_packs/%s.pck" % pack.sha256
	assert(not ResourceLoader.exists(players._PINS))
	assert(ResourceLoader.exists(scene) == (host or mode == "cached"))
	if not host:
		assert(OS.get_environment("GENERICXR_AVATAR_ISSUER").is_empty())
		assert(FileAccess.file_exists(cache) == (mode == "cached"))
	for i in 12:
		await process_frame
	var choice := {"id": "freakhound", "label": pack.name, "scene": scene}
	xr._save_name("Wearer" if host else "Viewer")
	if host:
		await players._switch(choice, pc)
		assert(pc.LocalPlayer.scene_file_path == scene)
	var mqtt: Node = gateway.MQTTsignalling
	var broker: OptionButton = mqtt.get_node("VBox/HBox/brokeraddress")
	broker.add_item("tcp://127.0.0.1:" + args[2])
	broker.select(broker.item_count - 1)
	mqtt.iceservers = []
	xr._panel.get_node("HBox/RoomName").text = "private-test"
	xr._panel.get_node("HBox/WebRTCConnect").button_pressed = true
	var fallback := false
	var progress := false
	var step := 0
	var previous := ""
	var connected := 0
	var started := Time.get_ticks_msec()
	while Time.get_ticks_msec() - started < 30000:
		await process_frame
		if pc.RemotePlayers.is_empty():
			continue
		if not connected:
			connected = Time.get_ticks_msec()
		var peer: Node = pc.RemotePlayers[0]
		var status: String = xr._client_labels[peer].get_node("ClientStatus").text
		if status.is_empty():
			continue
		var tunnel: bool = peer.scene_file_path == players._TUNNEL
		if status != previous:
			print("VIEW ", status.replace("\n", " "), " remote=", peer.scene_file_path)
			previous = status
		if step == 0:
			fallback = fallback or (status.contains("Fallback") if host else tunnel)
			progress = progress or status.contains("Downloading Freakhound")
		if mode == "denied":
			if fallback and Time.get_ticks_msec() - connected > 3500:
				assert(host or (tunnel and not FileAccess.file_exists(cache)))
				break
			continue
		var seen: bool = status.contains("Sees me as Freakhound") if host else peer.scene_file_path == scene
		if step == 0 and seen and peer.get_node("PlayerFrame")._received_count > 5:
			assert(fallback == (mode == "cold"))
			if not host:
				assert(FileAccess.get_sha256(cache) == pack.sha256)
				assert(progress == (mode == "cold"))
				assert(peer.has_node("Model/Armature/GeneralSkeleton"))
			if mode == "cached":
				break
			step = 1
			if host:
				await create_timer(0.6).timeout
				await players._switch(players._pin_choice("0000"), pc)
		elif step == 1 and (status.contains("Sees me as TunnelVR") if host else tunnel):
			step = 2
			if host:
				await create_timer(0.6).timeout
				await players._switch(choice, pc)
		elif step == 2 and seen:
			break
	if Time.get_ticks_msec() - started >= 30000:
		print("TIMEOUT step ", step)
		quit(1)
		return
	print("PASS private ", args[0], " ", mode)
	await create_timer(1.5 if host else 0.5).timeout
	quit()
