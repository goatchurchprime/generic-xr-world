extends SceneTree


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var main := (load("res://MainSolo.tscn") as PackedScene).instantiate()
	var players := main.get_node("PlayerAvatars")
	var args := OS.get_cmdline_user_args()
	players._startup_scene = args[0] if args else players._TEST_KUN
	root.add_child(main)
	for i in 12:
		await process_frame
	players.body_pipeline.set_process(false)
	players.set_process(false)
	var xr := main.get_node("XRSystem")
	var player: Node = players.local_player
	var skin: Skeleton3D = player._skeleton
	var hips := skin.find_bone("Hips")
	var head := skin.find_bone("Head")
	var inputs = player._inputs
	var placement: Node = player._solver.get_node("CalculationSkeleton/Placement")
	var walking := _settings(placement)
	xr._set_fly_mode(true)
	xr.origin.position = Vector3(0, 10, 0)
	inputs._view = Transform3D(Basis.IDENTITY, Vector3(0, 1.7, 0))
	player.PF_processlocalavatarposition(1.0 / 60.0)
	if _settings(placement) == walking:
		return _fail("Flight placement missing on takeoff")
	# Replacing the solver during flight must retain upright placement.
	player._reset_renik()
	placement = player._solver.get_node("CalculationSkeleton/Placement")
	var max_roll := 0.0
	var max_lean := 0.0
	for segment in [Vector2(20, 0), Vector2(-20, 0), Vector2(0, 35), Vector2(100, -35)]:
		inputs._view.basis = Basis(Vector3.BACK, deg_to_rad(segment.y))
		for i in 20:
			xr.origin.position.x += segment.x / 60.0
			player.PF_processlocalavatarposition(1.0 / 60.0)
			var hip_pose := skin.global_transform * skin.get_bone_global_pose(hips)
			var head_pose := skin.global_transform * skin.get_bone_global_pose(head)
			var spine := hip_pose.origin.direction_to(head_pose.origin)
			max_roll = maxf(max_roll, absf(rad_to_deg(asin(hip_pose.basis.y.normalized().x))))
			max_lean = maxf(max_lean, absf(rad_to_deg(asin(spine.x))))
			if not hip_pose.is_finite() or not head_pose.is_finite() or max_roll > 1.0 or max_lean > 2.0:
				return _fail("Flight roll %.2f, lean %.2f" % [max_roll, max_lean])
			if head_pose.basis.y.normalized().angle_to(inputs._view.basis.y) > deg_to_rad(0.1):
				return _fail("Flight cancelled tracked head rotation")
	xr._set_fly_mode(false)
	player.PF_processlocalavatarposition(1.0 / 60.0)
	if _settings(placement) != walking:
		return _fail("Walking settings were not restored")
	print("Flight passed ", player.scene_file_path, " max hip roll %.3f, spine lean %.3f" % [max_roll, max_lean])
	quit(0)


func _settings(placement: Node) -> Array:
	return [placement.dangle_follow_head, placement.dangle_stiffness, placement.hip_follow_head_influence]


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
