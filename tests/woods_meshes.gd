extends SceneTree
## Compare dense woodland meshes with the meadow variants from the same seed.
## godot --headless -s res://tests/woods_meshes.gd

var _failed := false


func _initialize() -> void:
	_check_texture_bounds()
	var library := VegetationLibrary.new()
	library.generate_now()
	var meadow := Vector2i.ZERO
	var woods := Vector2i.ZERO
	var card_area := Vector2.ZERO
	for variant: Dictionary in TreeSpecies.TREE_VARIANTS + TreeSpecies.BUSH_VARIANTS:
		var bush: bool = variant.species.has("stems")
		var plant: Dictionary = (library.bushes if bush else library.trees)[variant.name]
		for lod: String in ["near", "far"]:
			var label: String = variant.name + " " + lod
			var original: ArrayMesh = plant[lod]
			var compact: ArrayMesh = plant["woods_" + lod]
			if variant.species.get("flat_leaves", false):
				_check(compact == original, label + " should reuse the meadow conifer")
				continue
			for i in 2:
				_check(compact.surface_get_material(i) == original.surface_get_material(i), label + " changed material")
				meadow += Vector2i(original.surface_get_array_index_len(i) / 3, original.surface_get_array_len(i))
				woods += Vector2i(compact.surface_get_array_index_len(i) / 3, compact.surface_get_array_len(i))
			if not bush:
				_check_trunk(label, original.surface_get_arrays(0), compact.surface_get_arrays(0))
			var a := original.surface_get_arrays(1)
			var b := compact.surface_get_arrays(1)
			card_area += Vector2(_area(a), _area(b))
			var ratio := _bounds(b).size / _bounds(a).size
			_check(ratio[ratio.min_axis_index()] > 0.8, label + " sparse crown")
	print("Total card area before/after (m²): ", card_area)
	_check(card_area.y < card_area.x * 0.5, "Excessive woodland leaf overlap")
	print("Triangles, vertices per set of broadleaf variants: ", meadow, " -> ", woods)
	_check(woods.x < meadow.x * 0.45 and woods.y < meadow.y * 0.60, "Woodland geometry budget exceeded")
	quit(1 if _failed else 0)


func _check_trunk(label: String, original: Array, compact: Array) -> void:
	var vertices: PackedVector3Array = original[Mesh.ARRAY_VERTEX]
	var count := 0
	# Each tube's seam duplicates its first vertex. The trunk is the first
	# tube, ending with an entire ring of coincident vertices at its tip.
	while count + 1 < vertices.size() and vertices[count] != vertices[count + 1]:
		count += 1
	for channel in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV]:
		_check(original[channel].slice(0, count) == compact[channel].slice(0, count), label + " trunk or UV drift")
	var repeats: PackedFloat32Array = compact[Mesh.ARRAY_CUSTOM0]
	_check(repeats.slice(0, count * 2) == original[Mesh.ARRAY_CUSTOM0].slice(0, count * 2), label + " bark scale drift")


func _check_texture_bounds() -> void:
	for species: String in TreeGenerator.LEAF_BOUNDS:
		var texture := Image.new()
		var path := VegetationLibrary.TEXTURE_DIR + "leaf_cluster_" + species + ".png"
		_check(texture.load_png_from_buffer(FileAccess.get_file_as_bytes(path)) == OK, "Missing " + path)
		var bounds: Vector3 = TreeGenerator.LEAF_BOUNDS[species]
		var uv_rect := Rect2(bounds.x, bounds.z, bounds.y - bounds.x, 1.0 - bounds.z)
		var size := Vector2(texture.get_size())
		var used := Rect2(texture.get_used_rect())
		var pixels := Rect2(uv_rect.position * size, uv_rect.size * size)
		_check(pixels.encloses(used), species + " clipped visible foliage")


func _bounds(arrays: Array) -> AABB:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var box := AABB(vertices[0], Vector3.ZERO)
	for vertex in vertices:
		box = box.expand(vertex)
	return box


func _area(arrays: Array) -> float:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var area := 0.0
	for i in range(0, indices.size(), 3):
		var a := vertices[indices[i]]
		var ab := vertices[indices[i + 1]] - a
		var ac := vertices[indices[i + 2]] - a
		area += 0.5 * ab.cross(ac).length()
	return area


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failed = true
		push_error(message)
