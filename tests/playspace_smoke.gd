extends SceneTree


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var main := (load("res://MainNetworking.tscn") as PackedScene).instantiate()
	var players := main.get_node("PlayerAvatars")
	var args := OS.get_cmdline_user_args()
	players._startup_scene = args[0] if args else ""
	root.add_child(main)
	var origin := main.get_node("XRSystem/XROrigin3D") as Node3D
	origin.transform = Transform3D(Basis(Vector3.UP, 0.7), Vector3(3, 0, -2))
	for i in 12:
		await process_frame
	var player: Node3D = players.local_player
	var sender := player.get_node("PlayerFrame")
	var pipeline: Node = players.body_pipeline
	pipeline.set_process(false)
	var body: XRBodyTracker = pipeline.observed_body
	# Invalidate the entire diagnostic copy. The players use the live inputs.
	for joint in XRBodyTracker.JOINT_MAX:
		body.set_joint_flags(joint, 0)
	var inputs = pipeline._tracking
	await process_frame
	if not player.global_transform.is_equal_approx(origin.global_transform):
		return _fail("Skeleton root changed the player transform")
	if player.has_node("HeadCam"):
		var head: Node3D = player.get_node("HeadCam")
		if not head.global_transform.is_equal_approx(origin.get_node("XRCamera3D").global_transform):
			return _fail("TunnelVR head does not match camera position and axes")
	var initial := player.transform
	var initial_head := _head_position(player)
	var panel: Node = sender.PlayerConnections.get_node("../DoppelgangerPanel")
	panel.get_node("hbox/VBox_netdrop/netdroppc").text = "0"
	panel.get_node("hbox/VBox_netdelay/netdelayadd").text = "0"
	await sender.PlayerConnections._on_Doppelganger_toggled(true)
	await process_frame
	var double: Node3D = sender.doppelgangernode
	var receiver := double.get_node("PlayerFrame")
	if player.has_node("Model"):
		var skin := player.get_node("Model/Armature/GeneralSkeleton") as Skeleton3D
		var mesh := "Head" if skin.has_node("Head") else "HeadMesh"
		var local_head := skin.get_node(mesh) as MeshInstance3D
		var remote_head := double.get_node(player.get_path_to(local_head)) as MeshInstance3D
		var mirror := main.get_node("LocalPoseMirror/ReflectionView/Camera3D") as Camera3D
		if not (local_head.layers & mirror.cull_mask) or local_head.layers & remote_head.layers:
			return _fail("Local mirror and remote head layers are incorrect")
		var audio: Node = receiver.findaudioplayer()
		if not audio or not audio.get_parent() is BoneAttachment3D or audio.get_parent().bone_name != &"Head":
			return _fail("Remote voice is missing its head attachment")
	var expected := initial * Transform3D(Basis(Vector3.UP, PI), Vector3.FORWARD)
	sender.minframeseconds = 0.0
	for i in 40:
		origin.position.x += 0.025
		origin.rotate_y(0.025)
		inputs._view = inputs._view.translated(Vector3(0.006, 0, 0))
		for hand: XRHandTracker in inputs._hands:
			for joint in XRHandTracker.HAND_JOINT_MAX:
				if hand.get_hand_joint_flags(joint):
					var pose := hand.get_hand_joint_transform(joint)
					pose.origin.x += 0.006
					hand.set_hand_joint_transform(joint, pose)
		await process_frame
		if not player.global_transform.is_equal_approx(origin.global_transform):
			return _fail("Playspace lost during combined stick and physical movement")
	await create_timer(0.5).timeout
	var animation: Animation = receiver.currentplayeranimation
	if animation.track_get_key_count(0) != 1 or animation.track_get_key_count(1) != 1:
		return _fail("Stick motion entered doppelganger tracks")
	receiver.PlayerAnimation.seek(animation.length - 0.01, true)
	if not double.transform.is_equal_approx(expected):
		return _fail("Doppelganger moved from initial anchor")
	var displacement := _head_position(double) - initial_head
	# RenIK can change head height and depth during a stride. Check the driven axis.
	if absf(displacement.x - 0.24) > 0.04:
		return _fail("Unexpected room-scale head displacement: " + str(displacement))
	print("Playspace and doppelganger passed ", player.scene_file_path)
	quit(0)


func _head_position(player: Node3D) -> Vector3:
	if player.has_node("HeadCam"):
		return player.get_node("HeadCam").position
	var skin := player.get_node("Model/Armature/GeneralSkeleton") as Skeleton3D
	var head := skin.global_transform * skin.get_bone_global_pose(skin.find_bone("Head"))
	return player.to_local(head.origin)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
