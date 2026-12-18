class_name CityKitchen
extends RefCounted
## Fit the hearth against the back corner and keep the worktop below the
## side window. In deeper plans a raised pantry occupies the near end.

const GLAZES := [&"terracotta", &"navy", &"blue", &"cream", &"leaf_dark"]
const TIMBERS := [&"wood", &"oak", &"cedar", &"walnut"]


static func build(m: CityMesh, lot: Dictionary, _level: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(lot.seed) ^ 0xCA570
	var frame := m.frame
	# Local +X runs along the counter to the back, +Z projects into the room.
	var anchor := Vector3(0.25 - lot.width * 0.5, 0.007, 0.25 - lot.depth)
	var wall := frame * Transform3D(Basis(Vector3.UP, PI * 0.5), anchor)
	var front: float = lot.depth - 0.25 - 2.18
	var timber: StringName = TIMBERS[rng.randi_range(0, TIMBERS.size() - 1)]
	m.frame = wall.translated_local(Vector3.LEFT)
	_hearth(m, rng)
	if lot.depth >= 7.65 and rng.randf() < 0.78:
		m.frame = wall.translated_local(Vector3.LEFT * (front - 0.46))
		_pantry(m, rng, timber)
		front -= 0.96
	m.frame = wall.translated_local(Vector3.LEFT * (front + 1.88) * 0.5)
	_counter(m, rng, front - 1.88, timber)
	m.frame = frame


static func _hearth(m: CityMesh, rng: RandomNumberGenerator) -> void:
	var stone := &"sand" if rng.randf() < 0.5 else &"limestone"
	m.collider(Vector3(0, 1.1, 0.48), Vector3(1.66, 2.2, 0.96))
	m.box(Vector3(0, 0.09, 0.49), Vector3(1.68, 0.18, 0.97), &"slate")
	m.box(Vector3(0, 0.535, 0.045), Vector3(1.2, 0.71, 0.08), &"shadow")
	for side: float in [-1.0, 1.0]:
		for tier in 4:
			m.box(Vector3(side * 0.687, 0.27 + tier * 0.18, 0.382),
					Vector3(0.232, 0.176, 0.75), stone if tier % 2 else &"cream")
		m.box(Vector3(side * 0.687, 0.93, 0.405), Vector3(0.272, 0.085, 0.795), &"trim")
	# A splayed smoke hood tapers into the dressed flue.
	m.box(Vector3(0, 1.05, 0.39), Vector3(1.57, 0.15, 0.76), stone)
	m.box(Vector3(0, 1.16, 0.424), Vector3(1.665, 0.095, 0.836), &"walnut")
	var a := Vector3(0.756, 1.2075, 0.743)
	var b := Vector3(0.298, 1.94, 0.378)
	var mirror := Vector3(-1, 1, 1)
	m.quad(a * mirror, a, b, b * mirror, &"cream")
	m.quad(a, Vector3(a.x, a.y, 0), Vector3(b.x, b.y, 0), b, stone)
	m.quad(a * mirror, b * mirror, Vector3(-b.x, b.y, 0), Vector3(-a.x, a.y, 0), stone)
	m.box(Vector3(0, 1.956, 0.208), Vector3(0.683, 0.088, 0.414), &"trim")
	m.box(Vector3(0, 2.577, 0.19), Vector3(0.60, 1.155, 0.38), stone)
	# Inset glazed diamonds follow the rake of the hood.
	var rake := Basis(Vector3.RIGHT, -atan2(a.z - b.z, b.y - a.y))
	var tile := rake * Basis(Vector3.BACK, PI * 0.25)
	var color: StringName = GLAZES[rng.randi_range(0, GLAZES.size() - 1)]
	for ix in range(-2, 3):
		var center := a.lerp(b, 0.34)
		center.x = ix * 0.218
		m.box(center, Vector3(0.153, 0.153, 0.018), &"sand", tile)
		m.box(center + rake.z * 0.012, Vector3(0.117, 0.117, 0.008), color, tile)
	# A pair of rosemary bundles drying below the mantel, clear of the pot.
	for side: float in [-1.0, 1.0]:
		var nail := Vector3(side * 0.63, 1.162, 0.891)
		m.cylinder(nail - Vector3.BACK * 0.068, nail, 0.014, 0.019, &"iron", 5)
		m.cylinder(nail, nail - Vector3.UP * 0.086, 0.009, 0.022, &"sand", 5)
		var joint := nail - Vector3.UP * 0.076
		for i in 12:
			var theta := i * 2.40
			var axis := Vector3(cos(theta), 0, sin(theta))
			var tip := joint + axis * (0.079 - i * 0.003) - Vector3.UP * (0.155 + i * 0.013)
			var wing := axis.cross(Vector3.UP) * 0.032
			var mid := joint.lerp(tip, 0.61) + axis * 0.032
			var tint := &"leaf_dark" if i % 2 else &"leaf"
			m.tri(joint, mid + wing, tip, tint)
			m.tri(joint, tip, mid - wing, tint)
	# The hook, bail and pot share the same offset from the fireplace centre.
	var x := rng.randf_range(-0.17, 0.17)
	var pot := Vector3(x, 0.546, 0.48)
	m.ball(pot, Vector3(0.218, 0.172, 0.202), &"iron", 10, 5)
	m.cylinder(pot + Vector3.UP * 0.12, pot + Vector3.UP * 0.14, 0.174, 0.18, &"walnut", 10)
	m.cylinder(pot + Vector3.UP * 0.14, pot + Vector3.UP * 0.155, 0.158, 0.045, &"iron")
	var hook := pot + Vector3.UP * 0.298
	m.cylinder(hook, hook + Vector3.UP * 0.139, 0.018, 0.018, &"iron", 5)
	for sign_x: float in [-1.0, 1.0]:
		var end := pot + Vector3(sign_x * 0.195, 0.054, 0)
		var elbow := end + Vector3.UP * 0.134
		m.cylinder(end, elbow, 0.013, 0.013, &"iron", 5)
		m.cylinder(elbow, hook, 0.013, 0.013, &"iron", 5)
		m.cylinder(Vector3(0.28 * sign_x, 0.252, 0.22), Vector3(0.108 * sign_x, 0.252, 0.68),
				0.075, 0.065, &"bark", 7)
		m.ball(Vector3(sign_x * 0.143, 0.296, 0.456), Vector3(0.11, 0.023, 0.15), &"terracotta", 6, 3)


static func _counter(m: CityMesh, rng: RandomNumberGenerator, width: float, timber: StringName) -> void:
	var half := width * 0.5
	m.collider(Vector3(0, 0.429, 0.394), Vector3(width, 0.858, 0.756))
	for side: float in [-1.0, 1.0]:
		for depth: float in [0.105, 0.68]:
			m.box(Vector3(side * (half - 0.095), 0.39, depth), Vector3(0.112, 0.78, 0.112), timber)
		m.box(Vector3(0, 0.815, 0.394 + side * 0.19), Vector3(width, 0.086, 0.376), timber)
	m.box(Vector3(0, 0.13, 0.391), Vector3(width - 0.11, 0.06, 0.57), &"wood")
	m.box(Vector3(0, 0.697, 0.67), Vector3(width - 0.18, 0.15, 0.052), &"walnut")
	if rng.randf() < 0.55:
		var bays := roundi(width / 0.55)
		var span := (width - 0.32) / bays
		for i in bays:
			var center := (i + 0.5 - bays * 0.5) * span
			m.box(Vector3(center, 0.394, 0.62), Vector3(span - 0.009, 0.467, 0.125), timber)
			m.box(Vector3(center, 0.394, 0.686), Vector3(span - 0.083, 0.391, 0.018), &"wood")
			m.cylinder(Vector3(center, 0.53, 0.694), Vector3(center, 0.53, 0.743), 0.021, 0.031, &"gold", 6)
	else:
		_jar(m, rng, Vector3(half - 0.425, 0.16, 0.387), 0.44)
		_jar(m, rng, Vector3(half - 0.84, 0.16, 0.394), 0.36)
	var board := Vector3(rng.randf_range(-0.1, 0.1), 0.876, 0.493)
	m.box(board, Vector3(0.70, 0.036, 0.43), &"sand" if rng.randf() < 0.3 else &"oak")
	if rng.randf() < 0.5:
		m.ball(board + Vector3(-0.091, 0.10, 0), Vector3(0.189, 0.096, 0.111), &"cedar", 9, 5)
		for n in 3:
			m.box(board + Vector3(-0.18 + n * 0.086, 0.18, 0), Vector3(0.019, 0.034, 0.048), &"sand")
	else:
		for i in 4:
			var fruit := board + Vector3(-0.22 + i * 0.09, 0.079, 0.059 * (-1 if i % 2 else 1))
			m.ball(fruit, Vector3.ONE * 0.063, &"rose" if i % 2 else &"gold", 6, 4)
			m.beam(fruit, fruit + Vector3(0.01, 0.081, 0), 0.011, 0.01, &"leaf")
	m.box(board + Vector3(0.236, 0.025, -0.046), Vector3(0.068, 0.011, 0.218), &"slate_light")
	m.box(board + Vector3(0.251, 0.031, 0.121), Vector3(0.042, 0.026, 0.122), &"walnut")
	for side: float in [-1.0, 1.0]:
		_jar(m, rng, Vector3(side * (half - 0.237), 0.858, 0.42), rng.randf_range(0.245, 0.408))
	if width >= 2.52:
		_jar(m, rng, Vector3(-half + 0.608, 0.858, 0.383), 0.26)
	if width >= 2.83:
		# A copper basin of produce sits beside the chopping board.
		var p := Vector3(half - 0.697, 0.858, 0.41)
		m.cylinder(p, p + Vector3.UP * 0.121, 0.104, 0.209, &"terracotta")
		m.cylinder(p + Vector3.UP * 0.12, p + Vector3.UP * 0.137, 0.211, 0.215, &"gold")
		for i in 5:
			var v := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 5)
			var center := p + v * 0.119 + Vector3.UP * 0.161
			m.ball(center, Vector3.ONE * 0.063, &"rose" if i % 2 else &"leaf_light", 6, 4)
		m.ball(p + Vector3.UP * 0.217, Vector3.ONE * 0.073, &"gold", 6, 4)


static func _pantry(m: CityMesh, rng: RandomNumberGenerator, timber: StringName) -> void:
	m.collider(Vector3(0, 0.921, 0.25), Vector3(0.92, 1.842, 0.5))
	for side: float in [-1.0, 1.0]:
		m.box(Vector3(0.415 * side, 0.9, 0.25), Vector3(0.06, 1.8, 0.47), timber)
	m.box(Vector3(0, 0.9, 0.042), Vector3(0.77, 1.8, 0.035), &"walnut")
	m.box(Vector3(0, 1.822, 0.25), Vector3(0.92, 0.044, 0.495), timber)
	for i in 4:
		var y := 0.071 + 0.431 * i
		m.box(Vector3(0, y, 0.25), Vector3(0.77, 0.05, 0.46), timber)
		var side := -1 if rng.randf() < 0.5 else 1
		_jar(m, rng, Vector3(side * 0.19, y + 0.025, 0.265), rng.randf_range(0.227, 0.343))
		m.cylinder(Vector3(-side * 0.15, y + 0.025, 0.26), Vector3(-side * 0.15, y + 0.128, 0.26),
				0.084, 0.146, &"linen" if i % 2 else &"blue", 8)


## Turn a banded, stopper-sealed amphora. Share rings between successive bands.
static func _jar(m: CityMesh, rng: RandomNumberGenerator, p: Vector3, h: float) -> void:
	var glaze: StringName = GLAZES[rng.randi_range(0, GLAZES.size() - 1)]
	var bands: Array[Vector2] = [Vector2(0.256, 0), Vector2(0.44, 0.43), Vector2(0.43, 0.556),
			Vector2(0.185, 0.79), Vector2(0.189, 0.91), Vector2(0.227, 0.949)]
	var last := Vector3.RIGHT
	for i in range(1, 9):
		var angle := i * TAU / 8
		var next := Vector3(cos(angle), 0, sin(angle))
		var a := p + last * h * bands[0].x
		var b := p + next * h * bands[0].x
		for j in range(1, bands.size()):
			var ring: Vector2 = bands[j] * h
			var c := p + last * ring.x + Vector3.UP * ring.y
			var d := p + next * ring.x + Vector3.UP * ring.y
			m.quad(a, c, d, b, &"sand" if j == 2 else glaze)
			a = c
			b = d
		last = next
	if h > 0.30:
		for side: float in [-1.0, 1.0]:
			var top := p + Vector3(0.16 * side, 0.85, 0) * h
			var elbow := p + Vector3(0.47 * side, 0.81, 0) * h
			m.beam(top, elbow, 0.075 * h, 0.075 * h, glaze)
			m.beam(elbow, p + Vector3(0.37 * side, 0.459, 0) * h, 0.075 * h, 0.075 * h, glaze)
	m.cylinder(p + Vector3.UP * h * 0.949, p + Vector3.UP * h, h * 0.226, h * 0.148, &"oak", 8)
