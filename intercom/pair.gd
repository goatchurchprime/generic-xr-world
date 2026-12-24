extends Node3D

func _ready() -> void:
	get_window().title = "GenericXR • Intercom VR"
	$Intercom._local_link()
	if not multiplayer.multiplayer_peer is ENetMultiplayerPeer:
		push_error("Cannot host the intercom pair. Close any other local host on UDP 35493.")
		return
	var args := PackedStringArray(["--path", ProjectSettings.globalize_path("res://"),
		"--xr-mode", "off", "--resolution", "1152x648"])
	if DisplayServer.get_name() == "headless":
		args.append("--headless")
	if AudioServer.get_driver_name() == "Dummy":
		args.append_array(["--audio-driver", "Dummy"])
	args.append_array(["res://intercom/PairedDesktop.tscn", "--", str(OS.get_process_id())])
	var pid := OS.create_instance(args)
	if pid < 0:
		push_error("Could not launch the desktop. Run IntercomDesktop.tscn and click Join local XR.")
	else:
		print("Intercom desktop PID ", pid)
