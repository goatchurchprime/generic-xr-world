extends SceneTree

# Use a graphical renderer. Compare alpha bounds in the drone and map viewports.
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
	var overhead := main.get_node("%Overhead") as Camera3D
	var plan := overhead.get_viewport()
	plan.transparent_bg = true
	overhead.environment = environment
	overhead.cull_mask = label.layers
	for player_name in ["Alex", "Alexandra"]:
		label.text = player_name
		# TunnelXR uses a larger offset in the cave intercom.
		label.offset.y = 96.0 if player_name == "Alexandra" else 36.0
		var reference := Vector2i.ZERO
		for factor in [1.0, 0.65, 1.35]:
			avatar.get_node("Model").scale = Vector3.ONE * factor
			for distance in [30, 10, 1, 0.5]:
				for i in 2:
					await process_frame
				camera.global_position = label.global_position + camera.global_basis.z * distance
				overhead.global_position = label.global_position + overhead.global_basis.z * 10
				overhead.size = 0.8 if distance == 30 else 5.0
				for i in 2:
					await RenderingServer.frame_post_draw
				var rect := view.get_texture().get_image().get_used_rect()
				var size := rect.size
				var map_rect := plan.get_texture().get_image().get_used_rect()
				var map_size := map_rect.size
				if reference == Vector2i.ZERO:
					reference = size
				# Glyph bearings, the outline and pixel rounding affect the ink bounds.
				var expected := maxf(reference.x, _projected_width(camera, label))
				var corners := label.generate_triangle_mesh().get_faces()
				var map_expected := maxf(plan.size.y * 0.5 * corners[0].distance_to(corners[1]),
					_projected_width(overhead, label))
				var anchor := label.global_position + camera.global_basis.y * corners[0].y
				var map_anchor := label.global_position + overhead.global_basis.y * corners[0].y
				# The ink can end slightly above the bottom of the line box.
				var gap := camera.unproject_position(anchor).y - rect.end.y
				var map_gap := overhead.unproject_position(map_anchor).y - map_rect.end.y
				if absf(gap) > 1 + size.y * 0.3 or absf(map_gap) > 1 + map_size.y * 0.3:
					push_error("Nameplate drifted from its anchor by %s / %s px" % [gap, map_gap])
					quit(1)
					return
				if reference.y < 5 or absf(size.x - expected) > 2 + expected * 0.10 \
						or absf(map_size.x - map_expected) > 2 + map_expected * 0.10 \
						or (distance >= 10 and (size - reference).length() > 1.5):
					push_error("%s at %sm scale %s: drone %s expected %s, map %s expected %s" % [
						player_name, distance, factor, size, expected, map_size, map_expected])
					quit(1)
					return
	print("PASS nameplate distance, zoom, calibration and rename in both views")
	main.queue_free()
	await process_frame
	await process_frame
	quit()

func _projected_width(camera: Camera3D, label: Label3D) -> float:
	var origin := label.global_position
	return camera.unproject_position(origin).distance_to(
		camera.unproject_position(origin + camera.global_basis.x * 0.20))
