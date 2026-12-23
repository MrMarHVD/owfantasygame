extends RefCounted
## Temporary planting index. The crags and cliff meshes are in world space.
## A crown needs more clearance than its stem, especially at an overhang.

const TILE := 6.0
const MARGIN := 3.0
const RIM := [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK,
	Vector3(.707, 0, .707), Vector3(.707, 0, -.707),
	Vector3(-.707, 0, .707), Vector3(-.707, 0, -.707)]

var _stone_tiles := {}
var _cliff_tiles := {}
var _roots := {}


func index_cliffs(rocks: Node3D, terrain: Node3D) -> void:
	for node in rocks.get_children() + terrain.get_children():
		if not node is MeshInstance3D or (node.get_parent() == terrain and not node.name.begins_with("Buttress")):
			continue
		var bounds: AABB = node.get_aabb().grow(MARGIN)
		var lo := _tile(bounds.position)
		var hi := _tile(bounds.end)
		var triangles: TriangleMesh = node.mesh.generate_triangle_mesh()
		for j in range(lo.y, hi.y + 1):
			for i in range(lo.x, hi.x + 1):
				_cliff_tiles.get_or_add(Vector2i(i, j), []).append(triangles)


func add_stone(center: Vector3, radius: float) -> void:
	var extent := Vector3.ONE * (radius + MARGIN)
	var lo := _tile(center - extent)
	var hi := _tile(center + extent)
	for j in range(lo.y, hi.y + 1):
		for i in range(lo.x, hi.x + 1):
			_stone_tiles.get_or_add(Vector2i(i, j), []).append(Vector3(center.x, center.z, radius))


static func _tile(point: Vector3) -> Vector2i:
	return Vector2i(floori(point.x / TILE), floori(point.z / TILE))


func cliff_meshes(point: Vector3) -> Array:
	return _cliff_tiles.get(_tile(point), [])


## A stem must emerge between the buttresses, but its leaves can arch
## over the roots. Use a finer one-metre index for these narrow contacts.
func add_roots(feet: PackedVector4Array) -> void:
	for p in feet:
		var radius := p.w + .04
		for j in range(floori(p.z - radius), floori(p.z + radius) + 1):
			for i in range(floori(p.x - radius), floori(p.x + radius) + 1):
				_roots.get_or_add(Vector2i(i, j), []).append(Vector3(p.x, p.z, radius * radius))


func blocked(point: Vector3, radius: float) -> bool:
	var lip := CatacombMouth.LIP
	if point.x > lip.x - 8 - radius and point.x < lip.x + 13 + radius:
		var width := 6.5 if point.x > lip.x - 4 - radius else 2.0
		if absf(point.z - lip.z) < width + radius:
			return true
	var xz := Vector2(point.x, point.z)
	var metre := Vector2i(xz.floor())
	if _roots.has(metre):
		for p: Vector3 in _roots[metre]:
			if xz.distance_squared_to(Vector2(p.x, p.y)) <= p.z:
				return true
	var cell := _tile(point)
	if _stone_tiles.has(cell):
		for p: Vector3 in _stone_tiles[cell]:
			if xz.distance_squared_to(Vector2(p.x, p.y)) <= (p.z + radius) ** 2:
				return true
	if not _cliff_tiles.has(cell):
		return false
	var cliffs: Array = _cliff_tiles[cell]
	for cliff: TriangleMesh in cliffs:
		# Test from below the soil so a buried stem cannot emerge through
		# a slab. The ring also catches neighbouring ledges above the leaf tips.
		if not cliff.intersect_ray(point - Vector3.UP * 0.035, Vector3.UP).is_empty():
			return true
	for offset: Vector3 in RIM:
		var edge := point + offset * radius
		edge.y = HighroadTerrain.visual_height(edge.x, edge.z) - 0.025
		for cliff: TriangleMesh in cliffs:
			if not cliff.intersect_ray(edge, Vector3.UP).is_empty():
				return true
	return false
