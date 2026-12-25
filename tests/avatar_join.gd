extends SceneTree

# Run two instances with -- host <port> and then -- join <port> on loopback.
func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var host := args[0] == "host"
	var port := int(args[1])
	var full_body := host != args.has("--tunnel-host")
	var tali := args.has("--talivali")
	var display_name := "Host" if host else "Guest"
	var main := (load("res://MainNetworking.tscn") as PackedScene).instantiate()
	var players := main.get_node("PlayerAvatars")
	players._startup_scene = (players._TALIVALI if tali else players._TEST_KUN) if full_body else ""
	root.add_child(main)
	for i in 12:
		await process_frame
	var gateway: Node = main.get_node("XRMultiplayerSystem").NetworkGateway
	gateway.initialstatenormal(gateway.NETWORK_PROTOCOL.ENET, gateway.NETWORK_OPTIONS.NETWORK_OFF)
	var pc: Node = gateway.PlayerConnections
	pc.ensure_multiplayersignals_connected()
	var local: Node = pc.LocalPlayer
	var frame: Node = pc.LocalPlayerFrame
	var peer := ENetMultiplayerPeer.new()
	if full_body:
		local.set_meta("avatar_name", display_name)
		main.get_node("XRSystem/BaseXRPanel/Background/Margin/Rows/ResetRenIK").pressed.emit()
	else:
		local.get_node("HeadCam/NameplateLabel3D").text = display_name
	var mic := pc.get_node("VBox/RecordingFeature/TwoVoipMic")
	if tali and full_body:
		mic.set_process(false)
		mic.last_chunkmax = 0.25
	await pc._on_Doppelganger_toggled(true)
	await create_timer(0.3).timeout
	var anchor: Transform3D = frame.doppelgangernode.transform
	var initial: Dictionary = local.PF_getavatarconfiguration(false)
	if local.PF_getavatarconfiguration(true) != null:
		return _fail("Idle avatar still publishing")
	if frame.doppelgangernode.playername() != display_name:
		return _fail("Wrong initial doppelganger name")
	if full_body:
		if initial.bone_positions.is_empty() or initial.bone_positions.has("Hips"):
			return _fail("Expected fitted fingers without hips")
		for key in initial.bone_positions:
			var bone: int = local._skeleton.find_bone(key)
			if not local._sized_bones.has(bone) or initial.bone_positions[key].is_equal_approx(
					local._skeleton.get_bone_rest(bone).origin):
				return _fail("Redundant offset " + key)
	if tali and full_body:
		var until := Time.get_ticks_msec() + 2000
		while absf(frame.doppelgangernode.PF_capturepose().aa - 0.5) > 0.003:
			if Time.get_ticks_msec() >= until:
				return _fail("Missing doppelganger AA")
			await process_frame
	if host:
		peer.set_bind_ip("127.0.0.1")
		if peer.create_server(port) != OK:
			return _fail("Could not bind server")
		main.multiplayer.multiplayer_peer = peer
		pc._connected_to_server()
		print("READY ", local.scene_file_path)
	else:
		pc.premature_peerconnections = []
		if peer.create_client("127.0.0.1", port) != OK:
			return _fail("Could not start client")
		main.multiplayer.multiplayer_peer = peer
	var deadline := Time.get_ticks_msec() + 7000
	while pc.RemotePlayers.is_empty() and Time.get_ticks_msec() < deadline:
		await process_frame
	if pc.RemotePlayers.is_empty():
		return _fail("Peer did not join")
	while frame.bawaitingspawninfofromserver and Time.get_ticks_msec() < deadline:
		await process_frame
	var remote: Node = pc.RemotePlayers[0]
	if remote.get_node("PlayerFrame")._initial_pose == null:
		return _fail("Join snapshot failed to decode")
	if tali and not full_body and absf(remote.get_node("PlayerFrame")._initial_pose.aa - 0.5) > 0.003:
		return _fail("Missing AA on join")
	if remote.playername() != ("Guest" if host else "Host"):
		return _fail("Wrong name on join: " + remote.playername())
	if not full_body:
		var received: Dictionary = remote.PF_getavatarconfiguration(false)
		if received.bone_positions.is_empty() or is_equal_approx(received.body_scale, 1.0):
			return _fail("Missing late-join calibration")
	await create_timer(0.3).timeout
	var origin := main.get_node("XRSystem/XROrigin3D") as Node3D
	if tali and full_body:
		mic.last_chunkmax = 0.0
	origin.position.x = 3.25 if host else -2.5
	# Make a join snapshot in the same frame as a rename, before the live poll.
	if full_body:
		local.set_meta("avatar_name", display_name + "2")
	else:
		local.get_node("HeadCam/NameplateLabel3D").text = display_name + "2"
	var snapshot: Dictionary = frame.datafornewconnectedplayer(false)
	if snapshot.avatarconfiguration.playername != local.playername() or snapshot.avatarsceneresource != local.scene_file_path:
		return _fail("Join snapshot lost name or scene")
	# Avatar loading and clock setup can take different times on the two peers.
	var expected_x := -2.5 if host else 3.25
	var expected_name := "Guest2" if host else "Host2"
	deadline = Time.get_ticks_msec() + 3000
	while is_instance_valid(remote) and Time.get_ticks_msec() < deadline:
		if is_equal_approx(remote.position.x, expected_x) and remote.playername() == expected_name \
				and frame.doppelgangernode.playername() == local.playername():
			if not tali or (frame.doppelgangernode if full_body else remote).PF_capturepose().aa <= 0.003:
				break
		await process_frame
	if not is_instance_valid(remote):
		return _fail("Peer left before the streamed pose and name arrived")
	if remote.get_node("PlayerFrame")._received_count < 2:
		return _fail("Missing live poses after join")
	if not is_equal_approx(remote.position.x, expected_x):
		return _fail("Missing streamed playspace change: " + str(remote.position))
	if tali:
		var speaking: Node = frame.doppelgangernode if full_body else remote
		if speaking.PF_capturepose().aa > 0.003:
			return _fail("AA did not return to silence")
	if not frame.doppelgangernode.transform.is_equal_approx(anchor):
		return _fail("Doppelganger followed network spawn or stick motion")
	if frame.doppelgangernode.playername() != local.playername() or remote.playername() != expected_name:
		return _fail("Pending rename did not reach both recipients")
	for avatar in [local, remote, frame.doppelgangernode]:
		var tag := avatar.find_child("NameplateLabel3D") as Label3D
		if not tag or tag.text != avatar.playername():
			return _fail("Stale nameplate after rename on " + avatar.name)
	if full_body and initial.bone_positions != frame.doppelgangernode.PF_getavatarconfiguration(false).bone_positions:
		return _fail("Doppelganger finger offsets differ")
	if args.has("--switch"):
		var xr := main.get_node("XRMultiplayerSystem")
		var panel := xr.get_node("GoodUI/Control/VBoxTop")
		var network_id: int = frame.networkID
		for choice in ["TestKun", "TaliVali", "TunnelVR"]:
			var target: String = {"TestKun": players._TEST_KUN, "TaliVali": players._TALIVALI,
					"TunnelVR": players._TUNNEL}[choice]
			panel.get_node("Avatars/" + choice).pressed.emit()
			deadline = Time.get_ticks_msec() + 5000
			while Time.get_ticks_msec() < deadline:
				await process_frame
				frame = pc.LocalPlayerFrame
				if pc.RemotePlayers.size() != 1:
					continue
				remote = pc.RemotePlayers[0]
				if remote.scene_file_path == target and remote.get_node("PlayerFrame")._received_count >= 3 \
						and frame.doppelgangernode.scene_file_path == target:
					break
			if Time.get_ticks_msec() >= deadline:
				return _fail("Remote switch timed out: " + choice)
			if players.local_player != pc.LocalPlayer or pc.LocalPlayer.scene_file_path != target \
					or pc.LocalPlayer.playername() != display_name + "2" or remote.playername() != expected_name \
					or frame.networkID != network_id or not is_equal_approx(remote.position.x, expected_x):
				return _fail("Switch lost identity or pose: " + choice)
			var tag := pc.LocalPlayer.find_child("NameplateLabel3D") as Label3D
			if tag.layers != 1 << 19 or tag.text != display_name + "2":
				return _fail("Incorrect mirror visibility or name")
			print("PASS ", args[0], " switched to ", choice)
			await create_timer(0.45).timeout
	print("PASS ", args[0], " late join and live doppelganger")
	await create_timer(1.8 if host else 1.0).timeout
	quit(0)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
