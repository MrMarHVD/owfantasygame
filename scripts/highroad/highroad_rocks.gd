class_name HighroadRocks
extends Node3D
## Offset from road, station, footprint radius and exposed height. Shorter
## buttresses lead into the stacked beds at the steep cut under the peak.
const CRAGS := [
	Vector4(9.0, 277, 2.3, 1.6), Vector4(15, 273, 4.1, 3.6),
	Vector4(11, 257, 3.5, 3.8), Vector4(14, 251, 4.9, 5.2),
	Vector4(8.3, 248, 1.8, 1.5), Vector4(14, 244, 3.7, 2.3),
	Vector4(-13, 224, 4.0, 3.8), Vector4(-9, 219, 2.9, 4.0),
	Vector4(-14, 216, 4.1, 5.9), Vector4(-10, 211, 2.8, 2.6),
	Vector4(-8, 207, 1.6, 1.0),
	Vector4(9, 191, 2.0, 1.6), Vector4(12, 188, 3.1, 3.7),
	Vector4(12, 183, 4.4, 6.8), Vector4(18, 181, 5.3, 9.2),
	Vector4(9.8, 178, 3.7, 7.1), Vector4(16, 175, 5.2, 10.5),
	Vector4(10, 172, 3.1, 4.3), Vector4(13, 168, 3.9, 2.3),
	Vector4(-11, 172, 2.5, 1.4),
	Vector4(-12, 131, 3.8, 2.6), Vector4(-10, 125, 2.8, 3.2),
	Vector4(-17, 123, 4.7, 4.4), Vector4(-8, 121, 1.5, 1.3),
	Vector4(13, 120, 3.7, 2.6), Vector4(10, 115, 3.3, 3.7),
	Vector4(9, 111, 2.3, 1.1), Vector4(-11, 99, 2.8, 1.6),
]

const SURFACE := preload("res://assets/shaders/highroad_rocks.gdshader")
const CLEAR := 4.8
var _material := ShaderMaterial.new()
var _rng := RandomNumberGenerator.new()
var _vertices := PackedVector3Array()
var _colors := PackedColorArray()
var _indices := PackedInt32Array()
var _ground := 0.0
var _plants := {}
var _ferns: Array[Transform3D] = []
var _sorrel: Array[Transform3D] = []


static func occupied(x: float, z: float) -> bool:
	for site: Vector4 in CRAGS:
		var span := site.z * 1.6 + 0.5
		if absf(z - site.y) > span:
			continue
		var dx := x - HighroadPlan.road_x(site.y) - site.x
		if dx * dx + (z - site.y) ** 2 <= span * span:
			return true
	return false


func build(plants: Dictionary = {}) -> void:
	_material.shader = SURFACE
	_material.set_shader_parameter("stone", preload("res://assets/textures/terrain/mossy_rock_diff_2k.jpg"))
	_material.set_shader_parameter("relief", preload("res://assets/textures/terrain/mossy_rock_nor_gl_2k.jpg"))
	_material.set_shader_parameter("rough", preload("res://assets/textures/terrain/mossy_rock_rough_2k.jpg"))
	_plants = ForestFlora.new().build_clumps() if plants.is_empty() else plants
	# Keep scree and vegetation in short reaches for culling on the bends.
	for reach in range(96, 288, 32):
		for solid in [true, false]:
			for site: Vector4 in CRAGS:
				if site.y < reach or site.y >= reach + 32:
					continue
				_rng.seed = hash([HighroadPlan.SEED, site, solid])
				var x := HighroadPlan.road_x(site.y) + site.x
				var center := Vector3(x, HighroadTerrain.visual_height(x, site.y), site.y)
				if solid:
					_spur(center, site.z, site.w, signf(site.x))
				else:
					_talus(center, site.z, signf(site.x))
			if not _vertices.is_empty():
				_batch(reach, solid)
		_plant("fern", _ferns)
		_plant("wood_sorrel", _sorrel)


## Large slabs dip together. Put broken, more steeply jointed buttresses
## on the exposed road-facing edge of a bed and recess its upper shelves.
func _spur(center: Vector3, radius: float, height: float, side: float) -> void:
	var dip := Vector3(side * _rng.randf_range(.13, .28), 0, -.17 + .09 * sin(center.z * .1))
	var layers := clampi(ceili(height / 1.95), 1, 5)
	var lower := -radius * .91
	_ground = center.y
	for layer in layers:
		var t := float(layer) / layers
		var upper := height if layer + 1 == layers else height * (layer + _rng.randf_range(.72, 1.08)) / layers
		var width := radius * (1.0 - .42 * t)
		var seat := center + Vector3(side * radius * .18 * t, 0, _rng.randf_range(-.085, .085) * radius)
		_block(seat, width, lower, upper, dip, true)
		lower = upper - width * .17
	for i in 5:
		var angle := (i - 2) * .75 + _rng.randf_range(-.15, .15)
		var point := center + Vector3(-side * cos(angle), 0, sin(angle)) * radius * .93
		var width := radius * _rng.randf_range(.24, .47)
		point = _set_back(point, width, side)
		point.y = HighroadTerrain.visual_height(point.x, point.z)
		_ground = point.y
		var rise := maxf(width * .82, height * _rng.randf_range(.21, .77) + center.y - point.y)
		_block(point, width, -width, rise, dip, true)


## Keep a clear verge even where the road curls round a projecting slab.
func _set_back(point: Vector3, width: float, side: float) -> Vector3:
	var limit := -INF
	for i in range(-2, 3):
		var z := point.z + i * width * .68
		limit = maxf(limit, side * HighroadPlan.road_x(z))
	point.x = side * maxf(point.x * side, limit + CLEAR + width * 1.35)
	return point


func _talus(center: Vector3, radius: float, side: float) -> void:
	for i in 24:
		var width := _rng.randf_range(.065, .24) if i > 4 else _rng.randf_range(.21, .50)
		var z := center.z + _rng.randf_range(-1.65, 1.65) * radius
		var x := HighroadPlan.road_x(z) + side * (CLEAR + width * 1.8 + _rng.randf_range(.0, 2.8))
		_ground = HighroadTerrain.visual_height(x, z)
		var dip := Vector3(_rng.randf_range(-.32, .32), 0, _rng.randf_range(-.32, .32))
		_block(Vector3(x, _ground, z), width, -width * .65, width * _rng.randf_range(.33, .92), dip, false)


## A wandering fracture perimeter recurs through the height of each block.
## The minor facets erode away faster at the shoulders and along the seam.
func _block(center: Vector3, radius: float, bottom: float, top: float,
		dip: Vector3, solid: bool) -> void:
	var sides := _rng.randi_range(8, 12) if solid else 6
	var rim := PackedVector3Array()
	var yaw := _rng.randf() * TAU
	var stretch := _rng.randf_range(.82, 1.05)
	for i in sides:
		var theta := yaw + (i + _rng.randf_range(-.22, .22)) * TAU / sides
		var p := Vector3(cos(theta), 0, sin(theta) * stretch)
		rim.append(p * _rng.randf_range(.79, 1.13) * radius)
	var warm := _rng.randf_range(.14, .88)
	var depth := minf((top - bottom) * .26, radius * .19)
	var rings := [
		Vector3(.81, bottom, .44),
		Vector3(1, bottom + depth, .78),
		Vector3(_rng.randf_range(.77, 1), top - depth, .96),
		Vector3(_rng.randf_range(.54, .71), top, 1.0),
	]
	if not solid:
		rings.remove_at(1)
	var base := _vertices.size()
	for row: Vector3 in rings:
		var first := _vertices.size()
		for i in sides:
			var offset := rim[i] * row.x * _rng.randf_range(.92, 1.07)
			var point := center + offset
			point.y += row.y + dip.dot(offset) + depth * _rng.randf_range(-.22, .22)
			_vertex(point, row.z, warm)
			if first > base:
				var a := first + i
				var b := first + (i + 1) % sides
				_indices.append_array([a-sides, b-sides, a, a, b-sides, b])
	var cap := _vertices.size()
	_vertex(center + Vector3.UP * (top + depth * .25), 1.0, warm)
	_vertex(center + Vector3.UP * bottom, .52, warm)
	for i in sides:
		var j := (i + 1) % sides
		_indices.append_array([cap, cap-sides+i, cap-sides+j, cap+1, base+j, base+i])
		if solid and i % 2 == 0 and _rng.randf() < .47:
			var edge := _vertices[cap-sides+i].lerp(_vertices[cap-sides+j], .5)
			var point := edge.lerp(_vertices[cap], .12)
			var size := _rng.randf_range(.42, .93)
			var plant := Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * size), point)
			if _rng.randf() < .48:
				_ferns.append(plant)
			else:
				_sorrel.append(plant)


func _vertex(point: Vector3, brightness: float, warm: float) -> void:
	_vertices.append(point)
	_colors.append(Color(brightness, warm, clampf(point.y - _ground, 0.0, 1.0)))


func _batch(reach: int, solid: bool) -> void:
	var normals := PackedVector3Array()
	normals.resize(_vertices.size())
	for i in range(0, _indices.size(), 3):
		var a := _indices[i]
		var b := _indices[i+1]
		var c := _indices[i+2]
		var n := (_vertices[c] - _vertices[a]).cross(_vertices[b] - _vertices[a]).normalized()
		normals[a] += n
		normals[b] += n
		normals[c] += n
	for i in normals.size():
		normals[i] = normals[i].normalized()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_INDEX] = _indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _material)
	var view := MeshInstance3D.new()
	view.mesh = mesh
	view.name = ("Outcrop" if solid else "Talus") + str(reach)
	add_child(view)
	if solid:
		var body := StaticBody3D.new()
		body.collision_layer = 2
		body.collision_mask = 0
		var shape := CollisionShape3D.new()
		shape.shape = mesh.create_trimesh_shape()
		body.add_child(shape)
		view.add_child(body)
	else:
		view.visibility_range_end = 48.0
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_vertices.clear()
	_indices.clear()
	_colors.clear()


func _plant(kind: String, placements: Array[Transform3D]) -> void:
	if placements.is_empty():
		return
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = _plants[kind]
	batch.instance_count = placements.size()
	for i in placements.size():
		batch.set_instance_transform(i, placements[i])
	var view := MultiMeshInstance3D.new()
	view.multimesh = batch
	view.visibility_range_end = ForestFlora.DISTANCES[kind] + 3.0
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(view)
	placements.clear()
