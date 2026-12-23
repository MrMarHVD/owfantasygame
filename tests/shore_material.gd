extends SceneTree
## Compare the shader's shore input with the independently sampled water
## surface, including a shared edge, skirts and a lower resolution tile.
## godot --headless --path . -s res://tests/shore_material.gd

var _failed := false


func _initialize() -> void:
	TerrainSurface.warm_up()
	_check_shader()
	var lakes := WorldGen.lakes_in_rect(Rect2(-1800, -1800, 3600, 3600))
	_check(not lakes.is_empty(), "No lake to test")
	if not lakes.is_empty():
		_check_shore(lakes[0])
	_check_inland()
	quit(1 if _failed else 0)


func _check_shader() -> void:
	var terrain := TerrainStreamer.new()
	var material: ShaderMaterial = preload("res://assets/shaders/terrain_material.tres")
	terrain.material = material
	terrain._ready()
	var uniforms := material.shader.get_shader_uniform_list()
	for name in [&"sea_level", &"ocean_sand", &"lake_sand"]:
		_check(uniforms.any(func(entry: Dictionary) -> bool: return entry.name == name), "Missing " + name)
	_check(material.get_shader_parameter("sea_level") == WorldGen.SEA_LEVEL, "Sea level mismatch")
	_check(material.get_shader_parameter("ocean_sand") == TerrainSurface.OCEAN_SAND, "Beach mismatch")
	_check(material.get_shader_parameter("lake_sand") == TerrainSurface.LAKE_SAND, "Lake bank mismatch")
	terrain.free()


func _check_shore(lake: Dictionary) -> void:
	var center: Vector2 = lake.center
	var level: float = lake.level
	var origin := center.round() - Vector2(0, 32)
	var east := _colors(origin, 64)
	var west := _colors(origin - Vector2(64, 0), 64)
	var coarse := _colors(origin, 32)
	var bed := 0
	var bank := 0
	var dry := 0
	for z in 65:
		var edge := east[z * 65]
		_check(edge == west[z * 65 + 64], "Different mask across adjacent tiles")
		_check(edge == east[65 * 65 + 65 * 2 + z], "Skirt lost its shore mask")
		for x in 65:
			var p := origin + Vector2(x, z)
			var c := east[z * 65 + x]
			if x % 2 == 0 and z % 2 == 0:
				_check(c == coarse[z / 2 * 33 + x / 2], "LOD boundary mismatch")
			var h := WorldGen.get_height(p.x, p.y)
			var plane := TerrainSurface.water_plane(p.x, p.y, [lake])
			# Allow for 8-bit colour storage on the GPU.
			var decoded := roundf(c.a * 255) / 255 * 4.0 - 2.0
			_check(absf(decoded - clampf(h - plane, -2.0, 2.0)) < 0.009, "Incorrect shore height")
			if h < plane:
				_check(WorldGen.get_water_level(p.x, p.y) == level, "Flooded a dry bank")
				bed += 1
			elif h - plane < TerrainSurface.LAKE_SAND.y:
				bank += 1
			else:
				dry += 1
	_check(bed > 0 and bank > 0 and dry > 0, "Incomplete shore transition")
	print("Lake ", center, " bed ", bed, " bank ", bank, " grassland ", dry)


func _check_inland() -> void:
	var inland := _colors(Vector2.ZERO, 64)
	for c in inland:
		_check(c.a == 1.0, "Dry land has a waterline")


func _colors(origin: Vector2, cells: int) -> PackedColorArray:
	return TerrainMesher.build_node_arrays(origin.x, origin.y, 64.0, cells,
		TerrainMesher.build_indices(cells))[Mesh.ARRAY_COLOR]


func _check(ok: bool, message: String) -> void:
	if not ok and not _failed:
		push_error(message)
		_failed = true
