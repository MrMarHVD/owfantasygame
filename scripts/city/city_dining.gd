class_name CityDining
extends RefCounted
## A trestle table, woven rug and matching seating. The long axis is local Z.
## Fit everything between the kitchen aisle and the stair enclosure.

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
	m.frame = table.translated_local(Vector3.UP * (TOP + 0.008))
	_centerpiece(m, rng)
	m.frame = old


static func _table(m: CityMesh, length: float, wood: StringName, cloth: StringName) -> void:
	var plank := BOARD_WIDTH / 5.0
	for i in range(-2, 3):
		m.box(Vector3(i * plank, TOP - 0.036, 0), Vector3(plank - 0.004, 0.072, length), wood)
	var end := length * 0.5
	m.box(Vector3(0, 0.21, 0), Vector3(0.09, 0.13, length - 0.23), &"wood")
	for side: float in SIDES:
		var z := side * (end - 0.24)
		m.box(Vector3(0, 0.67, z), Vector3(0.76, 0.097, 0.11), &"wood")
		m.box(Vector3(0, 0.06, z), Vector3(0.77, 0.102, 0.14), wood)
		m.box(Vector3(0, 0.37, z), Vector3(0.19, 0.55, 0.14), wood)
		m.box(Vector3(0, 0.21, z + side * 0.099), Vector3(0.04, 0.2, 0.036), &"walnut")
		for s: float in SIDES:
			m.beam(Vector3(0, 0.32, z), Vector3(s * 0.29, 0.64, z), 0.065, 0.085, wood)
		# The runner hangs past both breadboard ends.
		m.box(Vector3(0, TOP - 0.13, side * (end + 0.004)), Vector3(0.2, 0.274, 0.009), cloth)
		for h: float in [0.2, 0.23]:
			m.box(Vector3(0, TOP - h, side * (end + 0.01)), Vector3(0.2, 0.012, 0.004), &"gold")
	m.box(Vector3(0, TOP + 0.004, 0), Vector3(0.2, 0.008, length), cloth)
	m.collider(Vector3(0, TOP * 0.5, 0), Vector3(BOARD_WIDTH, TOP, length))


## Local +Z faces the tabletop.
static func _seat(m: CityMesh, width: float, wood: StringName, bench: bool) -> void:
	var half := width * 0.5
	for side: float in SIDES:
		var x := side * (half - (0.12 if bench else 0.04))
		for end: float in SIDES:
			var height := 0.43 if bench or end > 0 else 0.93
			m.box(Vector3(x, height * 0.5, end * 0.16), Vector3(0.052, height, 0.052), wood)
		m.box(Vector3(x, 0.18, 0), Vector3(0.035, 0.046, 0.32), wood)
	m.box(Vector3(0, 0.447, 0), Vector3(width, 0.055, 0.38), wood)
	if bench:
		m.box(Vector3(0, 0.19, 0), Vector3(width - 0.15, 0.063, 0.044), &"wood")
	else:
		m.box(Vector3(0, 0.88, -0.16), Vector3(width - 0.045, 0.105, 0.04), wood)
		for i in range(-1, 2):
			m.box(Vector3(0.098 * i, 0.65, -0.16), Vector3(0.048, 0.36, 0.033), wood)
	var height := 0.47 if bench else 0.92
	m.collider(Vector3(0, height * 0.5, 0), Vector3(width, height, 0.38))


static func _setting(m: CityMesh, trim: StringName, rng: RandomNumberGenerator) -> void:
	m.cylinder(Vector3.ZERO, Vector3.UP * 0.025, 0.087, 0.132, trim, 10)
	m.cylinder(Vector3.UP * 0.025, Vector3.UP * 0.029, 0.118, 0.118, &"linen", 10)
	if rng.randf() < 0.36:
		m.ball(Vector3(0, 0.062, 0), Vector3(0.081, 0.033, 0.051), &"cedar", 6, 4)
	var cup := Vector3(-0.2, 0, rng.randf_range(0.076, 0.113))
	m.cylinder(cup, cup + Vector3.UP * 0.116, 0.04, 0.052, &"terracotta", 8)
	m.cylinder(cup + Vector3.UP * 0.116, cup + Vector3.UP * 0.118, 0.044, 0.044, &"walnut", 8)
	if rng.randf() < 0.78:
		m.box(Vector3(-0.166, 0.008, -0.063), Vector3(0.014, 0.016, 0.102), &"wood")
		m.box(Vector3(-0.166, 0.005, 0.025), Vector3(0.012, 0.01, 0.074), &"iron")


static func _centerpiece(m: CityMesh, rng: RandomNumberGenerator) -> void:
	m.cylinder(Vector3.ZERO, Vector3.UP * 0.07, 0.095, 0.15, &"terracotta", 10)
	if rng.randf() < 0.52:
		for i in 5:
			var turn := Vector2.from_angle(i * TAU / 5.0) * 0.081
			var fruit := Vector3(turn.x, 0.108, turn.y)
			m.ball(fruit, Vector3.ONE * 0.045, &"rose" if i % 2 else &"gold", 7, 4)
			_fruit_leaf(m, fruit)
	else:
		m.ball(Vector3.UP * 0.13, Vector3(0.112, 0.06, 0.14), &"cedar", 8, 4)
		for i in range(-1, 2):
			m.box(Vector3(0, 0.176, i * 0.046), Vector3(0.124, 0.018, 0.015), &"sand")


static func _fruit_leaf(m: CityMesh, fruit: Vector3) -> void:
	var stem := fruit + Vector3.UP * 0.045
	m.quad(stem, stem + Vector3(0.018, 0.013, 0.013), stem + Vector3(0.041, 0.016, 0.004),
			stem + Vector3(0.018, 0.01, -0.01), &"leaf")


static func _sideboard(m: CityMesh, wood: StringName, rng: RandomNumberGenerator) -> void:
	m.box(Vector3(0, 0.415, 0), Vector3(1.38, 0.82, 0.42), wood)
	m.box(Vector3(0, 0.85, 0), Vector3(1.46, 0.06, 0.48), &"walnut")
	m.collider(Vector3(0, 0.44, 0), Vector3(1.46, 0.88, 0.48))
	for side: float in SIDES:
		m.box(Vector3(side * 0.34, 0.436, 0.22), Vector3(0.635, 0.682, 0.035), &"walnut")
		m.box(Vector3(side * 0.34, 0.436, 0.24), Vector3(0.541, 0.597, 0.02), wood)
		m.cylinder(Vector3(side * 0.12, 0.56, 0.25), Vector3(side * 0.12, 0.56, 0.31), 0.015, 0.029, &"gold", 6)
	# A stack of folded cloths separates the serving dishes and pitcher.
	for i in 3:
		var h := 0.9 + i * 0.04
		m.box(Vector3(0, h, 0), Vector3(0.33, 0.039, 0.27), &"linen" if i % 2 == 0 else &"sand")
		m.box(Vector3(0.095, h, 0.136), Vector3(0.014, 0.039, 0.005), &"blue")
	var base := Vector3(0.395, 0.88, 0)
	for i in rng.randi_range(2, 5):
		m.cylinder(base, base + Vector3.UP * 0.027, 0.09, 0.127, &"linen", 8)
		base.y += 0.027
	base = Vector3(-0.41, 0.88, 0)
	m.cylinder(base, base + Vector3.UP * 0.21, 0.083, 0.133, &"blue", 9)
	m.cylinder(base + Vector3.UP * 0.21, base + Vector3.UP * 0.33, 0.133, 0.05, &"blue", 9)
	m.cylinder(base + Vector3.UP * 0.33, base + Vector3.UP * 0.37, 0.05, 0.069, &"gold", 9)
	m.cylinder(base + Vector3.UP * 0.37, base + Vector3.UP * 0.372, 0.056, 0.056, &"shadow", 9)
	var rim := base + Vector3(-0.05, 0.336, 0)
	var handle := base + Vector3(-0.166, 0.313, 0)
	m.beam(rim, handle, 0.025, 0.027, &"blue")
	m.beam(handle, base + Vector3(-0.115, 0.181, 0), 0.025, 0.027, &"blue")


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
