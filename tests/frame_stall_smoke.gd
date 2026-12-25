extends SceneTree

# Run via tests/test_frame_stalls.py so the test can also check the live log
# while the main thread is unavailable.
func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var main := (load("res://MainSolo.tscn") as PackedScene).instantiate()
	root.add_child(main)
	var xr := main.get_node("XRSystem")
	for i in 12:
		await process_frame
	print("TEST normal")
	for frame in 12:
		for call in 100:
			xr.begin_stall_section(&"normal")
			xr.end_stall_section()
		await process_frame
	print("TEST short")
	xr.begin_stall_section(&"drawing")
	for i in 3:
		xr.begin_stall_section(&"mesh")
		OS.delay_msec(24)
		xr.end_stall_section()
	xr.end_stall_section()
	await process_frame
	print("TEST freeze")
	xr.begin_stall_section(&"page")
	xr.begin_stall_section(&"triangulate")
	OS.delay_msec(620)
	print("TEST resumed")
	xr.end_stall_section()
	xr.end_stall_section()
	await process_frame
	print("TEST recovery")
	var monitor = xr._stalls
	assert(monitor._recent_ms.size() == 8)
	assert(monitor._recent_ms.back() >= 620.0)
	assert(monitor._sections.is_empty() and monitor._labels.is_empty())
	main.queue_free()
	await process_frame
	assert(not monitor._thread.is_started())
	OS.delay_msec(300)
	await process_frame
	# Lightweight desktop rigs have the usual origin but no watchdog.
	var desktop := (load("res://MainSolo.tscn") as PackedScene).instantiate()
	desktop.get_node("XRSystem").set_script(null)
	root.add_child(desktop)
	for i in 3:
		await process_frame
	assert(desktop.get_node("XRSystem/BodyPipeline").observation_timestamp_usec > 0)
	assert(desktop.get_node("PlayerAvatars").process_priority == -50)
	desktop.queue_free()
	await process_frame
	print("PASS frame stall smoke")
	quit()
