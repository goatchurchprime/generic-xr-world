extends Node3D

func _enter_tree() -> void:
	$Intercom.desktop_mode = false
	$PlayerAvatars._startup_scene = $PlayerAvatars._TALIVALI

func _ready() -> void:
	$XRMultiplayerSystem/GoodUI/Control/VBoxTop/HBox/WebRTCConnect.disabled = true
	get_window().title = "GenericXR • Intercom VR"
	var four := is_in_group("communicator_four")
	if four:
		get_window().title = "GenericXR • P1 VR"
		$Intercom._set_seat(1)
	$Intercom._local_link()
	if not multiplayer.multiplayer_peer is ENetMultiplayerPeer:
		push_error("Cannot host the intercom. Close any other local host on UDP 35493.")
		return
	var args := PackedStringArray(["--path", ProjectSettings.globalize_path("res://"),
		"--xr-mode", "off", "--resolution", "1152x648"])
	if DisplayServer.get_name() == "headless":
		args.append("--headless")
	if AudioServer.get_driver_name() == "Dummy":
		args.append_array(["--audio-driver", "Dummy"])
	args.append_array(["res://intercom/PairedDesktop.tscn", "--", str(OS.get_process_id())])
	for seat in range(2, 5 if four else 3):
		var launch := args.duplicate()
		if four:
			launch.append(str(seat))
		var pid := OS.create_instance(launch)
		if pid < 0:
			push_error("Could not launch desktop P%d." % seat)
		else:
			print("Intercom desktop PID ", pid)
