extends SceneTree

# Run with -- VR, then -- Desktop in a second process. The host approaches
# Test-Kun while the desktop hears the host's three-point avatar.
func _initialize() -> void:
	_run.call_deferred()

# Send a continuous test tone through the normal TwoVoIP encoder and transport.
func _send_audio(mic: Node) -> void:
	mic.set_process(false)
	var chunk := PackedVector2Array()
	for i in mic.opus_chunk_size:
		chunk.append(Vector2.ONE * (0.18 * sin(TAU * 300.0 * i / mic.opussamplerate)))
	var start := Time.get_ticks_usec()
	var period_usec := int(mic.opusframedurationms * 1000)
	var sent := 0
	while is_instance_valid(mic) and (sent == 0 or mic.currentlytalking):
		while sent * period_usec <= Time.get_ticks_usec() - start:
			mic.store_conditioned_chunk(chunk, start + sent * period_usec)
			if sent == 0:
				mic.processtalkstreamends(true)
			else:
				mic.processopuschunk(0)
			sent += 1
		await process_frame

func _filtered(source: AudioStreamQPlayer3D) -> bool:
	var bus := AudioServer.get_bus_index(source.effect_bus_name)
	assert(source.owns_effect_bus and bus > 0)
	var count := AudioServer.get_bus_effect_count(bus)
	assert(count == 2 or count == 6)
	assert(AudioServer.get_bus_effect(bus, count - 2) == source.steam_direct)
	assert(AudioServer.get_bus_effect(bus, count - 1) == source.steam_hrtf)
	assert(AudioServer.is_bus_effect_enabled(bus, count - 2))
	assert(AudioServer.is_bus_effect_enabled(bus, count - 1))
	assert(source.steam_hrtf.get("spatial_blend") == 1.0)
	if count == 2:
		return false
	assert(AudioServer.get_bus_effect(bus, 0) is AudioEffectEQ6)
	assert(AudioServer.get_bus_effect(bus, 1) is AudioEffectDistortion)
	assert(AudioServer.get_bus_effect(bus, 2) is AudioEffectHighPassFilter)
	assert(AudioServer.get_bus_effect(bus, 3) is AudioEffectLowPassFilter)
	var enabled := AudioServer.is_bus_effect_enabled(bus, 0)
	var slider := root.get_node("Main/Intercom/%SpeakerTone") as HSlider
	for slot in range(1, 4):
		assert(AudioServer.is_bus_effect_enabled(bus, slot) == (enabled and slider.value > 25))
	return enabled

func _run() -> void:
	var host := OS.get_cmdline_user_args()[0] == "VR"
	var main = load("res://intercom/PairedDesktop.tscn").instantiate()
	if host:
		main.set_script(null)
		main.get_node("Intercom").desktop_mode = false
		main.get_node("PlayerAvatars")._startup_scene = "res://addons/xr-system/players/three_point_player.tscn"
	root.add_child(main)
	create_timer(23).timeout.connect(func(): push_error("Voice test timeout"); quit(1))
	var session = main.get_node("Intercom")
	var share := session.get_node("%ShareCamera") as Button
	share.button_pressed = false
	await create_timer(0.25).timeout
	session._local_link()
	while session._pc.RemotePlayers.is_empty():
		await process_frame
	# Start a fresh episode after avatar registration and the initial clock probes.
	await create_timer(2.5).timeout
	var mic: Node = session._pc.get_node("VBox/RecordingFeature/TwoVoipMic")
	if not host:
		_send_audio(mic)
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
	assert(stream == source.stream and source.unit_size == 20.0)
	if not host:
		assert(source.top_level and _filtered(source))
		assert(effect.source_position.is_equal_approx(ear.to_global(Vector3(0, 0, -0.76))))
		var mouth := peer.get_node("HeadCam/MouthSign") as Node3D
		assert(mouth.global_position.distance_to(peer.get_node("HeadCam").global_position) < 0.15)
		print("PASS maximized Plan and three-point mouth graphic")
		session._open(&"Network")
		await create_timer(0.2).timeout
		assert(not source.top_level and not _filtered(source))
		session._open(&"Plan")
		# Wait for the host to finish checking camera-off routing.
		while session._feeds.is_empty():
			await process_frame
		share.button_pressed = true
		# Let the host see a live picture and then let that feed expire
		# while the microphone continues to send the same stream.
		await create_timer(3.0).timeout
		share.button_pressed = false
		# Stop the tone during the stowed distance check, before tablet recall.
		while ear.global_position.distance_to(mouth.global_position) < 15.0:
			await process_frame
		mic.processtalkstreamends(false)
		while ear.global_position.distance_to(mouth.global_position) < 45.0:
			await process_frame
		quit()
		return

	assert(not source.top_level and not _filtered(source))
	var head := source.get_parent() as Node3D
	var mouth_transform: Transform3D = source.transform
	session._open(&"Call")
	await create_timer(0.2).timeout
	var tile: Button = session._tiles[peer]
	assert(not tile.get_node("Picture").visible and source.top_level and _filtered(source))
	var rim := tile.get_node("Speaking") as Panel
	assert(voice.inopusstream and voice.outputsumsquares > 0.1 and rim.visible)
	var bezel := Vector3(0, -0.231, 0)
	assert(tablet.to_local(effect.source_position).distance_to(bezel) < 0.001)
	print("PASS camera-off Call routes speech to bezel and flashes name tile")
	share.button_pressed = true
	while not tile.get_node("Picture").visible:
		await process_frame
	await create_timer(0.2).timeout
	assert(rim.visible)
	print("PASS speaking on Call")
	var tone := session.get_node("%SpeakerTone") as HSlider
	var eq: AudioEffectEQ6 = session._speaker_eq
	assert(tone.value == 25 and eq.get_band_gain_db(2) == -2.0)
	assert(tone.is_visible_in_tree() and tone.size.x >= 130)
	assert(tone.get_global_rect().end.x <= session._display.size.x)
	tone.value = 0
	for i in eq.get_band_count():
		assert(eq.get_band_gain_db(i) == 0.0)
	for percent in range(5, 101, 5):
		tone.value = percent
		await process_frame
		assert(_filtered(source) and source.stream == stream and voice.inopusstream)
		assert(eq.get_band_gain_db(3) == 0.0)
	assert(eq.get_band_gain_db(2) == -17.0 and eq.get_band_gain_db(5) == -24.0)
	assert(session.get_node("%ToneValue").text == "100%")
	print("PASS live speakerphone tone, flat through strong on the same stream")
	assert(_filtered(source) and tablet.to_local(effect.source_position).distance_to(bezel) < 0.001)
	tile.get_node("Hide").button_pressed = true
	await create_timer(0.2).timeout
	assert(not tile.get_node("Picture").visible and source.top_level and _filtered(source))
	assert(rim.visible and voice.inopusstream and voice.audiostreamopus == stream)
	assert(tablet.to_local(effect.source_position).distance_to(bezel) < 0.001)
	print("PASS Hide view keeps speech and border on Call")
	tile.get_node("Hide").button_pressed = false
	session._promote(peer)
	await create_timer(0.2).timeout
	assert(rim.visible and tablet.to_local(effect.source_position).distance_to(bezel) < 0.001)
	session._open(&"Plan")
	await create_timer(0.2).timeout
	var initial_rect := tile.get_global_rect()
	var fixed: Vector3 = effect.source_position
	session._inset_fraction = Vector2(0, 1)
	session._place_inset()
	await create_timer(0.2).timeout
	assert(initial_rect.get_center().distance_to(tile.get_global_rect().get_center()) > 100)
	assert(rim.visible and fixed.distance_to(effect.source_position) < 0.001)
	var pose: Transform3D = tablet._pose
	tablet._pose = pose.translated(Vector3(0.2, 0, 0)).rotated_local(Vector3.FORWARD, 0.3)
	await create_timer(0.2).timeout
	assert(fixed.distance_to(effect.source_position) > 0.1)
	assert(tablet.to_local(effect.source_position).distance_to(bezel) < 0.001)
	tablet._pose = pose
	print("PASS bezel follows tablet translation and rotation, independent of picture layout")
	assert(tile.get_node("Picture").visible)
	print("PASS speaking on live Plan inset")
	while tile.get_node("Picture").visible:
		await process_frame
		assert(source.top_level and rim.visible and _filtered(source))
	assert(voice.inopusstream and voice.audiostreamopus == stream)
	assert(tablet.to_local(effect.source_position).distance_to(bezel) < 0.001)
	print("PASS camera expires on Plan inset without interrupting speech")
	session._clear_focus()
	await create_timer(0.2).timeout
	assert(not source.top_level and effect.source_position.distance_to(head.to_global(mouth_transform.origin)) < 0.01)
	print("PASS name-only and hidden tiles, live Call, Plan inset and plain Plan")
	session._promote(peer)
	await create_timer(0.2).timeout
	var inset_position := tablet.to_local(effect.source_position)
	assert(source.top_level and _filtered(source))

	var start: Vector3 = session._origin.global_position
	var direction := ear.global_position.direction_to(head.to_global(mouth_transform.origin))
	for distance in [0.72, 0.45, 0.82, 1.2]:
		session._origin.global_position += head.to_global(mouth_transform.origin) - ear.global_position - direction * distance
		await create_timer(0.25).timeout
		var routed: bool = distance == 0.72 or distance == 1.2
		assert(_filtered(source) == routed and source.top_level == routed and voice.inopusstream and rim.visible == routed)
		var expected := tablet.to_global(inset_position) if routed else head.to_global(mouth_transform.origin)
		assert(effect.source_position.distance_to(expected) < 0.01)
		assert(voice.audioplayeropus == source and source.stream == stream and source.steam_hrtf == effect)
		print("PASS mouth distance ", distance, " m, tablet ", routed, ", measured ", effect.source_position.distance_to(effect.receiver_position))
	session._origin.global_position = start
	session._tablet._toggle_tablet()
	await create_timer(0.4).timeout
	assert(not source.top_level and not _filtered(source) and source.transform.is_equal_approx(mouth_transform))
	assert(effect.source_position.distance_to(head.to_global(mouth_transform.origin)) < 0.01)
	print("PASS stow restores original head bone offset")
	for distance in [10.0, 20.0, 40.0]:
		session._origin.global_position += head.to_global(mouth_transform.origin) - ear.global_position - direction * distance
		await create_timer(0.25).timeout
		var gain: float = source.steam_direct.distance_attenuation
		assert(absf(gain - minf(1.0, 20.0 / distance)) < 0.01)
		print("PASS stowed voice at ", distance, " m, distance gain ", gain)
	session._tablet._toggle_tablet()
	await create_timer(0.5).timeout
	assert(source.top_level and stream == source.stream and not rim.visible)
	print("PASS silence clears the border without rerouting")
	session._origin.global_position -= direction * 10.0
	while is_instance_valid(peer):
		await process_frame
	assert(session._mouth_transforms.is_empty())
	print("PASS cleanup on peer disconnect")
	quit()
