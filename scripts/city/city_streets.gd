class_name CityStreets
extends RefCounted
## Cross-bonded setts follow the centreline. At a junction the earlier lane
## keeps its courses, but both pavements give way to the crossing roadway.

const GUTTER := 0.235
const WALK := 1.08
const BED := -0.022
const STONES := [&"cobble", &"cobble", &"cobble", &"cobble_light", &"cobble_light", &"cobble_dark"]
const FLAGS := [&"sand", &"cobble_light", &"cobble_light", &"curb"]


## Keep each sett intact, including its chipped edges and kerb faces. A blast
## can lift individual stones by dropping their index spans from a small tile.
class Setts:
	var centers := PackedVector2Array()
	var starts := PackedInt32Array()

	func lift(node: MeshInstance3D, center: Vector2, radius: float) -> void:
		var old := node.mesh.surface_get_arrays(0)
		var source: PackedInt32Array = old[Mesh.ARRAY_INDEX]
		var keep := PackedInt32Array()
		var remaining := Setts.new()
		for i in centers.size():
			if centers[i].distance_squared_to(center) <= radius * radius:
				continue
			remaining.centers.append(centers[i])
			remaining.starts.append(keep.size())
			var end := starts[i + 1] if i + 1 < starts.size() else source.size()
			keep.append_array(source.slice(starts[i], end))
		if keep.size() == source.size():
			return
		centers = remaining.centers
		starts = remaining.starts
		if keep.is_empty():
			node.mesh = null
			return
		old[Mesh.ARRAY_INDEX] = keep
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, old)
		node.mesh = mesh


class Tile extends CityMesh:
	var setts := Setts.new()


class Partition extends CityMesh:
	var tiles: Dictionary[Vector2i, Tile] = {}

	func batch(point: Vector3) -> Tile:
		var center := Vector2(point.x, point.z)
		var key := Vector2i((center / 10.0).floor())
		if not tiles.has(key):
			tiles[key] = Tile.new()
		var tile := tiles[key]
		tile.setts.centers.append(center)
		tile.setts.starts.append(tile.indices.size())
		return tile


static func build(m: CityMesh, plan: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(plan.seed) ^ 0x50D375
	var lane := float(plan.street_width) * 0.5 - WALK
	var edge := lane + GUTTER + WALK + 0.75
	var roads: Array[PackedVector3Array] = []
	var offsets: Array[PackedVector3Array] = []
	var lanes: Array[PackedVector2Array] = []
	var walks: Array[PackedVector2Array] = []
	for path: PackedVector3Array in plan.streets:
		var road := path.duplicate()
		# The extra half-width fills the outside corners of L junctions.
		road[0] += road[1].direction_to(road[0]) * lane
		road[-1] += road[-2].direction_to(road[-1]) * lane
		var normals := _offsets(road)
		roads.append(road)
		offsets.append(normals)
		lanes.append(_outline(road, normals, lane))
		walks.append(_outline(road, normals, edge))
	_market(m, rng, plan.plaza, plan.plaza_radius)
	for index in roads.size():
		var road := roads[index]
		var normals := offsets[index]
		var crossings: Array[PackedVector2Array] = []
		for other in roads.size():
			if index != other:
				crossings.append(walks[other] if other < index else lanes[other])
		var prior := lanes.slice(0, index)
		# A separate narrow bed per strip avoids coplanar surfaces at junctions.
		var down := Vector3.DOWN * (0.029 + 0.0015 * index)
		for i in range(road.size() - 1):
			var a := road[i]
			var b := road[i + 1]
			var u := normals[i]
			var v := normals[i + 1]
			m.quad(a - u * edge + down, a + u * edge + down,
					b + v * edge + down, b - v * edge + down, &"soil")
			_courses(m, rng, plan, prior, a, b, u, v, lane)
			_walkway(m, rng, plan, crossings, a, b, u, v, lane, edge)
			_walkway(m, rng, plan, crossings, b, a, -v, -u, lane, edge)


## At a bend the two courses meet on the angle bisector. Scale it to keep
## the actual perpendicular distance to the edges constant.
static func _offsets(path: PackedVector3Array) -> PackedVector3Array:
	var result := PackedVector3Array()
	var incoming := path[0].direction_to(path[1]).cross(Vector3.UP)
	for i in range(path.size() - 1):
		var outgoing := path[i].direction_to(path[i + 1]).cross(Vector3.UP)
		result.append((incoming + outgoing) / (1.0 + incoming.dot(outgoing)))
		incoming = outgoing
	result.append(incoming)
	return result


static func _outline(path: PackedVector3Array, normals: PackedVector3Array, width: float) -> PackedVector2Array:
	var polygon := PackedVector2Array()
	for side in [1.0, -1.0]:
		for i in path.size():
			var j := i if side > 0.0 else path.size() - 1 - i
			var p: Vector3 = path[j] + normals[j] * width * side
			polygon.append(Vector2(p.x, p.z))
	return polygon


static func _occupied(pos: Vector3, plan: Dictionary, masks: Array[PackedVector2Array]) -> bool:
	if pos.distance_squared_to(plan.plaza) < float(plan.plaza_radius) ** 2:
		return true
	for mask in masks:
		if Geometry2D.is_point_in_polygon(Vector2(pos.x, pos.z), mask):
			return true
	return false


static func _courses(m: CityMesh, rng: RandomNumberGenerator, plan: Dictionary,
		masks: Array[PackedVector2Array], a: Vector3, b: Vector3, u: Vector3, v: Vector3, lane: float) -> void:
	var rows := maxi(1, roundi(a.distance_to(b) / 0.245))
	var left := a
	var axis := u
	for row in rows:
		var t := 1.0 if row == rows - 1 else (row + rng.randf_range(0.88, 1.12)) / rows
		var right := a.lerp(b, t)
		var next := u.lerp(v, t)
		var x := -lane
		while x < lane:
			var span := rng.randf_range(0.305, 0.455)
			if row % 2 == 0 and x == -lane:
				span *= 0.58
			var end := x + span
			if lane - end < 0.17:
				end = lane
			var center := (left + right) * 0.5 + (axis + next) * (x + end) * 0.25
			if not _occupied(center, plan, masks):
				var mat: StringName = STONES[rng.randi() % STONES.size()]
				_stone(m, rng, left + axis * x, left + axis * end, right + next * end,
						right + next * x, mat, 0.0)
			x = end
		left = right
		axis = next


static func _walkway(m: CityMesh, rng: RandomNumberGenerator, plan: Dictionary,
		masks: Array[PackedVector2Array], a: Vector3, b: Vector3, u: Vector3, v: Vector3,
		lane: float, edge: float) -> void:
	var bands: Array[float] = [lane, lane + GUTTER, (lane + GUTTER + edge) * 0.5, edge]
	for strip in 3:
		var start: Vector3 = a + u * bands[strip]
		var end: Vector3 = b + v * bands[strip]
		var outer: Vector3 = a + u * bands[strip + 1]
		var tip: Vector3 = b + v * bands[strip + 1]
		var count := maxi(1, roundi(start.distance_to(end) / rng.randf_range(0.56, 0.84)))
		var prev := start
		var far := outer
		for k in count:
			var t := 1.0 if k == count - 1 else (k + rng.randf_range(0.84, 1.16)) / count
			var near := start.lerp(end, t)
			var back := outer.lerp(tip, t)
			if not _occupied((prev + far + back + near) * 0.25, plan, masks):
				var mat: StringName = &"curb" if strip == 0 else FLAGS[rng.randi() % FLAGS.size()]
				_stone(m, rng, prev, far, back, near, mat, 0.064 if strip == 0 else 0.055)
				if strip == 1 and rng.randf() < 0.2:
					_tuft(m, rng, prev)
			prev = near
			far = back


static func _tuft(m: CityMesh, rng: RandomNumberGenerator, root: Vector3) -> void:
	if m is Partition:
		m = m.batch(root)
	for blade in 8:
		var side := Vector3.RIGHT.rotated(Vector3.UP, rng.randf() * TAU)
		var foot := root + side * rng.randf_range(0.005, 0.038) + Vector3.UP * 0.034
		var tip := foot + side * rng.randf_range(0.036, 0.095) + Vector3.UP * rng.randf_range(0.054, 0.124)
		var width := side.cross(Vector3.UP) * 0.014
		m.tri(foot - width, foot + width, tip, &"leaf" if blade % 2 else &"leaf_light")


## Concentric paving around the fountain with an eight-point compass inlay.
static func _market(m: CityMesh, rng: RandomNumberGenerator, center: Vector3, radius: float) -> void:
	var courses := maxi(4, roundi(radius / 0.315))
	for ring in courses:
		var inner := radius * ring / courses
		var outer := radius * (ring + 1) / courses
		var divisions := maxi(8, roundi(TAU * outer / 0.43))
		var offset := PI / divisions if ring % 2 else 0.0
		for i in divisions:
			var start := TAU * i / divisions + offset
			var end := TAU * (i + 1) / divisions + offset
			var u := Vector3.RIGHT.rotated(Vector3.UP, start)
			var v := Vector3.RIGHT.rotated(Vector3.UP, end)
			var mat: StringName = STONES[rng.randi() % STONES.size()]
			if ring == courses - 1 or ring == courses - 4:
				mat = &"curb"
			elif ring == courses - 2 or ring == courses - 5:
				mat = &"slate"
			elif (inner / radius - 0.29) < pow(maxf(0.0, cos((start + end) * 4.0)), 3) * 0.4:
				mat = &"sand" if sin((start + end) * 4.0) > 0.0 else &"curb"
			if ring == 0:
				m.tri(center, center + u * outer, center + v * outer, mat)
			else:
				_stone(m, rng, center + u * inner, center + u * outer,
						center + v * outer, center + v * inner, mat, 0.0)
			if ring == courses - 1:
				var base := center + Vector3.DOWN * 0.026
				m.tri(base, base + u * radius, base + v * radius, &"soil")


## Open underside. Each worn edge rolls into the joint with a different
## bevel. Nick opposite corners independently to break up the silhouette.
static func _stone(m: CityMesh, rng: RandomNumberGenerator, a: Vector3, b: Vector3,
		c: Vector3, d: Vector3, mat: StringName, height: float) -> void:
	if rng.randf() < 0.5:
		var first := a
		a = b
		b = c
		c = d
		d = first
	var center := (a + b + c + d) * 0.25
	if m is Partition:
		m = m.batch(center)
	var rise := height + rng.randf_range(-0.005, 0.006)
	var up := Vector3.UP * rise
	var ta := a.lerp(center, rng.randf_range(0.075, 0.186)) + up
	var tb := b.lerp(center, rng.randf_range(0.075, 0.186)) + up
	var tc := c.lerp(center, rng.randf_range(0.075, 0.186)) + up
	var td := d.lerp(center, rng.randf_range(0.075, 0.186)) + up
	ta.y += rng.randf_range(-0.004, 0.004)
	tc.y += rng.randf_range(-0.004, 0.004)
	var base := Vector3.UP * (BED if height == 0.0 else height - 0.027)
	a = a.lerp(center, 0.010) + base
	b = b.lerp(center, 0.010) + base
	c = c.lerp(center, 0.010) + base
	d = d.lerp(center, 0.010) + base
	if height > 0.0:
		var drop := Vector3.UP * (base.y - BED)
		m.quad(a - drop, b - drop, b, a, mat)
		m.quad(b - drop, c - drop, c, b, mat)
		m.quad(c - drop, d - drop, d, c, mat)
		m.quad(d - drop, a - drop, a, d, mat)
	var corner := ta
	var opposite := tc
	if rng.randf() < 0.69:
		corner = ta.lerp(td, rng.randf_range(0.09, 0.24))
		ta = ta.lerp(tb, rng.randf_range(0.08, 0.23))
		m.tri(a, ta, corner, mat)
		m.tri(corner, ta, td, mat)
	if rng.randf() < 0.60:
		opposite = tc.lerp(tb, rng.randf_range(0.09, 0.24))
		tc = tc.lerp(td, rng.randf_range(0.08, 0.23))
		m.tri(c, tc, opposite, mat)
		m.tri(opposite, tc, tb, mat)
	m.quad(ta, tb, tc, td, mat)
	m.quad(a, b, tb, ta, mat)
	m.quad(b, c, opposite, tb, mat)
	m.quad(c, d, td, tc, mat)
	m.quad(d, a, corner, td, mat)
