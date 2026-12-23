extends RefCounted
## Crown Isle seating. The stairs, podium landings and aisles share one radial
## section, so a walk up any aisle meets the gallery exactly at 71 m.

const Materials := preload("res://scripts/world/crown_materials.gd")
const Crowd := preload("res://scripts/world/crown_crowd.gd")
const BAY := TAU / 48.0
const AISLE := 0.0058
const CURB := 0.0069
const ROWS := 32
const TREAD := 28.0 / ROWS
const RISE := 15.0 / ROWS
const SLICES := 8
const SECTOR := 6

var _stone := Surface.new()
var _cloth := Surface.new()
var _wood := Surface.new()
var _metal := Surface.new()
var _collision := PackedVector3Array()
var _balusters: Array[Transform3D] = []
var _rng := RandomNumberGenerator.new()


## Batch by material and sector. Colour keys along the radial section encode
## deep shade in joints and the bleached noses of steps.
class Surface:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	var indices := PackedInt32Array()

	func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, low: float, high: float) -> void:
		var i := points.size()
		var n := (d - a).cross(b - a).normalized()
		points.append(a)
		points.append(b)
		points.append(c)
		points.append(d)
		for j in 4:
			normals.append(n)
		colours.append(Color(low, low, low))
		colours.append(Color(high, high, high))
		colours.append(Color(high, high, high))
		colours.append(Color(low, low, low))
		indices.append(i)
		indices.append(i + 1)
		indices.append(i + 2)
		indices.append(i)
		indices.append(i + 2)
		indices.append(i + 3)

	func add_to(mesh: ArrayMesh, material: Material) -> void:
		if points.is_empty():
			return
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colours
		arrays[Mesh.ARRAY_INDEX] = indices
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(mesh.get_surface_count() - 1, material)


static func build(parent: Node3D) -> void:
	var stone: Material = Materials.stone()
	var baluster := _baluster(stone)
	# The ellipse repeats under a half turn. Share the dressed stone, canvas
	# and collision between opposite sectors, but seed spectators separately.
	for i in range(0, 24, SECTOR):
		var section := new()
		section._rng.seed = WorldGen.chunk_seed(Vector2i(i, 0), 51287)
		for bay in range(i, i + SECTOR):
			section._bay(bay)
		section._mount(parent, i, stone, baluster)
	Crowd.build(parent)


func _mount(parent: Node3D, index: int, stone: Material, baluster: Mesh) -> void:
	var mesh := ArrayMesh.new()
	_stone.add_to(mesh, stone)
	_wood.add_to(mesh, Materials.timber())
	_metal.add_to(mesh, Materials.gold())
	_cloth.add_to(mesh, Materials.shade())
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(_collision)
	for side in 2:
		var section := StaticBody3D.new()
		section.name = "Stands%d" % (index + 24 * side)
		section.collision_layer = 2
		section.collision_mask = 0
		section.rotation.y = PI * side
		var shell := MeshInstance3D.new()
		shell.mesh = mesh
		section.add_child(shell)
		var rails := MultiMesh.new()
		rails.transform_format = MultiMesh.TRANSFORM_3D
		rails.mesh = baluster
		rails.instance_count = _balusters.size()
		for i in _balusters.size():
			rails.set_instance_transform(i, _balusters[i])
		var railing := MultiMeshInstance3D.new()
		railing.multimesh = rails
		railing.set_meta(&"blast_frames", _balusters.duplicate())
		section.add_child(railing)
		var solid := CollisionShape3D.new()
		solid.shape = shape
		section.add_child(solid)
		parent.add_child(section)


static func _point(r: float, a: float, y: float) -> Vector3:
	return Vector3((256.0 + r) * cos(a), y, (192.0 + r) * sin(a))


func _solid(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	_collision.append(a)
	_collision.append(b)
	_collision.append(c)
	_collision.append(a)
	_collision.append(c)
	_collision.append(d)


func _bay(index: int) -> void:
	var a := index * BAY
	for tier in 3:
		var r := 8.0 + 36.0 * tier
		var y := 26.0 + 15.0 * tier
		_steps(r, y, a - AISLE, a + AISLE, true)
		_cheek(r, y, a - CURB, a - AISLE, a - AISLE)
		_cheek(r, y, a + AISLE, a + CURB, a + AISLE)
		for i in SLICES:
			var left := a + CURB + (BAY - 2.0 * CURB) * i / SLICES
			var right := a + CURB + (BAY - 2.0 * CURB) * (i + 1) / SLICES
			_steps(r, y, left, right, false)
		if tier < 2:
			_landing(r + 28.0, y + 15.0, a)
			if index % 4 == (0 if tier == 0 else 2):
				_awning(r + 28.0, y + 15.0, a)


## Three shallow steps per seat. The varying chamfer is cut deeper at chips.
func _steps(r: float, y: float, left: float, right: float, stair: bool) -> void:
	var count := ROWS * (3 if stair else 1)
	var run := 28.0 / count
	var rise := 15.0 / count
	var tint := 1.0 if stair else _rng.randf_range(0.66, 0.81)
	var a := _point(r, left, y)
	var b := _point(r, right, y)
	# A short return covers the chord mismatch at the podium.
	if r == 8.0:
		_stone.quad(_point(r - 0.08, left, y - 0.01), a, b,
			_point(r - 0.08, right, y - 0.01), 0.65, 0.59)
	for j in count:
		var top := y + (j + 1) * rise
		var lip := r + j * run
		var front_l := _point(lip, left, top)
		var front_r := _point(lip, right, top)
		# Adjacent blocks share the same cut where their corners meet.
		var wear_l := 0.012 + 0.001 * (hash(Vector2i(roundi(left * 10000), j)) % 25)
		var wear_r := 0.012 + 0.001 * (hash(Vector2i(roundi(right * 10000), j)) % 25)
		var cut_l := front_l - Vector3.UP * wear_l
		var cut_r := front_r - Vector3.UP * wear_r
		var rim_l := _point(lip + wear_l, left, top)
		var rim_r := _point(lip + wear_r, right, top)
		var shade := tint * _rng.randf_range(0.85, 1.0)
		var back := lip + run
		if j == count - 1 and r == 80.0:
			back -= 0.15
		var back_l := _point(back, left, top)
		var back_r := _point(back, right, top)
		# Only split the masonry around a local chip.
		var depth := 0.0
		var t := 0.0
		var cuts := [1.0]
		if stair and _rng.randf() < 0.23:
			t = _rng.randf_range(0.12, 0.88)
			depth = _rng.randf_range(0.025, 0.087)
			var span := depth / front_l.distance_to(front_r)
			cuts = [t - span * 2.2, t, t + span * 1.8, 1.0]
		var l := a
		var mid := cut_l
		var high := rim_l
		var last := back_l
		for u: float in cuts:
			var chip := depth if t == u else 0.0
			var low := a.lerp(b, u)
			var cut := cut_l.lerp(cut_r, u) - Vector3.UP * chip
			var rim := rim_l.lerp(rim_r, u) + front_l.direction_to(back_l) * chip
			var far_edge := back_l.lerp(back_r, u)
			_stone.quad(l, mid, cut, low, shade * 0.56, shade)
			_stone.quad(mid, high, rim, cut, shade * (1.0 - chip * 5.0), tint)
			_stone.quad(high, last, far_edge, rim, tint, shade * 0.65)
			l = low
			mid = cut
			high = rim
			last = far_edge
		a = back_l
		b = back_r
	if r == 80.0:
		_stone.quad(a, _point(108.0, left, 70.99), _point(108.0, right, 70.99), b, tint, tint)
	# No vertical stair lips in the movement collider. Occupied seats have
	# a single sloping envelope rather than thousands of character bodies.
	var height := 0.0 if stair else 1.25
	var start := r - 0.08 if r == 8.0 else r
	var l := _point(start, left, y)
	var h := _point(start, right, y)
	var p := _point(r + 28.0, left, y + 15.0)
	var q := _point(r + 28.0, right, y + 15.0)
	var up := Vector3.UP * height
	_solid(l + up, p + up, q + up, h + up)
	if not stair:
		_solid(l, l + up, h + up, h)
		_solid(q, q + up, p + up, p)


## Stone curbs close the mismatched risers and separate the walking lane.
func _cheek(r: float, y: float, left: float, right: float, aisle_edge: float) -> void:
	var up := Vector3.UP * 1.25
	var front := _point(r, aisle_edge, y)
	var back := _point(r + 28.0, aisle_edge, y + 15.0)
	_solid(front, back, back + up, front + up)
	_solid(_point(r, left, y) + up, _point(r + 28.0, left, y + 15.0) + up,
		_point(r + 28.0, right, y + 15.0) + up, _point(r, right, y) + up)
	for j in ROWS:
		var edge := r + j * TREAD
		var top := y + RISE * (j + 1) + 0.065
		var color := _rng.randf_range(0.78, 1.0)
		var a := _point(edge, left, top)
		var b := _point(edge + TREAD, left, top)
		var c := _point(edge + TREAD, right, top)
		var d := _point(edge, right, top)
		_stone.quad(a, b, c, d, color, color * 0.8)
		_stone.quad(a - Vector3.UP * 0.55, a, d, d - Vector3.UP * 0.55, 0.55, color)
		_stone.quad(b - Vector3.UP * 0.55, b, a, a - Vector3.UP * 0.55, 0.5, color)
		_stone.quad(d - Vector3.UP * 0.55, d, c, c - Vector3.UP * 0.55, 0.5, color)
		if j == ROWS - 1:
			_stone.quad(c - Vector3.UP * 0.09, c, b, b - Vector3.UP * 0.09, 0.5, color)


## The promenade's darker borders catch grit along both raised edges.
func _landing(r: float, y: float, a: float) -> void:
	const BANDS := [0.0, 0.93, 1.03, 1.28, 1.39, 3.2, 5.15, 6.94, 7.04, 7.29, 7.4, 8.0]
	const TONES := [0.74, 0.48, 0.98, 0.48, 0.86, 0.93, 0.86, 0.48, 0.98, 0.48, 0.7]
	var stride := (BAY - 2.0 * CURB) / SLICES
	var left := a - CURB
	for i in range(SLICES + 1):
		var right := a + CURB + stride * i
		var l := _point(r, left, y)
		var h := _point(r, right, y)
		_solid(l, _point(r + 8.0, left, y), _point(r + 8.0, right, y), h)
		for j in TONES.size():
			var p := _point(r + BANDS[j + 1], left, y)
			var q := _point(r + BANDS[j + 1], right, y)
			var tone: float = TONES[j] * _rng.randf_range(0.91, 1.0)
			if j >= 4 and j <= 6:
				var split := _rng.randf_range(0.35, 0.65)
				var near_end := l.lerp(h, split)
				var far_end := p.lerp(q, split)
				_paver(l, p, far_end, near_end, tone)
				_paver(near_end, far_end, q, h, tone * _rng.randf_range(0.81, 1.0))
			else:
				var inner := Vector3.UP * 0.011 if j == 7 else Vector3.ZERO
				var outer := Vector3.UP * 0.011 if j == 3 else Vector3.ZERO
				_stone.quad(l - inner, p - outer, q - outer, h - inner, tone, tone)
			l = p
			h = q
		if i > 0:
			_rail(r + 0.62, y, left, right, i)
		left = right


func _paver(a: Vector3, b: Vector3, c: Vector3, d: Vector3, tone: float) -> void:
	var corners := [a, b, c, d]
	var centre := (a + b + c + d) * 0.25
	var inset := PackedVector3Array()
	for p: Vector3 in corners:
		inset.append(p.lerp(centre, _rng.randf_range(0.012, 0.033)))
	_stone.quad(inset[0], inset[1], inset[2], inset[3], tone, tone)
	for i in 4:
		var j := (i + 1) % 4
		_stone.quad(corners[j] - Vector3.UP * 0.011, inset[j], inset[i],
			corners[i] - Vector3.UP * 0.011, tone * 0.25, tone)


func _rail(r: float, y: float, left: float, right: float, index: int) -> void:
	var a := _point(r, left, y)
	var b := _point(r, right, y)
	var span := a.distance_to(b)
	var count := ceili(span / 0.98)
	for j in count:
		var angle := lerpf(left, right, (j + 0.5) / count)
		_balusters.append(Transform3D(Basis(Vector3.UP, -angle), _point(r, angle, y)))
	_course(r, y, left, right, 0.47, 0.22)
	_course(r, y + 0.81, left, right, 0.4, 0.195)
	var up := Vector3.UP * 1.005
	_solid(a, a + up, b + up, b)
	for end in [left, right]:
		if end == right and index != SLICES:
			continue
		var base := _point(r, end, y)
		_beam(_stone, base, base + up * 1.1, 0.43)
		_beam(_stone, base + up * 1.045, base + up * 1.15, 0.54)
		if index == 1 or end == right:
			_beam(_metal, base + up * 1.015, base + up * 1.045, 0.45)


## Moulded string courses above and below the balusters.
func _course(r: float, y: float, left: float, right: float, width: float, height: float) -> void:
	var w := width * 0.5
	var section := [Vector2(-w, 0.0), Vector2(-w, height - 0.042),
		Vector2(0.82 * -w, height), Vector2(0.82 * w, height),
		Vector2(w, height - 0.042), Vector2(w, 0.0)]
	for j in section.size():
		var a: Vector2 = section[j]
		var b: Vector2 = section[(j + 1) % section.size()]
		_stone.quad(_point(r + a.x, left, y + a.y), _point(r + b.x, left, y + b.y),
			_point(r + b.x, right, y + b.y), _point(r + a.x, right, y + a.y),
			0.65 if a.y == 0.0 else 0.95, 0.65 if b.y == 0.0 else 0.95)


static func _baluster(stone: Material) -> Mesh:
	var profile := [Vector2(0.22, 0.21), Vector2(0.22, 0.3), Vector2(0.14, 0.37),
		Vector2(0.11, 0.66), Vector2(0.195, 0.72), Vector2(0.195, 0.83)]
	var turn := Surface.new()
	for j in 4:
		var left := Vector3.RIGHT.rotated(Vector3.UP, PI * 0.25 + j * PI * 0.5)
		var right := left.rotated(Vector3.UP, PI * 0.5)
		for i in range(1, profile.size()):
			var low: Vector2 = profile[i - 1]
			var high: Vector2 = profile[i]
			turn.quad(left * low.x + Vector3.UP * low.y, left * high.x + Vector3.UP * high.y,
				right * high.x + Vector3.UP * high.y, right * low.x + Vector3.UP * low.y, 0.76, 0.91)
	var mesh := ArrayMesh.new()
	turn.add_to(mesh, stone)
	return mesh


func _beam(batch: Surface, a: Vector3, b: Vector3, width: float) -> void:
	var axis := (b - a).normalized()
	var ref := Vector3.UP if absf(axis.y) < 0.95 else Vector3.RIGHT
	var x := axis.cross(ref).normalized() * width * 0.5
	var z := x.cross(axis)
	var corners := [x + z, x - z, -x - z, -x + z]
	for i in 4:
		var l: Vector3 = corners[i]
		var h: Vector3 = corners[(i + 1) % 4]
		batch.quad(a + l, b + l, b + h, a + h, 0.66, 0.91)
	batch.quad(b - x + z, b - x - z, b + x - z, b + x + z, 1.0, 1.0)
	batch.quad(a + x + z, a + x - z, a - x - z, a - x + z, 0.64, 0.64)


## A shade spans two pitched frames. Crosswise sag diminishes towards the
## high fixing line. Each bolt of cloth ends in a scallop with a bound hem.
func _awning(r: float, y: float, a: float) -> void:
	var tension := _rng.randf_range(0.63, 1.04)
	var width := _rng.randf_range(0.075, 0.092)
	var left := a + (BAY - width) * 0.5
	for j in 3:
		var angle := left + j * width * 0.5
		var front := _point(r - 3.5, angle, y + 4.45)
		var back := _point(r + 7.4, angle, y + 6.7)
		_beam(_wood, front, back, 0.19)
		for t in [0.38, 0.96]:
			var top := front.lerp(back, t)
			var foot := Vector3(top.x, y, top.z)
			_beam(_wood, foot, top, 0.24)
			_beam(_stone, foot, foot + Vector3.UP * 0.56, 0.41)
			_beam(_metal, foot + Vector3.UP * 0.54, foot + Vector3.UP * 0.67, 0.32)
			_beam(_metal, top - Vector3.UP * 0.44, top - Vector3.UP * 0.32, 0.27)
			_beam(_wood, top - Vector3.UP * 1.7, front.lerp(back, t - 0.18), 0.14)
			var x := Vector3.RIGHT * 0.16
			var z := Vector3.BACK * 0.16
			for dir in [x, z]:
				var other: Vector3 = z if dir == x else x
				_solid(foot + dir - other, top + dir - other, top + dir + other, foot + dir + other)
				_solid(foot - dir - other, top - dir - other, top - dir + other, foot - dir + other)
		_beam(_metal, front - Vector3.UP * 0.16, front + Vector3.UP * 0.39, 0.14)
		_beam(_metal, back, back + Vector3.UP * 0.45, 0.14)
	var last := PackedVector3Array()
	var tint := 1.0
	for j in 49:
		var u := j / 48.0
		var angle := left + u * width
		var sag := absf(sin(TAU * u)) * tension
		var lip := absf(sin(12.0 * PI * u))
		var strip := PackedVector3Array()
		if j % 4 == 1:
			tint = _rng.randf_range(0.78, 1.0)
		for k in 9:
			var v := k / 8.0
			var pleat := 0.09 * sin(24.0 * PI * u + sin(PI * v))
			var height := y + 4.56 + 2.25 * v - sag * (1.0 - v * 0.66)
			height += pleat - 0.31 * sin(PI * v)
			var tip := _point(r - 3.5 + 10.9 * v, angle, height)
			strip.append(tip)
			if j > 0 and k > 0:
				_cloth.quad(last[k - 1], last[k], tip, strip[k - 1], tint, tint)
		strip.append(strip[0] - Vector3.UP * (0.28 + 0.32 * lip))
		strip.append(strip[9] - Vector3.UP * 0.078)
		if j > 0:
			_cloth.quad(last[9], last[0], strip[0], strip[9], 0.94, tint)
			_cloth.quad(last[10], last[9], strip[9], strip[10], 0.44, 0.53)
		last = strip
