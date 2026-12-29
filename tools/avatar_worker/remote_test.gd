extends SceneTree

const Players = preload("res://addons/xr-system/players/xr_player_avatars.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	assert(OS.get_environment("GENERICXR_TEST_PROFILE") == OS.get_user_data_dir())
	var kun := OS.get_environment("GENERICXR_TEST_AVATAR") == "Test-Kun"
	var requested := Players._TEST_KUN if kun else Players._TALIVALI
	var other := Players._TALIVALI if kun else Players._TEST_KUN
	var button := "TestKun" if kun else "TaliVali"
	var label := "Test-Kun" if kun else "TaliVali"
	var mode := OS.get_cmdline_user_args()[0]
	var main := (load("res://MainNetworking.tscn") as PackedScene).instantiate()
	root.add_child(main)
	for i in 10:
		await process_frame
	var xr := main.get_node("XRMultiplayerSystem")
	var players := main.get_node("PlayerAvatars")
	var gateway: Node = xr.NetworkGateway
	assert(gateway.visible and not ResourceLoader.exists(other))
	gateway.initialstatenormal(gateway.NETWORK_PROTOCOL.ENET, gateway.NETWORK_OPTIONS.NETWORK_OFF)
	var pc: Node = gateway.PlayerConnections
	pc.ensure_multiplayersignals_connected()
	var peer := ENetMultiplayerPeer.new()
	if mode == "host":
		xr._panel.get_node("Avatars/" + button).pressed.emit()
		assert(pc.LocalPlayer.scene_file_path == requested)
		xr._save_name("Host")
		peer.set_bind_ip("127.0.0.1")
		assert(peer.create_server(0) == OK)
		main.multiplayer.multiplayer_peer = peer
		pc._connected_to_server()
		print("READY host ", peer.host.get_local_port())
		while pc.RemotePlayers.is_empty():
			await process_frame
		main.get_node("XRSystem/XROrigin3D").position.x = 3.0
		var views: Array[String] = []
		while not pc.RemotePlayers.is_empty():
			var row: Node = xr._client_labels[pc.RemotePlayers[0]]
			var text: String = row.get_node("ClientStatus").text
			if text.contains("\n"):
				var view := text.get_slice("\n", 1)
				if view != "Awaiting reply" and (views.is_empty() or views.back() != view):
					views.append(view)
			if OS.get_cmdline_user_args()[1] == "disconnect" and not views.is_empty():
				assert(views == ["Fallback · TunnelVR"])
				peer.disconnect_peer(pc.RemotePlayers[0].get_multiplayer_authority())
				break
			if pc.RemotePlayers[0].playername() == "Switch" and pc.LocalPlayer.scene_file_path != Players._TUNNEL:
				xr._panel.get_node("Avatars/TunnelVR").pressed.emit()
			await process_frame
		match OS.get_cmdline_user_args()[1]:
			"shared": assert(views == ["Fallback · TunnelVR", "Sees me as " + label], str(views))
			"reject": assert(views == ["Fallback · TunnelVR"], str(views))
			"switch": assert(views.back() == "Sees me as TunnelVR", str(views))
			"cached": assert(views == ["Sees me as " + label], str(views))
	else:
		assert(ResourceLoader.exists(requested) == (mode == "cached"))
		pc.premature_peerconnections = []
		assert(peer.create_client("127.0.0.1", int(OS.get_cmdline_user_args()[1])) == OK)
		main.multiplayer.multiplayer_peer = peer
		while pc.RemotePlayers.is_empty():
			await process_frame
		var first: Node = pc.RemotePlayers[0]
		assert(first.scene_file_path == (requested if mode == "cached" else Players._TUNNEL))
		var authority := first.get_multiplayer_authority()
		var original_token: int = first.get_meta(&"_avatar_token")
		if mode == "disconnect":
			while players._downloads._requests.is_empty():
				await process_frame
			while not players._remote_pending.is_empty():
				await process_frame
			assert(pc.RemotePlayers.is_empty() and ResourceLoader.exists(requested))
			print("PASS remote ", mode)
			quit()
			return
		if mode == "switch":
			xr._save_name("Switch")
		if mode == "shared":
			while players._downloads._requests.is_empty():
				await process_frame
			xr._panel.get_node("Avatars/" + button).pressed.emit()
		if mode in ["shared", "switch", "reject"]:
			await create_timer(0.6).timeout
			assert(first == pc.RemotePlayers[0] and first.get_node("PlayerFrame")._received_count > 3)
			assert(not players._remote_pending.is_empty())
		while not players._remote_pending.is_empty() or xr._busy:
			await process_frame
		await create_timer(0.5).timeout
		var remote: Node = pc.RemotePlayers[0]
		var fallback := mode in ["switch", "reject"]
		assert(remote.scene_file_path == (Players._TUNNEL if fallback else requested))
		assert(ResourceLoader.exists(requested) == (mode != "reject"))
		assert(not ResourceLoader.exists(other))
		assert(remote.playername() == "Host" and remote.get_multiplayer_authority() == authority)
		assert(remote.get_node("PlayerFrame/TwoVoipSpeaker").audioplayeropus == remote.find_child("AudioStreamPlayer"))
		var deadline := Time.get_ticks_msec() + 6000
		while absf(remote.PF_capturepose().playspace.origin.x - 3.0) >= 0.01 and Time.get_ticks_msec() < deadline:
			await process_frame
		assert(absf(remote.PF_capturepose().playspace.origin.x - 3.0) < 0.01)
		if mode == "switch":
			# An old reply must not change the wearer's new TunnelVR row.
			assert(original_token != remote.get_meta(&"_avatar_token"))
			xr.rpc_id(1, &"_avatar_seen", original_token, requested)
			await create_timer(0.2).timeout
		if mode == "shared":
			assert(pc.LocalPlayer.scene_file_path == requested)
		peer.close()
	print("PASS remote ", mode)
	quit()
