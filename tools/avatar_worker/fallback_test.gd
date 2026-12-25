extends SceneTree

# Run against separate desktop exports, never from a project with loose assets.
const Players = preload("res://addons/xr-system/players/xr_player_avatars.gd")
var pc: Node
var players: Node
var origin: Node3D
var xr: Node


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	assert(OS.get_environment("GENERICXR_TEST_PROFILE") == OS.get_user_data_dir())
	var host := args[0] == "host"
	var port := int(args[1])
	var id := args[2]
	var private_path := "res://avatars/private/%s/avatar.tscn" % id
	assert(ResourceLoader.exists(private_path) == host)
	var main := (load("res://MainNetworking.tscn") as PackedScene).instantiate()
	root.add_child(main)
	players = main.get_node("PlayerAvatars")
	xr = main.get_node("XRMultiplayerSystem")
	origin = main.get_node("XRSystem/XROrigin3D")
	for i in 15:
		await process_frame
	assert(xr._all_mounted())
	var gateway: Node = xr.NetworkGateway
	gateway.initialstatenormal(gateway.NETWORK_PROTOCOL.ENET, gateway.NETWORK_OPTIONS.NETWORK_OFF)
	pc = gateway.PlayerConnections
	pc.ensure_multiplayersignals_connected()
	var peer := ENetMultiplayerPeer.new()
	if host:
		assert(pc.LocalPlayer.scene_file_path == private_path)
		players.body_pipeline.set_process(false)
		peer.set_bind_ip("127.0.0.1")
		assert(peer.create_server(port) == OK)
		main.multiplayer.multiplayer_peer = peer
		pc._connected_to_server()
		print("READY private host")
		for connection in 2:
			while pc.RemotePlayers.is_empty():
				await process_frame
			var guest: Node = pc.RemotePlayers[0]
			assert(guest.scene_file_path == Players._TUNNEL)
			for step in 4:
				if step == 1:
					xr._panel.get_node("Avatars/TaliVali").pressed.emit()
				elif step == 2:
					xr._panel.get_node("Avatars/TunnelVR").pressed.emit()
				elif step == 3:
					await players._switch({"id": id, "scene": private_path, "label": id}, pc)
				assert(pc.LocalPlayer.scene_file_path == [private_path, Players._TALIVALI, Players._TUNNEL, private_path][step])
				var pose := _target(step)
				origin.transform = pose.playspace
				players.body_pipeline._tracking._view = pose.head
				origin.get_node("XRController3D_left").transform = pose.left
				origin.get_node("XRController3D_right").transform = pose.right
				for i in 3:
					await process_frame
				var data: PackedByteArray = pc.LocalPlayerFrame.datafornewconnectedplayer(false).snapshotpose.data
				print("Host step ", step, " payload ", data.size())
				while guest.playername() != "Seen%d" % step:
					await process_frame
				var status: Label = xr._client_labels[guest].get_node("ClientStatus")
				var expected := ["Fallback · TunnelVR", "Sees me as TaliVali", "Sees me as TunnelVR", "Fallback · TunnelVR"]
				assert(status.text.ends_with(expected[step]), status.text)
				var dot := guest.find_child("FallbackDot", true, false) as Label3D
				assert(dot.visible == (step in [0, 3]))
				assert(guest.playername() == "Seen%d" % step)
				assert(xr._panel.size.x <= xr._panel.get_viewport().size.x)
				print("PASS wearer sees ", expected[step])
			assert(guest.get_node("PlayerFrame")._received_count > 5)
			while not pc.RemotePlayers.is_empty():
				await process_frame
			assert(xr._seen_by.is_empty())
			print("PASS connection ", connection + 1)
	else:
		pc.premature_peerconnections = []
		assert(peer.create_client("127.0.0.1", port) == OK)
		main.multiplayer.multiplayer_peer = peer
		while pc.RemotePlayers.is_empty() or pc.LocalPlayerFrame.bawaitingspawninfofromserver:
			await process_frame
		assert(pc.RemotePlayers[0].get_node("PlayerFrame")._initial_pose != null)
		for step in 4:
			var scene := Players._TALIVALI if step == 1 else Players._TUNNEL
			var target := _target(step)
			var deadline := Time.get_ticks_msec() + 6000
			while true:
				await process_frame
				var remote: Node = pc.RemotePlayers[0]
				if Time.get_ticks_msec() > deadline:
					push_error("Step %d timed out on %s with %s" % [step, remote.scene_file_path, remote.PF_capturepose().playspace])
					quit(1)
					return
				if remote.scene_file_path != scene or remote.get_node("PlayerFrame")._received_count < 3:
					continue
				if not _matches(remote.PF_capturepose(), target):
					continue
				assert(remote.playername() == "Host" and remote.visible)
				assert(remote.get_node("PlayerFrame/TwoVoipSpeaker").audioplayeropus == remote.find_child("AudioStreamPlayer"))
				print("PASS remote camera, controllers, name and audio ", step, " ", scene)
				xr._save_name("Seen%d" % step)
				break
		await create_timer(0.5).timeout
		peer.close()
	quit()


func _target(step: int) -> Dictionary:
	var x := 0.05 * (step + 1)
	return {
		"playspace": Transform3D(Basis(Vector3.UP, 0.4), Vector3(2 + x, 0, 1)),
		"head": Transform3D(Basis(Vector3.RIGHT, x), Vector3(x, 1.62, -0.1)),
		"left": Transform3D(Basis(Vector3.UP, x), Vector3(-0.35, 1.1 + x, -0.5)),
		"right": Transform3D(Basis(Vector3.BACK, -x), Vector3(0.35, 1.3, -0.4 - x)),
	}


func _matches(actual: Dictionary, expected: Dictionary) -> bool:
	for key in expected:
		if actual[key].origin.distance_to(expected[key].origin) > 0.0002:
			return false
		for axis in 3:
			if actual[key].basis[axis].distance_to(expected[key].basis[axis]) > 0.0002:
				return false
	return true
