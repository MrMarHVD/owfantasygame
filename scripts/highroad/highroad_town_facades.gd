class_name HighroadTownFacades
extends RefCounted
## Finish the approach to the square, in the house-local frames of CityPlan.
## Only this district has the guild colours and these particular merchants.

const Bays := preload("res://scripts/highroad/highroad_town_facade_bays.gd")

enum Trade { POTTER, DRAPER, FRUITERER }
const DYES: Array[StringName] = [&"blue", &"terracotta", &"leaf_dark"]
const SHOPS := {1: Trade.DRAPER, 3: Trade.POTTER, 5: Trade.FRUITERER, 7: Trade.POTTER}


static func build(host: Node3D, plan: Dictionary, material: Material) -> void:
	Bays.build(host, plan.houses, material)
	# CityPlan places the two terraces and market first, before the outer lanes.
	var masonry := CityMesh.new()
	for i in mini(9, plan.houses.size()):
		var lot: Dictionary = plan.houses[i]
		var m := CityMesh.new() if SHOPS.has(i) else masonry
		m.frame = lot.frame
		var width: float = lot.width
		var style: int = lot.style
		var door := width * (-0.31 if style % 2 == 0 else 0.31)
		var dye := DYES[SHOPS.get(i, i % DYES.size())]
		_frieze(m, width, style, dye)
		if style == 2:
			_rose_window(m, lot)
		if not SHOPS.has(i):
			continue
		# Keep the swinging door, stone ramp, lantern and planted jamb clear.
		var front := m.frame
		m.frame = front.translated_local(Vector3(door - signf(door) * 1.12, 0, 0))
		_sign(m, dye, SHOPS[i])
		m.frame = front.translated_local(Vector3(-door + signf(door) * 0.48, 0, 0))
		# Offset the canvas to clear the oriel's lower corbels on the left.
		var counter := m.frame.translated_local(Vector3(0, 0, 1.27))
		if style == 1:
			m.frame = m.frame.translated_local(Vector3.LEFT * 0.365)
		_awning(m, dye)
		m.frame = counter
		_counter(m)
		var rng := RandomNumberGenerator.new()
		rng.seed = lot.seed
		match SHOPS[i]:
			Trade.POTTER: _pottery(m, rng)
			Trade.DRAPER: _cloth(m)
			Trade.FRUITERER: _fruit(m, rng)
		var node := m.instantiate(host, "Guildfront%02d" % i, material)
		node.visibility_range_end = 64.0
		node.visibility_range_end_margin = 5.0
		node.set_instance_shader_parameter(&"board_axis", Vector2(lot.frame.basis.x.x, lot.frame.basis.x.z))
	if not masonry.vertices.is_empty():
		masonry.instantiate(host, "GuildMasonry", material).visibility_range_end = 76.0


## Inlaid lozenges under the balcony rail, or along the stringcourse.
static func _frieze(m: CityMesh, width: float, style: int, dye: StringName) -> void:
	var span := width - 0.36
	var depth := 0.07
	var y := CityHouse.STOREY + 0.17
	if style < 2:
		span = 2.82 if style == 1 else width - 0.78
		depth = 1.22 if style == 1 else 1.33
		y = 3.315
	var h := 0.044 if style < 2 else 0.098
	var center := Vector3(0, y, depth)
	m.box(center - Vector3.BACK * 0.029, Vector3(span, h * 2, 0.064), &"sand")
	for s: float in [-1.0, 1.0]:
		m.box(center + Vector3.UP * s * h, Vector3(span + 0.025, 0.026, 0.056), &"trim")
	var count := roundi(span / (h * 3.1))
	var step := span / count
	var x := Vector3.RIGHT * step * 0.47
	var v := Vector3.UP * h * 0.88
	for i in count:
		var p := center + Vector3((i + 0.5) * step - span * 0.5, 0, 0.006)
		m.quad(p - x, p - v, p + x, p + v, dye if i % 3 else &"marble")
		if i % 3 == 0:
			p.z += 0.003
			m.quad(p - x * 0.4, p - v * 0.62, p + x * 0.4, p + v * 0.62, &"gold")


## A carved wheel set into the stone gable. Pairs of lancets meet at each tip.
static func _rose_window(m: CityMesh, lot: Dictionary) -> void:
	# Match the pitch and vent centre of CityRoof's cross-gabled style.
	var rng := RandomNumberGenerator.new()
	rng.seed = int(lot.seed) ^ 0x70A71
	var rise: float = (lot.width * 0.5 + 0.13) * rng.randf_range(0.48, 0.67)
	var height: float = CityHouse.STOREY * lot.floors + CityRoof.EAVE
	var c := Vector3(0, height + 0.42 * rise, 0.0)
	m.cylinder(c, c + Vector3.BACK * 0.19, 0.67, 0.60, &"sand", 32)
	c.z = 0.19
	m.cylinder(c, c + Vector3.BACK * 0.05, 0.60, 0.56, &"marble", 32)
	c.z = 0.24
	m.cylinder(c, c + Vector3.BACK * 0.013, 0.49, 0.51, &"glass", 32)
	c.z = 0.263
	for i in 8:
		var r := Vector3.UP.rotated(Vector3.BACK, i * TAU / 8.0)
		var tangent := r.cross(Vector3.BACK) * 0.095
		for s: float in [-1.0, 1.0]:
			var joint := c + r * 0.315 + tangent * s
			m.beam(c + r * 0.09, joint, 0.031, 0.042, &"cream")
			m.beam(joint, c + r * 0.50, 0.031, 0.042, &"cream")
		m.quad(c + r * 0.18, c + r * 0.315 + tangent * 0.7,
				c + r * 0.44, c + r * 0.315 - tangent * 0.7, &"blue")
	m.cylinder(c - Vector3.BACK * 0.022, c + Vector3.BACK * 0.045, 0.135, 0.107, &"trim", 16)
	m.cylinder(c + Vector3.BACK * 0.045, c + Vector3.BACK * 0.07, 0.079, 0.057, &"gold", 12)


## Split each strip along the centre of its fold. A second small wave at
## the hem keeps the braid following the scallops even from underneath.
static func _canvas(u: float, t: float) -> Vector3:
	var fold := sin(PI * t) * sin(PI * u)
	return Vector3((u - 4.5) * 0.25, 2.86 - t * 0.42 - sin(PI * t) * 0.085 - 0.025 * fold,
			0.04 + t * 1.81)


static func _awning(m: CityMesh, dye: StringName) -> void:
	m.box(Vector3(0, 2.861, 0.037), Vector3(2.302, 0.051, 0.082), &"walnut")
	for s: float in [-1.0, 1.0]:
		var x := s * 1.09
		m.box(Vector3(x, 2.52, 0.14), Vector3(0.081, 0.72, 0.27), &"walnut")
		m.beam(Vector3(x, 2.18, 0.23), Vector3(x, 2.39, 1.81), 0.054, 0.054, &"wood")
		m.beam(Vector3(x, 2.77, 0.23), Vector3(x, 2.31, 1.16), 0.035, 0.035, &"iron")
		m.ball(Vector3(x * 1.10, 2.393, 1.81), Vector3.ONE * 0.062, &"gold", 8, 4)
	m.cylinder(Vector3(-1.2, 2.393, 1.81), Vector3(1.2, 2.393, 1.81), 0.041, 0.041, &"walnut")
	for i in 9:
		var tint := dye if i % 2 == 0 else &"linen"
		for k in 4:
			var u := i + k * 0.25
			var v := u + 0.25
			for j in 5:
				var a := j / 5.0
				var b := (j + 1) / 5.0
				m.quad(_canvas(u, a), _canvas(u, b), _canvas(v, b), _canvas(v, a), tint)
			var l := _canvas(u, 1)
			var r := _canvas(v, 1)
			var left_hem := l + Vector3(0, -0.115 - 0.079 * sin(PI * k * 0.25), 0.017 + 0.018 * sin(u * PI))
			var right_hem := r + Vector3(0, -0.115 - 0.079 * sin(PI * (k + 1) * 0.25), 0.017 + 0.018 * sin(v * PI))
			m.quad(l, left_hem, right_hem, r, tint)
			m.quad(left_hem, left_hem - Vector3.UP * 0.018,
					right_hem - Vector3.UP * 0.018, right_hem, &"gold")


static func _sign(m: CityMesh, dye: StringName, trade: Trade) -> void:
	m.box(Vector3(0, 2.87, 0.063), Vector3(0.13, 0.53, 0.12), &"iron")
	m.beam(Vector3(0, 3.1, 0.08), Vector3(0, 3.1, 1.51), 0.045, 0.045, &"iron")
	m.ball(Vector3(0, 3.1, 1.52), Vector3.ONE * 0.058, &"gold", 8, 4)
	var prev := Vector3(0, 2.66, 0.11)
	for i in 16:
		var a := (i + 1) * PI / 8.0
		var p := Vector3(0, 2.91 - cos(a) * (0.25 - a * 0.02), 0.34 + sin(a) * (0.23 - a * 0.02))
		m.beam(prev, p, 0.026, 0.026, &"iron")
		prev = p
	var c := Vector3(0, 2.62, 0.99)
	for s: float in [-1.0, 1.0]:
		var hook := c + Vector3(0, 0.26, s * 0.17)
		m.cylinder(hook, hook + Vector3.UP * 0.22, 0.012, 0.012, &"iron", 6)
		m.ball(hook + Vector3.UP * 0.205, Vector3.ONE * 0.03, &"gold", 6, 3)
	m.cylinder(c - Vector3.RIGHT * 0.04, c + Vector3.RIGHT * 0.04, 0.345, 0.345, &"walnut", 24)
	for s: float in [-1.0, 1.0]:
		var out := Vector3.RIGHT * s
		m.cylinder(c + out * 0.04, c + out * 0.058, 0.319, 0.305, &"gold", 24)
		m.cylinder(c + out * 0.058, c + out * 0.065, 0.287, 0.288, dye, 24)
		var emblem := c + out * 0.071
		match trade:
			Trade.POTTER:
				m.ball(emblem - Vector3.UP * 0.042, Vector3(0.013, 0.116, 0.106), &"gold", 12, 6)
				m.box(emblem + Vector3.UP * 0.1, Vector3(0.017, 0.133, 0.108), &"gold")
				m.box(emblem + Vector3.UP * 0.165, Vector3(0.025, 0.028, 0.159), &"gold")
			Trade.DRAPER:
				for angle: float in [-0.63, 0.63]:
					m.box(emblem, Vector3(0.018, 0.391, 0.027), &"gold", Basis(Vector3.RIGHT, angle))
				m.box(emblem, Vector3(0.028, 0.144, 0.144), &"linen", Basis(Vector3.RIGHT, PI * 0.25))
			Trade.FRUITERER:
				for k in 3:
					m.cylinder(emblem, emblem + out * 0.012, 0.071, 0.068, &"gold", 10)
					emblem.z += 0.098 if k == 0 else -0.196
					emblem.y -= 0.099 if k == 0 else 0.0
				m.box(c + out * 0.071 + Vector3.UP * 0.115, Vector3(0.02, 0.143, 0.038), &"linen", Basis(Vector3.RIGHT, -0.65))


static func _counter(m: CityMesh) -> void:
	for s: float in [-1.0, 1.0]:
		for d: float in [-1.0, 1.0]:
			var foot := Vector3(s * 0.63, 0, d * 0.214)
			m.box(foot + Vector3.UP * 0.39, Vector3(0.095, 0.84, 0.095), &"wood")
			m.box(foot + Vector3.UP * 0.105, Vector3(0.102, 0.062, 0.102), &"iron")
			m.beam(foot + Vector3.UP * 0.41, foot + Vector3(-s * 0.31, 0.77, 0), 0.049, 0.055, &"oak")
		m.box(Vector3(0.0, 0.745, s * 0.221), Vector3(1.376, 0.124, 0.076), &"walnut")
		m.box(Vector3(0.63 * s, 0.25, 0), Vector3(0.075, 0.076, 0.49), &"oak")
		m.cylinder(Vector3(0.63 * s, 0.743, 0.255), Vector3(0.63 * s, 0.743, 0.279), 0.024, 0.021, &"iron", 6)
	m.box(Vector3(0, 0.26, 0), Vector3(1.27, 0.073, 0.069), &"wood")
	for i in 3:
		m.box(Vector3(0, 0.837, (i - 1) * 0.2), Vector3(1.57, 0.074, 0.196), &"oak" if i else &"wood")
	m.collider(Vector3(0, 0.53, 0), Vector3(1.57, 1.06, 0.60))


static func _pottery(m: CityMesh, rng: RandomNumberGenerator) -> void:
	const PROFILE := [Vector2(0.21, 0), Vector2(0.21, 0.07), Vector2(0.29, 0.27),
			Vector2(0.31, 0.49), Vector2(0.308, 0.53), Vector2(0.26, 0.68),
			Vector2(0.128, 0.815), Vector2(0.128, 0.916), Vector2(0.165, 0.973),
			Vector2(0.161, 1), Vector2(0.119, 1), Vector2(0.096, 0.83)]
	for i in 8:
		var p := Vector3((i % 4 - 1.5) * 0.391, 0.874, -0.107 if i < 4 else 0.162)
		var h := rng.randf_range(0.35, 0.545) if i < 4 else rng.randf_range(0.17, 0.274)
		var tint: StringName = [&"terracotta", &"blue", &"navy", &"marble"][rng.randi_range(0, 3)]
		for j in PROFILE.size() - 1:
			var a: Vector2 = PROFILE[j] * h
			var b: Vector2 = PROFILE[j + 1] * h
			var mat := &"gold" if j in [3, 8, 9] else tint
			for k in 12:
				var u := Vector3.RIGHT.rotated(Vector3.UP, k * TAU / 12)
				var v := Vector3.RIGHT.rotated(Vector3.UP, (k + 1) * TAU / 12)
				m.quad(p + u * a.x + Vector3.UP * a.y, p + v * a.x + Vector3.UP * a.y,
						p + v * b.x + Vector3.UP * b.y, p + u * b.x + Vector3.UP * b.y, mat)
		m.cylinder(p + Vector3.UP * h * 0.8, p + Vector3.UP * h * 0.832, h * 0.105, h * 0.105, &"shadow", 12)


static func _cloth(m: CityMesh) -> void:
	# Drape a length of embroidered cloth over the apron beneath the rolls.
	m.box(Vector3(-0.24, 0.879, 0), Vector3(0.546, 0.01, 0.61), &"navy")
	for i in 14:
		var a := Vector3(-0.513 + i * 0.039, 0.884, 0.305)
		var b := a + Vector3.RIGHT * 0.039
		var c := a + Vector3(0, -0.54 + sin(i) * 0.016, 0.038 + sin(i) * 0.032)
		var d := b + Vector3(0, -0.54 + sin(i + 1) * 0.016, 0.038 + sin(i + 1) * 0.032)
		m.quad(a, c, d, b, &"gold" if i in [1, 12] else &"navy")
		m.quad(c, c - Vector3.UP * 0.033, d - Vector3.UP * 0.033, d, &"gold")
	const WEAVES := [&"linen", &"blue", &"terracotta", &"lavender", &"leaf_dark", &"linen"]
	for i in 6:
		var start := Vector3(-0.605 + 0.234 * i, 0.989, -0.25)
		var end := start + Vector3.BACK * 0.49
		m.cylinder(start, end, 0.11, 0.11, WEAVES[i], 14)
		m.cylinder(start + Vector3.BACK * 0.37, start + Vector3.BACK * 0.392, 0.113, 0.113, &"gold", 14)
		m.cylinder(end, end + Vector3.BACK * 0.044, 0.046, 0.046, &"cedar", 10)
		m.cylinder(end + Vector3.BACK * 0.044, end + Vector3.BACK * 0.048, 0.029, 0.028, &"shadow", 10)


static func _fruit(m: CityMesh, rng: RandomNumberGenerator) -> void:
	for i in 3:
		var p := Vector3((i - 1) * 0.51, 0.895, 0)
		m.box(p, Vector3(0.489, 0.042, 0.504), &"walnut")
		for s: float in [-1.0, 1.0]:
			m.box(p + Vector3(0, 0.061, s * 0.237), Vector3(0.49, 0.121, 0.032), &"cedar")
			m.box(p + Vector3(s * 0.225, 0.061, 0), Vector3(0.031, 0.121, 0.444), &"oak")
		var tint: StringName = [&"rose", &"leaf_light", &"gold"][i]
		for layer in 2:
			for row in 4 - layer:
				for col in 4 - layer:
					var center := 1.5 - layer * 0.5
					var q := p + Vector3((col - center) * 0.106, 0.071 + layer * 0.074, (row - center) * 0.11)
					q.y += rng.randf_range(-0.007, 0.007)
					m.ball(q, Vector3(0.054, 0.056, 0.055), tint, 7, 4)
					if layer and rng.randf() < 0.6:
						m.beam(q, q + Vector3(0.011, 0.075, 0), 0.008, 0.008, &"bark")


## On the pass, the end walls and rears of houses are often the principal
## elevation. Dress the existing ashlar in place so it keeps its actual grout
## joints and never leaves an extra sheet of masonry under the new bevels.
static func dress_ashlar(m: CityMesh, lot: Dictionary) -> void:
	var frame: Transform3D = lot.frame
	if absf(frame.origin.x) > 19 or frame.origin.z < 4:
		return
	var inverse := frame.affine_inverse()
	var rng := RandomNumberGenerator.new()
	rng.seed = int(lot.seed) ^ 0x5ADE
	var right: float = lot.width * 0.5 + 0.009
	var rear: float = -lot.depth - 0.009
	# CityMesh appends a contiguous set of vertices per face. Only modify
	# vertical quads at the side/rear veneer depth, excluding all trim.
	var offset := 0
	var limit := m.indices.size()
	while offset + 5 < limit:
		var i := m.indices[offset]
		offset += 3
		if i != m.indices[offset]:
			continue
		offset += 3
		if m.colors[i].a >= 2.5 / 255:
			continue
		var a := m.vertices[i]
		var up := m.vertices[i + 3] - a
		if up.y < 0.22 or up.y > 0.53 or up.x != 0 or up.z != 0:
			continue
		var p := inverse * a
		if absf(absf(p.x) - right) < 0.0001 or absf(p.z - rear) < 0.0001:
			_bevel(m, rng, i, a.direction_to(m.vertices[i + 1]))


static func _bevel(m: CityMesh, rng: RandomNumberGenerator, i: int, axis: Vector3) -> void:
	var stone := m.colors[i]
	var n := m.normals[i]
	var projection := n * rng.randf_range(0.004, 0.024)
	var low := Vector3.UP * rng.randf_range(0.006, 0.015)
	var high := Vector3.UP * rng.randf_range(0.005, 0.013)
	var a := m.vertices[i]
	var b := m.vertices[i + 1]
	var c := m.vertices[i + 2]
	var d := m.vertices[i + 3]
	var p := a + projection + low + axis * rng.randf_range(0.006, 0.021)
	var q := b + projection + low - axis * rng.randf_range(0.006, 0.017)
	var r := c + projection - high - axis * rng.randf_range(0.005, 0.018)
	var s := d + projection - high + axis * rng.randf_range(0.005, 0.018)
	m.vertices[i] = p
	m.vertices[i + 1] = q
	m.vertices[i + 2] = r
	m.vertices[i + 3] = s
	# Seat the cut edges just behind the mortar facing.
	var bed := n * 0.009
	m._face(a - bed, b - bed, q, p, stone)
	m._face(b - bed, c - bed, r, q, stone)
	m._face(c - bed, d - bed, s, r, stone)
	m._face(d - bed, a - bed, p, s, stone)
