extends SceneTree

const Players = preload("res://addons/xr-system/players/xr_player_avatars.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	assert(OS.get_environment("GENERICXR_TEST_PROFILE") == OS.get_user_data_dir())
	var mode := OS.get_cmdline_user_args()[0]
	var main := (load("res://MainNetworking.tscn") as PackedScene).instantiate()
	root.add_child(main)
	for i in 10:
		await process_frame
	var xr := main.get_node("XRMultiplayerSystem")
	var players := main.get_node("PlayerAvatars")
	var gateway: Node = xr.NetworkGateway
	assert(gateway.visible and not ResourceLoader.exists(Players._TEST_KUN))
	gateway.initialstatenormal(gateway.NETWORK_PROTOCOL.ENET, gateway.NETWORK_OPTIONS.NETWORK_OFF)
	var pc: Node = gateway.PlayerConnections
	pc.ensure_multiplayersignals_connected()
	var peer := ENetMultiplayerPeer.new()
	if mode == "host":
		xr._panel.get_node("Avatars/TaliVali").pressed.emit()
		assert(pc.LocalPlayer.scene_file_path == Players._TALIVALI)
		xr._save_name("Host")
		peer.set_bind_ip("127.0.0.1")
		assert(peer.create_server(0) == OK)
		main.multiplayer.multiplayer_peer = peer
		pc._connected_to_server()
		print("READY host ", peer.host.get_local_port())
		while pc.RemotePlayers.is_empty():
			await process_frame
		main.get_node("XRSystem/XROrigin3D").position.x = 3.0
		while not pc.RemotePlayers.is_empty():
			if pc.RemotePlayers[0].playername() == "Switch" and pc.LocalPlayer.scene_file_path != Players._TUNNEL:
				xr._panel.get_node("Avatars/TunnelVR").pressed.emit()
			await process_frame
	else:
		assert(ResourceLoader.exists(Players._TALIVALI) == (mode == "cached"))
		pc.premature_peerconnections = []
		assert(peer.create_client("127.0.0.1", int(OS.get_cmdline_user_args()[1])) == OK)
		main.multiplayer.multiplayer_peer = peer
		while pc.RemotePlayers.is_empty():
			await process_frame
		var first: Node = pc.RemotePlayers[0]
		assert(first.scene_file_path == (Players._TALIVALI if mode == "cached" else Players._TUNNEL))
		var authority := first.get_multiplayer_authority()
		if mode == "switch":
			xr._save_name("Switch")
		if mode == "shared":
			while players._downloads._requests.is_empty():
				await process_frame
			xr._panel.get_node("Avatars/TaliVali").pressed.emit()
		if mode in ["shared", "switch", "reject"]:
			await create_timer(0.6).timeout
			assert(first == pc.RemotePlayers[0] and first.get_node("PlayerFrame")._received_count > 3)
			assert(not players._remote_pending.is_empty())
		while not players._remote_pending.is_empty() or xr._busy:
			await process_frame
		await create_timer(0.5).timeout
		var remote: Node = pc.RemotePlayers[0]
		var fallback := mode in ["switch", "reject"]
		assert(remote.scene_file_path == (Players._TUNNEL if fallback else Players._TALIVALI))
		assert(ResourceLoader.exists(Players._TALIVALI) == (mode != "reject"))
		assert(not ResourceLoader.exists(Players._TEST_KUN))
		assert(remote.playername() == "Host" and remote.get_multiplayer_authority() == authority)
		assert(remote.get_node("PlayerFrame/TwoVoipSpeaker").audioplayeropus == remote.find_child("AudioStreamPlayer"))
		var deadline := Time.get_ticks_msec() + 6000
		while absf(remote.PF_capturepose().playspace.origin.x - 3.0) >= 0.01 and Time.get_ticks_msec() < deadline:
			await process_frame
		assert(absf(remote.PF_capturepose().playspace.origin.x - 3.0) < 0.01)
		if mode == "shared":
			assert(pc.LocalPlayer.scene_file_path == Players._TALIVALI)
		peer.close()
	print("PASS remote ", mode)
	quit()
