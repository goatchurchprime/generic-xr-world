extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load("res://addons/xr-system/base_xr_panel.tscn") as PackedScene
	var panel := packed.instantiate() as SubViewport
	root.add_child(panel)
	await process_frame

	assert(panel.is_in_group(&"xr_hand_panels"))
	assert(panel.get_node("Background/Margin/Rows/Stats/CPUValue") is Label)
	var quality_option := panel.get_node("Background/Margin/Rows/QualityOption") as OptionButton
	var foveation_option := panel.get_node("Background/Margin/Rows/FoveationOption") as OptionButton
	var locomotion_option := panel.get_node("Background/Margin/Rows/LocomotionOption") as OptionButton
	assert(quality_option.item_count == 4)
	assert(foveation_option.item_count == 4)
	assert(foveation_option.selected == 0)
	assert(root.vrs_mode == Viewport.VRS_DISABLED)
	assert(locomotion_option.item_count == 2)
	assert(locomotion_option.selected == 1)
	quality_option.item_selected.emit(1)
	assert(is_equal_approx(root.scaling_3d_scale, 0.70))
	assert(root.msaa_3d == Viewport.MSAA_DISABLED)
	quality_option.item_selected.emit(2)
	assert(is_equal_approx(root.scaling_3d_scale, 0.85))
	assert(root.msaa_3d == Viewport.MSAA_2X)
	quality_option.item_selected.emit(0)
	foveation_option.item_selected.emit(2)
	assert(root.vrs_mode == Viewport.VRS_XR)
	foveation_option.item_selected.emit(0)
	assert(root.vrs_mode == Viewport.VRS_DISABLED)

	panel.queue_free()
	await process_frame
	print("Base XR panel smoke passed")
	quit()
