extends Label3D

const _SHADER := preload("res://addons/xr-system/players/nameplate.gdshader")
const _MIN_WIDTH := 0.20
static var _mip_font: FontFile

var _layout: TriangleMesh
var _dot_layout: TriangleMesh
var _bounds: AABB
@onready var _dot: Label3D = $FallbackDot

func _ready() -> void:
	# fixed_size cancels perspective. Ignore avatar calibration scale too,
	# while keeping the head attachment's world position.
	set_disable_scale(true)
	# Share a mipmapped glyph atlas without changing the UI theme's font.
	if font == null and ThemeDB.fallback_font is FontFile:
		if not _mip_font:
			_mip_font = ThemeDB.fallback_font.duplicate() as FontFile
			_mip_font.generate_mipmaps = true
		font = _mip_font
	_dot.font = font
	RenderingServer.frame_pre_draw.connect(_apply_nameplate_shader)

func _apply_nameplate_shader() -> void:
	# Label3D invalidates its cached layout whenever it replaces the glyph
	# materials. Keep their existing atlases and outline render priorities.
	if not is_inside_tree() or text.is_empty():
		return
	var layout := generate_triangle_mesh()
	if not layout:
		return
	if layout != _layout:
		_layout = layout
		var faces := layout.get_faces()
		_bounds = AABB(faces[0], Vector3.ZERO)
		for point in faces:
			_bounds = _bounds.expand(point)
		_style(get_base())
		# Keep the dot out of the player's name and the 20 cm width calculation.
		_dot.offset = Vector2(_bounds.end.x / pixel_size + 24.0, offset.y)
		_dot_layout = null
	if _dot.visible:
		if _dot.layers != layers:
			_dot.layers = layers
		# Changing offset can rebuild the dot's glyphs on the next frame.
		var glyph := _dot.generate_triangle_mesh()
		if glyph and glyph != _dot_layout:
			_dot_layout = glyph
			_style(_dot.get_base())


func _style(mesh: RID) -> void:
	var minimum_scale := _MIN_WIDTH / _bounds.size.x
	for i in RenderingServer.mesh_get_surface_count(mesh):
		var material := RenderingServer.mesh_surface_get_material(mesh, i)
		RenderingServer.material_set_shader(material, _SHADER.get_rid())
		RenderingServer.material_set_param(material, "minimum_scale", minimum_scale)
		RenderingServer.material_set_param(material, "bottom", _bounds.position.y)
