extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load("res://addons/xr-system/base_xr_panel.tscn") as PackedScene
	var panel := packed.instantiate() as SubViewport
	root.add_child(panel)
	await process_frame

	assert(panel.is_in_group(&"xr_hand_panels"))
	var quality_option := panel.get_node("Background/Margin/Rows/QualityOption") as OptionButton
	var locomotion_option := panel.get_node("Background/Margin/Rows/LocomotionOption") as OptionButton
	assert(quality_option.item_count == 4)
	assert(locomotion_option.item_count == 2)
	assert(locomotion_option.selected == 1)
	quality_option.item_selected.emit(1)
	assert(is_equal_approx(root.scaling_3d_scale, 0.70))
	assert(root.msaa_3d == Viewport.MSAA_DISABLED)
	quality_option.item_selected.emit(2)
	assert(is_equal_approx(root.scaling_3d_scale, 0.85))
	assert(root.msaa_3d == Viewport.MSAA_2X)
	quality_option.item_selected.emit(0)

	panel.queue_free()
	await process_frame
	print("Base XR panel smoke passed")
	quit()
