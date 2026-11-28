extends SceneTree

const PLAYER_SCENE := preload("res://addons/xr-system/players/full_body_player.tscn")
const DIAGNOSTIC_MESH := preload("res://addons/xr-system/players/full_body_lollipop_mesh.gd")

var _failed := false


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var player := PLAYER_SCENE.instantiate()
	root.add_child(player)
	await process_frame
	var skeleton := player.get_node("Skeleton3D") as Skeleton3D
	_assert(skeleton.get_bone_count() == 56, "standard humanoid bone count changed")
	var head := skeleton.find_bone("Head")
	var left_hand := skeleton.find_bone("LeftHand")
	var right_hand := skeleton.find_bone("RightHand")
	_assert(head >= 0 and left_hand >= 0 and right_hand >= 0, "required humanoid bones missing")
	var head_position := skeleton.get_bone_global_pose(head).origin
	var hand_span := skeleton.get_bone_global_pose(left_hand).origin.distance_to(
		skeleton.get_bone_global_pose(right_hand).origin
	)
	_assert(head_position.y > 1.2, "active pose collapsed: head height %.3f" % head_position.y)
	_assert(hand_span > 1.0, "active pose collapsed: hand span %.3f" % hand_span)
	var body_extent := _deformed_extent(
		player.get_node("LollipopBody") as MeshInstance3D, skeleton
	)
	_assert_rigid_skinning(player.get_node("LollipopBody") as MeshInstance3D)
	var head_mesh := player.get_node("LollipopHead") as MeshInstance3D
	_assert_rigid_skinning(head_mesh)
	_assert_bone_has_front_marker(head_mesh, skeleton, "Head")
	_assert_bone_has_front_marker(head_mesh, skeleton, "LeftEye")
	_assert_bone_has_front_marker(head_mesh, skeleton, "RightEye")
	_assert_bone_has_front_marker(head_mesh, skeleton, "Jaw")
	_assert_bone_geometry_centered(head_mesh, skeleton, "LeftEye", 0.001)
	_assert_bone_geometry_centered(head_mesh, skeleton, "RightEye", 0.001)
	_assert_bone_geometry_offset(head_mesh, skeleton, "Jaw", 0.04)
	_assert(body_extent.size.x > 1.0, "skinned body collapsed on X: %.3f" % body_extent.size.x)
	_assert(body_extent.size.y > 1.1, "skinned body collapsed on Y: %.3f" % body_extent.size.y)
	if _failed:
		player.queue_free()
		quit(1)
		return
	print("FullBodyPlayer spatial smoke passed: head=%.3f hands=%.3f skin=%s" % [
		head_position.y, hand_span, body_extent.size
	])
	player.queue_free()
	quit()


func _deformed_extent(mesh_instance: MeshInstance3D, skeleton: Skeleton3D) -> AABB:
	_assert(mesh_instance.mesh != null and mesh_instance.skin != null, "body mesh or skin missing")
	var arrays := mesh_instance.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	_assert(not vertices.is_empty(), "body mesh has no vertices")
	_assert(bones.size() == vertices.size() * 4, "body mesh bone array malformed")
	_assert(weights.size() == vertices.size() * 4, "body mesh weight array malformed")
	var minimum := Vector3(INF, INF, INF)
	var maximum := Vector3(-INF, -INF, -INF)
	for vertex_index in range(vertices.size()):
		var deformed := Vector3.ZERO
		for influence in range(4):
			var array_index := vertex_index * 4 + influence
			var weight := weights[array_index]
			if weight <= 0.0:
				continue
			var bind_index := bones[array_index]
			var bone_index := mesh_instance.skin.get_bind_bone(bind_index)
			deformed += (
				skeleton.get_bone_global_pose(bone_index)
				* mesh_instance.skin.get_bind_pose(bind_index)
				* vertices[vertex_index]
			) * weight
		minimum = minimum.min(deformed)
		maximum = maximum.max(deformed)
	return AABB(minimum, maximum - minimum)


func _assert_rigid_skinning(mesh_instance: MeshInstance3D) -> void:
	var arrays := mesh_instance.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var malformed_vertices := 0
	for vertex_index in range(vertices.size()):
		var rigid_bone := -1
		for influence in range(4):
			var array_index := vertex_index * 4 + influence
			var weight := weights[array_index]
			if not is_equal_approx(weight, 0.0) and not is_equal_approx(weight, 1.0):
				malformed_vertices += 1
			if is_equal_approx(weight, 1.0):
				if rigid_bone >= 0:
					malformed_vertices += 1
				rigid_bone = bones[array_index]
		if rigid_bone < 0:
			malformed_vertices += 1
	_assert(malformed_vertices == 0, "%s has %d non-one-hot vertices" % [
		mesh_instance.name, malformed_vertices
	])
	# Triangle vertices must share the same bone. One-hot vertices assigned to
	# different bones would still interpolate across the rasterised triangle.
	var blended_triangles := 0
	for triangle_start in range(0, vertices.size(), 3):
		var triangle_bone := _rigid_bone_for_vertex(bones, weights, triangle_start)
		for corner in range(1, 3):
			if _rigid_bone_for_vertex(bones, weights, triangle_start + corner) != triangle_bone:
				blended_triangles += 1
				break
	_assert(blended_triangles == 0, "%s has %d cross-bone triangles" % [
		mesh_instance.name, blended_triangles
	])


func _rigid_bone_for_vertex(bones: PackedInt32Array, weights: PackedFloat32Array,
		vertex_index: int) -> int:
	for influence in range(4):
		var array_index := vertex_index * 4 + influence
		if is_equal_approx(weights[array_index], 1.0):
			return bones[array_index]
	return -1


func _assert_bone_has_front_marker(mesh_instance: MeshInstance3D,
		skeleton: Skeleton3D, bone_name: String) -> void:
	var bone_index := skeleton.find_bone(bone_name)
	var arrays := mesh_instance.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var bone_vertices := 0
	var marker_vertices := 0
	for vertex_index in range(vertices.size()):
		var bind_index := _rigid_bone_for_vertex(bones, weights, vertex_index)
		if bind_index < 0 or mesh_instance.skin.get_bind_bone(bind_index) != bone_index:
			continue
		bone_vertices += 1
		if colors[vertex_index].is_equal_approx(DIAGNOSTIC_MESH.FRONT_FACE_COLOR):
			marker_vertices += 1
	_assert(bone_vertices > 0, "%s has no diagnostic geometry" % bone_name)
	_assert(marker_vertices > 0, "%s has no forward-face marker" % bone_name)


func _assert_bone_geometry_offset(mesh_instance: MeshInstance3D,
		skeleton: Skeleton3D, bone_name: String, minimum_offset: float) -> void:
	var bone_index := skeleton.find_bone(bone_name)
	var arrays := mesh_instance.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var centroid := Vector3.ZERO
	var count := 0
	for vertex_index in range(vertices.size()):
		var bind_index := _rigid_bone_for_vertex(bones, weights, vertex_index)
		if bind_index >= 0 and mesh_instance.skin.get_bind_bone(bind_index) == bone_index:
			centroid += vertices[vertex_index]
			count += 1
	_assert(count > 0, "%s has no vertices for offset check" % bone_name)
	if count > 0:
		centroid /= count
		var offset := centroid.distance_to(skeleton.get_bone_global_rest(bone_index).origin)
		_assert(offset > minimum_offset, "%s geometry is still on its virtual origin: %.3f" % [
			bone_name, offset
		])


func _assert_bone_geometry_centered(mesh_instance: MeshInstance3D,
		skeleton: Skeleton3D, bone_name: String, maximum_offset: float) -> void:
	var bone_index := skeleton.find_bone(bone_name)
	var arrays := mesh_instance.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var centroid := Vector3.ZERO
	var count := 0
	for vertex_index in range(vertices.size()):
		var bind_index := _rigid_bone_for_vertex(bones, weights, vertex_index)
		if bind_index >= 0 and mesh_instance.skin.get_bind_bone(bind_index) == bone_index:
			centroid += vertices[vertex_index]
			count += 1
	_assert(count > 0, "%s has no vertices for centre check" % bone_name)
	if count > 0:
		centroid /= count
		var offset := centroid.distance_to(skeleton.get_bone_global_rest(bone_index).origin)
		_assert(offset < maximum_offset, "%s geometry is displaced from its bone centre: %.4f" % [
			bone_name, offset
		])


func _assert(condition: bool, message: String) -> void:
	if not condition:
		_failed = true
		push_error(message)
