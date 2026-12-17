extends Node


func _ready() -> void:
	var packed := load("res://addons/xr-system/xr_system.tscn") as PackedScene
	var xr_system := packed.instantiate()
	var panel := xr_system.get_node("BaseXRPanel")
	var option := panel.get_node("Background/Margin/Rows/LocomotionOption") as OptionButton
	assert(option.selected == 0)
	add_child(xr_system)

	var old_flight := xr_system.get_node("XROrigin3D/MovementFlight") as XRToolsMovementFlight
	var fly := xr_system.get_node("XROrigin3D/MovementFly") as XRToolsMovementProvider
	var direct := xr_system.get_node("XROrigin3D/XRController3D_left/MovementDirect") as XRToolsMovementDirect
	var jump := xr_system.get_node("XROrigin3D/XRController3D_right/MovementJump") as XRToolsMovementJump
	var player_body := xr_system.get_node("XROrigin3D/PlayerBody") as XRToolsPlayerBody

	assert(not old_flight.enabled)
	assert(not old_flight.is_active)
	assert(not player_body.player_calibrate_height)
	assert(not fly.enabled)
	assert(not fly.is_active)
	assert(direct.enabled)
	assert(jump.enabled)
	await get_tree().process_frame
	player_body.velocity = Vector3(1.0, -10.0, 1.0)
	option.select(1)
	await get_tree().process_frame
	await get_tree().process_frame
	assert(fly.enabled)
	assert(fly.is_active)
	assert(not direct.enabled)
	assert(not jump.enabled)
	assert(player_body.velocity.is_zero_approx())
	await get_tree().physics_frame
	var fly_start_height: float = xr_system.origin.global_position.y
	await get_tree().physics_frame
	await get_tree().physics_frame
	assert(is_equal_approx(xr_system.origin.global_position.y, fly_start_height))
	player_body.velocity = Vector3(1.0, -10.0, 1.0)
	option.select(0)
	await get_tree().process_frame
	await get_tree().process_frame
	assert(not fly.enabled)
	assert(not fly.is_active)
	assert(direct.enabled)
	assert(jump.enabled)

	print("Locomotion mode runtime smoke passed")
	get_tree().quit()
