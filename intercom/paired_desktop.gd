extends Node3D

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or args[0].to_int() <= 0:
		push_error("Run IntercomPair.tscn to start both players.")
		get_tree().quit(1)
		return
	get_window().title = "GenericXR • Desktop plan"
	multiplayer.connection_failed.connect(_close)
	multiplayer.server_disconnected.connect(_close)
	$Intercom._local_link()
	# F8 can kill the host without an ENet goodbye. On Linux avoid waiting
	# for the network timeout. OS.is_process_running only accepts child PIDs.
	if OS.get_name() == "Linux" and DirAccess.dir_exists_absolute("/proc/self"):
		var host := "/proc/%d" % args[0].to_int()
		while is_inside_tree():
			await get_tree().create_timer(0.5).timeout
			if not DirAccess.dir_exists_absolute(host):
				_close()
				return

func _close() -> void:
	get_tree().quit()
