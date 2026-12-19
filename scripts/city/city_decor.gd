class_name CityDecor
extends RefCounted
## Interior joinery, translucent-looking diamond panes and a suspended brass lamp.
## Like the stair builder, work in mirrored room space with the stair on the right.

const Joinery := preload("res://scripts/city/city_joinery.gd")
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
	if level == 0:
		_lining(m, right, back, timber)


static func _boards(m: CityMesh, rng: RandomNumberGenerator, left: float, right: float,
		back: float, front: float) -> void:
	# The continuous collision deck sits below the nail heads and the rug.
	# A dark backing shows only through gaps between the individual boards.
	m.quad(Vector3(left, .001, front), Vector3(right, .001, front),
			Vector3(right, .001, back), Vector3(left, .001, back), &"shadow")
	var columns := maxi(1, roundi((right - left) / rng.randf_range(.176, .243)))
	var pitch := (right - left) / columns
	var x := left
	for i in columns:
		var end := right if i == columns - 1 else left + (i + rng.randf_range(.89, 1.11)) * pitch
		var z := back
		while z < front:
			var length := rng.randf_range(1.9, 3.4)
			if z == back and i % 2 == 1:
				length *= 0.55
			var next := front if front - z < length + 0.7 else z + length
			var wood: StringName = PLANKS[rng.randi_range(0, PLANKS.size() - 1)]
			_plank(m, rng, x, end, z, next, wood)
			z = next
		x = end


static func _plank(m: CityMesh, rng: RandomNumberGenerator, x0: float, x1: float,
		z0: float, z1: float, wood: StringName) -> void:
	var first := m.vertices.size()
	var h := rng.randf_range(.0059, .007)
	var w := rng.randf_range(.0028, .005)
	var a := Vector3(x0 + w, h, z1 - w)
	var b := Vector3(x1 - w, h, z1 - w)
	var c := Vector3(x1 - w, h, z0 + w)
	var d := Vector3(x0 + w, h, z0 + w)
	m.quad(a, b, c, d, wood)
	var rim := [a, b, c, d]
	var foot := [Vector3(x0 + .001, .001, z1 - .001), Vector3(x1 - .001, .001, z1 - .001),
			Vector3(x1 - .001, .001, z0 + .001), Vector3(x0 + .001, .001, z0 + .001)]
	for i in 4:
		m.quad(foot[i - 1], foot[i], rim[i], rim[i - 1], wood)
	m.finish_stock(first, (a + c) * .5, Vector3(x1 - x0, h, z1 - z0), wood)
	if z1 - z0 < .25:
		return
	# Two slightly staggered square-cut nails at the butt joint.
	for t: float in [.21, .79]:
		var nail := a.lerp(b, t) + Vector3(0, .00045, -rng.randf_range(.031, .05))
		var u := Vector3.RIGHT.rotated(Vector3.UP, rng.randf_range(-.44, .44)) * .005
		var v := u.cross(Vector3.UP) * 1.21
		m.quad(nail - u + v, nail + u + v, nail + u - v, nail - u - v, &"iron")
	if z1 - z0 > .86 and rng.randf() < .065:
		# A dark butterfly key bridges a split running in from the sawn end.
		var p := a.lerp(b, rng.randf_range(.42, .58)) + Vector3.UP * .00035
		var tip := p + Vector3(.008, 0, -rng.randf_range(.21, .37))
		m.tri(p - Vector3.RIGHT * .004, p + Vector3.RIGHT * .003, tip, &"shadow")
		var key := p.lerp(tip, .38) + Vector3.UP * .00036
		for sign_x: float in [-1, 1]:
			var end := key + Vector3.RIGHT * sign_x * .046
			var dz := Vector3.BACK * sign_x * .011
			m.quad(key + dz, end + dz * 2, end - dz * 2, key - dz, &"walnut")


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
		Joinery.board(m, Vector3(center, CEILING - 0.083, z), Vector3(width, 0.17, 0.16), timber, .014)
		# Pegged knee braces land on the wall plate above the window heads.
		for side: float in [-1, 1]:
			var heel := Vector3(center + side * (width * .5 - .061), CEILING - .39, z)
			var toe := heel + Vector3(-side * .32, .26, 0)
			m.beam(heel, toe, .092, .101, timber)
			m.box(heel + Vector3.UP * .108, Vector3(.093, .29, .139), timber)
			var peg := heel.lerp(toe, .22)
			m.cylinder(peg - Vector3.BACK * .055, peg + Vector3.BACK * .055, .014, .014, &"oak", 6)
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
	Joinery.board(m, Vector3(0, sill - .068, .043), Vector3(2 * r + .228, .044, .114), &"oak")
	for side: float in [-1, 1]:
		var x := side * (r - .054)
		m.beam(Vector3(x, sill - .19, .014), Vector3(x, sill - .085, .078), .055, .056, &"walnut")
		m.box(Vector3(side * (r + .078), mid, .016), Vector3(.026, height, .041), &"oak")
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


## Scribed skirting, a chair rail and a framed reveal on the back wall.
## Keep projecting trim clear of the hearth and the stair shaft.
static func _lining(m: CityMesh, right: float, back: float, wood: StringName) -> void:
	var old := m.frame
	m.frame = old.translated_local(Vector3(0, 0, back))
	var start := -right + .78
	var end := right - .096
	var mid := (start + end) * .5
	var span := end - start
	Joinery.board(m, Vector3(mid, .085, .025), Vector3(span, .158, .053), wood)
	m.box(Vector3(mid, .176, .019), Vector3(span, .026, .041), &"oak")
	Joinery.board(m, Vector3(mid, .711, .026), Vector3(span, .048, .055), wood)
	for i in roundi(span / .36):
		var x := start + (i + .5) * span / roundi(span / .36)
		m.box(Vector3(x, .437, .011), Vector3(.034, .498, .028), wood)
	var edge := right - 2.51
	for x: float in [right - .083, edge]:
		Joinery.board(m, Vector3(x, 1.54, .031), Vector3(.123, 3.08, .075), wood)
		for height: float in [.15, 2.84]:
			m.box(Vector3(x, height, .051), Vector3(.154, .114, .105), &"walnut")
			m.cylinder(Vector3(x, height, .1), Vector3(x, height, .112), .016, .011, &"iron", 7)
	m.frame = old
