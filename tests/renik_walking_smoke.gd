extends SceneTree

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var networking := OS.get_cmdline_user_args().has("--networking")
	var path := "res://MainNetworking.tscn" if networking else "res://MainSolo.tscn"
	var main := (load(path) as PackedScene).instantiate()
	# Exercise RenIK even with a fresh profile, without writing user settings.
	var players := main.get_node("PlayerAvatars")
	if players._startup_scene.is_empty():
		players._startup_scene = players._TEST_KUN
	root.add_child(main)
	await process_frame
	var origin := main.get_node("XRSystem/XROrigin3D") as XROrigin3D
	var player: Node = main.get_node("PlayerAvatars").local_player
	var skin := player.get_node("Model/Armature/GeneralSkeleton") as Skeleton3D
	var solver: Node = player._solver
	if player.has_node("PlayerFrame") != networking or solver == null:
		_fail("Local player or network frame missing")
		return
	var pose := solver.get_node("CalculationSkeleton") as Skeleton3D
	var left := skin.find_bone("LeftFoot")
	var right := skin.find_bone("RightFoot")
	var lifted_left := false
	var lifted_right := false
	var start: Vector3 = player.global_position
	for frame in 120:
		origin.position.z -= 0.025
		await process_frame
		var difference := skin.get_bone_global_pose(left).origin.y - skin.get_bone_global_pose(right).origin.y
		lifted_left = lifted_left or difference > 0.02
		lifted_right = lifted_right or difference < -0.02
		for bone in [left, right, skin.find_bone("Head"), skin.find_bone("Hips")]:
			var actual := skin.global_transform * skin.get_bone_global_pose(bone)
			var solved := pose.global_transform * pose.get_bone_global_pose(bone + 1)
			if not actual.is_finite() or actual.origin.distance_to(solved.origin) > 0.001:
				_fail("Skin diverged from RenIK at " + skin.get_bone_name(bone))
				return
	if not lifted_left or not lifted_right or player.global_position.z > start.z - 2.0:
		_fail("Player root or alternating foot lift missing")
		return
	print("Direct RenIK walking passed ", path)
	quit(0)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
