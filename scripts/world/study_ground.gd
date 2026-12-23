extends StaticBody3D
## Curved survey grids share their sample positions across all the tiles.
## Rebuild a tile's mesh and collision together after changing its samples.

const Crater := preload("res://scripts/world/blast_crater.gd")
const PATCH := 64
const SIDE := PATCH + 1

var flora: Node3D
var _width: int
var _rows: int
var _vertices: PackedVector3Array
var _latitudes := PackedFloat32Array()
var _offsets := PackedFloat32Array()
var _normals := PackedVector3Array()
var _detail: PackedVector2Array
var _cut := PackedVector2Array()
var _indices := PackedInt32Array()
var _material: ShaderMaterial
var _debris: StringName
var _tiles: Dictionary[Vector2i, MeshInstance3D] = {}
var _colliders: Dictionary[Vector2i, ConcavePolygonShape3D] = {}


func build(width: int, points: PackedVector3Array, detail: PackedVector2Array,
		material: ShaderMaterial, debris: StringName) -> void:
	collision_mask = 0
	add_to_group(&"blast_terrain")
	add_to_group(&"blast_managed")
	_width = width
	_rows = points.size() / width
	_vertices = points
	for j in _rows:
		_latitudes.append(points[j * width].z)
	for i in width:
		_offsets.append(points[i].x - points[0].x)
	_normals.resize(points.size())
	_detail = detail
	_cut.resize(points.size())
	_material = material
	_debris = debris
	_shade(Rect2i(0, 0, _width, _rows))
	for j in PATCH:
		for i in PATCH:
			var k := j * SIDE + i
			_indices.append_array([k, k + 1, k + SIDE, k + 1, k + SIDE + 1, k + SIDE])
	for j in range(0, _rows - 1, PATCH):
		for i in range(0, _width - 1, PATCH):
			var key := Vector2i(i, j)
			var tile := MeshInstance3D.new()
			add_child(tile)
			_tiles[key] = tile
			var collider := CollisionShape3D.new()
			_colliders[key] = ConcavePolygonShape3D.new()
			collider.shape = _colliders[key]
			add_child(collider)
			_rebuild(key)


func blast_material(_point: Vector3) -> StringName:
	return _debris


## Interpolate the live triangle under a spawn or water query. Every row
## follows the same spacing and shifts sideways with the forest trail.
func height(x: float, z: float) -> float:
	if z < _latitudes[0] or z > _latitudes[-1]:
		return INF
	var row := maxi(0, _latitudes.bsearch(z) - 1)
	var v := inverse_lerp(_latitudes[row], _latitudes[row + 1], z)
	var k := row * _width
	var dx := x - lerpf(_vertices[k].x, _vertices[k + _width].x, v)
	if dx < 0.0 or dx > _offsets[-1]:
		return INF
	var col := maxi(0, _offsets.bsearch(dx) - 1)
	var u := inverse_lerp(_offsets[col], _offsets[col + 1], dx)
	k += col
	var east := _vertices[k + 1].y
	var south := _vertices[k + _width].y
	if u + v <= 1:
		return _vertices[k].y * (1. - u - v) + east * u + south * v
	return _vertices[k + _width + 1].y * (u + v - 1.) + east * (1. - v) + south * (1. - u)


func excavate(point: Vector3, radius: float) -> bool:
	var local := to_local(point)
	if radius <= 0.0 or absf(height(local.x, local.z) - local.y) > .32:
		return false
	var center := Vector2(local.x, local.z)
	var start := Vector2i(_width, _rows)
	var stop := Vector2i.ZERO
	for j in range(_latitudes.bsearch(center.y - radius), _latitudes.bsearch(center.y + radius)):
		var row := j * _width
		var first := _offsets.bsearch(center.x - radius - _vertices[row].x)
		for i in range(first, _width):
			var k := row + i
			var p := _vertices[k]
			if p.x > center.x + radius:
				break
			if absf(p.y - local.y) >= radius:
				continue
			var depth := Crater.depth(Vector2(p.x, p.z) - center, radius)
			if depth <= _cut[k].x:
				continue
			p.y -= depth - _cut[k].x
			_vertices[k] = p
			_cut[k] = Vector2(depth, 0)
			start = start.min(Vector2i(i, j))
			stop = stop.max(Vector2i(i, j))
	if start.x > stop.x:
		return true
	var dirty := Rect2i(start, stop - start + Vector2i.ONE).grow(1).intersection(Rect2i(0, 0, _width, _rows))
	_shade(dirty)
	for key in _tiles:
		if dirty.intersects(Rect2i(key, Vector2i(SIDE, SIDE))):
			_rebuild(key)
	if flora:
		clear_cover(flora, point, radius)
	return true


func _shade(region: Rect2i) -> void:
	for j in range(region.position.y, region.end.y):
		for i in range(region.position.x, region.end.x):
			var k := j * _width + i
			var east := _vertices[k + mini(_width - i - 1, 1)] - _vertices[k - mini(i, 1)]
			var south := _vertices[k + (_width if j < _rows - 1 else 0)] - _vertices[k - (_width if j else 0)]
			_normals[k] = south.cross(east).normalized()


func _rebuild(key: Vector2i) -> void:
	var points := PackedVector3Array()
	var shading := PackedVector3Array()
	var uvs := PackedVector2Array()
	var depths := PackedVector2Array()
	for row in range(key.y, key.y + SIDE):
		var first := row * _width + key.x
		points.append_array(_vertices.slice(first, first + SIDE))
		shading.append_array(_normals.slice(first, first + SIDE))
		uvs.append_array(_detail.slice(first, first + SIDE))
		depths.append_array(_cut.slice(first, first + SIDE))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_INDEX] = _indices
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = shading
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = depths
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _material)
	_tiles[key].mesh = mesh
	_colliders[key].set_faces(mesh.get_faces())


## Remove the same roots in both the herb models and their distant cards.
static func clear_cover(root: Node3D, point: Vector3, radius: float) -> void:
	for layer: MultiMeshInstance3D in root.find_children("*", "MultiMeshInstance3D", true, false):
		var batch := layer.multimesh
		if not batch or batch.instance_count == 0:
			continue
		var local := layer.to_local(point)
		var bounds := batch.get_aabb()
		if not bounds.grow(radius + .3).has_point(local):
			continue
		var count := batch.visible_instance_count if batch.visible_instance_count >= 0 else batch.instance_count
		var remaining := count
		for i in range(count - 1, -1, -1):
			var p := layer.to_global(batch.get_instance_transform(i).origin)
			var horizontal := Vector2(p.x - point.x, p.z - point.z)
			if horizontal.length_squared() > radius * radius or absf(p.y - point.y) > radius:
				continue
			remaining -= 1
			if remaining != i:
				batch.set_instance_transform(i, batch.get_instance_transform(remaining))
				if batch.use_custom_data:
					batch.set_instance_custom_data(i, batch.get_instance_custom_data(remaining))
				if batch.use_colors:
					batch.set_instance_color(i, batch.get_instance_color(remaining))
		if remaining < count:
			batch.visible_instance_count = remaining
