extends Control

const _FEED := Color("4ef5da")
const _DRONE := Color("ffbf59")
const _INK := Color("0c2334")
@onready var _map: Camera3D = %Overhead
@onready var _session := $"../../../Intercom"
var _dragging := false

func _ready() -> void:
	%Centre.pressed.connect(_centre)

func _centre() -> void:
	var target: Vector3 = %Camera.global_position
	_map.position = Vector3(target.x, 100, target.z)
	_map.size = 5.0

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE]:
			_dragging = event.pressed
		elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			var old := _map.size
			_map.size = clampf(old * (0.8 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.25), 0.8, 60.0)
			var shift: Vector2 = (event.position - size * 0.5) * ((old - _map.size) / size.y)
			_map.position += Vector3(shift.x, 0, shift.y)
	elif event is InputEventMouseMotion and _dragging:
		_map.position -= Vector3(event.relative.x, 0, event.relative.y) * (_map.size / size.y)

func _process(_delta: float) -> void:
	queue_redraw()

func _draw() -> void:
	if not is_node_ready() or size.y < 1:
		return
	for id in _session._feeds:
		var feed: Dictionary = _session._feeds[id]
		if is_instance_valid(feed.player):
			_marker(feed.player.global_transform * feed.pose, _FEED, "Intercom", id == _session._selected)
	if _session._pc.LocalPlayer._flying:
		_marker(%Camera.global_transform, _DRONE, "Drone", true)
	for peer in _session._pc.RemotePlayers:
		if peer.has_node("HeadCam/Lens") and peer.get_node("HeadCam/Lens").is_visible_in_tree():
			_marker(peer.global_transform, _DRONE, peer.playername(), false)
	var metres := pow(10.0, floor(log(_map.size * 0.23) / log(10.0)))
	var length := metres * size.y / _map.size
	var start := Vector2(24, size.y - 20)
	draw_line(start, start + Vector2.RIGHT * length, _INK, 5)
	draw_line(start, start + Vector2.RIGHT * length, Color.WHITE, 2)
	_caption(start + Vector2(0,-10), str(metres) + " m", Color.WHITE)

func _marker(pose: Transform3D, colour: Color, title: String, selected: bool) -> void:
	var centre := _map.unproject_position(pose.origin)
	var forward := -pose.basis.z
	var direction := Vector2(forward.x, forward.z)
	if selected:
		# Project the four corners of a 16:9 viewing plane one metre from the lens.
		var half_height := tan(deg_to_rad(%Camera.fov * 0.5))
		var corners := PackedVector2Array([centre])
		for sign_x in [-1,1]:
			for sign_y in [-1,1]:
				var p := pose * Vector3(sign_x * half_height * 16.0 / 9.0, sign_y * half_height, -1.0)
				corners.append(_map.unproject_position(p))
		var outline := Geometry2D.convex_hull(corners)
		if outline.size() >= 4:
			draw_colored_polygon(outline, Color(colour, 0.15))
			draw_polyline(outline, Color(colour, 0.9), 2.0, true)
	draw_circle(centre, 10, _INK)
	draw_circle(centre, 6, colour)
	if direction.length() > 0.01:
		draw_line(centre, centre + direction.normalized() * 20, colour, 3, true)
	_caption(centre + Vector2(13,-10), title, colour)

func _caption(at: Vector2, title: String, colour: Color) -> void:
	var font := get_theme_default_font()
	draw_string_outline(font, at, title, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 5, _INK)
	draw_string(font, at, title, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, colour)
