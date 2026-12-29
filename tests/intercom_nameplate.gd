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
	var avatar := (load("res://addons/xr-system/players/three_point_player.tscn") as PackedScene).instantiate()
	main.get_node("PlayerAvatars").add_child(avatar)
	var label := avatar.find_child("NameplateLabel3D", true, false) as Label3D
	assert(label.font is FontFile and label.font.generate_mipmaps)
	assert(label.get_node("FallbackDot").font == label.font)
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
			avatar.get_node("HeadCam").scale = Vector3.ONE * factor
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
				if factor == 1.0 and distance in [30, 1]:
					var dot := label.get_node("FallbackDot") as Label3D
					dot.show()
					for i in 2:
						await RenderingServer.frame_post_draw
					var marked := view.get_texture().get_image().get_used_rect()
					var marked_map := plan.get_texture().get_image().get_used_rect()
					dot.hide()
					if marked.position != rect.position or marked.end.x <= rect.end.x \
							or marked_map.position != map_rect.position or marked_map.end.x <= map_rect.end.x:
						push_error("Fallback dot must extend only the right edge in both views")
						quit(1)
						return
	# Model an eye projection with a small translation along the depth axis.
	# This is a single-view test process. Only change its in-memory shader.
	var shader := load("res://addons/xr-system/players/nameplate.gdshader") as Shader
	var original := shader.code
	shader.code = original.replace("IS_MULTIVIEW", "true").replace(
		"void vertex() {", "void vertex() {\n PROJECTION_MATRIX[3][3] += 0.003;")
	var widths: Array[int] = []
	for depth in [10, 30, 100]:
		camera.global_position = label.global_position + camera.global_basis.z * depth
		for i in 3:
			await RenderingServer.frame_post_draw
		widths.append(view.get_texture().get_image().get_used_rect().size.x)
	shader.code = original
	if widths.min() < 8 or widths.max() - widths.min() > 2:
		push_error("Stereo nameplate widths changed with distance: %s" % [widths])
		quit(1)
		return
	print("PASS nameplate distance, zoom, calibration, fallback dot, rename and stereo widths ", widths)
	main.queue_free()
	await process_frame
	await process_frame
	quit()

func _projected_width(camera: Camera3D, label: Label3D) -> float:
	var origin := label.global_position
	return camera.unproject_position(origin).distance_to(
		camera.unproject_position(origin + camera.global_basis.x * 0.20))
