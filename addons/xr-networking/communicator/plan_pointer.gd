extends "res://addons/godot-xr-tools/objects/viewport_2d_in_3d_body.gd"

# Keep XR Tools' pointer arbitration and hit mapping. Only replace a mouse
# gesture armed on the tablet, starting inside the embedded plan.
@onready var _tools: HBoxContainer = %MouseTools
var _gesture: InputEventMouseButton
var _last_hit: Vector2

func _ready() -> void:
	super()
	_tools.get_node("Esc").pressed.connect(_escape)
	_tools.visibility_changed.connect(func():
		if not _tools.visible: _cancel())
	get_window().focus_exited.connect(_cancel)

func _clear() -> bool:
	var armed := false
	for button in _tools.get_children():
		if button.toggle_mode and button.button_pressed:
			button.button_pressed = false
			armed = true
	return armed

func _escape() -> void:
	if _clear():
		return
	for pressed in [true, false]:
		var key := InputEventKey.new()
		key.keycode = KEY_ESCAPE
		key.pressed = pressed
		_viewport.push_input.call_deferred(key, true)

func _cancel() -> void:
	_clear()
	if _gesture:
		_report_mouse_up(_last_hit)

func _on_pointer_event(event: XRToolsPointerEvent) -> void:
	if _gesture and event.pointer == _mouse and event.event_type == XRToolsPointerEvent.Type.EXITED:
		_report_mouse_up(_last_hit)
	super(event)

func _report_mouse_down(at: Vector2) -> void:
	if not _tools.visible or not %Plan.get_global_rect().has_point(at) \
			or (%Inset.visible and %Inset.get_global_rect().has_point(at)):
		super(at)
		return
	var action: Button = _tools.get_node("Right").button_group.get_pressed_button()
	var ctrl: bool = _tools.get_node("Ctrl").button_pressed
	var shift: bool = _tools.get_node("Shift").button_pressed
	if not action and not ctrl and not shift:
		super(at)
		return
	var button := InputEventMouseButton.new()
	button.ctrl_pressed = ctrl
	button.shift_pressed = shift
	button.button_index = MOUSE_BUTTON_LEFT
	if action:
		match action.name:
			&"Right": button.button_index = MOUSE_BUTTON_RIGHT
			&"Double": button.double_click = true
			&"Pan": button.button_index = MOUSE_BUTTON_MIDDLE
			&"ZoomIn": button.button_index = MOUSE_BUTTON_WHEEL_UP
			&"ZoomOut": button.button_index = MOUSE_BUTTON_WHEEL_DOWN
	button.position = at
	button.global_position = at
	button.pressed = true
	button.button_mask = 1 << (button.button_index - 1)
	# A Tree activates its existing selection on a double press. Give it
	# the first click too. A drawing canvas must receive just one point.
	var tree := _viewport.gui_get_hovered_control() as Tree
	if button.double_click and tree:
		var local := tree.get_global_transform_with_canvas().affine_inverse() * at
		var row := tree.get_item_at_position(local)
		var col := tree.get_column_at_position(local)
		if row and col >= 0 and row.get_cell_mode(col) == TreeItem.CELL_MODE_STRING:
			var first := button.duplicate() as InputEventMouseButton
			first.double_click = false
			_viewport.push_input(first, true)
			var release := first.duplicate() as InputEventMouseButton
			release.pressed = false
			release.button_mask = 0
			_viewport.push_input(release, true)
	_last_hit = at
	_gesture = button
	_viewport.push_input(button, true)

func _report_mouse_move(pressed: bool, from: Vector2, to: Vector2) -> void:
	if not _gesture:
		super(pressed, from, to)
		return
	var motion := InputEventMouseMotion.new()
	motion.position = to
	motion.global_position = to
	motion.relative = to - from
	motion.button_mask = _gesture.button_mask
	motion.ctrl_pressed = _gesture.ctrl_pressed
	motion.shift_pressed = _gesture.shift_pressed
	motion.pressure = 1.0
	_last_hit = to
	_viewport.push_input(motion, true)

func _report_mouse_up(at: Vector2) -> void:
	if not _gesture:
		super(at)
		return
	var up := _gesture.duplicate() as InputEventMouseButton
	_gesture = null
	up.pressed = false
	up.double_click = false
	up.button_mask = 0
	up.position = at
	up.global_position = at
	_viewport.push_input(up, true)
	_clear()
