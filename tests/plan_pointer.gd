extends "res://tests/communicator.gd"

func _run() -> void:
	create_timer(15).timeout.connect(func(): quit(1))
	var main = load("res://intercom/PairedDesktop.tscn").instantiate()
	root.add_child(main)
	var session = main.get_node("Intercom")
	var tablet = session.get_node("Tablet")
	var plan = session.get_node("%Plan").get_child(0)
	for i in 5: await process_frame
	session._set_maximized(false)
	for i in 4: await process_frame
	assert(not session.find_child("MouseTools"))
	var events := []
	plan.gui_input.connect(func(e):
		if e is InputEventMouseButton: events.append(e))
	var body = tablet.get_node("Pointer")
	var laser = main.get_node("XRSystem/XROrigin3D/XRController3D_right/FunctionPointer")
	var hit = tablet.to_global(Vector3.ZERO)
	for mode in ["release", "exit", "stow", "release"]:
		events.clear()
		XRToolsPointerEvent.entered(laser, body, hit)
		XRToolsPointerEvent.moved(laser, body, hit, hit)
		XRToolsPointerEvent.pressed(laser, body, hit)
		if mode == "release":
			XRToolsPointerEvent.released(laser, body, hit)
		if mode == "stow":
			tablet._toggle_tablet()
			assert(body._presses.is_empty())
			tablet._toggle_tablet()
		XRToolsPointerEvent.exited(laser, body, hit)
		assert(events.size() == 2 and events[0].pressed and not events[1].pressed)
		for event in events:
			assert(event.button_index == MOUSE_BUTTON_LEFT and not event.double_click)
		assert(events[1].button_mask == 0 and body._presses.is_empty())
		print("PASS ordinary tablet input, ", mode)
	quit()
