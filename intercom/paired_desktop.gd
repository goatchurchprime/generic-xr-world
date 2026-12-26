extends Node3D

var _seat := 0

func _enter_tree() -> void:
	# Choose a full body for this experiment without changing the saved profile.
	var args := OS.get_cmdline_user_args()
	if args.size() == 2 and args[0].to_int() > 0 and args[1] in ["2", "3", "4"]:
		_seat = args[1].to_int()
	$PlayerAvatars._startup_scene = $PlayerAvatars._TALIVALI if _seat == 3 else $PlayerAvatars._TEST_KUN

func _ready() -> void:
	get_window().title = "GenericXR • Communicator"
	var args := OS.get_cmdline_user_args()
	if _seat:
		get_window().title = "GenericXR • P%d desktop" % _seat
		$Intercom._set_seat(_seat)
	elif args.size() != 1 or args[0].to_int() <= 0:
		return
	multiplayer.connection_failed.connect(_close)
	multiplayer.server_disconnected.connect(_close)
	$Intercom._local_link()
	# The launcher owns the transport while paired. Keep the profile editable.
	$XRMultiplayerSystem/GoodUI/Control/VBoxTop/HBox/WebRTCConnect.disabled = true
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
