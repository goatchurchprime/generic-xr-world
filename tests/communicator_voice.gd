extends SceneTree

# Run with -- VR, then -- Desktop in a second process. The host approaches
# Test-Kun while the desktop hears the host's three-point avatar.
func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var host := OS.get_cmdline_user_args()[0] == "VR"
	var main = load("res://intercom/PairedDesktop.tscn").instantiate()
	if host:
		main.set_script(null)
		main.get_node("Intercom").desktop_mode = false
		main.get_node("PlayerAvatars")._startup_scene = "res://addons/xr-system/players/three_point_player.tscn"
	root.add_child(main)
	create_timer(20).timeout.connect(func(): push_error("Voice test timeout"); quit(1))
	var session = main.get_node("Intercom")
	await create_timer(0.25).timeout
	session._local_link()
	while session._pc.RemotePlayers.is_empty():
		await process_frame
	await create_timer(1.0).timeout
	var peer: Node3D = session._pc.RemotePlayers[0]
	var voice = peer.get_node("PlayerFrame/TwoVoipSpeaker")
	var source = voice.audioplayeropus
	var stream = voice.audiostreamopus
	var effect = source.steam_hrtf
	var ear: Node3D = session._listener
	var tablet: Node3D = session._tablet
	session._open(&"Plan")
	await create_timer(0.2).timeout
	assert(effect.receiver_position.is_equal_approx(ear.global_position))
	assert(source.top_level and stream == source.stream)
	if not host:
		assert(effect.source_position.is_equal_approx(ear.to_global(Vector3(0, 0, -0.76))))
		var mouth := peer.get_node("HeadCam/MouthSign") as Node3D
		assert(mouth.global_position.distance_to(peer.get_node("HeadCam").global_position) < 0.15)
		print("PASS maximized Plan and three-point mouth graphic")
		# The host moves away after testing wrist stow and recall.
		while ear.global_position.distance_to(mouth.global_position) < 2.5:
			await process_frame
		quit()
		return

	assert(effect.source_position.is_equal_approx(tablet.global_position))
	var head := source.get_parent() as Node3D
	var mouth_transform: Transform3D = session._mouth_transforms[source]
	session._open(&"Call")
	await create_timer(0.2).timeout
	assert(not session._tiles[peer].get_node("Picture").visible)
	var on_screen := tablet.to_local(effect.source_position)
	assert(on_screen.x > 0.1 and on_screen.x < 0.4 and absf(on_screen.z) < 0.001)
	session._promote(peer)
	session._open(&"Plan")
	await create_timer(0.2).timeout
	assert(tablet.to_local(effect.source_position).x > 0.1)
	session._clear_focus()
	await create_timer(0.2).timeout
	assert(effect.source_position.is_equal_approx(tablet.global_position))
	print("PASS camera-off tile, Plan inset and plain Plan through Steam Audio")

	var start: Vector3 = session._origin.global_position
	var direction := ear.global_position.direction_to(head.to_global(mouth_transform.origin))
	for distance in [0.72, 0.45, 0.82, 1.2]:
		session._origin.global_position += head.to_global(mouth_transform.origin) - ear.global_position - direction * distance
		await create_timer(0.25).timeout
		var routed: bool = distance == 0.72 or distance == 1.2
		assert(source.top_level == routed)
		var expected := tablet.global_position if routed else head.to_global(mouth_transform.origin)
		assert(effect.source_position.distance_to(expected) < 0.01)
		assert(voice.audioplayeropus == source and source.stream == stream and source.steam_hrtf == effect)
		print("PASS mouth distance ", distance, " m, tablet ", routed, ", measured ", effect.source_position.distance_to(effect.receiver_position))
	session._origin.global_position = start
	session._tablet._toggle_tablet()
	await create_timer(0.4).timeout
	assert(not source.top_level and source.transform.is_equal_approx(mouth_transform))
	assert(effect.source_position.distance_to(head.to_global(mouth_transform.origin)) < 0.01)
	print("PASS stow restores original head bone offset")
	session._tablet._toggle_tablet()
	await create_timer(0.5).timeout
	assert(source.top_level and stream == source.stream)
	session._origin.global_position -= direction * 2.0
	while is_instance_valid(peer):
		await process_frame
	assert(session._mouth_transforms.is_empty())
	print("PASS cleanup on peer disconnect")
	quit()
