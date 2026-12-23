class_name CityStair
extends RefCounted
## Two equal flights around a central banister. The floor deck, stair opening
## and ramps share their endpoints, including in mirrored houses.

const HEIGHT := 3.35
const HALF := HEIGHT * 0.5
const SLAB := 0.18
const WIDTH := 2.50
const FRONT := -1.95
const TURN := -4.51
const BACK := -5.76
const SIDE_WALL := 0.09
const BACK_WALL := 0.08
const STEPS := 10


static func build(m: CityMesh, lot: Dictionary) -> void:
	var right: float = lot.width * 0.5 - 0.25
	var left := right - WIDTH
	var rear: float = 0.25 - lot.depth
	var height: float = lot.floors * HEIGHT
	var wood := &"oak" if lot.seed % 2 == 0 else &"cedar"
	_slab(m, -right, right, rear, -0.24, 0.0)
	for i in range(1, lot.floors):
		var y := i * HEIGHT
		_slab(m, -right, left, rear, -0.25, y)
		_slab(m, left, right, FRONT, -0.25, y)
		_slab(m, left, right, rear, BACK, y)
		# Seat the landing inside the walls to prevent z-fighting with
		# the plaster in the adjacent room.
		_slab(m, left + SIDE_WALL * 0.5, right, BACK + BACK_WALL * 0.5, TURN, y - HALF)
		_flight(m, left, y - HEIGHT, FRONT, TURN, wood)
		_flight(m, left + WIDTH * 0.5, y - HALF, TURN, FRONT, wood)
		_post(m, Vector3(left + WIDTH * 0.5, y - HALF, TURN), wood)

	# Butt the side partition into the rear wall so only one face covers the corner.
	var spine := left + WIDTH * 0.5
	var length := FRONT - BACK - BACK_WALL
	_solid(m, Vector3(left + SIDE_WALL * 0.5, height * 0.5, FRONT - length * 0.5),
			Vector3(SIDE_WALL, height, length), &"plaster")
	_solid(m, Vector3(spine, height * 0.5, BACK + BACK_WALL * 0.5),
			Vector3(WIDTH, height, BACK_WALL), &"plaster")
	m.box(Vector3(left + SIDE_WALL * 0.5, height * 0.5, FRONT), Vector3(0.11, height, 0.09), &"walnut")
	m.collider(Vector3(spine, height * 0.5, (TURN + FRONT) * 0.5),
			Vector3(0.11, height, FRONT - TURN + 0.08))
	for i in lot.floors:
		_post(m, Vector3(spine, i * HEIGHT, FRONT), wood)
	_cupboard(m, spine, right, wood)
	# The top hall has no further ascending flight. Guard the open half.
	var a := Vector3(left + 0.055, height - HEIGHT, FRONT)
	var b := Vector3(spine, a.y, FRONT)
	_post(m, a, wood)
	_rail(m, a, b, 7, wood)
	m.collider((a + b) * 0.5 + Vector3.UP * 0.48, Vector3(b.x - a.x, 0.96, 0.1))


## The enclosed volume beneath the return doubles as hall storage.
static func _cupboard(m: CityMesh, spine: float, right: float, wood: StringName) -> void:
	var x_side := spine + 0.01
	m.quad(Vector3(x_side, 0, TURN), Vector3(x_side, 0, FRONT),
			Vector3(x_side, HEIGHT - SLAB, FRONT), Vector3(x_side, HALF - SLAB, TURN), &"walnut")
	_solid(m, Vector3((spine + right) * 0.5, (HEIGHT - SLAB) * 0.5, FRONT - 0.072),
			Vector3(WIDTH * 0.5, HEIGHT - SLAB, 0.14), &"walnut")
	for i in 2:
		var x := spine + WIDTH * (0.125 + i * 0.25)
		m.box(Vector3(x, 1.23, FRONT + 0.014), Vector3(0.58, 2.34, 0.045), wood)
		for j in 3:
			m.box(Vector3(x, 0.51 + 0.74 * j, FRONT + 0.044),
					Vector3(0.45, 0.63, 0.028), &"wood")
		var sign_x := 1.0 - i * 2.0
		var latch := Vector3(x + 0.18 * sign_x, 1.16, FRONT + 0.08)
		m.box(latch, Vector3(0.086, 0.187, 0.047), &"iron")
		m.cylinder(latch, latch + Vector3.BACK * 0.096, 0.024, 0.042, &"gold", 8)
		for y: float in [0.48, 1.92]:
			var hinge := Vector3(x - sign_x * 0.216, y, FRONT + 0.07)
			m.box(hinge, Vector3(0.185, 0.047, 0.017), &"iron")
			m.box(hinge + Vector3.RIGHT * 0.06 * sign_x, Vector3(0.05, 0.05, 0.021),
					&"iron", Basis(Vector3.BACK, PI * 0.25))
	m.box(Vector3((spine + right) * 0.5, 2.43, FRONT + 0.03),
			Vector3(WIDTH * 0.5, 0.085, 0.122), wood)


static func _solid(m: CityMesh, center: Vector3, size: Vector3, material: StringName) -> void:
	m.box(center, size, material)
	m.collider(center, size)


static func _slab(m: CityMesh, x0: float, x1: float, z0: float, z1: float, y: float) -> void:
	_solid(m, Vector3((x0 + x1) * 0.5, y - SLAB * 0.5, (z0 + z1) * 0.5),
			Vector3(x1 - x0, SLAB, z1 - z0), &"wood")


static func _flight(m: CityMesh, x: float, base: float, start: float, end: float,
		wood: StringName) -> void:
	var run := end - start
	var span := WIDTH * 0.5
	var center := Vector3(x + span * 0.5, base + HALF * 0.5, (start + end) * 0.5)
	var slope := Basis(Vector3.RIGHT, -atan(HALF / run))
	# The top face of this hidden ramp meets the landings at floor height.
	# A continuous surface lets a running capsule descend without bouncing.
	var ramp := center - slope.y * 0.09
	var size := Vector3(span, 0.18, Vector2(run, HALF).length())
	m.collider(ramp, size, slope)
	# Build both flights in a frame looking uphill along -Z. Only the tread
	# boards have a horizontal top. The risers and cheeks stop underneath
	# them, and the physics ramp never contributes a visible surface.
	var previous := m.frame
	var uphill := Basis(Vector3.UP, PI) if run > 0.0 else Basis.IDENTITY
	m.frame = previous * Transform3D(uphill, Vector3(center.x, base, start))
	_steps(m, span, absf(run), wood)
	m.frame = previous
	var spine := x + span if run < 0.0 else x
	_rail(m, Vector3(spine, base, start), Vector3(spine, base + HALF, end), STEPS, wood)


static func _steps(m: CityMesh, span: float, length: float, wood: StringName) -> void:
	const BOARD := 0.034
	const OVERHANG := 0.025
	var rise := HALF / STEPS
	var tread := length / STEPS
	var edge := span * 0.5 - 0.008
	for j in STEPS:
		var y := j * rise
		var z := -j * tread
		var under := y + rise - BOARD
		m.box(Vector3(0, under + BOARD * 0.5, z - (tread - OVERHANG) * 0.5),
				Vector3(span - 0.006, BOARD, tread + OVERHANG), wood)
		m.quad(Vector3(-edge, y, z), Vector3(edge, y, z),
				Vector3(edge, under, z), Vector3(-edge, under, z), &"wood")
		# Sloping cheeks run continuously from one landing to the other.
		var a := Vector3(edge, y - SLAB, z)
		var b := Vector3(edge, y + rise - SLAB, z - tread)
		var c := Vector3(edge, under, z - tread)
		var d := Vector3(edge, under, z)
		var across := Vector3.LEFT * (2.0 * edge)
		m.quad(a, b, c, d, &"walnut")
		m.quad(d + across, c + across, b + across, a + across, &"walnut")
	var bottom := Vector3(0, -SLAB, 0)
	var top := Vector3(0, HALF - SLAB, -length)
	var side := Vector3.RIGHT * edge
	m.quad(bottom - side, top - side, top + side, bottom + side, &"walnut")


static func _post(m: CityMesh, foot: Vector3, wood: StringName) -> void:
	m.box(foot + Vector3.UP * 0.52, Vector3(0.106, 1.04, 0.106), &"walnut")
	m.box(foot + Vector3.UP * 1.04, Vector3(0.142, 0.055, 0.142), wood)
	m.cylinder(foot + Vector3.UP * 1.06, foot + Vector3.UP * 1.15, 0.07, 0.017, &"gold", 6)


static func _rail(m: CityMesh, a: Vector3, b: Vector3, count: int, wood: StringName) -> void:
	m.beam(a + Vector3.UP * 0.16, b + Vector3.UP * 0.16, 0.061, 0.08, &"walnut")
	m.beam(a + Vector3.UP * 0.94, b + Vector3.UP * 0.94, 0.091, 0.078, wood)
	for i in range(1, count):
		var p := a.lerp(b, float(i) / count)
		m.box(p + Vector3.UP * 0.55, Vector3(0.04, 0.79, 0.04), &"walnut")
		m.box(p + Vector3.UP * 0.55, Vector3(0.065, 0.105, 0.065), wood)
