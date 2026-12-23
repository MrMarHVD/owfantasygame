extends RefCounted
## Weathered boulder groups break into scree and grit by the path.
## Place deadwood first to keep the bank beneath the nurse log clear.

const Timber := preload("res://scripts/world/groves/debris_timber.gd")
const STONES := VegetationLibrary.ROCK_MODELS

var _rng := RandomNumberGenerator.new()
var _land: RefCounted
var _batches := {}
var _library: VegetationLibrary
var _colliders := {}
var _body := preload("res://scripts/world/study_rubble.gd").new()


func build(root: Node3D, land: RefCounted) -> void:
	_land = land
	_rng.seed = WorldGen.chunk_seed(Vector2i.ZERO, 8590 if land.magic else 8591)
	_library = VegetationLibrary.new()
	_library.rock_material.set_shader_parameter("moss_amount", .72 if land.magic else .58)
	_body.name = "Outcrops"
	_body.collision_layer = 2
	_body.collision_mask = 0
	root.add_child(_body)
	for kind in STONES + ["leaf_litter", "fern", "wood_sorrel", "chips"]:
		_batches[kind] = []
	Timber.new().lay(root, land, _batches, _body)
	for i in 78:
		var z := _rng.randf_range(-59, 59)
		var dx := _rng.randf_range(3.7, 48) * (-1 if i % 2 else 1)
		var x: float = land.path_x(z) + dx
		if land.blocked(x, z):
			continue
		var radius := _rng.randf_range(.49, 1.81)
		_rock(x, z, radius)
		for j in _rng.randi_range(3, 9):
			var p := Vector2(x,z) + Vector2.from_angle(TAU * _rng.randf()) * radius * _rng.randf_range(.81, 1.93)
			_rock(p.x, p.y, radius * _rng.randf_range(.083, .53))
	_bank()
	for key: String in _batches:
		var placements: Array = _batches[key]
		if placements.is_empty():
			continue
		var mesh: Mesh
		if key == "chips":
			mesh = _chips()
		elif key in STONES:
			mesh = _library.rocks[key].mesh
		else:
			mesh = _library.forest_plants[key]
		# One valley-wide MultiMesh forces the closest rock LOD on every
		# neighbour in the colour pass and every shadow cascade. Keep
		# lightweight litter together, partition only the rock placements.
		var groups := {}
		if key in STONES:
			for tr: Transform3D in placements:
				var cell := Vector2i((Vector2(tr.origin.x, tr.origin.z) / 24.0).floor())
				groups.get_or_add(cell, []).append(tr)
		else:
			groups[Vector2i.ZERO] = placements
		for group: Array in groups.values():
			_patch(_body, key, mesh, group)


func _patch(root: Node3D, key: String, mesh: Mesh, poses: Array) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = poses.size()
	for i in poses.size():
		mm.set_instance_transform(i, poses[i])
	var patch := MultiMeshInstance3D.new()
	patch.name = key.to_pascal_case()
	patch.multimesh = mm
	if key == "chips" or key == "leaf_litter" or key.begins_with("rock_stone"):
		patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(patch)


## Narrow windrows form on the undisturbed edges. Loose fragments spill
## into the worn strip, stopping at the water film of the shallow pools.
func _bank() -> void:
	for i in 2850:
		var z := _rng.randf_range(-56, 56)
		var drift := .27 * sin(z * .71) + .15 * sin(z * 1.79)
		var side := -1.0 if i % 2 else 1.0
		var edge := 1.29 + drift * side
		var offset := absf(_rng.randfn(edge, .51)) if i % 4 else _rng.randf_range(1.8, 11.0)
		var x: float = _land.path_x(z) + side * offset
		if _land.blocked(x, z):
			continue
		if i % 3 == 0:
			_rock(x, z, _rng.randf_range(.026, .128) * minf(offset, 2.1))
			continue
		var surf: Vector2 = _land.surface(x, z, x - _land.path_x(z))
		if surf.y > -.15:
			continue
		var up := _normal(x, z, .123)
		if up.y < .88:
			continue
		var frame := Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, TAU * _rng.randf())
		var scale := _rng.randf_range(.46, .96)
		var chips := _rng.randf() < (.28 if _land.magic else .62)
		var key := "chips" if chips else "leaf_litter"
		var p := Vector3(x, surf.x + .002, z)
		_batches[key].append(Transform3D(frame.scaled(Vector3.ONE * scale), p))


func _normal(x: float, z: float, offset: float) -> Vector3:
	return Vector3(_land.height(x-offset, z) - _land.height(x+offset, z), offset*2.0,
			_land.height(x, z-offset) - _land.height(x, z+offset)).normalized()


func _rock(x: float, z: float, radius: float) -> void:
	var d := absf(x - _land.path_x(z))
	if radius < .018 or (radius > .12 and d < radius + 1.55):
		return
	if radius > .23 and _land.blocked(x, z):
		return
	if _land.magic and x > _land.path_x(z) and d < 4.2 and absf(z - 18) < 3.0:
		return
	var kind: String = STONES[_rng.randi_range(0, 3) if radius > .43 else _rng.randi_range(4, 5)]
	var rock: Dictionary = _library.rocks[kind]
	var up := _normal(x, z, radius * .71)
	var p := Vector3(x, _land.height(x, z) - radius * .071, z)
	var scale: float = radius / rock.radius
	var frame := Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, _rng.randf() * TAU)
	_batches[kind].append(Transform3D(frame.scaled(Vector3.ONE * scale), p))
	if radius < .43:
		return
	_land.reserve_rock(x, z, radius * .87)
	if not _colliders.has(kind):
		_colliders[kind] = rock.mesh.create_convex_shape(true, true)
	var shape := CollisionShape3D.new()
	shape.shape = _colliders[kind]
	shape.transform = Transform3D(frame.scaled(Vector3.ONE * scale), p)
	_body.add_rock(shape)


## Folded cedar flakes with dark bark on one edge and a lighter split.
func _chips() -> ArrayMesh:
	var surface := TreeGenerator.SurfaceArrays.new()
	for i in 8:
		var axis := Vector3.RIGHT.rotated(Vector3.UP, TAU * _rng.randf())
		var side := axis.cross(Vector3.UP)
		var center := Vector3(_rng.randf_range(-.17,.17), .005, _rng.randf_range(-.17,.17))
		var length := _rng.randf_range(.055,.196)
		var width := length * _rng.randf_range(.039,.14)
		var tint := Color(.24,.097,.038) * _rng.randf_range(.35,1.1)
		for j in 4:
			var p := center + axis * length * (j / 3.0 - .5)
			var w := width * _rng.randf_range(.52,1.36)
			p.y += .006 * sin(1.05*j)
			var k := surface.add_vertex(p - side*w, Vector3.UP, axis, Vector2.ZERO, Vector2.ZERO, tint * .48)
			surface.add_vertex(p + side*w + Vector3.UP*.003, Vector3.UP, axis, Vector2.ZERO, Vector2.ZERO, tint)
			if j:
				surface.indices.append_array([k-2,k,k+1,k-2,k+1,k-1])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surface.to_mesh_arrays())
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.roughness = .94
	mesh.surface_set_material(0, material)
	return mesh
