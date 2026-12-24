extends SceneTree

# Use a graphical renderer. Compare alpha bounds in the actual drone viewport.
func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Nameplate measurement requires a graphical renderer")
		quit(1)
		return
	var main := (load("res://IntercomDesktop.tscn") as PackedScene).instantiate()
	root.add_child(main)
	var camera := main.get_node("%Camera") as Camera3D
	var view := camera.get_viewport()
	view.transparent_bg = true
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color.TRANSPARENT
	camera.environment = environment
	var avatar := (load("res://avatars/public/talivali/avatar.tscn") as PackedScene).instantiate()
	main.get_node("PlayerAvatars").add_child(avatar)
	var label := avatar.find_child("NameplateLabel3D", true, false) as Label3D
	label.layers = 1 << 15
	camera.cull_mask = label.layers
	var reference := Vector2i.ZERO
	for factor in [1.0, 0.65, 1.35]:
		avatar.get_node("Model").scale = Vector3.ONE * factor
		for distance in [1, 3, 10, 30]:
			for i in 2:
				await process_frame
			camera.global_position = label.global_position + camera.global_basis.z * distance
			for i in 2:
				await RenderingServer.frame_post_draw
			var size := view.get_texture().get_image().get_used_rect().size
			if reference == Vector2i.ZERO:
				reference = size
			if size.x < 5 or size.y < 5 or size.x >= view.size.x \
					or absi(size.x - reference.x) > 1 or absi(size.y - reference.y) > 1:
				push_error("Unexpected label %s at %sm and scale %s" % [size, distance, factor])
				quit(1)
				return
	print("PASS nameplate ", reference, " at all 12 distances and scales")
	quit()
