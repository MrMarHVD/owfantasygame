class_name CityLandmark
extends RefCounted
## Stone campanile. Its open belfry frames the bell against the sky from all four streets.

const STONE := [&"limestone", &"cream", &"limestone", &"sand", &"limestone"]
const ARCH_STEPS := 16


static func build(m: CityMesh, plan: Dictionary) -> void:
	var saved := m.frame
	var center := saved * Transform3D(Basis.IDENTITY, plan.tower)
	m.frame = center
	var rng := RandomNumberGenerator.new()
	rng.seed = plan.seed ^ 0x7b311
	m.box(Vector3(0, 6.35, 0), Vector3(4.48, 12.9, 4.48), &"mortar")
	m.collider(Vector3(0, 6.35, 0), Vector3(4.84, 12.9, 4.84))
	m.collider(Vector3(0, 0.12, 0), Vector3(5.5, 0.24, 5.5))
	m.collider(Vector3(0, 12.98, 0), Vector3(5.30, 0.44, 5.30))
	m.collider(Vector3(0, 17.46, 0), Vector3(5.30, 1.08, 5.30))
	m.collider(Vector3(0, 18.77, 0), Vector3(3.72, 1.54, 3.72))
	m.collider(Vector3(0, 19.98, 0), Vector3(2.15, 0.88, 2.15))
	# The plinth, string courses and overhanging cornices tie the four faces together.
	for band: Array in [
		[-0.08, 0.22, 5.50], [0.14, 0.15, 5.12], [0.29, 0.13, 4.91],
		[4.22, 0.12, 4.88], [4.34, 0.19, 5.04], [4.53, 0.12, 4.85],
		[9.05, 0.12, 4.86], [9.17, 0.15, 5.03], [9.32, 0.08, 4.93],
		[12.45, 0.12, 4.95], [12.76, 0.16, 5.12], [12.92, 0.14, 5.40],
		[13.06, 0.14, 4.97], [17.40, 0.15, 4.98], [17.55, 0.17, 4.52], [17.72, 0.16, 5.20],
		[17.88, 0.12, 5.40]
	]:
		var width: float = band[2]
		m.box(Vector3(0, band[0] + band[1] * 0.5, 0), Vector3(width, band[1], width), &"trim")
	for i in 4:
		m.frame = center * Transform3D(Basis(Vector3.UP, i * PI * 0.5), Vector3.ZERO)
		_masonry(m, rng)
		if i == 0:
			_portal(m)
		else:
			_lancet(m, 0.0, 1.14)
		for x: float in [-0.54, 0.54]:
			_lancet(m, x, 5.40)
		_dial(m)
		_belfry(m)
	m.frame = center
	_bell(m)
	_cupola(m)
	m.frame = saved


static func _masonry(m: CityMesh, rng: RandomNumberGenerator) -> void:
	for row in 32:
		var y := 0.2 + row * 0.4
		var x := -1.94
		while x < 1.93:
			var end := minf(1.94, x + rng.randf_range(0.66, 1.12))
			if 1.94 - end < 0.39:
				end = 1.94
			var depth := rng.randf_range(0.051, 0.074)
			m.box(Vector3((x + end) * 0.5, y, 2.23), Vector3(end - x - 0.013, 0.386, depth),
					STONE[rng.randi_range(0, STONE.size() - 1)])
			x = end
		# One corner per face. Alternating long and short quoins turn the corner.
		var size := Vector3(0.63, 0.391, 0.47) if row % 2 == 0 else Vector3(0.47, 0.391, 0.63)
		m.box(Vector3(2.405 - size.x * 0.5, y, 2.405 - size.z * 0.5), size, &"trim")
	for y: float in [12.665, 17.635]:
		for i in 12:
			m.box(Vector3((i - 5.5) * 0.4, y, 2.35), Vector3(0.18, 0.21, 0.36), &"marble")


## A semicircular band with a real soffit. Local origin lies on the spring line.
static func _arch(m: CityMesh, inner: float, outer: float, front: float, rear: float,
		mat: StringName) -> void:
	for i in ARCH_STEPS:
		var angle := i * PI / ARCH_STEPS
		var u := Vector3(cos(angle), sin(angle), 0.0)
		var v := Vector3(cos(angle + PI / ARCH_STEPS), sin(angle + PI / ARCH_STEPS), 0.0)
		var f := Vector3.BACK * front
		var b := Vector3.BACK * rear
		var key := i == 7 or i == 8
		var surface := &"marble" if key and mat == &"trim" else mat
		m.quad(f + u * inner, f + u * outer, f + v * outer, f + v * inner, surface)
		m.quad(b + v * inner, b + v * outer, b + u * outer, b + u * inner, surface)
		m.quad(f + u * inner, f + v * inner, b + v * inner, b + u * inner, mat)
		m.quad(f + u * outer, b + u * outer, b + v * outer, f + v * outer, mat)


static func _portal(m: CityMesh) -> void:
	var saved := m.frame
	m.frame = saved.translated_local(Vector3(0, 2.52, 0))
	_arch(m, 0.91, 1.28, 2.45, 2.22, &"trim")
	_arch(m, 1.22, 1.33, 2.50, 2.30, &"marble")
	_arch(m, 0.99, 1.06, 2.48, 2.40, &"limestone")
	m.cylinder(Vector3(0, 0, 2.25), Vector3(0, 0, 2.31), 0.94, 0.94, &"walnut", 32)
	m.box(Vector3(0, -1.1, 2.29), Vector3(1.88, 2.2, 0.06), &"shadow")
	for i in 14:
		var x := (i - 6.5) * 0.13
		var top := sqrt(0.91 * 0.91 - x * x)
		var wood := &"cedar" if i % 3 == 0 else &"oak"
		m.box(Vector3(x, (top - 2.11) * 0.5, 2.34), Vector3(0.124, top + 2.11, 0.065), wood)
	for sign_x: float in [-1.0, 1.0]:
		var foot := Vector3(sign_x * 1.12, -2.14, 2.39)
		m.box(foot + Vector3(0, 1.07, -0.05), Vector3(0.43, 2.14, 0.2), &"trim")
		m.cylinder(foot, foot + Vector3.UP * 2.14, 0.17, 0.15, &"marble", 12)
		for h: float in [0.14, 2.06]:
			m.box(foot + Vector3.UP * h, Vector3(0.56, 0.23, 0.54), &"trim")
			m.box(foot + Vector3.UP * (h + 0.12), Vector3(0.61, 0.065, 0.58), &"marble")
		for h: float in [-1.74, -0.43]:
			m.box(Vector3(sign_x * 0.61, h, 2.39), Vector3(0.63, 0.075, 0.045), &"iron")
			for pin: float in [0.34, 0.58, 0.81]:
				m.ball(Vector3(sign_x * pin, h, 2.42), Vector3.ONE * 0.026, &"gold", 6, 3)
		m.ball(Vector3(sign_x * 0.14, -1.11, 2.395), Vector3.ONE * 0.07, &"gold")
	m.box(Vector3(0, 0.93, 2.44), Vector3(0.26, 0.12, 0.23), &"marble")
	m.frame = saved


static func _lancet(m: CityMesh, x: float, base: float) -> void:
	var saved := m.frame
	m.frame = saved.translated_local(Vector3(x, base + 2.15, 0))
	m.box(Vector3(0, -1.075, 2.289), Vector3(0.69, 2.15, 0.06), &"shadow")
	m.cylinder(Vector3(0, 0, 2.26), Vector3(0, 0, 2.317), 0.35, 0.35, &"shadow", 16)
	_arch(m, 0.34, 0.53, 2.46, 2.25, &"trim")
	_arch(m, 0.39, 0.44, 2.49, 2.44, &"marble")
	for side: float in [-0.435, 0.435]:
		m.box(Vector3(side, -1.075, 2.35), Vector3(0.19, 2.15, 0.19), &"trim")
		m.box(Vector3(side, -0.04, 2.38), Vector3(0.25, 0.12, 0.24), &"marble")
	for i in 12:
		m.box(Vector3(0, -0.11 - i * 0.17, 2.33), Vector3(0.68, 0.115, 0.04), &"slate_blue",
				Basis(Vector3.RIGHT, -0.46))
	m.box(Vector3(0, -2.2, 2.38), Vector3(1.075, 0.16, 0.35), &"trim")
	m.frame = saved


static func _dial(m: CityMesh) -> void:
	var origin := Vector3(0, 10.98, 2.23)
	for ring: Array in [[1.30, 0.11, &"trim"], [1.20, 0.16, &"gold"], [1.11, 0.19, &"navy"]]:
		m.cylinder(origin, origin + Vector3.BACK * ring[1], ring[0], ring[0], ring[2], 40)
	for i in 12:
		var rot := Basis(Vector3.BACK, i * TAU / 12.0)
		var length := 0.25 if i % 3 == 0 else 0.15
		m.box(origin + rot * Vector3(0, 0.92, 0.2), Vector3(0.06, length, 0.045), &"gold", rot)
	for angle: float in [1.05, -1.05]:
		var rot := Basis(Vector3.BACK, angle)
		var length := 0.58 if angle > 0 else 0.78
		m.box(origin + rot * Vector3(0, length * 0.5, 0.24), Vector3(0.065, length, 0.055),
				&"gold", rot)
	m.ball(origin + Vector3.BACK * 0.25, Vector3.ONE * 0.105, &"gold")


static func _belfry(m: CityMesh) -> void:
	var saved := m.frame
	m.frame = saved.translated_local(Vector3(0, 15.45, 0))
	var pier := Vector3(1.84, -1.125, 1.84)
	m.collider(Vector3(1.84, -0.39, 1.84), Vector3(0.94, 3.72, 0.94))
	m.box(pier, Vector3(0.88, 2.25, 0.88), &"limestone")
	for h: float in [-2.14, -0.11]:
		m.box(Vector3(1.84, h, 1.84), Vector3(1.04, 0.22, 1.04), &"trim")
		m.box(Vector3(1.84, h + 0.11, 1.84), Vector3(1.12, 0.07, 1.12), &"marble")
	for x: float in [-1.62, 1.62]:
		m.cylinder(Vector3(x, -2.1, 2.275), Vector3(x, -0.23, 2.275), 0.14, 0.12, &"marble")
		m.cylinder(Vector3(x, -0.39, 2.275), Vector3(x, -0.19, 2.275), 0.13, 0.22, &"trim")
	_arch(m, 1.40, 1.84, 2.28, 1.40, &"trim")
	_arch(m, 1.52, 1.62, 2.365, 2.26, &"marble")
	_arch(m, 1.80, 1.89, 2.34, 2.22, &"limestone")
	# Stone spandrels above the open arches leave a clear sight line through the hall.
	m.box(Vector3(2.06, 0.99, 2.06), Vector3(0.44, 1.98, 0.44), &"cream")
	for i in ARCH_STEPS:
		var a := i * PI / ARCH_STEPS
		var b := (i + 1) * PI / ARCH_STEPS
		var u := Vector3(1.84 * cos(a), 1.84 * sin(a), 2.26)
		var v := Vector3(1.84 * cos(b), 1.84 * sin(b), 2.26)
		m.quad(u, Vector3(u.x, 1.98, u.z), Vector3(v.x, 1.98, v.z), v, &"cream")
	for x: float in [-1.57, 1.57]:
		var p := Vector3(x, 1.46, 2.24)
		m.cylinder(p, p + Vector3.BACK * 0.10, 0.245, 0.25, &"marble", 16)
		m.cylinder(p, p + Vector3.BACK * 0.11, 0.175, 0.175, &"navy", 16)
		m.box(p + Vector3.BACK * 0.13, Vector3(0.15, 0.15, 0.055), &"gold", Basis(Vector3.BACK, PI / 4))
	m.frame = saved


## Lathe a hollow bell from its section. The inside curves back toward the clapper.
static func _bell(m: CityMesh) -> void:
	# Lift the bell above the near cornice so it reads from street level.
	var saved := m.frame
	m.frame = saved.translated_local(Vector3.UP * 0.72)
	m.collider(Vector3(0, 14.82, 0), Vector3(1.53, 1.92, 1.53))
	m.box(Vector3(0, 15.68, 0), Vector3(3.92, 0.26, 0.37), &"walnut")
	for x: float in [-1.86, 1.86]:
		m.box(Vector3(x, 16.20, 0), Vector3(0.24, 1.45, 0.31), &"walnut")
		m.beam(Vector3(x, 16.54, 0), Vector3(x * 0.47, 15.78, 0), 0.16, 0.19, &"wood")
		m.box(Vector3(x, 15.68, 0), Vector3(0.32, 0.36, 0.44), &"iron")
	for x: float in [-0.25, 0.25]:
		m.box(Vector3(x, 15.42, 0), Vector3(0.14, 0.89, 0.24), &"iron")
	m.cylinder(Vector3(0, 13.57, 0), Vector3(0, 15.26, 0), 0.06, 0.085, &"iron")
	m.ball(Vector3(0, 13.71, 0), Vector3(0.17, 0.23, 0.17), &"gold", 12, 6)
	var profile := [
		Vector2(0.08, 15.28), Vector2(0.39, 15.19), Vector2(0.515, 15.07),
		Vector2(0.54, 15.00), Vector2(0.51, 14.96), Vector2(0.55, 14.62),
		Vector2(0.64, 14.31), Vector2(0.74, 14.15), Vector2(0.81, 14.12),
		Vector2(0.84, 14.05), Vector2(0.96, 13.95), Vector2(0.96, 13.88),
		Vector2(0.80, 13.88), Vector2(0.58, 14.23), Vector2(0.39, 14.78),
		Vector2(0.07, 15.05)
	]
	const SEGMENTS := 24
	for i in SEGMENTS:
		var a := i * TAU / SEGMENTS
		var b := (i + 1) * TAU / SEGMENTS
		var u := Vector3(sin(a), 0, cos(a))
		var v := Vector3(sin(b), 0, cos(b))
		for j in range(1, profile.size()):
			var p: Vector2 = profile[j - 1]
			var q: Vector2 = profile[j]
			var material := &"gold" if j in [3, 4, 8, 11, 12] else &"iron"
			m.quad(u * p.x + Vector3.UP * p.y, u * q.x + Vector3.UP * q.y,
					v * q.x + Vector3.UP * q.y, v * p.x + Vector3.UP * p.y, material)
	m.frame = saved


static func _cupola(m: CityMesh) -> void:
	# A shallow drum and corner pinnacles bridge the square roof and round cap.
	m.cylinder(Vector3(0, 18.0, 0), Vector3(0, 18.27, 0), 2.41, 2.24, &"marble", 32)
	m.cylinder(Vector3(0, 18.23, 0), Vector3(0, 18.36, 0), 2.29, 2.29, &"slate_blue", 32)
	for x: float in [-2.18, 2.18]:
		for z: float in [-2.18, 2.18]:
			var base := Vector3(x, 18.0, z)
			m.box(base + Vector3.UP * 0.19, Vector3(0.52, 0.39, 0.52), &"trim")
			m.box(base + Vector3.UP * 0.40, Vector3(0.63, 0.09, 0.63), &"marble")
			m.ball(base + Vector3.UP * 0.60, Vector3.ONE * 0.18, &"gold")
			m.cylinder(base + Vector3.UP * 0.71, base + Vector3.UP * 1.06, 0.095, 0.012, &"gold")
	const RINGS := 10
	const RIBS := 8
	for i in RINGS:
		var a := i * 1.49 / RINGS
		var b := (i + 1) * 1.49 / RINGS
		var bottom := Vector3.UP * (18.35 + 2.07 * sin(a))
		var top := Vector3.UP * (18.35 + 2.07 * sin(b))
		var r0 := 2.18 * cos(a)
		var r1 := 2.18 * cos(b)
		m.cylinder(bottom, top, r0, r1, &"gold", 32)
		for j in RIBS:
			var axis := Vector3(sin(j * TAU / RIBS), 0, cos(j * TAU / RIBS))
			m.cylinder(bottom + axis * r0, top + axis * r1, 0.045, 0.045, &"gold", 6)
	m.cylinder(Vector3.UP * 20.39, Vector3.UP * 20.53, 0.36, 0.21, &"gold", 16)
	m.cylinder(Vector3.UP * 20.50, Vector3.UP * 21.55, 0.095, 0.018, &"gold", 12)
	m.ball(Vector3.UP * 20.81, Vector3(0.21, 0.26, 0.21), &"gold", 12, 6)
