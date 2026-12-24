extends SceneTree

func _initialize() -> void:
	_run.call_deferred()

func _click(at: Vector2, button: MouseButton, pressed := true, double := false) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.position = at
	event.pressed = pressed
	event.double_click = double
	root.push_input(event, true)

func _run() -> void:
	var main := (load("res://IntercomDesktop.tscn") as PackedScene).instantiate()
	root.add_child(main)
	for i in 8:
		await process_frame
	var map: Camera3D = main.get_node("%Overhead")
	var camera: Camera3D = main.get_node("%Camera")
	var initial := camera.global_transform
	var start := map.position
	var size_before := map.size
	var point := Vector2(180, 260)
	_click(point, MOUSE_BUTTON_LEFT)
	var drag := InputEventMouseMotion.new()
	drag.relative = Vector2(45, 20)
	drag.position = point + drag.relative
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(drag, true)
	_click(drag.position, MOUSE_BUTTON_LEFT, false)
	_click(point, MOUSE_BUTTON_WHEEL_UP)
	await process_frame
	var moved := map.position != start and map.size < size_before and camera.global_transform == initial
	var window: Window = main.get_node("%IntercomWindow")
	var original := window.size
	var enlarged := false
	for i in 2:
		var centre := Vector2(window.position + window.size / 2)
		_click(centre, MOUSE_BUTTON_LEFT, true, true)
		_click(centre, MOUSE_BUTTON_LEFT, false)
		for frame in 4:
			await process_frame
		if i == 0:
			var viewport: SubViewport = main.get_node("%View")
			enlarged = viewport.size.x > original.x and absf(viewport.size.aspect() - 16.0 / 9.0) < 0.01
	main.get_node("%Network").pressed.emit()
	await process_frame
	var panel: Window = main.get_node("%NetworkWindow")
	print("Plan moved independently ", moved, ", enlarged 16:9 ", enlarged, ", restored ", window.size == original, ", network ", panel.visible)
	quit(int(not (moved and enlarged and window.size == original and panel.visible)))
