extends Label3D

const _SHADER := preload("res://addons/xr-system/players/nameplate.gdshader")
const _MIN_WIDTH := 0.20
var _layout: TriangleMesh

func _ready() -> void:
	# fixed_size cancels perspective. Ignore avatar calibration scale too,
	# while keeping the head attachment's world position.
	set_disable_scale(true)
	RenderingServer.frame_pre_draw.connect(_apply_nameplate_shader)

func _apply_nameplate_shader() -> void:
	# Label3D invalidates its cached layout whenever it replaces the glyph
	# materials. Keep their existing atlases and outline render priorities.
	if not is_inside_tree() or text.is_empty():
		return
	var layout := generate_triangle_mesh()
	if not layout or layout == _layout:
		return
	_layout = layout
	var faces := layout.get_faces()
	var bounds := AABB(faces[0], Vector3.ZERO)
	for point in faces:
		bounds = bounds.expand(point)
	var minimum_scale := _MIN_WIDTH / bounds.size.x
	var mesh := get_base()
	for i in RenderingServer.mesh_get_surface_count(mesh):
		var material := RenderingServer.mesh_surface_get_material(mesh, i)
		RenderingServer.material_set_shader(material, _SHADER.get_rid())
		RenderingServer.material_set_param(material, "minimum_scale", minimum_scale)
		RenderingServer.material_set_param(material, "bottom", bounds.position.y)
