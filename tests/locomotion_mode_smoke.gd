extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load("res://addons/xr-system/xr_system.tscn") as PackedScene
	var xr_system := packed.instantiate()
	var panel := xr_system.get_node("BaseXRPanel")
	var option := panel.get_node("Background/Margin/Rows/LocomotionOption") as OptionButton
	assert(option.selected == 0)
	root.add_child(xr_system)

	var old_flight := xr_system.get_node("XROrigin3D/MovementFlight")
	var fly := xr_system.get_node("XROrigin3D/MovementFly")
	var direct := xr_system.get_node("XROrigin3D/XRController3D_left/MovementDirect")
	var jump := xr_system.get_node("XROrigin3D/XRController3D_right/MovementJump")
	var player_body := xr_system.get_node("XROrigin3D/PlayerBody")

	assert(not old_flight.enabled)
	assert(not old_flight.is_active)
	assert(not player_body.player_calibrate_height)
	assert(not fly.enabled)
	assert(not fly.is_active)
	assert(direct.enabled)
	assert(jump.enabled)
	await process_frame
	player_body.velocity = Vector3(1.0, -10.0, 1.0)
	option.select(1)
	await process_frame
	assert(fly.enabled)
	assert(fly.is_active)
	assert(not direct.enabled)
	assert(not jump.enabled)
	assert(player_body.velocity.is_zero_approx())
	player_body.velocity = Vector3(1.0, -10.0, 1.0)
	option.select(0)
	await process_frame
	assert(not fly.enabled)
	assert(not fly.is_active)
	assert(direct.enabled)
	assert(jump.enabled)

	xr_system.queue_free()
	await process_frame
	print("Locomotion mode smoke passed")
	quit()
