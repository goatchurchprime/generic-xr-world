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
		var head: Node3D = player.get_node("HeadCam/EyeCentre")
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
	var local_tag := player.find_child("NameplateLabel3D") as Label3D
	var tag := double.find_child("NameplateLabel3D") as Label3D
	var camera := origin.get_node("XRCamera3D") as Camera3D
	var reflection := main.get_node("LocalPoseMirror/ReflectionView/Camera3D") as Camera3D
	if not local_tag or not tag or local_tag.layers & camera.cull_mask or not local_tag.layers & reflection.cull_mask:
		return _fail("Local nameplate should only appear in the mirror")
	if not tag.layers & camera.cull_mask or tag.text != player.playername() or not tag.is_visible_in_tree():
		return _fail("Doppelganger nameplate missing or incorrect")
	if not tag.fixed_size or not tag.no_depth_test or tag.billboard != BaseMaterial3D.BILLBOARD_ENABLED:
		return _fail("Nameplate must stay legible through geometry and at distance")
	var receiver := double.get_node("PlayerFrame")
	var audio: Node = receiver.findaudioplayer()
	if not audio or receiver.get_node("TwoVoipSpeaker").audioplayeropus != audio:
		return _fail("TwoVoIP did not bind the avatar voice player")
	if not audio.get_spatial_capabilities().hrtf or audio.steam_hrtf == null:
		return _fail("Steam Audio HRTF is inactive")
	var bus: int = audio.effect_bus_index
	if bus < 0 or AudioServer.is_bus_bypassing_effects(bus) or not AudioServer.is_bus_effect_enabled(bus, 1) \
			or AudioServer.get_bus_effect(bus, 1) != audio.steam_hrtf or audio.steam_hrtf.spatial_blend != 1.0:
		return _fail("Remote voice does not have full Steam Audio spatialization")
	print("Steam Audio voice, panning ", audio.panning_strength, ", HRTF blend ", audio.steam_hrtf.spatial_blend)
	if player.has_node("Model"):
		var skin := player.get_node("Model/Armature/GeneralSkeleton") as Skeleton3D
		if player.scene_file_path == "res://avatars/public/talivali/avatar.tscn":
			for side in ["Left", "Right"]:
				var wrist := skin.get_bone_global_rest(skin.find_bone(side + "Hand"))
				for digit in ["Index", "Middle"]:
					var knuckle := skin.find_bone(side + digit + "Proximal")
					var base := wrist.affine_inverse() * skin.get_bone_global_rest(knuckle)
					if base.origin.y < 0.09 or absf(base.origin.z) > 0.015:
						return _fail("Misplaced knuckle " + side + digit)
					for link in ["Intermediate", "Distal"]:
						var offset := skin.get_bone_rest(skin.find_bone(side + digit + link)).origin
						if offset.normalized().dot(Vector3.UP) < 0.99:
							return _fail("Curled bind pose " + side + digit + link)
		var mesh := "Head" if skin.has_node("Head") else "HeadMesh"
		var local_head := skin.get_node(mesh) as MeshInstance3D
		var remote_head := double.get_node(player.get_path_to(local_head)) as MeshInstance3D
		var mirror := main.get_node("LocalPoseMirror/ReflectionView/Camera3D") as Camera3D
		if not (local_head.layers & mirror.cull_mask) or local_head.layers & remote_head.layers:
			return _fail("Local mirror and remote head layers are incorrect")
		if not audio.get_parent() is BoneAttachment3D or audio.get_parent().bone_name != &"Head":
			return _fail("Remote voice is missing its head attachment")
	# Quaternion quantization affects the initial anchor, never subsequent motion.
	var ideal := initial * Transform3D(Basis(Vector3.UP, PI), Vector3.FORWARD)
	var expected := double.transform
	if expected.origin.distance_to(ideal.origin) > 0.0002:
		return _fail("Doppelganger anchor position changed")
	for axis in 3:
		if expected.basis[axis].distance_to(ideal.basis[axis]) > 0.0002:
			return _fail("Doppelganger anchor orientation changed")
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
		if not double.transform.is_equal_approx(expected):
			return _fail("Doppelganger followed stick motion")
		if not player.global_transform.is_equal_approx(origin.global_transform):
			return _fail("Playspace lost during combined stick and physical movement")
	await create_timer(0.5).timeout
	if not double.transform.is_equal_approx(expected):
		return _fail("Doppelganger moved from initial anchor")
	var displacement := _head_position(double) - initial_head
	# RenIK can change head height and depth during a stride. Check the driven axis.
	if absf(displacement.x - 0.24) > 0.04:
		return _fail("Unexpected room-scale head displacement: " + str(displacement))
	if not _check_midpoint(player, double):
		return _fail("Pose serialization or midpoint interpolation failed")
	print("Playspace and doppelganger passed ", player.scene_file_path)
	quit(0)


# Exercise independently decodable snapshots and live samples.
func _check_midpoint(player: Node3D, double: Node3D) -> bool:
	var a: Dictionary = player.PF_capturepose()
	var b: Dictionary = player.PF_capturepose()
	b.playspace.origin.x += 2.0
	b.visible = not a.visible
	if a.has("aa"):
		a.aa = 0.0
		b.aa = 1.0
	var groups := ["rotations"] if a.has("hips") else []
	if a.has("hips"):
		b.hips.y += 0.2
	else:
		if a.has("left_fingers") or a.has("right_fingers"):
			return false
		a.mouth = 0.0
		b.mouth = 1.0
	var live: Dictionary = double.PF_decodepose(bytes_to_var(var_to_bytes(player.PF_encodepose(a, false))))
	for key in a:
		if a[key] is Transform3D:
			if not live[key].origin.is_equal_approx(a[key].origin):
				return false
			for axis in 3:
				if live[key].basis[axis].distance_to(a[key].basis[axis]) > 0.0002:
					return false
		elif key == "mouth":
			if absf(live.mouth - a.mouth) > 0.002:
				return false
		elif key not in groups and live[key] != a[key]:
			return false
	for key in groups:
		for i in a[key].size():
			var original: Quaternion = a[key][i]
			var decoded_joint: Quaternion = live[key][i]
			# Opposite quaternion signs represent the same orientation.
			if minf((original - decoded_joint).length(), (original + decoded_joint).length()) > 0.0001:
				return false
		if a[key].is_empty():
			return false
		for i in a[key].size():
			a[key][i] = Quaternion.IDENTITY
			b[key][i] = Quaternion(Vector3.RIGHT, 0.4 if i % 2 else -0.4)
	var packet: PackedByteArray = player.PF_encodepose(b, false)
	var expected_bytes := 86 if b.has("hips") else 74
	for key in groups:
		expected_bytes += b[key].size() * 6
	var last_rotation := expected_bytes - 1 if b.has("hips") else 71
	if a.has("aa"):
		expected_bytes += 1
	if packet.size() != expected_bytes or double.PF_decodepose(packet.slice(1)) != null:
		return false
	var broken := packet.duplicate()
	broken.encode_float(0, NAN)
	if double.PF_decodepose(broken) != null:
		return false
	broken = packet.duplicate()
	broken[last_rotation] |= 0x80
	if double.PF_decodepose(broken) != null:
		return false
	var decoded: Dictionary = double.PF_decodepose(bytes_to_var(var_to_bytes(packet)))
	var snapshot: Dictionary = double.PF_decodepose(bytes_to_var(var_to_bytes(player.PF_encodepose(a, true))))
	double.PF_applypose(double.PF_interpolatepose(snapshot, decoded, 0.5))
	var result: Dictionary = double.PF_capturepose()
	if a.has("aa") and not is_equal_approx(result.aa, 0.5):
		return false
	if result.visible != a.visible or not is_equal_approx(result.playspace.origin.x, a.playspace.origin.x + 1.0):
		return false
	for key in groups:
		for i in a[key].size():
			var expected := Quaternion(Vector3.RIGHT, 0.2 if i % 2 else -0.2)
			if (result[key][i] - expected).length() > 0.00005:
				return false
	if a.has("hips"):
		return is_equal_approx(result.hips.y, a.hips.y + 0.1)
	return is_equal_approx(result.mouth, 0.5)


func _head_position(player: Node3D) -> Vector3:
	if player.has_node("HeadCam"):
		return player.get_node("HeadCam").position
	var skin := player.get_node("Model/Armature/GeneralSkeleton") as Skeleton3D
	var head := skin.global_transform * skin.get_bone_global_pose(skin.find_bone("Head"))
	return player.to_local(head.origin)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
