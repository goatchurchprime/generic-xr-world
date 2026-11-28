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

	print("Desktop XRSimulator fallback smoke passed")
	quit(0)
