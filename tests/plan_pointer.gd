extends "res://tests/communicator.gd"

class Keys extends Node:
	var escapes := 0

	func _unhandled_key_input(event: InputEvent) -> void:
		if event.keycode == KEY_ESCAPE and event.pressed:
			escapes += 1

func _run() -> void:
	create_timer(15).timeout.connect(func(): quit(1))
	var main = load("res://intercom/PairedDesktop.tscn").instantiate()
	root.add_child(main)
	var session = main.get_node("Intercom")
	var tablet = session.get_node("Tablet")
	var tools = session.get_node("%MouseTools")
	var plan = session.get_node("%Plan").get_child(0)
	for i in 5: await process_frame
	assert(not tools.visible)
	session._set_maximized(false)
	for i in 4: await process_frame
	assert(tools.visible and tools.get_global_rect().end.x < 1152)
	var events := []
	plan.gui_input.connect(func(e):
		if e is InputEventMouse: events.append(e))
	var body = tablet.get_node("Pointer")
	var laser = main.get_node("XRSystem/XROrigin3D/XRController3D_right/FunctionPointer")
	for name in ["Ctrl", "Shift", "Right"]:
		await _point(tablet, tools.get_node(name))
		assert(tools.get_node(name).button_pressed)
	var hit = tablet.to_global(Vector3.ZERO)
	var end = tablet.to_global(Vector3(0.05, -0.05, 0))
	XRToolsPointerEvent.entered(laser, body, hit)
	XRToolsPointerEvent.moved(laser, body, hit, hit)
	events.clear()
	XRToolsPointerEvent.pressed(laser, body, hit)
	XRToolsPointerEvent.moved(laser, body, end, hit)
	XRToolsPointerEvent.released(laser, body, end)
	XRToolsPointerEvent.exited(laser, body, end)
	assert(events.size() == 3)
	for e in events: assert(e.ctrl_pressed and e.shift_pressed)
	assert(events[0].button_index == MOUSE_BUTTON_RIGHT and events[1].button_mask == MOUSE_BUTTON_MASK_RIGHT)
	assert(events[2].button_index == MOUSE_BUTTON_RIGHT and not events[2].pressed and events[2].button_mask == 0)
	for button in tools.get_children(): assert(not button.button_pressed)
	print("PASS combined modifiers, drag and release")
	for name in ["Double", "Pan", "ZoomIn", "ZoomOut", ""]:
		if name: await _point(tablet, tools.get_node(name))
		events.clear()
		await _point(tablet, plan)
		var buttons = events.filter(func(e): return e is InputEventMouseButton)
		assert(buttons.size() == 2 and buttons[0].pressed and not buttons[1].pressed)
		assert(buttons[0].double_click == (name == "Double"))
		assert(buttons[0].button_index == {"Pan":3, "ZoomIn":4, "ZoomOut":5}.get(name, 1))
		print("PASS gesture ", name if name else "ordinary left click")
	var tree := Tree.new()
	plan.add_child(tree)
	tree.hide_root = true
	tree.size = Vector2(300, 170)
	var parent := tree.create_item()
	var target := tree.create_item(parent)
	target.set_text(0, "First")
	tree.create_item(parent).select(0)
	var activated := []
	tree.item_activated.connect(func(): activated.append(tree.get_selected()))
	await _point(tablet, tools.get_node("Double"))
	var row_hit = tree.get_global_rect().position + tree.get_item_area_rect(target, 0).get_center()
	var uv = row_hit / body.viewport_size - Vector2(0.5, 0.5)
	hit = tablet.to_global(Vector3(uv.x * body.screen_size.x, -uv.y * body.screen_size.y, 0))
	XRToolsPointerEvent.entered(laser, body, hit)
	XRToolsPointerEvent.moved(laser, body, hit, hit)
	XRToolsPointerEvent.pressed(laser, body, hit)
	XRToolsPointerEvent.released(laser, body, hit)
	XRToolsPointerEvent.exited(laser, body, hit)
	assert(activated == [target])
	print("PASS activate the pointed Tree row")
	var keys := Keys.new()
	plan.add_child(keys)
	await _point(tablet, tools.get_node("Ctrl"))
	await _point(tablet, tools.get_node("Esc"))
	assert(not tools.get_node("Ctrl").button_pressed and keys.escapes == 0)
	await _point(tablet, tools.get_node("Esc"))
	await process_frame
	assert(keys.escapes == 1)
	await _point(tablet, tools.get_node("Pan"))
	session._open(&"Call")
	assert(not tools.visible and not tools.get_node("Pan").button_pressed)
	session._open(&"Plan")
	await _point(tablet, tools.get_node("Shift"))
	tablet._toggle_tablet()
	assert(not tools.visible and not tools.get_node("Shift").button_pressed)
	print("PASS cancel, switch and stow")
	quit()
