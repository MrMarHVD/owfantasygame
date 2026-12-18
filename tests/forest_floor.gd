extends SceneTree
## Terrain and grass share glade boundaries across chunk and LOD changes.
## godot --headless -s res://tests/forest_floor.gd

var _failures := 0
var _sampler := WorldGen.ClearingSampler.new()


func _initialize() -> void:
	TerrainSurface.warm_up()
	GrassField._ensure_clump_noises()
	var material := preload("res://assets/shaders/terrain_material.tres")
	_check(not material.shader.get_shader_uniform_list().is_empty(), "Terrain shader failed to parse")
	_check_meadow()
	var clearings: Array[Vector2] = []
	for z in range(-8, 9):
		for x in range(-8, 9):
			clearings.append_array(WorldGen.get_clearings(Vector2i(x, z)))
	_check(clearings.size() >= 4, "Expected several glades near spawn")
	for center in clearings:
		var cover := TerrainSurface.get_cover(center.x, center.y, _sampler)
		_check(cover.b == 0.0, "Tree cover at clearing centre")
		_check(cover.r >= WorldGen.get_moisture(center.x, center.y), "Drying out a clearing")
		_check(cover.g <= 0.321, "Bare soil dominating a clearing")
	if not clearings.is_empty():
		_check_edges(clearings[0])
		_check_blades(clearings.slice(0, 6))
	print("Forest floor failures: ", _failures)
	quit(1 if _failures else 0)


func _check_meadow() -> void:
	for z in range(-64, 65, 4):
		for x in range(-64, 65, 4):
			var moisture := WorldGen.get_moisture(x, z)
			var dirt := TerrainSurface.get_dirt_amount(x, z, moisture)
			_check(TerrainSurface.get_cover(x, z, _sampler) == Color(moisture, dirt, 0.0), "Spawn meadow changed")


func _check_edges(center: Vector2) -> void:
	# Bisect a glade, comparing the shared edge and the skirt with its
	# neighbours at both the same and half the resolution.
	var x := floorf(center.x)
	var z := floorf(center.y) - 32.0
	var left := _colors(x - 64.0, z, 64)
	var right := _colors(x, z, 64)
	var coarse := _colors(x, z, 32)
	var shaded := 0
	var open := 0
	for i in 65:
		var cover := right[65 * i]
		_check(cover == left[65 * i + 64], "Gap in forest colour between terrain chunks")
		_check(cover == right[65 * 65 + 2 * 65 + i], "Skirt changed ground cover")
		if i % 2 == 0:
			_check(cover == coarse[33 * (i / 2)], "Forest colour changed across LOD")
		_check(is_equal_approx(cover.b, WorldGen.get_canopy(x, z + i)), "Canopy detached from terrain")
		if cover.b > 0.5:
			shaded += 1
		elif cover.b == 0.0:
			open += 1
	_check(shaded > 0 and open > 0, "Edge must sample both forest and clearing")


func _colors(x: float, z: float, cells: int) -> PackedColorArray:
	var arrays := TerrainMesher.build_node_arrays(x, z, 64.0, cells, TerrainMesher.build_indices(cells))
	return arrays[Mesh.ARRAY_COLOR]


func _check_blades(clearings: Array[Vector2]) -> void:
	var samples := Vector2.ZERO
	var counts := Vector2.ZERO
	var heights := Vector2.ZERO
	for center in clearings:
		var tile := Vector2i((center / 16.0).floor())
		for z in range(-2, 3):
			for x in range(-2, 3):
				var coord := tile + Vector2i(x, z)
				var origin := Vector2(coord) * 16.0
				var buffer := GrassField.build_tile_buffer(coord, 16.0, 8.0)
				if x == 0 and z == 0:
					_check(buffer == GrassField.build_tile_buffer(coord, 16.0, 8.0), "Grass changed on reload")
				for j in 16:
					for i in 16:
						var zone := _zone(origin + Vector2(i + 0.5, j + 0.5))
						if zone >= 0:
							samples[zone] += 1
				for i in range(0, buffer.size(), GrassField.FLOATS_PER_INSTANCE):
					var zone := _zone(origin + Vector2(buffer[i + 3], buffer[i + 11]))
					if zone >= 0:
						counts[zone] += 1
						heights[zone] += buffer[i + 5]
	_check(samples.x > 1000 and samples.y > 1000, "Insufficient clearing or shaded samples")
	var density := counts / samples
	var mean_height := heights / counts
	print("Clearing, canopy clumps/m² ", density, " mean vertical scale ", mean_height)
	_check(density.x > 6.5, "Glades lost their grass")
	_check(density.y > 0.2 and density.y < 0.3 * density.x, "Shaded grass density out of range")
	_check(mean_height.y < mean_height.x * 0.8, "Tall meadow grass under canopy")


func _zone(point: Vector2) -> int:
	if WorldGen.get_forest_weight(point.x, point.y) > 0.99:
		var clearing := WorldGen.get_clearing_weight(point.x, point.y)
		if clearing > 0.99:
			return 0
		if clearing < 0.01:
			return 1
	return -1


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failures += 1
		push_error(message)
