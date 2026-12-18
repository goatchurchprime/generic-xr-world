extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load("res://MainSolo.tscn") as PackedScene
	var main := packed.instantiate()
	# Exercise RenIK even with a fresh profile, without writing user settings.
	var players := main.get_node("PlayerAvatars")
	if players._startup_scene.is_empty():
		players._startup_scene = players._TEST_KUN
	root.add_child(main)
	for unused_frame in 3:
		await process_frame

	var simulator := main.get_node("XRSystem/XROrigin3D/XRSimulator")
	if not simulator.get("enabled"):
		push_error("XRSimulator was not enabled after OpenXR initialization failed")
		quit(1)
		return

	var pipeline := main.get_node("XRSystem/BodyPipeline")
	var body: XRBodyTracker = pipeline.get("observed_body")
	var required_joints := [XRBodyTracker.JOINT_HEAD, XRBodyTracker.JOINT_LEFT_WRIST,
		XRBodyTracker.JOINT_RIGHT_WRIST]
	for joint: int in required_joints:
		if not int(body.get_joint_flags(joint)) & XRBodyTracker.JOINT_FLAG_POSITION_VALID:
			push_error("XRSimulator observation did not populate body joint %d" % joint)
			quit(1)
			return
	var valid_joint_count := 0
	for joint in range(XRBodyTracker.JOINT_MAX):
		if int(body.get_joint_flags(joint)) & XRBodyTracker.JOINT_FLAG_POSITION_VALID:
			valid_joint_count += 1
	if valid_joint_count != 52:
		push_error("XRSimulator body has %d valid joints instead of 52" % valid_joint_count)
		quit(1)
		return
	var auxiliary: Dictionary = pipeline.get("auxiliary_observations")
	if auxiliary.get("left_controller", {}).get("attachment") != "controller_grip_proxy":
		push_error("XRSimulator controller observation is not identified as a grip proxy")
		quit(1)
		return

	var observed_left_wrist := body.get_joint_transform(XRBodyTracker.JOINT_LEFT_WRIST)
	var body_view := main.get_node("XRSystem/XROrigin3D/BodyDebugViews/ObservedBody")
	var left_hand_marker := body_view.get_node("Markers/LEFT_WRIST") as MeshInstance3D
	if not left_hand_marker.transform.is_equal_approx(observed_left_wrist):
		push_error("XRBodyStickView did not apply the updated hand transform")
		quit(1)
		return
	if left_hand_marker.mesh.get_surface_count() != 6:
		push_error("XRBodyStickView joint marker is not a six-face convention cube")
		quit(1)
		return
	if not left_hand_marker.transform.basis.get_scale().is_equal_approx(Vector3.ONE):
		push_error("XRBodyStickView marker transform contains mesh sizing scale")
		quit(1)
		return
	var finger_stick := body_view.get_node(
		"Markers/LEFT_INDEX_FINGER_PHALANX_PROXIMAL/LEFT_INDEX_FINGER_PHALANX_PROXIMAL_to_LEFT_INDEX_FINGER_PHALANX_INTERMEDIATE"
	) as MeshInstance3D
	var expected_finger_length := body.get_joint_transform(
		XRBodyTracker.JOINT_LEFT_INDEX_FINGER_PHALANX_PROXIMAL
	).origin.distance_to(
		body.get_joint_transform(XRBodyTracker.JOINT_LEFT_INDEX_FINGER_PHALANX_INTERMEDIATE).origin
	)
	if not finger_stick.transform.basis.get_scale().is_equal_approx(Vector3.ONE) \
		or not is_equal_approx((finger_stick.mesh as BoxMesh).size.y, expected_finger_length):
		push_error("XRBodyStickView link length is not represented by its BoxMesh")
		quit(1)
		return
	if not finger_stick.transform.basis.is_equal_approx(Basis.IDENTITY):
		push_error("XRBodyStickView chain link adds a basis below its source joint")
		quit(1)
		return

	var local_player: Node = main.get_node("PlayerAvatars").local_player
	var solver: Node = local_player._solver
	var pose := solver.get_node("CalculationSkeleton") as Skeleton3D
	var skin := local_player.get_node("Model/Armature/GeneralSkeleton") as Skeleton3D
	for bone in ["Hips", "Head", "LeftHand", "RightHand", "LeftFoot", "RightFoot"]:
		var solved := pose.global_transform * pose.get_bone_global_pose(pose.find_bone(bone))
		var actual := skin.global_transform * skin.get_bone_global_pose(skin.find_bone(bone))
		if not actual.is_finite() or actual.origin.distance_to(solved.origin) > 0.001:
			push_error("Direct RenIK pose mismatch at " + bone)
			quit(1)
			return
	var finger := skin.find_bone("LeftIndexProximal")
	var relative := observed_left_wrist.basis.inverse() * body.get_joint_transform(
		XRBodyTracker.JOINT_LEFT_INDEX_FINGER_PHALANX_PROXIMAL).basis
	if not Basis(skin.get_bone_pose_rotation(finger)).is_equal_approx(relative):
		push_error("Observed finger orientation did not reach the skin")
		quit(1)
		return
	var config: Dictionary = local_player.PF_getavatarconfiguration(false)
	var remote := (load(local_player.scene_file_path) as PackedScene).instantiate()
	root.add_child(remote)
	remote.PF_applyavatarconfiguration(config)
	var remote_skin := remote.get_node("Model/Armature/GeneralSkeleton") as Skeleton3D
	# Abrupt grip changes reveal a one-frame lag that a held pose cannot.
	var origin := main.get_node("XRSystem/XROrigin3D") as XROrigin3D
	for side in ["Left", "Right"]:
		var hand := origin.get_node("XRController3D_" + side.to_lower() + "/" + side + "Hand")
		var source := hand.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
		var index := source.find_bone("Index_Distal_" + side.left(1))
		var joint := XRBodyTracker.JOINT_LEFT_INDEX_FINGER_PHALANX_DISTAL if side == "Left" else XRBodyTracker.JOINT_RIGHT_INDEX_FINGER_PHALANX_DISTAL
		var open := body.get_joint_transform(joint).origin
		for amount in [1.0, 0.0]:
			hand.force_grip_trigger(amount, amount)
			await process_frame
			var live := source.global_transform * source.get_bone_global_pose(index)
			var sampled := origin.global_transform * body.get_joint_transform(joint)
			if sampled.origin.distance_to(live.origin) > 0.0001 or (
					amount == 1.0 and open.distance_to(body.get_joint_transform(joint).origin) < 0.01):
				push_error(side + " finger sample did not match the current XR Tools animation")
				quit(1)
				return
			var wrist_joint := XRBodyTracker.JOINT_LEFT_WRIST if side == "Left" else XRBodyTracker.JOINT_RIGHT_WRIST
			var wrist := skin.find_bone(side + "Hand")
			var wrist_inverse := skin.get_bone_global_pose(wrist).affine_inverse()
			var input_inverse := body.get_joint_transform(wrist_joint).affine_inverse()
			var count := 0
			var has_ring := skin.find_bone(side + "RingProximal") != -1
			for suffix: String in local_player._FINGERS:
				var name: String = side + suffix
				var id: int = wrist_joint - XRHandTracker.HAND_JOINT_WRIST + local_player._FINGERS[suffix]
				if not has_ring and String(name).begins_with(side + "Ring"):
					continue
				var bone := skin.find_bone(name)
				var expected := input_inverse * body.get_joint_transform(id)
				var actual := wrist_inverse * skin.get_bone_global_pose(bone)
				if actual.origin.distance_to(expected.origin) > 0.0001 or not remote_skin.get_bone_pose_position(bone).is_equal_approx(skin.get_bone_pose_position(bone)):
					push_error("Finger fit or remote configuration mismatch at " + name)
					quit(1)
					return
				count += 1
			if count != (15 if has_ring else 12) or not skin.get_bone_pose_position(wrist).is_equal_approx(skin.get_bone_rest(wrist).origin):
				push_error("Finger coverage or arm length changed")
				quit(1)
				return
		hand.force_grip_trigger()
	var cleared := config.duplicate(true)
	cleared.bone_positions.clear()
	remote.PF_applyavatarconfiguration(cleared)
	if not remote_skin.get_bone_pose_position(finger).is_equal_approx(remote_skin.get_bone_rest(finger).origin):
		push_error("Omitted finger override did not return to rest")
		quit(1)
		return
	remote.free()
	var button := main.get_node("XRSystem/BaseXRPanel/Background/Margin/Rows/ResetRenIK")
	button.pressed.emit()
	if is_instance_valid(solver) or local_player._solver == null:
		push_error("Reset did not replace the local solver")
		quit(1)
		return
	await process_frame
	if not local_player._solver.get_node("CalculationSkeleton/Placement").target_hip_is_valid:
		push_error("New solver did not resume placement")
		quit(1)
		return
	var fitted: Dictionary = local_player.PF_getavatarconfiguration(true)
	var head_height := body.get_joint_transform(XRBodyTracker.JOINT_HEAD).origin.y
	var expected_scale := head_height / skin.get_bone_global_rest(skin.find_bone("Head")).origin.y
	if not is_equal_approx(fitted.body_scale, expected_scale):
		push_error("Panel reset did not fit standing height")
		quit(1)
		return
	button.pressed.emit()
	if local_player.PF_getavatarconfiguration(true) != null:
		push_error("Unnecessary finger refit during animation or reset")
		quit(1)
		return
	print("Desktop XRSimulator direct RenIK pose, finger dimensions, remote configuration and reset passed")
	quit(0)
