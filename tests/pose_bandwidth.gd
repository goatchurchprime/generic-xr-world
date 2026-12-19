extends SceneTree

# Optional argument after -- is the avatar scene. Default is TunnelVR.
func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var main := (load("res://MainNetworking.tscn") as PackedScene).instantiate()
	var players := main.get_node("PlayerAvatars")
	var args := OS.get_cmdline_user_args()
	players._startup_scene = args[0] if args else ""
	root.add_child(main)
	for i in 12:
		await process_frame
	var player: Node = players.local_player
	var frame := player.get_node("PlayerFrame")
	var pc: Node = frame.PlayerConnections
	pc.get_node("../DoppelgangerPanel/hbox/VBox_netdrop/netdroppc").text = "0"
	await pc._on_Doppelganger_toggled(true)
	var receiver: Node = frame.doppelgangernode.get_node("PlayerFrame")
	var monitor: Node = pc._pose_monitor
	# Keep the workbench's byte counter running without its one-second UI reset.
	monitor.set_process(false)
	pc.show()
	var payload: PackedByteArray = player.PF_encodepose(player.PF_capturepose(), false)
	print("Pose stream ", player.scene_file_path, "  ", payload.size(), " B payload")
	for hz in [10, 15, 30]:
		monitor._rate.value = hz
		await create_timer(0.5).timeout
		monitor._reset_measurements()
		var received: int = receiver._received_count
		var start := Time.get_ticks_usec()
		while Time.get_ticks_usec() - start < 4000000:
			await process_frame
		var seconds := (Time.get_ticks_usec() - start) * 0.000001
		var count: int = monitor._samples
		var delivered: int = receiver._received_count - received
		if absf(count - hz * seconds) > 2 or absi(delivered - count) > 3:
			push_error("Unexpected sample count %d Hz, sent %d, received %d" % [hz, count, delivered])
			quit(1)
			return
		print("%d Hz  %d samples  %d received  %.0f B/pose  %.2f kbit/s" % [
			hz, count, delivered, float(monitor._bytes) / count, monitor._bytes * 0.008 / seconds])
	quit(0)
