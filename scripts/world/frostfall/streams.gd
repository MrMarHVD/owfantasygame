extends "res://scripts/world/alpine/river.gd"
## Frostfall's braids share one continuous surface so forks and confluences
## have no seams. The terrain cuts its exposed shingle bars out of this sheet.

const Rubble := preload("res://scripts/world/study_rubble.gd")
const WATER := preload("res://assets/frostfall/streams.gdshader")
const WEST := -44
const NORTH := -46
const SOUTH := 182
const SHINGLE_START := NORTH + 3
const SUBDIV := 4
const BANK_REACH := 8.0
const STRIDE := -WEST * 2 * SUBDIV + 1

var _foam := PackedFloat32Array()


func build(parent: Node3D, land: RefCounted) -> void:
	_land = land
	_meshes = sculpts()
	_random.seed = WorldGen.chunk_seed(Vector2i(WEST, SHINGLE_START), 29848)
	_batches.clear()
	_foam.resize(STRIDE * ((SOUTH - NORTH) * SUBDIV + 1))
	_foam.fill(0.0)
	_shingle(parent)
	var material := ShaderMaterial.new()
	material.shader = WATER
	material.set_shader_parameter("wind", preload("res://assets/textures/water/wind.png"))
	var water := MeshInstance3D.new()
	water.name = "Meltwater"
	water.mesh = _braids()
	water.material_override = material
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(water)
	_foam.clear()


func _braids() -> ArrayMesh:
	var points := PackedVector3Array()
	var velocity := PackedVector2Array()
	var banks := PackedVector2Array()
	var triangles := PackedInt32Array()
	var ids := PackedInt32Array()
	ids.resize(_foam.size())
	ids.fill(-1)
	for row in (SOUTH - NORTH) * SUBDIV + 1:
		var z := NORTH + float(row) / SUBDIV
		var water: float = _land.level(z)
		for col in STRIDE:
			var x := WEST + float(col) / SUBDIV
			var distance: float = _land.channel(x, z)
			# Continue under the gravel bars so a broken bank exposes
			# continuous meltwater all the way into the depression.
			if distance > BANK_REACH:
				continue
			var i := row * STRIDE + col
			var a := points.size()
			ids[i] = a
			points.append(Vector3(x, water, z))
			velocity.append(_land.current(x, z))
			banks.append(Vector2(_foam[i], -distance))
			if row == 0 or col == 0:
				continue
			var b := ids[i - 1]
			var c := ids[i - STRIDE]
			var d := ids[i - STRIDE - 1]
			if b >= 0 and c >= 0 and d >= 0:
				triangles.append_array([d, c, b, c, a, b])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = velocity
	arrays[Mesh.ARRAY_TEX_UV2] = banks
	arrays[Mesh.ARRAY_INDEX] = triangles
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _shingle(parent: Node3D) -> void:
	var body := Rubble.new()
	body.name = "FordStones"
	body.collision_layer = 2
	parent.add_child(body)
	var shapes: Array[Shape3D] = []
	for kind in 3:
		shapes.append(_meshes[kind].create_convex_shape(true, true))
	# Gravel gathers on the insides of bends in long, broken tongues.
	for i in 11500:
		var z := _random.randf_range(SHINGLE_START, SOUTH - 3.0)
		var x := _random.randf_range(WEST, -WEST)
		var bank: float = _land.channel(x, z)
		if bank > 0.18:
			continue
		var flow: Vector2 = _land.current(x, z)
		if bank > -0.44 and _random.randf() < 0.55:
			for j in _random.randi_range(9, 26):
				var p := Vector2(x, z) + flow * _random.randfn(0, 0.87)
				p += flow.orthogonal() * _random.randfn(0, 0.26)
				_erratic(body, shapes, p, 0.037 + 0.19 * pow(_random.randf(), 3), true)
		if bank < -0.28 and _random.randf() < 0.105:
			var radius := _random.randf_range(0.32, 1.05)
			_erratic(body, shapes, Vector2(x, z), radius, false)
			for j in _random.randi_range(1, 4):
				var p := Vector2(x, z) + flow.rotated(_random.randf_range(-2, 2)) * radius * 1.5
				_erratic(body, shapes, p, radius * _random.randf_range(0.22, 0.58), false)
	# Broken shelves cross the shallow western ford. The larger shoulders
	# break the current, leaving an open run between the outcrops.
	var drops := SphereMesh.new()
	drops.radius = .013
	drops.height = .046
	drops.radial_segments = 5
	drops.rings = 2
	var mist := StandardMaterial3D.new()
	mist.albedo_color = Color("a4c2ca")
	mist.roughness = .19
	drops.material = mist
	for shelf: Vector3 in [
		Vector3(-5.45, 24.2, .76), Vector3(-7.5, 21.1, 1.05),
		Vector3(-4.24, 19.4, .84), Vector3(-6.05, 16.7, .61),
		Vector3(-8.67, 15.1, 1.18), Vector3(-3.91, 14.5, .55),
		Vector3(-8.1, 8.1, .91), Vector3(-11.6, 6.5, 1.11),
		Vector3(-4.95, 5.44, .77), Vector3(-8.91, 39.0, .87),
		Vector3(-7.58, 41.5, .63), Vector3(-4.75, 43.37, .89),
	]:
		var p := Vector2(shelf.x, shelf.y)
		var flow: Vector2 = _land.current(p.x, p.y)
		_erratic(body, shapes, p, shelf.z, false)
		for j in 6:
			var q := p + flow.rotated(_random.randf_range(-2.1, 2.1)) * shelf.z * _random.randf_range(1.0, 1.61)
			_erratic(body, shapes, q, shelf.z * _random.randf_range(.27, .65), false)
		if _land.channel(p.x, p.y) < 0:
			_breakers(parent, drops, p, flow, shelf.z)
	_place_stones(body)


func _breakers(parent: Node3D, drops: Mesh, p: Vector2, flow: Vector2, radius: float) -> void:
	var spray := CPUParticles3D.new()
	var face := p - flow * radius * .85
	spray.position = Vector3(face.x, _land.level(face.y) + .075, face.y)
	spray.rotation.y = flow.angle_to(Vector2.DOWN)
	spray.mesh = drops
	spray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	spray.visibility_range_end = 33
	spray.use_fixed_seed = true
	spray.seed = _random.randi()
	spray.amount = 53
	spray.lifetime = .55
	spray.preprocess = .6
	spray.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	spray.emission_box_extents = Vector3(radius, .065, .18)
	spray.direction = Vector3(0, .89, .46)
	spray.spread = 48
	spray.gravity = Vector3.DOWN * 9.8
	spray.initial_velocity_min = 1.25
	spray.initial_velocity_max = 2.73
	spray.particle_flag_align_y = true
	spray.scale_amount_min = .32
	spray.scale_amount_max = .96
	parent.add_child(spray)


func _erratic(body: Rubble, shapes: Array[Shape3D], p: Vector2, radius: float, gravel: bool) -> void:
	var bank: float = _land.channel(p.x, p.y)
	if bank > 0.45 or (gravel and bank < -0.65):
		return
	var bed: float = _land.height(p.x, p.y)
	var depth: float = _land.level(p.y) - bed
	var kind := _random.randi_range(3, 4) if gravel else _random.randi_range(0, 2)
	var bounds := _meshes[kind].get_aabb()
	var size := 2.0 * radius / bounds.size.x
	var rise := size * _random.randf_range(0.66, 1.11)
	if radius > 0.49:
		rise = maxf(rise, (depth + radius * _random.randf_range(0.38, 0.80)) / bounds.end.y)
	var clearance := rise * bounds.end.y - depth
	if clearance < -0.28:
		return
	var frame := Basis(Vector3.UP, _random.randf_range(0.0, TAU))
	frame *= Basis(Vector3.RIGHT, _random.randf_range(-0.18, 0.18))
	frame = frame.scaled_local(Vector3(size, rise, size * _random.randf_range(0.79, 1.17)))
	var pose := Transform3D(frame, Vector3(p.x, bed, p.y))
	var grade: float = _land.level(p.y) - _land.level(p.y + 1.0)
	var data := Color(depth, grade, _random.randf() * 0.66, _random.randf())
	var key := Vector2i(kind, floori(p.y / PATCH))
	if not _batches.has(key):
		_batches[key] = []
	_batches[key].append([pose, data])
	if radius >= .45 and clearance > 0.0:
		_land.erratics.append(Vector3(p.x, p.y, radius))
	if not gravel and radius > 0.30:
		var collider := CollisionShape3D.new()
		collider.shape = shapes[kind]
		collider.transform = pose
		body.add_rock(collider)
		if clearance > -0.11:
			_bow_wave(p, radius)


## Stamp in stream-local coordinates. Water piles up on the upstream face,
## then two narrow jets converge downstream while bubbles dissipate.
func _bow_wave(p: Vector2, radius: float) -> void:
	var flow: Vector2 = _land.current(p.x, p.y)
	var centre := (p - Vector2(WEST, NORTH)) * SUBDIV
	var reach := ceilf(5.5 * radius * SUBDIV)
	var rows := (SOUTH - NORTH) * SUBDIV + 1
	for y in range(maxi(0, floori(centre.y - reach)), mini(rows, ceili(centre.y + reach))):
		for x in range(maxi(0, floori(centre.x - reach)), mini(STRIDE, ceili(centre.x + reach))):
			var offset := (Vector2(x, y) - centre) / (SUBDIV * radius)
			var along := offset.dot(flow)
			if along < -1.6 or along > 5.2:
				continue
			var edge := maxf(0.0, 0.87 + minf(0, along) * 0.53 - maxf(0, along) * 0.16)
			var strength := smoothstep(-1.6, -0.78, along) * (1.0 - smoothstep(0.82, 5.2, along))
			strength *= 1.0 - smoothstep(0.05, 0.83, absf(absf(offset.cross(flow)) - edge))
			var index := y * STRIDE + x
			_foam[index] = maxf(_foam[index], strength)
