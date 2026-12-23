class_name CityPlan
extends RefCounted
## Generates a market quarter. Streets come first, followed by frontage lots
## fitted to the bends, then shade trees in the remaining pockets of land.
## Lot frames sit at the centre of each doorway wall, +Z facing the street.

const STREET_WIDTH := 6.5
const PLAZA_RADIUS := 9.0
const LOT_GAP := 0.79
const FRONT_SETBACK := 4.14
const PAVEMENT_EDGE := STREET_WIDTH * 0.5 + 0.5
const LEVEL_RADIUS := 61.0

var _rng := RandomNumberGenerator.new()
var _streets: Array[PackedVector3Array] = []
var _houses: Array[Dictionary] = []
var _trees: Array[Vector3] = []
var _blocks: Array[Dictionary] = []


static func generate(seed_value: int) -> Dictionary:
	var district := CityPlan.new()
	district._rng.seed = seed_value
	return district._layout(seed_value)


func _layout(seed_value: int) -> Dictionary:
	var west := Vector3.LEFT * _rng.randf_range(26.0, 29.0)
	var east := Vector3.RIGHT * _rng.randf_range(26.0, 29.0)
	var gate := Vector3(_rng.randf_range(0.3, 1.2), 0.0, 43.0)
	var tower := Vector3(_rng.randf_range(-1.8, -0.5), 0.0, -10.9)
	var north := _rng.randf_range(-32.0, -23.0)
	var nw := west + Vector3(_rng.randf_range(-4.5, 6.0), 0, north)
	var ne := east + Vector3(_rng.randf_range(-7.0, 4.5), 0, _rng.randf_range(-32.0, -21.0))
	var sw := west + Vector3(_rng.randf_range(-5.0, 5.0), 0, _rng.randf_range(42.8, 47.0))
	var se := east + Vector3(_rng.randf_range(-5.0, 5.0), 0, _rng.randf_range(42.8, 47.0))

	# All intersections share a sampled point, including the T at the square.
	var approach := _lane(gate, Vector3.ZERO, _rng.randf_range(-1.85, -1.1))
	var market := _through(west, Vector3.ZERO, east)
	var left := _through(sw, west, nw, 2.3)
	var right := _through(se, east, ne, 2.3)
	var rear := _lane(nw, ne, _rng.randf_range(-2.5, 2.5))
	var front := _through(sw, gate, se, 0.9)
	_streets.assign([approach, market, left, right, rear, front])

	_blocks.append(_footprint(Transform3D(Basis.IDENTITY, tower), 5.5, 5.5))
	# A break in the eastern terrace reserves space for an overhanging tree.
	_trees.append(_sample(approach, 14.6) + Vector3.RIGHT * 4.83)
	for i in 3:
		_lot(approach, 11.0 + i * 9.5, -1, i, 2)
	_lot(approach, 7.9, 1, 2, 2, 7.6)
	_lot(approach, 21.3, 1, 1, 2, 7.75)
	_lot(approach, 30.8, 1, 3, 2)

	for sign_x in [-1, 1]:
		var station := west.length() + float(sign_x) * 15.9
		_lot(market, station, -1)
		_lot(market, station, 1)
	# The outer streets bend independently. Give the cross-street and
	# landmark priority over smaller plots on the inside of each loop.
	for avenue in [left, right]:
		var outside := -1 if avenue == left else 1
		_row(avenue, outside, 1.1)
		_row(avenue, -outside, 6.2)
	_row(rear, -1, 1.0)
	_row(rear, 1, 6.0)
	_row(front, 1, 1.0)
	_gardens()

	var spawn := _sample(approach, 5.7) + Vector3.LEFT * 0.26
	var look := _sample(approach, 14.7) + Vector3.LEFT * 3.74
	return {
		"seed": seed_value, "spawn": spawn, "look": look,
		"plaza": Vector3.ZERO, "plaza_radius": PLAZA_RADIUS, "tower": tower,
		"streets": _streets, "street_width": STREET_WIDTH, "houses": _houses, "trees": _trees,
	}


func _through(start: Vector3, junction: Vector3, end: Vector3, bend := 1.7) -> PackedVector3Array:
	var path := _lane(start, junction, _rng.randf_range(-bend, bend))
	path.append_array(_lane(junction, end, _rng.randf_range(-bend, bend)).slice(1))
	return path


func _lane(start: Vector3, end: Vector3, bend: float) -> PackedVector3Array:
	var across := (end - start).normalized().cross(Vector3.UP)
	var count := ceili(start.distance_to(end) / 4.0)
	var path := PackedVector3Array([start])
	for i in range(1, count):
		var t := float(i) / count
		path.append(start.lerp(end, t) + across * (bend * sin(t * PI)))
	path.append(end)
	return path


func _sample(path: PackedVector3Array, distance: float) -> Vector3:
	for i in range(1, path.size()):
		var span := path[i - 1].distance_to(path[i])
		if distance <= span:
			return path[i - 1].lerp(path[i], distance / span)
		distance -= span
	return path[-1]


func _row(path: PackedVector3Array, side: int, margin: float) -> void:
	var length := 0.0
	for i in range(1, path.size()):
		length += path[i - 1].distance_to(path[i])
	var usable := length - 2.0 * margin
	var count := roundi(usable / _rng.randf_range(9.7, 11.0))
	var cell := usable / count
	for i in count:
		_lot(path, margin + (i + 0.5) * cell, side, -1, 0, cell - LOT_GAP)


## Try narrower buildings before leaving a garden gap at a tight turn.
func _lot(path: PackedVector3Array, distance: float, side: int, style := -1, floors := 0,
		max_width := 9.25) -> void:
	var a := _sample(path, distance - 4.0)
	var b := _sample(path, distance + 4.0)
	var normal := (b - a).normalized().cross(Vector3.UP) * side
	var pivot := (a + b) * 0.5 + normal * _rng.randf_range(FRONT_SETBACK, FRONT_SETBACK + 0.22)
	var frame := Transform3D(Basis.looking_at(normal), pivot)
	var width := maxf(7.0, max_width - _rng.randf_range(0.05, 0.62))
	var depth := _rng.randf_range(6.4, 8.9)
	while true:
		var footprint := _footprint(frame.translated_local(Vector3.FORWARD * depth * 0.5), width, depth)
		if _available(footprint):
			_blocks.append(footprint)
			_houses.append({
				"frame": frame, "width": width, "depth": depth,
				"floors": floors if floors else (3 if _rng.randf() < 0.32 else 2),
				"style": style if style >= 0 else _rng.randi_range(0, 3),
				"seed": _rng.randi(),
			})
			return
		if width <= 7.0:
			return
		width = maxf(7.0, width - 0.38)
		depth = maxf(6.1, depth - 0.42)


func _footprint(frame: Transform3D, width: float, depth: float) -> Dictionary:
	return {"frame": frame, "half": Vector3(width * 0.5, 0.0, depth * 0.5)}


func _available(candidate: Dictionary) -> bool:
	for block in _blocks:
		if not _separated(candidate, block) and not _separated(block, candidate):
			return false
	var local: Transform3D = candidate.frame.inverse()
	var half: Vector3 = candidate.half
	for tree in _trees:
		if _distance_to_box(local * tree, half) < 2.45:
			return false
	if (local.origin.abs() + half).length() > LEVEL_RADIUS:
		return false
	if _distance_to_box(local.origin, half) < PLAZA_RADIUS + 0.3:
		return false
	# Clip the lane centreline against a footprint inflated by the pavement.
	var ext := half + Vector3(PAVEMENT_EDGE, 1.0, PAVEMENT_EDGE)
	var bounds := AABB(-ext, ext * 2.0)
	for path in _streets:
		for i in range(1, path.size()):
			if bounds.intersects_segment(local * path[i - 1], local * path[i]) != null:
				return false
	return true


## Test both pairs of local rectangle axes for a clear alley between lots.
func _separated(a: Dictionary, b: Dictionary) -> bool:
	var relative: Transform3D = a.frame.inverse() * b.frame
	var extent: Vector3 = a.half + relative.basis.x.abs() * b.half.x + relative.basis.z.abs() * b.half.z
	return absf(relative.origin.x) > extent.x + LOT_GAP or absf(relative.origin.z) > extent.z + LOT_GAP


func _distance_to_box(point: Vector3, half: Vector3) -> float:
	return (point.abs() - half).max(Vector3.ZERO).length()


func _gardens() -> void:
	# Try planting by the colonnade and in courtyards before the outskirts.
	for side in [-1.0, 1.0]:
		var flank := Vector3(6.5 * side, 0.0, -9.1)
		if _tree_fits(flank):
			_trees.append(flank)
	for i in 160:
		var yard := Vector3(_rng.randf_range(-28, 28), 0.0, _rng.randf_range(-27, 38))
		if _tree_fits(yard):
			_trees.append(yard)
	for i in 400:
		var p := Vector3(_rng.randf_range(-46, 46), 0.0, _rng.randf_range(-45, 59))
		if _tree_fits(p):
			_trees.append(p)
			if _trees.size() >= 28:
				return


func _tree_fits(p: Vector3) -> bool:
	if p.length() < PLAZA_RADIUS + 1.5 or p.length() > LEVEL_RADIUS:
		return false
	for point in _trees:
		if point.distance_to(p) < 5.0:
			return false
	for block in _blocks:
		if _distance_to_box(block.frame.inverse() * p, block.half) < 3.15:
			return false
	for path in _streets:
		for i in range(1, path.size()):
			if Geometry3D.get_closest_point_to_segment(p, path[i - 1], path[i]).distance_to(p) < 4.5:
				return false
	return true
