extends RefCounted

## Builds an intentionally plain diagnostic skin for SkeletonProfileHumanoid.
## Every box is rigidly weighted to exactly one bone. Connecting boxes belong
## to their parent bone, so independently translating a child exposes a gap.
## The semantic forward face is green. Most humanoid bones face local +Z;
## Godot's eye and jaw control bones point along local +Y.

const FRONT_FACE_COLOR := Color("72ff70")


static func build_mesh(skeleton: Skeleton3D, included_bones: Array[String]) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for bone_name: String in included_bones:
		var bone_index := skeleton.find_bone(bone_name)
		if bone_index < 0:
			continue
		var bone_rest := skeleton.get_bone_global_rest(bone_index)
		var joint_basis := bone_rest.basis.orthonormalized()
		if bone_name == "Head":
			_add_robot_skull(surface, Transform3D(joint_basis, bone_rest.origin),
				bone_index, _bone_color(bone_name))
		else:
			var joint_origin := bone_rest.origin + joint_basis * _joint_local_offset(bone_name)
			var joint_transform := Transform3D(joint_basis, joint_origin)
			_add_box(surface, joint_transform, _joint_half_extents(bone_name), bone_index,
				_bone_color(bone_name), _marker_normal(bone_name))
		var parent_index := skeleton.get_bone_parent(bone_index)
		if parent_index >= 0 and _has_connector(bone_name):
			var parent_rest := skeleton.get_bone_global_rest(parent_index)
			# Connector geometry deliberately retains the nominal humanoid length.
			# A calibrated child origin can therefore pull away from it and expose
			# the dimensional mismatch as a gap instead of beautifying it away.
			var nominal_finish := parent_rest * _nominal_local_origin(bone_name)
			_add_connector(surface, parent_rest, nominal_finish, parent_index,
				_connector_half_width(bone_name), _bone_color(bone_name))
	var mesh := surface.commit()
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.8
	if mesh.get_surface_count() > 0:
		mesh.surface_set_material(0, material)
	return mesh


static func build_skin(skeleton: Skeleton3D) -> Skin:
	var skin := Skin.new()
	for bone_index in range(skeleton.get_bone_count()):
		skin.add_bind(bone_index, skeleton.get_bone_global_rest(bone_index).affine_inverse())
	return skin


static func _add_robot_skull(surface: SurfaceTool, head_transform: Transform3D,
		head_index: int, color: Color) -> void:
	# The Head bone is a pivot, not the centre of a solid cranium. An open frame
	# keeps the true eye-bone centres visible while remaining rigidly Head-driven.
	_add_offset_box(surface, head_transform, Vector3(0.0, 0.1, 0.065),
		Vector3(0.105, 0.12, 0.012), head_index, color)
	_add_offset_box(surface, head_transform, Vector3(0.0, 0.205, 0.0),
		Vector3(0.105, 0.015, 0.075), head_index, color)
	_add_offset_box(surface, head_transform, Vector3(-0.095, 0.11, 0.0),
		Vector3(0.012, 0.095, 0.075), head_index, color)
	_add_offset_box(surface, head_transform, Vector3(0.095, 0.11, 0.0),
		Vector3(0.012, 0.095, 0.075), head_index, color)


static func _add_offset_box(surface: SurfaceTool, parent_transform: Transform3D,
		local_offset: Vector3, half_extents: Vector3, bone_index: int,
		color: Color) -> void:
	var box_transform := Transform3D(parent_transform.basis,
		parent_transform * local_offset)
	_add_box(surface, box_transform, half_extents, bone_index, color,
		Vector3(0.0, 0.0, 1.0))


static func _add_connector(surface: SurfaceTool, parent_rest: Transform3D,
		finish: Vector3, parent_index: int, half_width: float, color: Color) -> void:
	var start := parent_rest.origin
	var offset := finish - start
	var length := offset.length()
	if length < 0.000001:
		return
	var axis_y := offset / length
	# Preserve the parent's forward direction as closely as possible while the
	# connector's long Y axis is constrained to point towards the child.
	var forward := -parent_rest.basis.z
	forward -= axis_y * forward.dot(axis_y)
	if forward.length_squared() < 0.000001:
		forward = parent_rest.basis.x
		forward -= axis_y * forward.dot(axis_y)
	forward = forward.normalized()
	var axis_z := forward
	var axis_x := axis_y.cross(axis_z).normalized()
	axis_z = axis_x.cross(axis_y).normalized()
	var box_transform := Transform3D(Basis(axis_x, axis_y, axis_z), (start + finish) * 0.5)
	_add_box(surface, box_transform, Vector3(half_width, length * 0.5, half_width),
		parent_index, color, Vector3(0.0, 0.0, 1.0))


static func _add_box(surface: SurfaceTool, box_transform: Transform3D,
		half_extents: Vector3, bone_index: int, color: Color,
		marker_normal: Vector3) -> void:
	var x := half_extents.x
	var y := half_extents.y
	var z := half_extents.z
	# Each face owns its vertices and a constant normal, giving genuinely flat
	# shading. Exactly one face is the semantic forward marker.
	_add_quad(surface, box_transform,
		Vector3(-x, -y, -z), Vector3(x, -y, -z),
		Vector3(x, y, -z), Vector3(-x, y, -z),
		Vector3(0.0, 0.0, -1.0), bone_index,
		_face_color(Vector3(0.0, 0.0, -1.0), marker_normal, color))
	_add_quad(surface, box_transform,
		Vector3(x, -y, z), Vector3(-x, -y, z),
		Vector3(-x, y, z), Vector3(x, y, z),
		Vector3(0.0, 0.0, 1.0), bone_index,
		_face_color(Vector3(0.0, 0.0, 1.0), marker_normal, color))
	_add_quad(surface, box_transform,
		Vector3(-x, -y, z), Vector3(-x, -y, -z),
		Vector3(-x, y, -z), Vector3(-x, y, z),
		Vector3(-1.0, 0.0, 0.0), bone_index,
		_face_color(Vector3(-1.0, 0.0, 0.0), marker_normal, color))
	_add_quad(surface, box_transform,
		Vector3(x, -y, -z), Vector3(x, -y, z),
		Vector3(x, y, z), Vector3(x, y, -z),
		Vector3(1.0, 0.0, 0.0), bone_index,
		_face_color(Vector3(1.0, 0.0, 0.0), marker_normal, color))
	_add_quad(surface, box_transform,
		Vector3(-x, y, -z), Vector3(x, y, -z),
		Vector3(x, y, z), Vector3(-x, y, z),
		Vector3(0.0, 1.0, 0.0), bone_index,
		_face_color(Vector3(0.0, 1.0, 0.0), marker_normal, color))
	_add_quad(surface, box_transform,
		Vector3(-x, -y, z), Vector3(x, -y, z),
		Vector3(x, -y, -z), Vector3(-x, -y, -z),
		Vector3(0.0, -1.0, 0.0), bone_index,
		_face_color(Vector3(0.0, -1.0, 0.0), marker_normal, color))


static func _face_color(face_normal: Vector3, marker_normal: Vector3,
		base_color: Color) -> Color:
	return FRONT_FACE_COLOR if face_normal.is_equal_approx(marker_normal) else base_color


static func _add_quad(surface: SurfaceTool, box_transform: Transform3D,
		a: Vector3, b: Vector3, c: Vector3, d: Vector3, local_normal: Vector3,
		bone_index: int, color: Color) -> void:
	var normal := (box_transform.basis * local_normal).normalized()
	_add_vertex(surface, box_transform * a, normal, color, bone_index)
	_add_vertex(surface, box_transform * b, normal, color, bone_index)
	_add_vertex(surface, box_transform * c, normal, color, bone_index)
	_add_vertex(surface, box_transform * a, normal, color, bone_index)
	_add_vertex(surface, box_transform * c, normal, color, bone_index)
	_add_vertex(surface, box_transform * d, normal, color, bone_index)


static func _add_vertex(surface: SurfaceTool, position: Vector3, normal: Vector3,
		color: Color, bone_index: int) -> void:
	surface.set_normal(normal)
	surface.set_color(color)
	surface.set_bones(PackedInt32Array([bone_index, 0, 0, 0]))
	surface.set_weights(PackedFloat32Array([1.0, 0.0, 0.0, 0.0]))
	surface.add_vertex(position)


static func _joint_half_extents(bone_name: String) -> Vector3:
	if bone_name.ends_with("Eye"):
		return Vector3(0.026, 0.02, 0.022)
	if _is_finger_bone(bone_name):
		return Vector3(0.009, 0.014, 0.009)
	if bone_name == "Head":
		return Vector3(0.1, 0.12, 0.07)
	if bone_name == "Jaw":
		return Vector3(0.065, 0.035, 0.035)
	if bone_name.ends_with("Hand"):
		return Vector3(0.035, 0.05, 0.018)
	if bone_name.ends_with("Foot"):
		# Ankle pivot marker. Keep this small: the ankle-to-toe connector is the
		# measured foot length and should remain visually measurable on its own.
		return Vector3(0.026, 0.026, 0.026)
	if bone_name.ends_with("Toes"):
		return Vector3(0.026, 0.018, 0.026)
	return Vector3(0.025, 0.035, 0.025)


static func _joint_local_offset(bone_name: String) -> Vector3:
	# Eye bone origins are the eyeball centres. Never displace eye geometry from
	# them; orientation is shown by the coloured face instead.
	if bone_name == "Jaw":
		return Vector3(0.0, 0.06, 0.0)
	return Vector3.ZERO


static func _marker_normal(bone_name: String) -> Vector3:
	if bone_name.ends_with("Eye") or bone_name == "Jaw":
		return Vector3(0.0, 1.0, 0.0)
	return Vector3(0.0, 0.0, 1.0)


static func _has_connector(bone_name: String) -> bool:
	# The cranium visually contains these virtual controls; diagonal rods from
	# the Head pivot would obscure rather than clarify the robot face.
	return not bone_name.ends_with("Eye") and bone_name != "Jaw"


static func _connector_half_width(bone_name: String) -> float:
	if _is_finger_bone(bone_name):
		return 0.007
	if bone_name.ends_with("Eye"):
		return 0.009
	return 0.018


static func _nominal_local_origin(bone_name: String) -> Vector3:
	var profile := SkeletonProfileHumanoid.new()
	for profile_index in range(profile.get_bone_size()):
		if str(profile.get_bone_name(profile_index)) == bone_name:
			return profile.get_reference_pose(profile_index).origin
	return Vector3.ZERO


static func _bone_color(bone_name: String) -> Color:
	if bone_name.begins_with("Left"):
		return Color("19c5de")
	if bone_name.begins_with("Right"):
		return Color("e528ae")
	return Color("d8b24b")


static func _is_finger_bone(bone_name: String) -> bool:
	return bone_name.contains("Thumb") or bone_name.contains("Index") \
		or bone_name.contains("Middle") or bone_name.contains("Ring") \
		or bone_name.contains("Little")
