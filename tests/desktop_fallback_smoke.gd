extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load("res://MainSolo.tscn") as PackedScene
	var main := packed.instantiate()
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
	if valid_joint_count != 51:
		push_error("XRSimulator body has %d valid joints instead of 51" % valid_joint_count)
		quit(1)
		return
	var auxiliary: Dictionary = pipeline.get("auxiliary_observations")
	if auxiliary.get("left_controller", {}).get("attachment") != "controller_grip_proxy":
		push_error("XRSimulator controller observation is not identified as a grip proxy")
		quit(1)
		return

	var observed_left_wrist := body.get_joint_transform(XRBodyTracker.JOINT_LEFT_WRIST)
	var body_view := main.get_node("XRSystem/XROrigin3D/BodyDebugViews/ObservedBody")
	var left_hand_marker := body_view.get_child(XRBodyTracker.JOINT_LEFT_WRIST) as MeshInstance3D
	if not left_hand_marker.transform.is_equal_approx(observed_left_wrist):
		push_error("XRBodyStickView did not apply the updated hand transform")
		quit(1)
		return
	if not left_hand_marker.mesh is BoxMesh:
		push_error("XRBodyStickView joint marker is not an oriented BoxMesh")
		quit(1)
		return

	var local_player := main.get_node("PlayerAvatars/ThreePointPlayer")
	var human_body: XRBodyTracker = pipeline.get("human_body")
	if not local_player.get_node("HeadCam").transform.is_equal_approx(
			human_body.get_joint_transform(XRBodyTracker.JOINT_HEAD)):
		push_error("PlayerAvatars did not apply the pushed XR Human head")
		quit(1)
		return
	var avatar_hand := local_player.get_node("hand_l") as Node3D
	var avatar_skeleton := avatar_hand.get_node("Armature/Skeleton3D") as Skeleton3D
	var avatar_wrist := avatar_skeleton.find_bone("Wrist_L")
	var avatar_wrist_transform: Transform3D = (
		local_player.global_transform.affine_inverse()
		* avatar_skeleton.global_transform
		* avatar_skeleton.get_bone_global_pose(avatar_wrist)
	)
	if not avatar_wrist_transform.is_equal_approx(
			human_body.get_joint_transform(XRBodyTracker.JOINT_LEFT_WRIST)):
		push_error("PlayerAvatars did not align the hand to the pushed XR Human wrist")
		quit(1)
		return
	if not int(human_body.get_joint_flags(XRBodyTracker.JOINT_HIPS)) \
			& XRBodyTracker.JOINT_FLAG_POSITION_VALID:
		push_error("XR Human body did not complete the simulator observation")
		quit(1)
		return

	print("Desktop XRSimulator observation and XR Human completion smoke passed")
	quit(0)
