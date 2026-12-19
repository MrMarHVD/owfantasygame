class_name CityDining
extends RefCounted
## A trestle table, woven rug and matching seating. The long axis is local Z.
## Fit everything between the kitchen aisle and the stair enclosure.

const Joinery := preload("res://scripts/city/city_joinery.gd")
const Food := preload("res://scripts/city/city_food.gd")
const Pottery := preload("res://scripts/city/city_pottery.gd")

const SIDES := [-1.0, 1.0]
const TOP := 0.79
const SEAT_PITCH := 0.68
const BOARD_WIDTH := 0.9


static func build(m: CityMesh, lot: Dictionary, level: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(lot.seed) ^ 0xD1716 ^ level
	var old := m.frame
	var left := -0.5 * float(lot.width) + 2.23
	var right := 0.5 * float(lot.width) - 2.85
	var back := -float(lot.depth) + 0.25
	var front := -2.15
	var cloth: StringName = [&"navy", &"terracotta", &"leaf_dark"][rng.randi_range(0, 2)]
	var wood: StringName = [&"oak", &"wood", &"walnut"][rng.randi_range(0, 2)]
	var center := (left + right) * 0.5
	# Hang the woven panel in the bay between the window and stair.
	var wall_center: float = (-lot.width * 0.23 + 0.48 + right) * 0.5
	m.frame = old.translated_local(Vector3(wall_center, 2.57, back))
	_hanging(m, cloth, 0.41 + 0.045 * (lot.seed % 4))
	# Keep 80 cm clear in front of the cupboard, including in shallow rooms.
	if front - back >= 3.85 and rng.randf() < 0.72:
		m.frame = old.translated_local(Vector3(center, 0, back + 0.34))
		_sideboard(m, wood, rng)
		back += 1.32
	var across := right - left > 3.2 and rng.randf() < 0.45
	var space := right - left if across else front - back
	var places := 3 if space > 3.48 and rng.randf() < 0.54 else 2
	var length := SEAT_PITCH * places + 0.16
	var offset := rng.randf_range(0.42, 0.58)
	var z := lerpf(back, front - (1.88 if across else length), offset)
	z += 0.94 if across else length * 0.5
	m.frame = old.translated_local(Vector3(center, 0, z))
	if across:
		m.frame = m.frame.rotated_local(Vector3.UP, PI * 0.5)
	_rug(m, length, cloth)
	_table(m, length, wood, cloth)
	var table := m.frame
	var seating := rng.randi_range(0, 3)
	for i in 2:
		var side: float = SIDES[i]
		var base := table.rotated_local(Vector3.UP, -PI * 0.5 * side)
		var bench := (seating & (1 << i)) != 0
		if bench:
			m.frame = base.translated_local(Vector3(0, 0, -0.68))
			_seat(m, length - 0.08, wood, true)
		for seat in places:
			var x := (seat - (places - 1) * 0.5) * SEAT_PITCH
			if not bench:
				m.frame = base.translated_local(Vector3(x, 0, rng.randf_range(-0.71, -0.68)))
				m.frame = m.frame.rotated_local(Vector3.UP, rng.randf_range(-0.09, 0.09))
				_seat(m, 0.44, wood, false)
			m.frame = base.translated_local(Vector3(x + rng.randf_range(-0.025, 0.025), TOP, -0.26))
			_setting(m, cloth, rng)
	m.frame = table.translated_local(Vector3.UP * (TOP + 0.002))
	_centerpiece(m, rng)
	m.frame = old


## Follow the pleats with the hem, braid and contrasting diamond inlay.
static func _hanging(m: CityMesh, dye: StringName, half: float) -> void:
	var rod := Vector3(half + 0.11, 0, 0.058)
	var across := Vector3(-1, 1, 1)
	m.cylinder(rod * across, rod, 0.022, 0.022, &"walnut", 6)
	for side: float in SIDES:
		var x := side * (half + 0.072)
		m.box(Vector3(x, 0, 0.028), Vector3(0.046, 0.098, 0.064), &"gold")
		m.cylinder(Vector3(x, 0, rod.z), Vector3(x + side * 0.105, 0, rod.z),
				0.045, 0.018, &"gold", 6)
	var prev := PackedVector3Array()
	const STRIPS := 16
	const COLORS := [&"sand", &"linen", &"gold", &"navy", &"gold", &"linen", &"sand"]
	for i in STRIPS + 1:
		var t := 2.0 * i / STRIPS - 1.0
		var v := absf(t)
		var wave := 0.013 * cos(i * PI * 0.5)
		var tip := 1.16 - 0.21 * v
		var motif := maxf(0.0, 1.0 - v / 0.75)
		var points := PackedVector3Array()
		for h: float in [0.017, 0.069, 0.516 - 0.34 * motif, 0.516 - 0.276 * motif,
				0.516 + 0.276 * motif, 0.516 + 0.34 * motif, tip - 0.068, tip]:
			points.append(Vector3(half * t, -h, rod.z + wave + 0.012 * sin(h * 4.5 + i * 0.4)))
		if i > 0:
			for j in COLORS.size():
				var mat: StringName = COLORS[j]
				if j == 1 or j == 5:
					mat = &"sand" if i == 1 or i == STRIPS else dye
				if prev[j] == prev[j + 1]:
					if points[j] != points[j + 1]:
						m.tri(prev[j], points[j + 1], points[j], mat)
				elif points[j] == points[j + 1]:
					m.tri(prev[j], prev[j + 1], points[j], mat)
				else:
					m.quad(prev[j], prev[j + 1], points[j + 1], points[j], mat)
			var fringe := prev[-1].lerp(points[-1], 0.5)
			m.tri(prev[-1], fringe + Vector3.DOWN * (0.075 if i % 2 else 0.054),
					points[-1], &"gold")
		prev = points


static func _table(m: CityMesh, length: float, wood: StringName, cloth: StringName) -> void:
	var plank := BOARD_WIDTH / 5.0
	for i in range(-2, 3):
		Joinery.board(m, Vector3(i * plank, TOP - 0.036, 0), Vector3(plank - 0.002, 0.072, length), wood, .003)
	var end := length * 0.5
	m.box(Vector3(0, 0.21, 0), Vector3(0.09, 0.13, length - 0.23), &"wood")
	for side: float in SIDES:
		var z := side * (end - 0.24)
		Joinery.board(m, Vector3(0, 0.67, z), Vector3(0.76, 0.097, 0.11), &"wood")
		Joinery.board(m, Vector3(0, 0.06, z), Vector3(0.77, 0.102, 0.14), wood)
		Joinery.leg(m, Vector3(0, 0.105, z), 0.52, 0.106, wood)
		m.box(Vector3(0, 0.21, z + side * 0.099), Vector3(0.04, 0.2, 0.036), &"walnut")
		for s: float in SIDES:
			m.beam(Vector3(0, 0.32, z), Vector3(s * 0.29, 0.64, z), 0.065, 0.085, wood)
		_runner_end(m, side, end, cloth)
	m.collider(Vector3(0, TOP * 0.5, 0), Vector3(BOARD_WIDTH, TOP, length))


## Ease the embroidered runner over each edge of the table, with
## slight rippling along the free hem and a double band of braid.
static func _runner_end(m: CityMesh, side: float, end: float, cloth: StringName) -> void:
	var previous := PackedVector3Array()
	for i in 9:
		var x: float = [-.1, -.095, -.067, -.034, 0, .033, .067, .095, .1][i]
		var ripple := sin(2.7 * i + side) * .007
		var ring := PackedVector3Array()
		for row: Vector2 in [Vector2(0, .002), Vector2(end - .012, .002),
				Vector2(end + .003, -.001), Vector2(end + .009, -.011),
				Vector2(end + .013, -.188), Vector2(end + .013, -.2),
				Vector2(end + .014, -.218), Vector2(end + .014, -.226),
				Vector2(end + .015, -.268 + ripple)]:
			var lift := ripple * smoothstep(.0, .19, -row.y)
			ring.append(Vector3(x, TOP + row.y, side * (row.x + lift)))
		if i > 0:
			var a := previous if side > 0 else ring
			var b := ring if side > 0 else previous
			for j in 8:
				var dye := &"gold" if j in [4, 6] or i in [1, 8] else cloth
				m.quad(a[j], a[j + 1], b[j + 1], b[j], dye)
		previous = ring


## Local +Z faces the tabletop.
static func _seat(m: CityMesh, width: float, wood: StringName, bench: bool) -> void:
	var half := width * 0.5
	for side: float in SIDES:
		var x := side * (half - (0.12 if bench else 0.04))
		for end: float in SIDES:
			Joinery.leg(m, Vector3(x, 0, end * 0.16), 0.427, 0.032, wood)
		if not bench:
			var post := Vector3(x, 0.47, -0.16)
			m.lathe(post, [Vector2(.026, 0), Vector2(.022, .28), Vector2(.027, .34),
					Vector2(.028, .435), Vector2(.021, .445), Vector2(.027, .462),
					Vector2(.018, .482), Vector2(0, .489)], wood, 9, {4: &"walnut"})
		m.box(Vector3(x, 0.18, 0), Vector3(0.035, 0.046, 0.32), wood)
	Joinery.board(m, Vector3(0, 0.447, 0), Vector3(width, 0.055, 0.38), wood)
	if bench:
		m.box(Vector3(0, 0.19, 0), Vector3(width - 0.15, 0.063, 0.044), &"wood")
	else:
		# Bow the top rail into a low arch, capped with dark heartwood.
		var last := Vector3.ZERO
		for i in 9:
			var u := (i - 4) / 4.0
			var p := Vector3(.18 * u, .964 - .079 * u * u, -.16)
			if i > 0:
				var drop := Vector3.DOWN * .075
				var edge := Vector3.BACK * .018
				m.quad(last + drop + edge, p + drop + edge, p + edge, last + edge, wood)
				m.quad(last - edge, p - edge, p + drop - edge, last + drop - edge, wood)
				m.quad(last + drop - edge, p + drop - edge, p + drop + edge, last + drop + edge, wood)
				var crown := Vector3.UP * .025
				m.quad(last + edge, p + edge, p + edge + crown, last + edge + crown, &"walnut")
				m.quad(last - edge + crown, p - edge + crown, p - edge, last - edge, &"walnut")
				m.quad(last + edge + crown, p + edge + crown, p - edge + crown, last - edge + crown, &"walnut")
			last = p
		for i in range(-1, 2):
			var x := .091 * i
			var base := Vector3(x, .47, -.16)
			m.lathe(base, [Vector2(.022, 0), Vector2(.018, .039), Vector2(.012, .18),
					Vector2(.02, .23), Vector2(.014, .26), Vector2(.019, .43)], wood, 8)
		m.box(Vector3(0, .931, -.16), Vector3(.051, .051, .046),
				&"sand", Basis(Vector3.BACK, PI * .25))
	var height := 0.47 if bench else 0.92
	m.collider(Vector3(0, height * 0.5, 0), Vector3(width, height, 0.38))


## Den mess tables share this entry point and specify their old facet count.
static func _vessel(m: CityMesh, p: Vector3, foot: float, rim: float, height: float,
		well: float, glaze: StringName, inside: StringName, _sides: int) -> void:
	Pottery.dish(m, p, foot, rim, height, well, glaze, inside)


static func _setting(m: CityMesh, trim: StringName, rng: RandomNumberGenerator) -> void:
	_vessel(m, Vector3.ZERO, 0.087, 0.132, 0.033, 0.018, trim, &"linen", 12)
	if rng.randf() < 0.36:
		Food.loaf(m, Vector3(0, 0.018, 0), Vector3(0.081, 0.033, 0.051))
	var cup := Vector3(-0.2, 0, rng.randf_range(0.076, 0.113))
	_vessel(m, cup, 0.04, 0.054, 0.114, 0.093, &"terracotta", &"walnut", 9)
	var fold := Basis(Vector3.UP, 0.11 + cup.z * 0.9)
	Joinery.board(m, Vector3(.193, .005, 0), Vector3(.092, .01, .202), &"linen", .003, fold)
	m.box(Vector3(0.193, 0, 0) + fold * Vector3(0, 0.011, -0.064), Vector3(0.092, 0.003, 0.01), trim, fold)
	if rng.randf() < 0.78:
		m.cylinder(Vector3(-.166, .008, -.117), Vector3(-.166, .008, -.015), .009, .007, &"wood", 8)
		Joinery.board(m, Vector3(-.166, .007, .009), Vector3(.012, .003, .05), &"iron", .001)


static func _centerpiece(m: CityMesh, rng: RandomNumberGenerator) -> void:
	_vessel(m, Vector3.ZERO, 0.084, 0.137, 0.081, 0.065, &"terracotta", &"wood", 12)
	if rng.randf() < 0.52:
		for i in 5:
			var turn := Vector2.from_angle(i * TAU / 5.0) * 0.081
			Food.apple(m, Vector3(turn.x, .065, turn.y), .046, &"rose" if i % 2 else &"leaf_light", i)
	else:
		Food.loaf(m, Vector3.UP * .065, Vector3(.115, .06, .127))


static func _sideboard(m: CityMesh, wood: StringName, rng: RandomNumberGenerator) -> void:
	m.box(Vector3(0, 0.415, 0), Vector3(1.38, 0.82, 0.42), wood)
	Joinery.board(m, Vector3(0, 0.85, 0), Vector3(1.46, 0.06, 0.48), &"walnut")
	m.collider(Vector3(0, 0.44, 0), Vector3(1.46, 0.88, 0.48))
	for side: float in SIDES:
		m.box(Vector3(side * 0.34, 0.436, 0.22), Vector3(0.635, 0.682, 0.035), &"walnut")
		Joinery.board(m, Vector3(side * 0.34, 0.436, 0.24), Vector3(.541, .02, .597),
				wood, .008, Basis(Vector3.RIGHT, PI * .5))
		m.cylinder(Vector3(side * 0.12, 0.56, 0.25), Vector3(side * 0.12, 0.56, 0.31), 0.015, 0.029, &"gold", 6)
	# A stack of folded cloths separates the serving dishes and pitcher.
	for i in 3:
		var h := 0.9 + i * 0.04
		Joinery.board(m, Vector3(0, h, 0), Vector3(0.33, 0.039, 0.27), &"linen" if i % 2 == 0 else &"sand")
		m.box(Vector3(0.095, h, 0.136), Vector3(0.014, 0.039, 0.005), &"blue")
	var base := Vector3(0.395, 0.88, 0)
	for i in rng.randi_range(2, 5):
		Pottery.dish(m, base, .08, .127, .024, .012, &"linen", &"linen")
		base.y += .014
	Pottery.pitcher(m, Vector3(-.41, .88, 0), .37, &"blue")


static func _rug(m: CityMesh, length: float, cloth: StringName) -> void:
	var span := length + 0.4
	m.box(Vector3(0, 0.011, 0), Vector3(1.86, 0.007, span), cloth)
	for s: float in SIDES:
		m.box(Vector3(s * 0.896, 0.015, 0), Vector3(0.016, 0.003, span), &"sand")
		var tip := s * (span * 0.5 - 0.085)
		for i in range(-5, 6):
			var x := i * 0.15
			m.quad(Vector3(x - 0.055, 0.015, tip), Vector3(x, 0.015, tip + 0.044),
					Vector3(x + 0.055, 0.015, tip), Vector3(x, 0.015, tip - 0.044), &"gold")
