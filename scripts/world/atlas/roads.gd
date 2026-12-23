extends RefCounted
## North-up survey paths in metres. The first five paths preserve the
## Amenge walk and the four original ink lines. Branches join at vertices.
## Build the index once before terrain and scatter workers start.

const Regions := preload("res://scripts/world/atlas/regions.gd")
const HALF_WIDTH := 2.3
const RANGE := 24.0
const CELL := 64.0

var paths: Array[PackedVector2Array] = []
var _cells: Dictionary[Vector2i, PackedVector4Array] = {}


func _init() -> void:
	var routes: Dictionary = load("res://data/atlas/roads.json").data
	for key: String in routes:
		var path := PackedVector2Array()
		for pixel: Array in routes[key]:
			var point := Regions.world(Vector2(pixel[0], pixel[1]))
			if not path.is_empty():
				_index(path[-1], point)
			path.append(point)
		paths.append(path)


func _index(a: Vector2, b: Vector2) -> void:
	var segment := Vector4(a.x, a.y, b.x, b.y)
	var bounds := Rect2(a, b - a).abs().grow(RANGE)
	var start := Vector2i((bounds.position / CELL).floor())
	var end := Vector2i((bounds.end / CELL).floor())
	# Restrict diagonal segments to cells within one padded half-diagonal.
	var reach := CELL * 0.707107 + RANGE
	for z in range(start.y, end.y + 1):
		for x in range(start.x, end.x + 1):
			var coord := Vector2i(x, z)
			var centre := (Vector2(coord) + Vector2.ONE * 0.5) * CELL
			var closest := Geometry2D.get_closest_point_to_segment(centre, a, b)
			if centre.distance_squared_to(closest) <= reach * reach:
				if not _cells.has(coord):
					_cells[coord] = PackedVector4Array()
				_cells[coord].append(segment)


func intersects_chunk(coord: Vector2i) -> bool:
	return _cells.has(coord)


## Exact up to RANGE metres, including round ends and junctions.
func distance_to(point: Vector2) -> float:
	var coord := Vector2i((point / CELL).floor())
	if not _cells.has(coord):
		return RANGE
	var best := RANGE * RANGE
	for s in _cells[coord]:
		var nearest := Geometry2D.get_closest_point_to_segment(point, Vector2(s.x, s.y), Vector2(s.z, s.w))
		best = minf(best, point.distance_squared_to(nearest))
	return sqrt(best)


## Leave space for wayposts at the original vertices. The extra radius
## also keeps tree roots and scree away from trail junctions.
func reserved(point: Vector2, margin: float) -> bool:
	var coord := Vector2i((point / CELL).floor())
	if not _cells.has(coord):
		return false
	var radius := HALF_WIDTH + margin
	for s in _cells[coord]:
		var a := Vector2(s.x, s.y)
		var b := Vector2(s.z, s.w)
		if minf(point.distance_squared_to(a), point.distance_squared_to(b)) < 25.0:
			return true
		if point.distance_squared_to(Geometry2D.get_closest_point_to_segment(point, a, b)) < radius * radius:
			return true
	return false
