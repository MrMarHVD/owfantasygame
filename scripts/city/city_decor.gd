class_name CityDecor
extends RefCounted
## Interior joinery, translucent-looking diamond panes and a suspended brass lamp.
## Like the stair builder, work in mirrored room space with the stair on the right.

const CEILING := 3.13
const LANDING := -1.95
const STAIR_BACK := -5.76
const PLANKS := [&"wood", &"oak", &"oak", &"cedar"]


static func light_position(lot: Dictionary, level: int) -> Vector3:
	# Hang the ground floor lantern closer to the dining table.
	return Vector3(-1.25 + (0.62 if level == 0 else 0.0), 2.67, (-lot.depth - 1.79) * 0.5)


static func build(m: CityMesh, lot: Dictionary, level: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(lot.seed) ^ 0xCE11 ^ (level * 0x27D4)
	var right: float = lot.width * 0.5 - 0.25
	var stair := right - 2.5
	var back: float = -lot.depth + 0.25
	var highest: bool = level == lot.floors - 1
	var timber: StringName = &"walnut" if rng.randf() < 0.64 else &"wood"
	var accent: StringName = &"blue" if lot.style % 2 == 0 else &"walnut"

	# Leave the shaft open both above a rising flight and below a descending one.
	_boards(m, rng, -right, stair, back, -0.25)
	if level == 0:
		_boards(m, rng, stair, right, back, -0.25)
	else:
		_boards(m, rng, stair, right, LANDING, -0.25)
		_boards(m, rng, stair, right, back, STAIR_BACK)
	_ceiling(m, -right, stair, back, -0.25, timber)
	if highest:
		_ceiling(m, stair, right, back, -0.25, timber)
	else:
		_ceiling(m, stair, right, LANDING, -0.25, timber)
		_ceiling(m, stair, right, back, STAIR_BACK, timber)
	_lamp(m, light_position(lot, level), rng.randi_range(5, 8), accent)
	_windows(m, lot, level, right, back, accent)


static func _boards(m: CityMesh, rng: RandomNumberGenerator, left: float, right: float,
		back: float, front: float) -> void:
	# Longitudinal planks follow the grain direction of CityPaint's wood.
	var columns := maxi(1, roundi((right - left) / 0.206))
	var pitch := (right - left) / columns
	for i in columns:
		var x := left + i * pitch + 0.003
		var end := x + pitch - 0.006
		var z := back
		while z < front:
			var length := rng.randf_range(1.9, 3.4)
			if z == back and i % 2 == 1:
				length *= 0.55
			var next := front if front - z < length + 0.7 else z + length
			var wood: StringName = PLANKS[rng.randi_range(0, PLANKS.size() - 1)]
			m.quad(Vector3(x, 0.007, next - 0.003), Vector3(end, 0.007, next - 0.003),
					Vector3(end, 0.007, z + 0.003), Vector3(x, 0.007, z + 0.003), wood)
			z = next


static func _ceiling(m: CityMesh, left: float, right: float, back: float,
		front: float, timber: StringName) -> void:
	var width := right - left
	var center := (left + right) * 0.5
	m.box(Vector3(center, CEILING + 0.02, (front + back) * 0.5),
			Vector3(width, 0.04, front - back), &"trim")
	var count := maxi(1, roundi((front - back) / 1.18))
	if front - back < 0.25:
		return
	for i in count:
		var z := back + (i + 0.5) * (front - back) / count
		m.box(Vector3(center, CEILING - 0.083, z), Vector3(width, 0.17, 0.16), timber)
		m.box(Vector3(center, CEILING - 0.041, z), Vector3(width, 0.085, 0.20), &"oak")
	# Wall plate and the trimmed outside edge of the stair opening.
	for x: float in [left + 0.055, right - 0.055]:
		m.box(Vector3(x, CEILING - 0.096, (front + back) * 0.5),
				Vector3(0.11, 0.194, front - back), timber)


static func _lamp(m: CityMesh, center: Vector3, sides: int, accent: StringName) -> void:
	var up := Vector3.UP
	var hook := center + up * 0.18
	m.cylinder(hook, center + up * 0.47, 0.013, 0.013, &"iron", 5)
	m.cylinder(center + up * 0.428, center + up * 0.465, 0.045, 0.095, &"iron", 8)
	m.cylinder(center + up * 0.10, hook, 0.195, 0.043, accent, sides)
	m.cylinder(center + up * 0.08, center + up * 0.105, 0.193, 0.194, &"gold", sides)
	m.cylinder(center - up * 0.12, center + up * 0.082, 0.117, 0.168, &"linen", sides)
	m.cylinder(center - up * 0.135, center - up * 0.104, 0.131, 0.136, &"gold", sides)
	m.cylinder(center - up * 0.196, center - up * 0.133, 0.024, 0.124, accent, sides)
	m.cylinder(center - up * 0.218, center - up * 0.193, 0.012, 0.03, &"gold", sides)
	for i in sides:
		var angle := TAU * i / sides
		var ray := Vector3(cos(angle), 0, sin(angle))
		m.beam(center - up * 0.115 + ray * 0.122, center + up * 0.091 + ray * 0.172,
				0.019, 0.019, &"iron")


static func _windows(m: CityMesh, lot: Dictionary, level: int, right: float,
		back: float, accent: StringName) -> void:
	var base := m.frame
	var width: float = lot.width
	# Match the two alley lights. The stair masks the far right of the room.
	m.frame = base.translated_local(Vector3(-width * 0.23, 0, back))
	_window(m, 0.39, 1.205, 2.17, accent)
	m.frame = base * Transform3D(Basis(Vector3.UP, PI / 2), Vector3(-right, 0, -lot.depth * 0.5))
	_window(m, 0.39, 1.205, 2.17, accent)

	# The door is always on the left in room space. Match the street arches,
	# the balcony openings and the two side lights of the oriel.
	var bays := 4 if width >= 10.4 else 3
	var span := 0.62 * width
	var radius := 0.43 if lot.style % 2 == 1 else 0.51
	if level == 1:
		if lot.style == 0:
			var length := width - 0.96
			bays = maxi(3, roundi(length / 1.95))
			span = length * (bays - 1) / bays
		elif lot.style == 1:
			bays = 3
			span = width * 0.5 + 1.4
	for i in range(1 if level == 0 else 0, bays):
		var x := span * (float(i) / (bays - 1) - 0.5)
		if level == 0 and i == 1 and lot.style % 2 == 0 and bays == 3:
			x = width * 0.31 - 1.88
		m.frame = base * Transform3D(Basis(Vector3.UP, PI), Vector3(x, 0, -0.25))
		_window(m, radius, 0.83, 2.07, accent)
	m.frame = base


static func _window(m: CityMesh, r: float, sill: float, spring: float, trim: StringName) -> void:
	var mid := (spring + sill) * 0.5
	var height := spring - sill
	m.box(Vector3(0, mid, 0.011), Vector3(2 * r, height, 0.024), &"linen")
	m.box(Vector3(0, sill - 0.032, 0.041), Vector3(2 * r + 0.18, 0.064, 0.09), &"limestone")
	m.box(Vector3(0, spring, 0.032), Vector3(2 * r, 0.05, 0.046), trim)
	m.box(Vector3(0, mid, 0.032), Vector3(0.047, height, 0.046), trim)
	for x: float in [-r - 0.035, r + 0.035]:
		m.box(Vector3(x, mid, 0.03), Vector3(0.07, height, 0.063), trim)
	for i in 10:
		var a := Vector2.from_angle(PI * i / 10.0)
		var b := Vector2.from_angle(PI * (i + 1) / 10.0)
		var center := Vector3(0, spring, 0.023)
		var p := Vector3(a.x, a.y, 0)
		var q := Vector3(b.x, b.y, 0)
		m.tri(center, center + p * r, center + q * r, &"linen")
		m.quad(center + p * r, center + p * (r + 0.07), center + q * (r + 0.07),
				center + q * r, trim)
		if i % 2 == 1:
			_lead(m, Vector2(0, spring), Vector2(0, spring) + a * r)
	# Crossing lead strips clipped to the rectangular part of the opening.
	for sign_x: float in [-1, 1]:
		for i in range(-5, 5):
			var h := sill + height * i / 5
			var lo := maxf(-r, (sill - h) / 1.38 - r)
			var hi := minf(r, (spring - h) / 1.38 - r)
			if hi > lo + 0.01:
				_lead(m, Vector2(sign_x * lo, h + (lo + r) * 1.38),
						Vector2(sign_x * hi, h + (hi + r) * 1.38))


static func _lead(m: CityMesh, a: Vector2, b: Vector2) -> void:
	var normal := (b - a).normalized().orthogonal() * 0.007
	var p := Vector3(a.x, a.y, 0.026)
	var q := Vector3(b.x, b.y, 0.026)
	var offset := Vector3(normal.x, normal.y, 0)
	m.quad(p + offset, q + offset, q - offset, p - offset, &"iron")
