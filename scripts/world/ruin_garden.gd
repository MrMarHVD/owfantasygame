class_name RuinGarden
extends RefCounted
## Grounded fragments of the Sunwell garden. Everything is local to the
## streamed site. All sites share one small mesh library and wind materials.

const VIEWS := {"flags": 72.0, "rubble": 64.0, "bells": 70.0}
const BEDS := {"wall": Vector2(2.4, 0.6), "pillar": Vector2(0.6, 0.7),
	"gate": Vector2(3.6, 1.1), "relic": Vector2(1.8, 1.7)}
static var _meshes: Dictionary = {}

var _rng := RandomNumberGenerator.new()
var _terrain := WorldGen.HeightSampler.new()
var _root: Node3D
var _instances: Dictionary = {}
var _gate: Vector3
var _chest: Vector3


static func decorate(root: Node3D, pieces: Array[Node3D], site_seed: int) -> void:
	var garden := RuinGarden.new()
	garden.plan(root, pieces, site_seed)
	garden._batch()


func _batch() -> void:
	if _meshes.is_empty():
		_meshes = ForestFlora.new().build_clumps()
		_meshes["bells"] = _bellflowers()
		_meshes["flags"] = _stone(false)
		_meshes["rubble"] = _stone(true)
	for kind: String in _instances:
		var transforms: Array = _instances[kind]
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = _meshes[kind]
		batch.instance_count = transforms.size()
		for i in transforms.size():
			batch.set_instance_transform(i, transforms[i])
		var group := MultiMeshInstance3D.new()
		group.name = "Garden_" + kind
		group.multimesh = batch
		group.visibility_range_end = VIEWS.get(kind, ForestFlora.DISTANCES.get(kind, 36.0) + 12.0)
		group.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_root.add_child(group)


## Return CPU transforms before uploading to the renderer.
func plan(root: Node3D, pieces: Array[Node3D], site_seed: int) -> Dictionary:
	_root = root
	_rng.seed = hash([site_seed, "garden"])
	_instances = {}
	for piece in pieces:
		match piece.get_meta("kind"):
			"gate":
				_gate = piece.position.slide(Vector3.UP)
			"chest":
				_chest = piece.position.slide(Vector3.UP)
	_path(_gate + Vector3.BACK * 6.0, _gate)
	_path(_gate, _chest.move_toward(_gate, 1.0))
	for piece in pieces:
		var kind: String = piece.get_meta("kind")
		if BEDS.has(kind):
			_footing(piece.transform, kind)
	return _instances


## Flagstone courses lead through the entrance to the actual loot location.
## Leave gaps for the forest floor to show through, especially on the approach.
func _path(start: Vector3, end: Vector3) -> void:
	var axis := start.direction_to(end)
	var across := axis.cross(Vector3.UP)
	var length := start.distance_to(end)
	var depth := 0.47
	for i in floori(length / depth):
		var row := start + axis * (i + 0.5) * depth
		var offset := -1.0 + _rng.randf_range(-0.12, 0.09)
		while offset < 0.78:
			var width := minf(1.0 - offset, _rng.randf_range(0.39, 0.86))
			var center := row + across * (offset + width * 0.5)
			offset += width
			if _rng.randf() < 0.16 + 0.47 * smoothstep(5.0, 10.0, row.z):
				continue
			var yaw := atan2(axis.x, axis.z) + _rng.randf_range(-0.07, 0.07)
			_place("flags", center, Vector3(width - 0.02, _rng.randf_range(0.032, 0.068), depth - 0.018), yaw)
		for side: int in [-1, 1]:
			var edge := row + across * side * _rng.randf_range(1.18, 1.68)
			if _rng.randf() < 0.54:
				_plant("wood_sorrel", edge, _rng.randf_range(0.52, 1.1))
			if _rng.randf() < 0.37:
				_plant("plantain", edge, _rng.randf_range(0.4, 0.89))


## Broken stones at the wall, deep shade at their base and flowering margins.
## The chest and both sides of the central passage stay clear of tall growth.
func _footing(frame: Transform3D, kind: String) -> void:
	var half: Vector2 = BEDS[kind]
	for side: int in [-1, 1]:
		for i in ceili(half.x * 1.4):
			var x := _rng.randf_range(-half.x, half.x)
			if kind == "gate":
				x = (1.93 + _rng.randf() * 1.47) * (1 if i % 2 else -1)
			var hub := frame * Vector3(x, 0, side * (half.y + _rng.randf_range(0.14, 0.47)))
			if not _clear(hub):
				continue
			var width := _rng.randf_range(0.25, 0.63)
			var dimensions := Vector3(width, width * _rng.randf_range(0.15, 0.37), width * 0.7)
			_place("rubble", hub, dimensions, _rng.randf() * TAU)
			for j in 4:
				var point := hub + Vector3.BACK.rotated(Vector3.UP, _rng.randf() * TAU) * _rng.randf_range(0.25, 0.93)
				if not _clear(point):
					continue
				match j:
					0:
						_plant("fern", point, _rng.randf_range(0.55, 1.14))
					1:
						_plant("bells" if _rng.randf() < 0.46 else "bramble", point, _rng.randf_range(0.68, 1.12))
					2:
						_plant("wood_sorrel", point, _rng.randf_range(0.75, 1.37))
					3:
						_place("rubble", point, dimensions * _rng.randf_range(0.21, 0.52), _rng.randf() * TAU)


func _clear(point: Vector3) -> bool:
	var flat := point.slide(Vector3.UP)
	var nearest := Geometry3D.get_closest_point_to_segment(flat, _gate, _chest)
	return flat.length_squared() < 135.0 and flat.distance_squared_to(nearest) > 1.56 \
			and (point.z < _gate.z or absf(point.x - _gate.x) > 1.25)


func _plant(kind: String, point: Vector3, size: float) -> void:
	_place(kind, point, Vector3.ONE * size, _rng.randf() * TAU)


func _place(kind: String, point: Vector3, dimensions: Vector3, yaw: float) -> void:
	var world := _root.to_global(point)
	point.y = _terrain.get_height(world.x, world.z) - _root.global_position.y
	var normal := _root.global_basis.inverse() * _terrain.get_normal(world.x, world.z)
	var basis := Basis(Quaternion(Vector3.UP, normal)) * Basis(Vector3.UP, yaw)
	_instances.get_or_add(kind, []).append(Transform3D(basis.scaled_local(dimensions), point))


## Irregular eight-sided blocks with sheared corners, a bevel and a crown.
## Keep the lower ring buried and let the world-space moss map cross joints.
static func _stone(broken: bool) -> ArrayMesh:
	var ring := [Vector2(-0.43, -0.5), Vector2(0.34, -0.49), Vector2(0.5, -0.39),
			Vector2(0.47, 0.36), Vector2(0.38, 0.5), Vector2(-0.38, 0.49),
			Vector2(-0.5, 0.34), Vector2(-0.49, -0.42)]
	if broken:
		ring[0] = Vector2(-0.12, -0.37)
		ring[3] = Vector2(0.33, 0.08)
	var points := PackedVector3Array([Vector3.UP])
	var normals := PackedVector3Array([Vector3.UP])
	var indices := PackedInt32Array()
	for i in ring.size():
		var tangent: Vector2 = (ring[(i + 1) % 8] - ring[i - 1]).normalized()
		var side := Vector3(tangent.y, 0, -tangent.x)
		var rim := Vector3(ring[i].x, 0, ring[i].y)
		var height := Vector3.UP * (0.90 + 0.09 * sin(i * 4.3))
		points.append_array([rim * 0.87 + height, rim + height * 0.53, rim * 0.97 + Vector3.DOWN])
		normals.append_array([(side * 0.07 + Vector3.UP).normalized(), (side + Vector3.UP * 0.35).normalized(), side])
		var a := 1 + 3 * i
		var b := 1 + 3 * ((i + 1) % 8)
		indices.append_array([0, a, b, a, a + 1, b, b, a + 1, b + 1, a + 1, a + 2, b + 1, b + 1, a + 2, b + 2])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var material := ShaderMaterial.new()
	material.shader = preload("res://assets/shaders/rock.gdshader")
	material.set_shader_parameter("rock_albedo", preload("res://assets/textures/vegetation/mossy_rock_diff_2k.jpg"))
	material.set_shader_parameter("rock_normal", preload("res://assets/textures/vegetation/mossy_rock_nor_gl_2k.jpg"))
	material.set_shader_parameter("rock_roughness", preload("res://assets/textures/vegetation/mossy_rock_rough_2k.jpg"))
	material.set_shader_parameter("moss_amount", 0.76 if broken else 0.25)
	material.set_shader_parameter("texture_scale", 0.72)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, material)
	return mesh


## Nodding bells become small upright buds at the tip of a lilac spire.
static func _bellflowers() -> ArrayMesh:
	var surface := TreeGenerator.SurfaceArrays.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 353
	for stalk in 3:
		var phase := rng.randf()
		var radial := Vector3.RIGHT.rotated(Vector3.UP, stalk * TreeGenerator.GOLDEN_ANGLE)
		var base := radial * 0.063 + Vector3.DOWN * 0.032
		var height := 0.89 - stalk * 0.13
		var tip := base + (Vector3.UP + radial * 0.25) * height
		FloraGenerator._add_stem(surface, base, tip, phase, height)
		for leaf in 4:
			FloraGenerator._add_leaf(surface, rng, base, height, phase)
		for i in 11:
			var t := i * 0.1
			var dir := radial.rotated(Vector3.UP, i * TreeGenerator.GOLDEN_ANGLE)
			var axis := (dir + Vector3.UP * (1.45 * t * t * t - 0.61)).normalized()
			var u := axis.cross(Vector3.UP).normalized()
			var v := axis.cross(u)
			var start := base.lerp(tip, 0.53 + t * 0.47)
			var size := 1.0 - 0.56 * t * t
			var rim := start + axis * 0.056 * size
			var first := surface.vertices.size()
			for j in 8:
				var angle := j * TAU / 8.0
				var out := u * cos(angle) + v * sin(angle)
				var edge := rim + size * (out * (0.023 - 0.014 * t * t) + axis * (0.007 if j % 2 else -0.004))
				FloraGenerator._add_vertex(surface, start + out * 0.005, out, Color("614192"), phase)
				FloraGenerator._add_vertex(surface, edge, out, Color("d3afff"), phase)
				var a := first + j * 2
				var b := first + ((j + 1) % 8) * 2
				surface.indices.append_array([a, b, b + 1, a, b + 1, a + 1])
	var material := ShaderMaterial.new()
	material.shader = preload("res://assets/shaders/foliage_flower.gdshader")
	material.set_shader_parameter("fade_start", 40.0)
	material.set_shader_parameter("fade_end", 58.0)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surface.to_mesh_arrays())
	mesh.surface_set_material(0, material)
	return mesh
