extends SceneTree
## Check native index LODs on the actual flower clumps with no renderer.

var failed := false


func _initialize() -> void:
	var meshes := FloraGenerator.build_flower_clumps(null)
	for species: String in meshes:
		var mesh: ArrayMesh = meshes[species]
		var data := mesh.surface_get_arrays(0)
		var full: PackedInt32Array = data[Mesh.ARRAY_INDEX]
		# ArrayMesh serialises each LOD as an edge length and a packed
		# index buffer. Clumps have fewer than 65,536 vertices.
		var lods: Array = mesh.get("_surfaces")[0].get("lods", [])
		if lods.size() != 2 or not is_equal_approx(lods[0], FloraGenerator.LOD_EDGE):
			_check(false, species + " missing distant LOD")
			continue
		var packed: PackedByteArray = lods[1]
		var low := PackedInt32Array()
		for i in range(0, packed.size(), 2):
			low.append(packed.decode_u16(i))
		_check(low.size() < full.size() * 0.65, species + " geometry budget")
		var count: int = FloraGenerator.SPECIES[species].count
		var high_area := _check_blooms(data, full, count)
		var low_area := _check_blooms(data, low, count)
		var ratio := low_area / high_area
		print(species, " triangles ", full.size() / 3, " -> ", low.size() / 3, " head area ratio ", ratio)
		_check(absf(1.0 - ratio) < 0.15, species + " changed bloom coverage")
	quit(1 if failed else 0)


func _check_blooms(data: Array, indices: PackedInt32Array, count: int) -> float:
	var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var phases: PackedVector2Array = data[Mesh.ARRAY_TEX_UV]
	var stride := vertices.size() / count
	var coverage := 0.0
	var heads := {}
	for i in range(0, indices.size(), 3):
		var a := indices[i]
		var b := indices[i + 1]
		var c := indices[i + 2]
		_check(phases[a] == phases[b] and phases[b] == phases[c], "Triangle crosses wind phases")
		# Eight stem and twelve basal leaf vertices precede each bloom.
		if a % stride >= 20:
			heads[a / stride] = true
			coverage += (vertices[b] - vertices[a]).cross(vertices[c] - vertices[a]).length() * 0.5
	_check(heads.size() == count, "Every stem keeps its bloom")
	return coverage


func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		failed = true
