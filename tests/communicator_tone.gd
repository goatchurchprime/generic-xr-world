extends SceneTree

# Run headless with the Dummy driver. Measure the actual stereo mix after HRTF.
var _capture := AudioEffectCapture.new()
var _source := AudioStreamQPlayer3D.new()

func _initialize() -> void:
	_run.call_deferred()

func _play(hz: int) -> void:
	var wave := AudioStreamWAV.new()
	wave.mix_rate = int(AudioServer.get_mix_rate())
	wave.format = AudioStreamWAV.FORMAT_16_BITS
	wave.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wave.loop_end = wave.mix_rate / 10
	var samples := PackedByteArray()
	samples.resize(wave.loop_end * 2)
	for i in wave.loop_end:
		samples.encode_s16(i * 2, roundi(0.18 * 32767 * sin(TAU * hz * i / wave.mix_rate)))
	wave.data = samples
	_source.stop()
	_source.stream = wave
	_source.play()

func _levels(label: String) -> Vector2:
	var frames := _capture.get_buffer(_capture.get_frames_available())
	var power := Vector2.ZERO
	var peak := 0.0
	for sample in frames:
		assert(sample.is_finite())
		power += sample * sample
		peak = maxf(peak, maxf(absf(sample.x), absf(sample.y)))
	var rms := Vector2(sqrt(power.x / frames.size()), sqrt(power.y / frames.size()))
	print(label, " RMS ", rms, " peak ", peak)
	assert(frames.size() > 1000 and peak < 1.0)
	return rms

func _measure(label: String) -> Vector2:
	await create_timer(0.16).timeout
	_capture.clear_buffer()
	await create_timer(0.12).timeout
	return _levels(label)

func _run() -> void:
	create_timer(15).timeout.connect(func(): push_error("Tone test timeout"); quit(1))
	var main = load("res://intercom/PairedDesktop.tscn").instantiate()
	root.add_child(main)
	await create_timer(0.3).timeout
	var session = main.get_node("Intercom")
	var slider := session.get_node("%SpeakerTone") as HSlider
	var ear: Node3D = session._listener
	session.set_process(false)
	var head := Node3D.new()
	main.add_child(head)
	head.global_position = ear.to_global(Vector3(0, 0, -5))
	head.add_child(_source)
	session._route_voice(_source, true)
	assert(_source.top_level and _source.owns_effect_bus)
	var bus := AudioServer.get_bus_index(_source.effect_bus_name)
	_capture.buffer_length = 2.0
	AudioServer.add_bus_effect(bus, _capture)
	AudioServer.set_bus_volume_db(bus, -80)
	for hz in [100, 1000, 7000]:
		_play(hz)
		slider.value = 25
		var normal := await _measure("%d Hz default" % hz)
		slider.value = 100
		var radio := await _measure("%d Hz radio" % hz)
		assert(normal.length() > 0.001)
		if hz == 1000:
			assert(radio.length() > normal.length() * 0.5 and radio.length() < normal.length() * 2)
		else:
			assert(radio.length() < normal.length() * 0.25)
	_play(1700)
	_source.global_position = ear.to_global(Vector3(-0.8, 0, -0.4))
	var left := await _measure("left")
	_source.global_position = ear.to_global(Vector3(0.8, 0, -0.4))
	var right := await _measure("right")
	assert(left.x > left.y * 1.2 and right.y > right.x * 1.2)
	_capture.clear_buffer()
	for i in 90:
		slider.value = (i * 47) % 101
		await process_frame
	assert(_levels("rapid slider changes").length() > 0.01)
	assert(_capture.get_discarded_frames() == 0)
	_source.stop()
	session._restore_voice(_source)
	head.queue_free()
	await process_frame
	await process_frame
	print("PASS narrow band, levels, left/right spatialization and live adjustments")
	quit()
