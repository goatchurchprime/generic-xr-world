extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	for effect_class in ["AudioEffectSteamDirect", "AudioEffectSteamSpatial"]:
		if not ClassDB.class_exists(effect_class):
			push_error("Steam Audio class was not registered: %s" % effect_class)
			quit(1)
			return

	var packed := load(
			"res://addons/steam_spatial/audio_stream_q_player_3d.tscn"
			) as PackedScene
	if packed == null:
		push_error("AudioStreamQPlayer3D scene could not be loaded")
		quit(1)
		return

	var player := packed.instantiate()
	root.add_child(player)
	await process_frame

	var private_player := player.get_node_or_null("AudioStreamPlayer") as AudioStreamPlayer
	if private_player == null or AudioServer.get_bus_index(private_player.bus) < 0:
		push_error("AudioStreamQPlayer3D did not create its Steam Audio bus")
		quit(1)
		return

	print("Steam Audio dependency smoke passed")
	player.queue_free()
	await process_frame
	quit(0)
