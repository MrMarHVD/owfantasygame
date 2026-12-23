class_name CityProps
extends RefCounted
## Street furniture and textiles in the same local coordinates as the architecture.


static func house(m: CityMesh, lot: Dictionary) -> void:
	var saved := m.frame
	var style: int = lot.style
	var door: float = lot.width * (-0.31 if style % 2 == 0 else 0.31)
	if style == 0 and lot.floors > 1:
		# A pennant unfurls from the gallery balustrade.
		m.frame = saved.translated_local(Vector3(0.17 * lot.width, 4.14, 1.45))
		_pennant(m, lot.seed)
	elif style >= 2 or lot.seed % 3 == 0:
		# A wrought bracket, offset from the door jamb. Hang beneath the stone band.
		m.frame = saved.translated_local(Vector3(door + signf(door) * 1.03, 3.10, 0))
		_lantern(m)
	m.frame = saved


static func build(m: CityMesh, plan: Dictionary) -> void:
	var saved := m.frame
	m.frame = saved.translated_local(plan.plaza)
	_fountain(m)
	m.frame = saved
	_wash_lines(m, plan)


static func _silk(u: float, v: float, phase: float) -> Vector3:
	# Flatten folds near the rod and let the pointed hem catch the breeze.
	var hem := maxf(0, v - 0.70) * (1.0 - absf(u)) * 1.12
	return Vector3(u * 0.43 + 0.064 * v * v, -1.27 * v - hem,
			v * (0.105 + 0.043 * sin(u * 7.4 + v * 0.9 + phase)))


static func _pennant(m: CityMesh, seed_value: int) -> void:
	var phase := float(posmod(seed_value, 20)) * 0.31
	m.cylinder(Vector3(-0.54, 0, 0), Vector3(0.54, 0, 0), 0.026, 0.026, &"gold", 8)
	for side in [-1.0, 1.0]:
		m.beam(Vector3(side * 0.48, 0, 0), Vector3(side * 0.48, 0, -0.18), 0.043, 0.045, &"iron")
		m.ball(Vector3(side * 0.55, 0, 0), Vector3.ONE * 0.049, &"gold", 6, 3)
	var rows := [0.0, 0.02, 0.25, 0.5, 0.70, 0.84, 0.98, 1.0]
	for i in range(-10, 10):
		var left := i / 10.0
		var right := (i + 1) / 10.0
		for j in rows.size() - 1:
			var mat := &"navy"
			if i == -10 or i == 9 or j == 0 or j == rows.size() - 2:
				mat = &"gold"
			m.quad(_silk(left, rows[j], phase), _silk(left, rows[j + 1], phase),
					_silk(right, rows[j + 1], phase), _silk(right, rows[j], phase), mat)
	# Eight-pointed sun and a pair of gilded laurel branches.
	var center := _silk(0, 0.32, phase) + Vector3.BACK * 0.008
	for i in 8:
		var ray := Vector2.from_angle(i * TAU / 8.0)
		var tip := ray * (0.49 if i % 2 == 0 else 0.31)
		for side in [-1.0, 1.0]:
			var edge := ray.rotated(side * PI / 8) * 0.10
			var a := _silk(tip.x, 0.32 + tip.y * 0.35, phase) + Vector3.BACK * 0.03
			var b := _silk(edge.x, 0.32 + edge.y * 0.35, phase) + Vector3.BACK * 0.009
			m.tri(center, a if side < 0 else b, b if side < 0 else a, &"gold")
	for s in [-1.0, 1.0]:
		for i in 8:
			var u := i / 8.0
			var base := _silk(s * 0.73 * sin(u * 1.75), 0.82 - u * 0.51, phase)
			var end := _silk(s * 0.73 * sin((u + 0.125) * 1.75), 0.82 - (u + 0.125) * 0.51, phase)
			base.z += 0.011
			end.z += 0.011
			m.beam(base, end, 0.011, 0.009, &"gold")
			var tip := base + Vector3(s * (0.065 if i % 2 == 0 else -0.055), 0.077, 0.013)
			var mid := base.lerp(tip, 0.45)
			m.quad(base, mid + Vector3.RIGHT * 0.022, tip, mid - Vector3.RIGHT * 0.022, &"gold")


static func _lantern(m: CityMesh) -> void:
	m.box(Vector3(0, -0.12, 0.065), Vector3(0.115, 0.45, 0.105), &"iron")
	m.beam(Vector3(0, -0.03, 0.05), Vector3(0, 0.16, 1.12), 0.053, 0.048, &"iron")
	m.beam(Vector3(0, -0.29, 0.07), Vector3(0, 0.052, 0.58), 0.038, 0.044, &"gold")
	var p := Vector3(0, 0.148, 1.045)
	for i in 13:
		var angle := (i + 1) * 0.44
		var radius := 0.163 - i * 0.008
		var q := Vector3(0, -0.015 + cos(angle) * radius, 1.045 - sin(angle) * radius)
		m.beam(p, q, 0.024, 0.023, &"gold")
		p = q
	var hook := Vector3(0, 0.159, 1.10)
	m.cylinder(hook, hook + Vector3.DOWN * 0.25, 0.016, 0.016, &"iron", 6)
	m.ball(hook, Vector3.ONE * 0.05, &"gold", 6, 4)
	var origin := hook + Vector3.DOWN * 0.25
	# Bell-shaped canopy, tapered blue panes and brass ribs.
	_turn(m, origin, [Vector2(0.02, 0), Vector2(0.084, -0.119), Vector2(0.23, -0.192),
			Vector2(0.23, -0.213), Vector2(0.202, -0.222), Vector2(0.158, -0.625),
			Vector2(0.179, -0.635), Vector2(0.179, -0.664), Vector2(0.063, -0.727),
			Vector2(0.015, -0.829)], [&"gold", &"navy", &"gold", &"gold", &"blue",
			&"gold", &"gold", &"navy", &"gold"], 6)
	for i in 6:
		var radial := _radial(i / 6.0)
		var rim := origin + radial * 0.215 - Vector3.UP * 0.20
		m.beam(rim, origin + radial * 0.164 - Vector3.UP * 0.65, 0.024, 0.024, &"gold")
		m.beam(rim, origin + radial * 0.08 - Vector3.UP * 0.115, 0.018, 0.018, &"gold")
		var c := origin + _radial((i + 0.5) / 6.0) * 0.173 - Vector3.UP * 0.42
		m.box(c, Vector3(0.09, 0.09, 0.018), &"gold",
				Basis(Vector3.UP, TAU * (i + 0.5) / 6.0) * Basis(Vector3.BACK, PI / 4))
	m.ball(origin - Vector3.UP * 0.84, Vector3.ONE * 0.034, &"gold", 6, 3)


static func _radial(turns: float) -> Vector3:
	return Vector3(sin(turns * TAU), 0, cos(turns * TAU))


## Revolve a radius-height contour from top to bottom, avoiding hidden end caps.
static func _turn(m: CityMesh, base: Vector3, profile: Array[Vector2], finishes: Array[StringName], sides: int) -> void:
	for i in sides:
		var a := _radial(float(i) / sides)
		var b := _radial(float(i + 1) / sides)
		for j in profile.size() - 1:
			var top := profile[j]
			var bottom := profile[j + 1]
			m.quad(base + a * top.x + Vector3.UP * top.y, base + a * bottom.x + Vector3.UP * bottom.y,
					base + b * bottom.x + Vector3.UP * bottom.y, base + b * top.x + Vector3.UP * top.y,
					finishes[j])


static func _fountain(m: CityMesh) -> void:
	# Octagonal apron, jets that spill from a scalloped upper bowl, and a fluted pier.
	m.cylinder(Vector3.DOWN * 0.08, Vector3.UP * 0.10, 2.10, 2.06, &"trim", 8)
	m.cylinder(Vector3.UP * 0.10, Vector3.UP * 0.16, 1.93, 1.90, &"cream", 8)
	_turn(m, Vector3.ZERO, [Vector2(1.60, 0.16), Vector2(1.60, 0.69), Vector2(1.64, 0.73),
			Vector2(1.83, 0.73), Vector2(1.88, 0.68), Vector2(1.88, 0.63), Vector2(1.81, 0.60),
			Vector2(1.81, 0.26), Vector2(1.87, 0.22), Vector2(1.87, 0.15)],
			[&"limestone", &"trim", &"marble", &"trim", &"cream", &"sand", &"limestone", &"trim", &"cream"], 8)
	for i in 8:
		var angle := TAU * (i + 0.5) / 8.0
		var radial := _radial((i + 0.5) / 8.0)
		var point := radial * 1.685 + Vector3.UP * 0.43
		m.box(point, Vector3(0.216, 0.216, 0.062), &"trim",
				Basis(Vector3.UP, angle) * Basis(Vector3.BACK, PI / 4))
		m.ball(point + radial * 0.036, Vector3.ONE * 0.063, &"gold", 8, 4)
	# Four overlapping boxes fit the eight sides of the basin.
	for i in 4:
		m.collider(Vector3.UP * 0.37, Vector3(1.43, 0.74, 3.46), Basis(Vector3.UP, PI * (i + 0.5) / 4))
	m.collider(Vector3.UP * 0.37, Vector3(2.36, 0.74, 2.36))
	m.collider(Vector3.UP * 1.31, Vector3(1.08, 2.62, 1.08))
	_turn(m, Vector3.ZERO, [Vector2(0.082, 2.48), Vector2(0.215, 2.24), Vector2(0.16, 2.16),
			Vector2(0.14, 1.94), Vector2(0.29, 1.74), Vector2(0.805, 1.74), Vector2(0.805, 1.85),
			Vector2(0.82, 1.85), Vector2(0.84, 1.80),
			Vector2(0.84, 1.72), Vector2(0.73, 1.67), Vector2(0.58, 1.48), Vector2(0.34, 1.38),
			Vector2(0.34, 1.31), Vector2(0.24, 1.24), Vector2(0.26, 0.84), Vector2(0.46, 0.75),
			Vector2(0.54, 0.55)], [&"marble", &"gold", &"trim", &"marble", &"marble", &"trim", &"trim", &"trim",
			&"gold", &"cream", &"trim", &"marble", &"gold", &"limestone", &"cream", &"trim", &"cream"], 24)
	m.ball(Vector3.UP * 2.48, Vector3(0.132, 0.151, 0.132), &"gold", 12, 8)
	for i in 16:
		var radial := _radial(i / 16.0)
		m.cylinder(radial * 0.26 + Vector3.UP * 0.825, radial * 0.24 + Vector3.UP * 1.26, 0.042, 0.04, &"marble", 6)
		m.beam(radial * 0.49 + Vector3.UP * 1.47, radial * 0.765 + Vector3.UP * 1.7, 0.054, 0.075, &"cream")


## UV2 stores basin coordinates for the two sheets, and flight time and a
## phase above 3 for each stream. Both tiers share one transparent draw.
static func fountain_flow(m: CityMesh) -> void:
	_turn(m, Vector3.ZERO, [Vector2(0.44, 0.59), Vector2(1.605, 0.59)], [&"water"], 8)
	_turn(m, Vector3.ZERO, [Vector2(0.185, 1.85), Vector2(0.806, 1.85)], [&"water"], 24)
	for v in m.vertices:
		var local := v - m.frame.origin
		m.stock.append(Vector2(local.x, local.z))
	for i in 8:
		var radial := _radial(i / 8.0)
		_jet(m, radial, 0.785, 1.85, 0.48, 0.59, 0.035, 3.0 + i * 1.73)
		_jet(m, radial, 0.16, 2.25, 0.44, 1.85, 0.018, 4.0 + i * 2.17)


# Sweep a smooth tube around a ballistic arc. Faster falling water narrows
# towards the basin, and the last ring runs just below the surface.
static func _jet(m: CityMesh, radial: Vector3, radius: float, y: float, reach: float,
		level: float, thickness: float, phase: float) -> void:
	const STEPS := 20
	const SIDES := 9
	var side := radial.cross(Vector3.UP)
	var last: Array[Vector3] = []
	var previous := Vector3.ZERO
	for i in STEPS + 1:
		var t := float(i) / STEPS
		var point := radial * (radius + t * reach) + Vector3.UP * (y + 0.57 * t - (y - level + 0.60) * t * t)
		var velocity := radial * reach + Vector3.UP * (0.57 - 2.0 * (y - level + 0.60) * t)
		var across := velocity.normalized().cross(side)
		var r := thickness * sqrt(0.7 / velocity.length())
		var ring: Array[Vector3] = []
		for j in SIDES:
			var angle := TAU * j / SIDES
			ring.append((side * cos(angle) + across * sin(angle)) * r)
		if i > 0:
			for j in SIDES:
				var k := (j + 1) % SIDES
				m.quad(previous + last[j], previous + last[k], point + ring[k], point + ring[j], &"water")
				for normal in [last[j], last[k], ring[k], ring[j]]:
					var index := m.stock.size()
					m.normals[index] = m.frame.basis * normal.normalized()
					m.stock.append(Vector2(t - 1.0 / STEPS if index % 4 < 2 else t, phase))
		previous = point
		last = ring


static func _wash_lines(m: CityMesh, plan: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = plan.seed ^ 9234
	var previous: Array[Vector3] = []
	var view: Vector3 = plan.spawn.direction_to(plan.look)
	for lot: Dictionary in plan.houses:
		if lot.floors < 2:
			continue
		var frame: Transform3D = lot.frame
		var anchor := frame * Vector3(-lot.width * 0.41, 5.23, 0)
		var best := 11.0
		var opposite := Vector3.ZERO
		for other: Dictionary in plan.houses:
			var facing: Transform3D = other.frame
			if other.floors < 2 or facing.basis.z.dot(frame.basis.z) > -0.76:
				continue
			for side in [-0.41, 0.41]:
				var end := facing * Vector3(other.width * side, 5.32, 0)
				var direction := (end - anchor).normalized()
				var distance := anchor.distance_to(end)
				if distance > 5 and distance < best and direction.dot(frame.basis.z) > 0.82 and direction.dot(facing.basis.z) < -0.82:
					opposite = end
					best = distance
		if best == 11.0:
			continue
		var mid := anchor.lerp(opposite, 0.5)
		mid.y = 0.0
		# Keep the first stretch open. Favour a line farther down the approach.
		var distance_from_gate := mid.distance_to(plan.spawn)
		if distance_from_gate < 14.5:
			continue
		var on_approach := distance_from_gate < 24 and view.dot(plan.spawn.direction_to(mid)) > 0.82
		if not on_approach and rng.randf() > 0.42:
			continue
		var clear := true
		for point in previous:
			if mid.distance_to(point) < 12.0:
				clear = false
				break
		if clear:
			previous.append(mid)
			_line(m, anchor, opposite, rng)


static func _line(m: CityMesh, a: Vector3, b: Vector3, rng: RandomNumberGenerator) -> void:
	var span := a.distance_to(b)
	var breeze := (b - a).cross(Vector3.UP).normalized()
	for i in 18:
		m.beam(_rope(a, b, i / 18.0), _rope(a, b, (i + 1) / 18.0), 0.017, 0.017, &"oak")
	var t := 1.56 / span
	while t < 1.0 - 2.36 / span:
		var width := minf(rng.randf_range(0.64, 1.18), span * (1.0 - t) - 1.56) / span
		var length := rng.randf_range(0.86, 1.44)
		var wind := breeze * rng.randf_range(0.14, 0.31)
		var trim := &"blue" if rng.randf() < 0.56 else &"cream"
		for pin in [t, t + width]:
			m.box(_rope(a, b, pin), Vector3(0.036, 0.119, 0.036), &"cedar")
		var heights := [0.0, 0.15, 0.42, 0.69, 0.84, 0.864, 0.90, 0.915, 1.0]
		for i in 8:
			var left := i / 8.0
			var right := (i + 1) / 8.0
			var p := _rope(a, b, t + width * left)
			var q := _rope(a, b, t + width * right)
			for j in range(1, heights.size()):
				var next_p := _drape(a, b, t, width, left, heights[j], length, wind)
				var next_q := _drape(a, b, t, width, right, heights[j], length, wind)
				m.quad(p, q, next_q, next_p, trim if j == 5 or j == 7 else &"linen")
				p = next_p
				q = next_q
		t += width + rng.randf_range(0.17, 0.42) / span


static func _rope(a: Vector3, b: Vector3, t: float) -> Vector3:
	return a.lerp(b, t) - Vector3.UP * 2.1 * t * (1 - t)


static func _drape(a: Vector3, b: Vector3, t: float, width: float, u: float, v: float, length: float, wind: Vector3) -> Vector3:
	var top := _rope(a, b, t + width * u)
	var fold := 0.26 * sin(13 * u + 2 * length + v) + 0.76
	var sag := sin(u * PI) * (0.172 - 0.081 * v)
	return top - Vector3.UP * (length * v + sag) + wind * (v * fold)
