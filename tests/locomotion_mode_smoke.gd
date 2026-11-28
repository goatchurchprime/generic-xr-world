extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load("res://addons/xr-system/xr_system.tscn") as PackedScene
	var xr_system := packed.instantiate()
	var panel := xr_system.get_node("BaseXRPanel")
	var option := panel.get_node("Background/Margin/Rows/LocomotionOption") as OptionButton
	option.select(1)
	root.add_child(xr_system)
	await process_frame

	var old_flight := xr_system.get_node("XROrigin3D/MovementFlight") as XRToolsMovementFlight
	var fly := xr_system.get_node("XROrigin3D/MovementFly") as XRToolsMovementProvider

	assert(not old_flight.enabled)
	assert(fly.is_active)
	assert(not old_flight.is_active)
	option.select(0)
	await process_frame
	assert(not fly.is_active)

	xr_system.queue_free()
	await process_frame
	print("Locomotion mode smoke passed")
	quit()
