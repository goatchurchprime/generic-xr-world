extends SceneTree


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var main := (load("res://MainNetworking.tscn") as PackedScene).instantiate()
	var players := main.get_node("PlayerAvatars")
	var args := OS.get_cmdline_user_args()
	players._startup_scene = args[0] if args else players._TEST_KUN
	root.add_child(main)
	for i in 12:
		await process_frame
	var player: Node3D = players.local_player
	var sender := player.get_node("PlayerFrame")
	sender.minframeseconds = 0.0
	await sender.PlayerConnections._on_Doppelganger_toggled(true)
	var double: Node3D = sender.doppelgangernode
	var pipeline: Node = players.body_pipeline
	pipeline.set_process(false)
	var inputs = pipeline._tracking
	var reset := main.get_node("XRSystem/BaseXRPanel/Background/Margin/Rows/ResetRenIK")
	var origin := main.get_node("XRSystem/XROrigin3D") as Node3D
	var world_scale := XRServer.world_scale
	var skin: Skeleton3D = player._skeleton
	var finger := skin.find_bone("LeftIndexProximal")
	var finger_offset := skin.get_bone_pose_position(finger)
	var eyes: Array[int] = []
	for index in skin.get_bone_count():
		if "eye" in skin.get_bone_name(index).to_lower():
			eyes.append(index)
	if eyes.size() != 2:
		return _fail("Expected two eye pivots in this test rig")
	var rest_centre := (skin.get_bone_global_rest(eyes[0]).origin + skin.get_bone_global_rest(eyes[1]).origin) * 0.5
	var rest_height := rest_centre.y
	var head_rest := skin.get_bone_global_rest(skin.find_bone("Head"))
	var head_to_eye := head_rest.affine_inverse() * rest_centre
	for height in [1.28, 1.60, 1.70, 1.80, 1.76, 1.76]:
		inputs._view = Transform3D(Basis.IDENTITY, Vector3(0, height, 0))
		var before := origin.global_transform
		reset.pressed.emit()
		for i in 20:
			await process_frame
		if XRServer.world_scale != world_scale or not origin.global_transform.is_equal_approx(before):
			return _fail("Height fit changed playspace")
		var rig := player._solver.get_node("CalculationSkeleton") as Skeleton3D
		var fit: float = height / rest_height
		var rig_head := rig.get_bone_global_rest(rig.find_bone("Head"))
		if not is_equal_approx(rig_head.origin.y + (rest_height - head_rest.origin.y) * fit, height):
			return _fail("Solver measured the wrong standing eye height")
		var view: Transform3D = before * inputs._view
		var target: Transform3D = rig.get_node("HeadGoal").global_transform
		if (target * (head_to_eye * fit)).distance_to(view.origin) > 0.0001:
			return _fail("Head goal does not place the eyes at the camera")
		var centre := (skin.get_bone_global_pose(eyes[0]).origin + skin.get_bone_global_pose(eyes[1]).origin) * 0.5
		var error := view.affine_inverse() * (skin.global_transform * centre)
		print("Eye offset in camera axes at ", height, " m: ", error * 1000.0, " mm")
		if not error.is_finite() or absf(error.y) > 0.025 or error.length() > 0.055:
			return _fail("Standing eye alignment outside measured RenIK range")
		for avatar: Node3D in [player, double]:
			var model := avatar.get_node("Model") as Node3D
			if not model.scale.is_equal_approx(Vector3.ONE * fit):
				return _fail("Wrong model scale on " + avatar.name)
			var skeleton: Skeleton3D = avatar._skeleton
			if not (skeleton.get_bone_pose_position(finger) * fit).is_equal_approx(finger_offset):
				return _fail("Finger dimensions changed on " + avatar.name)
			for bone in skin.get_bone_count():
				if skin.get_bone_name(bone) == &"Hips":
					continue # Live pose, subject to playback delay.
				if not skeleton.get_bone_pose_position(bone).is_equal_approx(skin.get_bone_pose_position(bone)):
					return _fail("Remote dimensions differ at " + skin.get_bone_name(bone))
		for name in ["Head", "Hips", "LeftHand", "LeftFoot", "RightFoot"]:
			var actual := skin.global_transform * skin.get_bone_global_pose(skin.find_bone(name))
			var solved := rig.global_transform * rig.get_bone_global_pose(rig.find_bone(name))
			if actual.origin.distance_to(solved.origin) > 0.001:
				return _fail("Scaled skin diverged at " + name + " by " + str(actual.origin - solved.origin))
	var previous: Dictionary = player.PF_getavatarconfiguration(false)
	inputs._view = null
	reset.pressed.emit()
	if player.PF_getavatarconfiguration(false) != previous or not is_equal_approx(
			player.get_node("Model").scale.y, 1.76 / rest_height):
		return _fail("Missing head tracking lost the previous fit")
	print("Standing height and live doppelganger dimensions passed ", player.scene_file_path)
	quit(0)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
