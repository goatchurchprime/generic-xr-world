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
	var export_button := panel.get_node(
		"Background/Margin/Rows/ExportXRBodyButton") as Button
	assert(quality_option.item_count == 4)
	assert(foveation_option.item_count == 4)
	assert(foveation_option.selected == 0)
	assert(root.vrs_mode == Viewport.VRS_DISABLED)
	assert(locomotion_option.item_count == 2)
	assert(locomotion_option.selected == 0)
	assert(export_button.text == "Export current observed XRBody")
	var body := XRBodyTracker.new()
	body.set_has_tracking_data(true)
	body.set_joint_flags(XRBodyTracker.JOINT_HIPS, 0)
	body.set_joint_flags(XRBodyTracker.JOINT_ROOT, 0x0f)
	body.set_joint_transform(
		XRBodyTracker.JOINT_ROOT,
		Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 0.25))
	)
	var fixture: Dictionary = panel.call(
		"_xrbody_fixture", body, "smoke", "2000-01-01T00-00-00"
	)
	assert(fixture["schema"] == "genericxr.xrbody_frame")
	assert(fixture["completion_required"] == true)
	var exported_root := false
	for joint: Dictionary in fixture["joints"]:
		if int(joint["joint"]) == XRBodyTracker.JOINT_ROOT:
			exported_root = joint["name"] == "ROOT"
	assert(exported_root)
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
