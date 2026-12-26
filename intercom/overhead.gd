extends TextureRect

@onready var _intercom := get_node("/root/Main/Intercom")

func _ready() -> void:
	texture = %Map.get_texture()
	resized.connect(_size_map)
	_size_map()
	visibility_changed.connect(_visibility)
	_visibility()

func _visibility() -> void:
	%Map.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE if is_visible_in_tree() else SubViewport.UPDATE_DISABLED

func _size_map() -> void:
	%Map.size = Vector2i(size).maxi(2)

func _process(_delta: float) -> void:
	if is_visible_in_tree() and is_instance_valid(_intercom.follow_target):
		%Overhead.global_position = _intercom.follow_target.global_position + Vector3.UP * 60.0

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			%Overhead.size = clampf(%Overhead.size * (0.8 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.25), 2, 50)
