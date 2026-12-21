extends SceneTree
## Check native index LODs on the actual flower clumps with no renderer.

const Herbs := preload("res://scripts/highroad/highroad_herbs.gd")
var failed := false


func _initialize() -> void:
	var meshes := FloraGenerator.build_flower_clumps(null)
	var herbs := Herbs.new()
	herbs._rng.seed = 731
	for species: String in meshes:
		var shape: Dictionary = FloraGenerator.SPECIES[species]
		_check_mesh(species, meshes[species], shape.count, shape.petals)
		_check_mesh("Highroad " + species, herbs.flower(species, null), 4, shape.petals)
	quit(1 if failed else 0)


func _check_mesh(species: String, mesh: ArrayMesh, count: int, petals: int) -> void:
	var data := mesh.surface_get_arrays(0)
	var full: PackedInt32Array = data[Mesh.ARRAY_INDEX]
	var high_area := _check_blooms(data, full, count, petals)
	_check(full.size() / (3 * count) > 160, species + " lacks close detail")
	# ArrayMesh serialises each LOD as an edge length and a packed
	# index buffer. Clumps have fewer than 65,536 vertices.
	var lods: Array = mesh.get("_surfaces")[0].get("lods", [])
	var edges := [FloraGenerator.MID_EDGE, FloraGenerator.LOD_EDGE, FloraGenerator.FIELD_EDGE]
	if lods.size() != edges.size() * 2:
		_check(false, species + " missing flower LODs")
		return
	var previous := full.size()
	var previous_area := high_area
	for level in edges.size():
		var edge: float = edges[level]
		_check(is_equal_approx(lods[level * 2], edge), species + " incorrect LOD threshold")
		var packed: PackedByteArray = lods[level * 2 + 1]
		var low := PackedInt32Array()
		for i in range(0, packed.size(), 2):
			low.append(packed.decode_u16(i))
		_check(low.size() < previous * 0.70, species + " geometry budget")
		var area := _check_blooms(data, low, count, petals)
		if edge == FloraGenerator.FIELD_EDGE:
			_check(low.size() == count * 6 * 3, species + " distant silhouette budget")
			_check(absf(area / previous_area - 1.0) < .001, species + " coverage changed at field switch")
		previous = low.size()
		previous_area = area
		var ratio := area / high_area
		print(species, " triangles ", full.size() / 3, " -> ", low.size() / 3, " head area ratio ", ratio)
		_check(absf(1.0 - ratio) < 0.15, species + " changed bloom coverage")


func _check_blooms(data: Array, indices: PackedInt32Array, count: int, petals: int) -> float:
	var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var phases: PackedVector2Array = data[Mesh.ARRAY_TEX_UV]
	var wind: PackedVector2Array = data[Mesh.ARRAY_TEX_UV2]
	var stride := vertices.size() / count
	var coverage := 0.0
	var heads := {}
	var leaf_size := 3 * FloraGenerator.LEAF_STEPS + 1
	var head_start := FloraGenerator.STEM_NODES.size() * 4 + FloraGenerator.LEAVES * leaf_size
	var disk := head_start + petals * FloraGenerator.PETAL_VERTICES + int(petals >= 8)
	for i in range(0, indices.size(), 3):
		var a := indices[i]
		var b := indices[i + 1]
		var c := indices[i + 2]
		_check(phases[a] == phases[b] and phases[b] == phases[c], "Triangle crosses wind phases")
		if a % stride >= head_start:
			heads[a / stride] = true
			_check(wind[a] == wind[b] and wind[a] == wind[c], "Bloom bends apart in wind")
			var face := (vertices[c] - vertices[a]).cross(vertices[b] - vertices[a])
			if a % stride < disk or a % stride == stride - 5:
				# The line between the receptacle and pollen disk is the axis
				# of the bloom. Reversed faces put black wedges along the lip.
				var top := (a / stride) * stride + disk
				_check(face.dot(vertices[top] - vertices[top + 1]) > 0.0, "Inverted petal")
			coverage += face.length() * .5
	_check(heads.size() == count, "Every stem keeps its bloom")
	return coverage


func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		failed = true
