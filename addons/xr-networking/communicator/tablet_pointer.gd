extends "res://addons/godot-xr-tools/objects/viewport_2d_in_3d_body.gd"

# XR Tools forgets presses on exit without releasing the viewport's mouse
# or touch. End them outside the surface so a cancelled tap can't activate a button.
func _ready() -> void:
	super()
	get_parent().visibility_changed.connect(func():
		if not get_parent().is_visible_in_tree():
			_release_all())
	get_window().focus_exited.connect(_release_all)

func _release_all() -> void:
	for pointer in _presses.keys():
		_release(pointer)

func _release(pointer: Node3D) -> void:
	var outside: Vector3 = $CollisionShape3D.to_global(Vector3(-screen_size.x, screen_size.y, 0))
	super._on_pointer_event(XRToolsPointerEvent.new(
			XRToolsPointerEvent.Type.RELEASED, pointer, self, outside, outside))

func _on_pointer_event(event: XRToolsPointerEvent) -> void:
	if event.event_type == XRToolsPointerEvent.Type.EXITED and _presses.has(event.pointer):
		_release(event.pointer)
	super(event)
