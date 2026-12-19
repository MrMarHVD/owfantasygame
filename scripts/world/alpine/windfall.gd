extends "res://scripts/highroad/highroad_deadfall.gd"
## Fallen spruce on sheltered ground. Reject unsupported spans and reserve
## the wood before the ground cover is planted.

func scatter(host: Node3D, land: RefCounted, area := Rect2i(-64, -128, 128, 224)) -> void:
	var material := ShaderMaterial.new()
	material.shader = WOOD
	material.set_shader_parameter("sink_range", SINK_RANGE)
	material.set_shader_parameter("bark", preload("res://assets/textures/vegetation/Bark007_1K-JPG_Color.jpg"))
	material.set_shader_parameter("relief", preload("res://assets/textures/vegetation/Bark007_1K-JPG_NormalGL.jpg"))
	material.set_shader_parameter("moss", preload("res://assets/textures/terrain/leafy_grass_diff_2k.jpg"))
	for row in range(floori(area.position.y / 32.0), ceili(area.end.y / 32.0)):
		for col in range(floori(area.position.x / 32.0), ceili(area.end.x / 32.0)):
			_rng.seed = hash([land.seed, row, col, 591])
			_wood = Surface.new()
			for i in 34:
				var x := (col + _rng.randf()) * 32.0
				var z := (row + _rng.randf()) * 32.0
				if Rect2(area).has_point(Vector2(x, z)) and land.tree_cover(x, z) > .57 and land.height(x, z) - land.datum(z) < 125:
					_log(land, Vector3(x, 0, z))
			if _wood.vertices.is_empty():
				continue
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _wood.to_mesh_arrays())
			mesh.surface_set_material(0, material)
			var wood := MeshInstance3D.new()
			wood.mesh = mesh
			wood.visibility_range_end = SINK_RANGE.y + 24.0
			host.add_child(wood)


func _log(land: RefCounted, p: Vector3) -> void:
	var radius := _rng.randf_range(.046, .18)
	var half := Vector3.RIGHT.rotated(Vector3.UP, TAU * _rng.randf()) * _rng.randf_range(.6, 1.8)
	var a := p - half
	var b := p + half
	a.y = land.height(a.x, a.z) + radius * .54
	b.y = land.height(b.x, b.z) + radius * .3
	if absf(a.y - b.y) > .6 * half.length():
		return
	var samples := ceili(a.distance_to(b) / radius)
	for i in samples + 1:
		var at := a.lerp(b, float(i) / samples)
		if land.blocked(at.x, at.z) or absf(at.y - land.height(at.x, at.z)) > radius:
			return
	for i in samples + 1:
		var at := a.lerp(b, float(i) / samples)
		land.register_wood(at, radius)
	var axis := a.direction_to(b)
	var side := axis.cross(Vector3.UP).normalized()
	var wet: float = .31 + land.tree_cover(p.x, p.z) * .45
	_bough(a, b, radius, radius * .56, wet, 16)
	for i in 5:
		var start := a.lerp(b, _rng.randf_range(.12, .87))
		var ray := side.rotated(axis, _rng.randf_range(.11, 3.0))
		_bough(start, start + (ray + axis * .73) * radius * _rng.randf_range(1.5, 3.6),
				radius * .26, radius * .09, wet, 7)
	if radius > .11:
		for i in 4:
			var start := a.lerp(b, _rng.randf_range(.16, .58))
			_bracket(start + (side * .7 + Vector3.UP * _rng.randf_range(.05, .54)) * radius,
					side, radius * _rng.randf_range(.27, .59))
