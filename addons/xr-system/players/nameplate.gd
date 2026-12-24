extends Label3D

func _ready() -> void:
	# fixed_size cancels perspective. Ignore avatar calibration scale too,
	# while keeping the head attachment's world position.
	set_disable_scale(true)
