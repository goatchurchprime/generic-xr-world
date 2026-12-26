extends SceneTree

# Run with no arguments for solo or with -- VR and -- Desktop in two processes.
func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var role := args[0] if args else "Solo"
	var host := role == "VR"
	var main := (load("res://IntercomVR.tscn" if host else "res://intercom/PairedDesktop.tscn") as PackedScene).instantiate()
	root.add_child(main)
	var session := main.get_node("Intercom")
	var pc: Node = session._pc
	create_timer(25).timeout.connect(func(): push_error("Communicator timeout"); quit(1))
	if role != "Solo":
		session._local_link()
		while pc.RemotePlayers.is_empty():
			await process_frame
		await create_timer(1.5).timeout
	if host:
		var peer: Node3D = pc.RemotePlayers[0]
		assert(peer.scene_file_path.ends_with("test_kun_avatar.tscn") and peer.visible)
		var start := peer.position
		while peer.position.distance_to(start) < 0.6:
			await process_frame
		print("PASS VR sees Test-Kun moving ", start, " to ", peer.position)
		await create_timer(1.5).timeout
	else:
		var avatar: Node3D = pc.LocalPlayer
		assert(avatar.scene_file_path.ends_with("test_kun_avatar.tscn"))
		var shell := main.get_node("Communicator")
		var map := main.get_node("%Overhead") as Camera3D
		assert(shell.visible and main.get_node("%Plan").visible)
		for app in ["Network", "Profile", "World", "Call"]:
			main.get_node("%Apps").get_node(app).pressed.emit()
			await process_frame
			assert(session._app == app)
			if app != "Call":
				assert(main.get_node("%PanelSurface").texture == session._panel.get_texture())
		if role == "Desktop":
			assert(session._feeds.size() == 1 and main.get_node("%Picture").visible)
			assert(pc.RemotePlayers[0].scene_file_path.ends_with("talivali/avatar.tscn"))
		main.get_node("%Minimize").pressed.emit()
		assert(not shell.visible and main.get_node("WalkCamera").current)
		var start := avatar.position
		# Headless has no keyboard focus. Drive the same simulated stick.
		session.set_physics_process(false)
		session._sim.left_tracker.set_input("primary", Vector2(0, 1))
		for i in 45:
			await physics_frame
		session._sim.left_tracker.set_input("primary", Vector2.ZERO)
		session.set_physics_process(true)
		main.get_node("%Restore").pressed.emit()
		assert(main.get_node("%CallPage").visible)
		main.get_node("%Apps/Plan").pressed.emit()
		await create_timer(0.35).timeout
		assert(pc.LocalPlayer == avatar and avatar.position.distance_to(start) > 0.6)
		assert(Vector2(map.position.x, map.position.z).distance_to(Vector2(avatar.position.x, avatar.position.z)) < 0.02)
		print("PASS ", role, " apps, walking and recentring ", avatar.position)
	quit()
