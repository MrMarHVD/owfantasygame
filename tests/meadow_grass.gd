extends SceneTree
## Static Highroad LODs and streamed grass must use the same silhouettes.

var failed := false


func _initialize() -> void:
	TerrainSurface.warm_up()
	GrassField._ensure_clump_noises()
	var material := preload("res://assets/shaders/grass_material.tres")
	_check(not material.shader.get_shader_uniform_list().is_empty(), "Grass shader failed to load")
	for kind: String in GrassField.MEADOW:
		_check_profile(kind)
	_check_layers()
	quit(1 if failed else 0)


func _check_profile(kind: String) -> void:
	var mesh := GrassMeshBuilder.meadow_patch(kind)
	var lods: Array = mesh.get("_surfaces")[0].get("lods", [])
	if lods.size() != 4:
		_check(false, kind + " missing detail levels")
		return
	var vertices: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var tips := PackedVector3Array()
	var areas := []
	var costs := []
	for level in 3:
		var patch := GrassMeshBuilder.meadow_patch(kind, level, false)
		var data := patch.surface_get_arrays(0)
		var points: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = data[Mesh.ARRAY_INDEX]
		var area := 0.0
		var level_tips := PackedVector3Array()
		for i in points.size():
			_check(points[i].is_finite() and points[i].y >= -.001, "Invalid meadow blade")
			if data[Mesh.ARRAY_TEX_UV][i].y == 1.0:
				level_tips.append(points[i])
		if level == 0:
			tips = level_tips
		elif level == 1:
			_check(level_tips == tips, kind + " shifted tips at first transition")
		if level > 0:
			var packed: PackedByteArray = lods[level * 2 - 1]
			_check(packed.size() == indices.size() * 2, kind + " LOD index count")
			for j in indices.size():
				_check(vertices[packed.decode_u16(j * 2)] == points[indices[j]], kind + " static LOD differs")
		for j in range(0, indices.size(), 3):
			var a := points[indices[j]]
			var b := points[indices[j+1]]
			var c := points[indices[j+2]]
			if data[Mesh.ARRAY_COLOR][indices[j]].g < .25:
				area += .5 * (b-a).cross(c-a).length()
		areas.append(area)
		costs.append(indices.size() / 3)
	_check(absf(areas[1] / areas[0] - 1.0) < .035, kind + " thins at first transition")
	_check(costs[0] <= 210 and costs[1] <= 55 and costs[2] <= 10, kind + " geometry budget")
	print(kind, " triangles ", costs, " area retention ", areas[1] / areas[0])


func _check_layers() -> void:
	var counts := [0, 0, 0]
	var dryness := [0.0, 0.0, 0.0]
	for z in range(-2, 3):
		for x in range(-2, 3):
			var tile := Vector2i(x, z)
			var layers := GrassField._build_layers(tile, 16, 8, PackedFloat32Array(), true)
			var meadow := GrassField.build_tile_buffer(tile, 16, 8)
			var ranks := {}
			for i in GrassField.MEADOW.size():
				var data: PackedFloat32Array = layers[i]
				var last := -1.0
				for j in range(0, data.size(), GrassField.FLOATS_PER_INSTANCE):
					var rank := data[j + 14]
					_check(rank > last and not ranks.has(rank), "Unsorted or duplicated meadow rank")
					_check((i == 2) == (data[j + 15] >= GrassField.FLAG_STALKS), "Seedhead outside oat stand")
					counts[i] += 1
					dryness[i] += data[j + 12]
					last = rank
					ranks[rank] = true
			_check(ranks.size() * GrassField.FLOATS_PER_INSTANCE == meadow.size(), "Lost meadow roots")
	for i in counts.size():
		_check(counts[i] > 100, "Missing " + GrassField.MEADOW[i])
		dryness[i] /= maxi(1, counts[i])
	_check(dryness[1] > dryness[0] + .2, "Fescue did not favour dry ground")
	print("Meadow counts ", counts, " mean dryness ", dryness)


func _check(condition: bool, message: String) -> void:
	if not condition and not failed:
		push_error(message)
		failed = true
