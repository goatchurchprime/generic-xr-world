extends SceneTree

# Keep the original vertex, skin, LOD and material buffers verbatim. Godot 4.8
# stores an equal-size block per target on each imported ArrayMesh surface.
const KEEP := [&"Jaw_Open", &"A", &"I", &"U", &"E", &"O", &"Blink.L", &"Blink.R", &"Joy", &"Sorrow"]

func _initialize() -> void:
	var path := OS.get_cmdline_user_args()[0]
	var model := (load(path) as PackedScene).instantiate()
	var head := model.get_node("Armature/GeneralSkeleton/Head") as MeshInstance3D
	var original := head.mesh as ArrayMesh
	var reduced := ArrayMesh.new()
	reduced.blend_shape_mode = original.blend_shape_mode
	for target in KEEP:
		assert(head.find_blend_shape_by_name(target) >= 0)
		reduced.add_blend_shape(target)
	var surfaces: Array = original.get("_surfaces")
	for surface in surfaces:
		var data: PackedByteArray = surface.blend_shapes
		assert(data.size() > 0 and data.size() % original.get_blend_shape_count() == 0)
		@warning_ignore("integer_division")
		var stride := data.size() / original.get_blend_shape_count()
		var selected := PackedByteArray()
		for target in KEEP:
			var offset := head.find_blend_shape_by_name(target) * stride
			selected.append_array(data.slice(offset, offset + stride))
		surface.blend_shapes = selected
	reduced.set("_surfaces", surfaces)
	for i in original.get_surface_count():
		var before := original.surface_get_blend_shape_arrays(i)
		var after := reduced.surface_get_blend_shape_arrays(i)
		for j in KEEP.size():
			assert(after[j] == before[head.find_blend_shape_by_name(KEEP[j])])
	head.mesh = reduced
	var packed := PackedScene.new()
	assert(packed.pack(model) == OK)
	var output := OS.get_cmdline_user_args()[1]
	assert(ResourceSaver.save(packed, output, ResourceSaver.FLAG_COMPRESS) == OK)
	var check := (load(output) as PackedScene).instantiate()
	assert(check.get_node("Armature/GeneralSkeleton/Head").mesh.get_blend_shape_count() == KEEP.size())
	check.free()
	model.free()
	print("PASS retained ", KEEP.size(), " facial targets on ", surfaces.size(), " surfaces")
	quit()
