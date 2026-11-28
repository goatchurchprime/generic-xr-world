extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load("res://addons/xr-system/xr_system.tscn") as PackedScene
	var xr_system := packed.instantiate()
	root.add_child(xr_system)
	await process_frame

	var panel := xr_system.get_node("BaseXRPanel")
	var option := panel.get_node("Background/Margin/Rows/LocomotionOption") as OptionButton
	var old_flight := xr_system.get_node("XROrigin3D/MovementFlight") as XRToolsMovementFlight
	var fly := xr_system.get_node("XROrigin3D/MovementFly") as XRToolsMovementProvider

	assert(not old_flight.enabled)
	assert(not fly.is_active)
	option.item_selected.emit(1)
	assert(fly.is_active)
	assert(not old_flight.is_active)
	option.item_selected.emit(0)
	assert(not fly.is_active)

	xr_system.queue_free()
	await process_frame
	print("Locomotion mode smoke passed")
	quit()
