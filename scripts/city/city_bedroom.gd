class_name CityBedroom
extends RefCounted
## Upper chambers use the rear or stair-side wall for the bed heads.
## Keep a cross aisle between the footboards and the storage by the door.

const Joinery := preload("res://scripts/city/city_joinery.gd")

const TIMBER := [&"oak", &"walnut", &"wood"]
const DYES := [&"blue", &"navy", &"terracotta", &"lavender", &"leaf_dark"]
const FLOOR := 0.007


static func build(m: CityMesh, lot: Dictionary, level: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(lot.seed) ^ 0xBEDD1 ^ level
	var wood: StringName = TIMBER[rng.randi_range(0, TIMBER.size() - 1)]
	var dye: StringName = DYES[rng.randi_range(0, DYES.size() - 1)]
	var original := m.frame
	m.frame = original.translated_local(Vector3(-lot.width * 0.23, 2.7, 0.25 - lot.depth))
	_drapes(m, dye)
	var room := original.translated_local(Vector3(-lot.width * 0.5 + 0.25, FLOOR, 0.25 - lot.depth))
	var width := float(lot.width) - 3.10
	var depth := float(lot.depth) - 2.37
	# Leave 60 cm at the partition for clothes storage. The entrance runs
	# from x=1.18 to 2.48 regardless of which side the stairs occupy.
	m.frame = room.translated_local(Vector3(width - 0.71, 0, depth - 0.08)).rotated_local(Vector3.UP, PI)
	_wardrobe(m, wood, rng.randf_range(1.8, 2.12))
	m.frame = room.translated_local(Vector3(0.58, 0, depth - 0.08)).rotated_local(Vector3.UP, PI)
	_coffer(m, wood, rng.randf() < 0.55)

	var sideways := width > 4.95 and depth >= 4.55 and rng.randf() < 0.32
	var span := depth - 0.7 if sideways else width
	var length := width if sideways else depth - 0.7
	var wall := room
	if sideways:
		wall = room.translated_local(Vector3(width, 0, 0)).rotated_local(Vector3.UP, -PI * 0.5)
	var middle := span * 0.5
	# A twin chamber shares a nightstand between the sleepers. A double
	# bed has a reading table and candle stand on opposite sides.
	if span >= 4.3 and rng.randf() < 0.38:
		var offset := minf(1.65, middle - 0.75)
		for side: float in [-1.0, 1.0]:
			m.frame = wall.translated_local(Vector3(middle + side * offset, 0, 0.16))
			_bed(m, rng, 1.0, wood, dye)
		m.frame = wall.translated_local(Vector3(middle, 0, 0.27))
		_stand(m, wood, true)
	else:
		var wide := rng.randf() < 0.76
		var size := 1.59 if wide else 1.07
		var center := middle + rng.randf_range(-0.21, 0.21)
		m.frame = wall.translated_local(Vector3(center, 0, 0.16))
		_bed(m, rng, size, wood, dye)
		for side: float in [-1.0, 1.0]:
			if side < 0 and not wide:
				continue
			m.frame = wall.translated_local(Vector3(center + side * (size * 0.5 + 0.38), 0, 0.27))
			_stand(m, wood, side > 0)

	m.frame = wall.translated_local(Vector3(middle, 0, 2.28))
	_rug(m, minf(span - 0.5, 3.5), minf(1.7, length - 2.405), dye)
	m.frame = original


## Pinched fabric leaves the middle of the rear window open. Weave the
## border and the gathered tie directly into the same strips of cloth.
static func _drapes(m: CityMesh, dye: StringName) -> void:
	m.cylinder(Vector3(-0.76, 0, 0.14), Vector3(0.76, 0, 0.14), 0.022, 0.022, &"walnut", 7)
	for side: float in [-1.0, 1.0]:
		m.box(Vector3(0.682 * side, 0, 0.074), Vector3(0.039, 0.08, 0.15), &"gold")
		m.ball(Vector3(0.756 * side, 0, 0.14), Vector3.ONE * 0.045, &"gold", 6, 3)
		var last := PackedVector3Array()
		for i in 11:
			var t := i / 10.0
			var fold := 0.028 * cos(2.9 * i)
			var x := 0.42 + t * 0.22
			var tie := 0.48 + t * 0.113
			var hem := 1.507 + fold
			var stripe := PackedVector3Array([
				Vector3(side * (0.12 + t * 0.49), -0.013, 0.14 + fold * 0.35),
				Vector3(side * (0.193 + t * 0.446), -0.43, 0.169 + fold),
				Vector3(side * x, -0.86, 0.174 + fold),
				Vector3(side * tie, -0.994, 0.144 + fold * 0.4),
				Vector3(side * tie, -1.044, 0.144 + fold * 0.4),
				Vector3(side * (0.36 + t * 0.308), -hem + 0.044, 0.162 + fold),
				Vector3(side * (0.35 + t * 0.323), -hem, 0.163 + fold)])
			if i > 0:
				for k in stripe.size() - 1:
					var tint := dye
					if k == 3:
						tint = &"gold"
					elif i == 1 or k == 5:
						tint = &"linen"
					if side > 0:
						m.quad(last[k], last[k + 1], stripe[k + 1], stripe[k], tint)
					else:
						m.quad(stripe[k], stripe[k + 1], last[k + 1], last[k], tint)
			last = stripe


## The linen turns down over the coverlet. The bent outer strips drape over
## both sides of the frame, with an inlaid border above the footboard.
static func _bed(m: CityMesh, rng: RandomNumberGenerator, width: float, wood: StringName, dye: StringName) -> void:
	var half := width * 0.5
	m.collider(Vector3(0, 0.31, 1.07), Vector3(width + 0.09, 0.62, 2.14))
	m.box(Vector3(0, 0.295, 1.07), Vector3(width, 0.17, 2.02), wood)
	Joinery.board(m, Vector3(0, 0.47, 1.07), Vector3(width - 0.04, 0.20, 1.96), &"linen", .039)
	for end in 2:
		var z := 0.06 + 2.02 * end
		var height := 0.88 if end == 0 else 0.56
		m.box(Vector3(0, height * 0.5 + 0.1, z), Vector3(width, height - 0.2, 0.07), wood)
		Joinery.board(m, Vector3(0, height, z), Vector3(width, 0.052, 0.098), &"walnut")
		m.box(Vector3(0, height - 0.068, z), Vector3(width, 0.014, 0.076), &"cedar")
		if end == 1:
			var panels := 3 if width > 1.2 else 2
			var pitch := (width - 0.15) / panels
			for panel in panels:
				var cx := (panel - (panels - 1) * 0.5) * pitch
				m.box(Vector3(cx, 0.34, z + 0.04), Vector3(pitch - 0.025, 0.21, 0.022), &"walnut")
				m.box(Vector3(cx, 0.34, z + 0.055), Vector3(pitch - 0.085, 0.16, 0.02), wood)
				m.box(Vector3(cx, 0.34, z + 0.066), Vector3(0.064, 0.064, 0.012),
						&"gold", Basis(Vector3.BACK, PI * 0.25))
		for s: float in [-1.0, 1.0]:
			var x := s * (half - 0.018)
			m.box(Vector3(x, height * 0.5, z), Vector3(0.095, height, 0.095), &"walnut")
			Joinery.board(m, Vector3(x, height, z), Vector3(0.114, 0.058, 0.114), wood)
			m.lathe(Vector3(x, height + .028, z), [Vector2(.043, 0), Vector2(.03, .016),
					Vector2(.034, .025), Vector2(.039, .047), Vector2(.026, .068),
					Vector2(0, .089)], &"walnut", 12, {1: &"gold"})
	var pillows := 2 if width > 1.2 else 1
	for i in pillows:
		var x := (i - (pillows - 1) * 0.5) * 0.705
		var old := m.frame
		m.frame = old.translated_local(Vector3(x, 0.65, 0.34)).rotated_local(Vector3.UP, rng.randf_range(-0.09, 0.09))
		_pillow(m)
		m.frame = old

	var turn := rng.randf_range(0.61, 0.85)
	var run := 1.995 - turn
	m.box(Vector3(0, 0.586, turn + run * 0.5), Vector3(width, 0.052, run), dye)
	Joinery.board(m, Vector3(0, 0.614, turn + 0.068), Vector3(width, 0.038, 0.145), &"linen")
	for side: float in [-1.0, 1.0]:
		var prev := Vector3.ZERO
		for i in 13:
			var z := turn + run * i / 12.0
			var lower := Vector3(side * (half + 0.03 + 0.024 * (i % 2)), 0.27 + 0.022 * sin(3.8 * i), z)
			if i > 0:
				m.quad(Vector3(side * half, 0.612, prev.z), prev, lower,
						Vector3(side * half, 0.612, z), dye)
			prev = lower
	# Carry the contrast border down both sides of the overhanging blanket.
	for z: float in [1.61, 1.65, 1.86, 1.9]:
		m.box(Vector3(0, 0.613, z), Vector3(width, 0.004, 0.014), &"cream")
		for side: float in [-1.0, 1.0]:
			var strip := 12.0 * (z - turn) / run
			var index := floori(strip)
			var offset := lerpf(index % 2, (index + 1) % 2, strip - index)
			var upper := Vector3(side * (half + 0.003), 0.612, z)
			var lower := Vector3(side * (half + 0.036 + offset * 0.024), 0.306, z)
			var edge := Vector3(0, 0, 0.007 * side)
			m.quad(upper + edge, lower + edge, lower - edge, upper - edge, &"cream")
	for i in 5:
		_diamond(m, Vector3((i - 2) * width * 0.18, 0.615, 1.755), 0.085, 0.077, &"gold")


## Puff the middle, pinch a seam and lift the corners above the mattress.
static func _pillow(m: CityMesh) -> void:
	var previous := PackedVector3Array()
	for j in 7:
		var ring := PackedVector3Array()
		var spread: float = [.40, .79, .93, 1.0, .91, .75, .45][j]
		var y: float = [-.088, -.052, -.02, .0, .016, .067, .091][j]
		for i in 20:
			var angle := TAU * i / 20.0
			var x := signf(cos(angle)) * sqrt(absf(cos(angle)))
			var z := signf(sin(angle)) * sqrt(absf(sin(angle)))
			var lift := .043 * x * x * z * z * spread + .007 * sin(3 * angle)
			ring.append(Vector3(.351 * spread * x, y + lift, .219 * spread * z))
		for i in 20:
			if j > 0:
				m.quad(previous[i - 1], ring[i - 1], ring[i], previous[i], &"white")
			if j == 6:
				m.tri(Vector3.UP * .094, ring[i], ring[i - 1], &"white")
		previous = ring


static func _stand(m: CityMesh, wood: StringName, candle: bool) -> void:
	m.collider(Vector3(0, 0.32, 0.23), Vector3(0.49, 0.64, 0.46))
	for x: float in [-0.18, 0.18]:
		for z: float in [0.065, 0.395]:
			Joinery.leg(m, Vector3(x, 0, z), .44, .03, wood)
	m.box(Vector3(0, 0.14, 0.23), Vector3(0.42, 0.036, 0.38), wood)
	m.box(Vector3(0, 0.51, 0.23), Vector3(0.42, 0.17, 0.38), &"walnut")
	m.box(Vector3(0, 0.51, 0.429), Vector3(0.375, 0.115, 0.02), wood)
	m.ball(Vector3(0, 0.51, 0.453), Vector3.ONE * 0.022, &"gold", 6, 3)
	Joinery.board(m, Vector3(0, 0.615, 0.23), Vector3(0.49, 0.05, 0.46), wood)
	if candle:
		m.cylinder(Vector3(0, 0.64, 0.25), Vector3(0, 0.675, 0.25), 0.08, 0.1, &"gold")
		m.cylinder(Vector3(0, 0.675, 0.25), Vector3(0, 0.85, 0.25), 0.046, 0.041, &"linen")
		m.box(Vector3(0, 0.86, 0.25), Vector3(0.008, 0.024, 0.008), &"shadow")
	else:
		_books(m, Vector3(0, 0.64, 0.23))


static func _books(m: CityMesh, base: Vector3) -> void:
	for i in 2:
		var angle := Basis(Vector3.UP, -0.16 + 0.35 * i)
		var center := base + Vector3.UP * (0.035 + 0.07 * i)
		var cover := &"navy" if i else &"terracotta"
		m.box(center, Vector3(0.234, 0.052, 0.288), &"cream", angle)
		for sign_y: float in [-1.0, 1.0]:
			m.box(center + Vector3.UP * sign_y * 0.03, Vector3(0.25, 0.01, 0.30), cover, angle)
		m.box(center + angle.x * 0.12, Vector3(0.01, 0.069, 0.3), cover, angle)


static func _coffer(m: CityMesh, wood: StringName, with_books: bool) -> void:
	m.collider(Vector3(0, 0.25, 0.24), Vector3(0.94, 0.5, 0.48))
	m.box(Vector3(0, 0.21, 0.24), Vector3(0.89, 0.42, 0.44), wood)
	Joinery.board(m, Vector3(0, 0.454, 0.24), Vector3(0.94, 0.084, 0.48), &"walnut")
	for x: float in [-0.314, 0.314]:
		m.box(Vector3(x, 0.25, 0.25), Vector3(0.055, 0.5, 0.48), &"iron")
		for y: float in [0.044, 0.36, 0.458]:
			m.ball(Vector3(x, y, 0.492), Vector3.ONE * 0.013, &"gold", 5, 3)
	m.box(Vector3(0, 0.382, 0.472), Vector3(0.1, 0.12, 0.032), &"gold")
	if with_books:
		_books(m, Vector3(0, 0.496, 0.24))


static func _wardrobe(m: CityMesh, wood: StringName, height: float) -> void:
	m.collider(Vector3(0, height / 2, 0.27), Vector3(1.07, height, 0.54))
	m.box(Vector3(0, height * 0.5, 0.27), Vector3(1.0, height - 0.1, 0.49), &"walnut")
	for y: float in [0.065, height - 0.065]:
		Joinery.board(m, Vector3(0, y, 0.27), Vector3(1.08, 0.13, 0.54), wood)
		Joinery.board(m, Vector3(0, y, 0.27), Vector3(1.11, 0.044, 0.55), &"walnut")
	for s: float in [-1.0, 1.0]:
		var x := s * 0.246
		m.box(Vector3(x, height * 0.5, 0.53), Vector3(0.473, height - 0.315, 0.044), wood)
		for y: float in [height * 0.30, height * 0.70]:
			m.box(Vector3(x, y, 0.561), Vector3(0.35, height * 0.4 - 0.13, 0.023), &"walnut")
			Joinery.board(m, Vector3(x, y, .575), Vector3(.294, .021, height * .4 - .19),
					wood, .008, Basis(Vector3.RIGHT, PI * .5))
			m.box(Vector3(s * 0.425, y, 0.577), Vector3(0.145, 0.036, 0.018), &"iron")
		m.ball(Vector3(s * 0.069, height * 0.5, 0.574), Vector3.ONE * 0.03, &"gold", 7, 4)


static func _diamond(m: CityMesh, center: Vector3, u: float, v: float, color: StringName) -> void:
	var dx := Vector3.RIGHT * u
	var dz := Vector3.BACK * v
	m.quad(center - dx, center + dz, center + dx, center - dz, color)


static func _rug(m: CityMesh, width: float, depth: float, dye: StringName) -> void:
	var center := Vector3(0, 0.007, depth * 0.5)
	m.box(center, Vector3(width, 0.014, depth), dye)
	for s: float in [-1.0, 1.0]:
		var offset := Vector3(0, 0.008, s * (depth * 0.5 - 0.084))
		m.box(center + offset, Vector3(width - 0.11, 0.003, 0.036), &"cream")
		for i in 19:
			var fringe := Vector3((i - 9) * width / 20.0, 0.004, (s + 1.0) * depth * 0.5)
			m.box(fringe, Vector3(0.024, 0.007, 0.095), &"linen")
	for i in 7:
		var motif := center + Vector3((i - 3) * width / 7.5, 0.01, 0)
		_diamond(m, motif, width * 0.061, depth * 0.32, &"cream")
		_diamond(m, motif + Vector3.UP * 0.002, width * 0.039, depth * 0.22, &"terracotta")
