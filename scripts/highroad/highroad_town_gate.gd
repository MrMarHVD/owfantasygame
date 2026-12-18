extends CityFlora
## The two watchtowers frame the belfry. The arch and the climbing roses
## share one stone batch and one cutout batch with both towers.

const TOWER_X := 4.7
const SPRING := 3.3
const RADIUS := 3.05
const STONE: Array[StringName] = [&"limestone", &"limestone", &"sand", &"cream"]
const ROOF: Array[StringName] = [&"slate", &"slate", &"slate_blue", &"slate_light"]

var _lamps := CityMesh.new()


func build(host: Node3D, origin: Vector3, finish: Material) -> void:
	_m = CityMesh.new()
	_rng.seed = 91384
	var base := Transform3D(Basis.IDENTITY, origin)
	_m.frame = base
	_arch()
	for side: float in [-1.0, 1.0]:
		_m.frame = base.translated_local(Vector3.RIGHT * TOWER_X * side)
		_tower()
		_standard()
		_m.frame = _m.frame.rotated_local(Vector3.UP, -side * 0.9)
		_lantern(host)
		_m.frame = base
		_wing(side)
		_rose(side)
	_m.instantiate(host, "RoseGate", finish)
	var light := StandardMaterial3D.new()
	light.albedo_color = Color("ffd880")
	light.emission_enabled = true
	light.emission = Color("ffab55")
	light.emission_energy_multiplier = 3.0
	_lamps.instantiate(host, "GateLanterns", light)


func _tower() -> void:
	# Offset the joints of the dressed blocks on alternate courses.
	_m.cylinder(Vector3.DOWN * 0.1, Vector3.UP * 8.4, 1.6, 1.6, &"mortar", 32)
	for i in 4:
		_m.collider(Vector3.UP * 4.15, Vector3(3.27, 8.5, 1.34), Basis(Vector3.UP, i * PI / 4))
	for row in 20:
		for block in 16:
			var basis := Basis(Vector3.UP, (block + 0.5 * (row % 2)) * TAU / 16.0)
			var p := basis.z * _rng.randf_range(1.52, 1.55) + Vector3.UP * (0.21 + row * 0.42)
			_m.box(p, Vector3(0.635, 0.406, 0.206), STONE[_rng.randi() % STONE.size()], basis)
	for y: float in [0.0, SPRING - 0.16, 7.76]:
		var bottom := Vector3.UP * (y - 0.1)
		_m.cylinder(bottom, bottom + Vector3.UP * 0.21, 1.72, 1.8, &"trim", 24)
		_m.cylinder(bottom + Vector3.UP * 0.21, bottom + Vector3.UP * 0.34, 1.805, 1.805, &"cream", 24)
		_m.cylinder(bottom + Vector3.UP * 0.34, bottom + Vector3.UP * 0.44, 1.805, 1.67, &"trim", 24)
	var tower := _m.frame
	for i in 16:
		_m.frame = tower.rotated_local(Vector3.UP, i * TAU / 16)
		_m.box(Vector3(0, 8.27, 1.73), Vector3(0.28, 0.45, 0.54), &"limestone")
		_m.box(Vector3(0, 8.42, 1.76), Vector3(0.43, 0.15, 0.64), &"trim")
		if i in [2, 6, 8, 10, 14]:
			_m.box(Vector3(0, 6.42, 1.66), Vector3(0.338, 1.21, 0.05), &"shadow")
			_m.box(Vector3(0, 5.74, 1.73), Vector3(0.76, 0.16, 0.32), &"trim")
			for side: float in [-1.0, 1.0]:
				_m.box(Vector3(side * 0.23, 6.42, 1.68), Vector3(0.15, 1.21, 0.23), &"cream")
			_m.box(Vector3(0, 7.09, 1.71), Vector3(0.72, 0.16, 0.29), &"limestone")
	_m.frame = tower
	_m.cylinder(Vector3.UP * 8.48, Vector3.UP * 8.63, 2.02, 2.11, &"walnut", 32)
	_roof()


func _roof() -> void:
	# Individually lapped slate courses flare out at the eaves.
	for row in 14:
		var t := row / 14.0
		var u := (row + 1.0) / 14.0
		var a := 2.12 * pow(1.0 - t, 1.35) + 0.085
		var b := 2.12 * pow(1.0 - u, 1.35) + 0.024
		var bottom := Vector3.UP * (8.61 + t * 3.9)
		var top := Vector3.UP * (8.65 + u * 3.9)
		var n := maxi(8, ceili(a * 17.0))
		_m.cylinder(bottom, top, a - 0.042, b, &"slate", n)
		for i in n:
			var from := TAU * (i + 0.5 * (row % 2)) / n
			var e := Vector3.BACK.rotated(Vector3.UP, from)
			var f := Vector3.BACK.rotated(Vector3.UP, from + TAU / n - 0.003)
			var edge := bottom + Vector3.DOWN * _rng.randf_range(0.02, 0.049)
			_m.quad(edge + e * a, edge + f * a, top + f * b, top + e * b, ROOF[_rng.randi() % ROOF.size()])
			_m.quad(edge + f * a, edge + e * a, bottom + e * (a - 0.09), bottom + f * (a - 0.09), &"slate")
	_m.cylinder(Vector3.UP * 12.24, Vector3.UP * 13.22, 0.113, 0.009, &"gold", 12)
	_m.ball(Vector3.UP * 12.63, Vector3.ONE * 0.163, &"gold", 12)


func _arch() -> void:
	var start := Vector3.UP * SPRING
	var depth := Vector3.BACK * 0.93
	var rise := Vector3.UP * (7.32 - SPRING)
	const PIECES := 29
	for i in PIECES:
		var u := Vector3.RIGHT.rotated(Vector3.BACK, i * PI / PIECES)
		var v := Vector3.RIGHT.rotated(Vector3.BACK, (i + 1) * PI / PIECES)
		var a := start + u * RADIUS
		var b := start + v * RADIUS
		var c := start + v * 3.74
		var d := start + u * 3.74
		var stone := STONE[_rng.randi() % STONE.size()]
		_m.quad(a - depth, a + depth, b + depth, b - depth, stone)
		for face: float in [-1.0, 1.0]:
			var z := depth * face
			_m.quad(d + z, start + rise + Vector3.RIGHT * d.x + z,
					start + rise + Vector3.RIGHT * c.x + z, c + z, &"limestone")
			_m.quad(a + z, d + z, c + z, b + z, stone)
			var joint := Vector3.BACK * (z.z + 0.012 * face)
			_m.beam(a + joint, d + joint, 0.018, 0.022, &"mortar")
			for r: float in [3.07, 3.67, 3.79]:
				_m.beam(start + u * r + z, start + v * r + z, 0.126, 0.126, &"trim")
			_m.beam(start + u * 3.51 + z, start + v * 3.51 + z, 0.045, 0.045, &"gold")
	# Collision stepped along the underside instead of closing the arch.
	for i in 12:
		var x := (i + 0.5) * 0.5 - 3.0
		var y := SPRING + sqrt(RADIUS * RADIUS - x * x)
		_m.collider(Vector3(x, (y + 7.52) / 2, 0), Vector3(0.5, 7.52 - y, 1.86))
	_m.box(Vector3.UP * 7.34, Vector3(7.45, 0.21, 2.12), &"trim")
	_m.box(Vector3.UP * 7.5, Vector3(7.45, 0.13, 2.24), &"slate_blue")
	for side: float in [-1.0, 1.0]:
		var p := Vector3(0, 6.92, side * 1.11)
		var out := Vector3.BACK * side
		_m.cylinder(p - out * 0.27, p, 0.55, 0.51, &"trim", 24)
		_m.cylinder(p, p + out * 0.06, 0.47, 0.47, &"gold", 24)
		_m.cylinder(p + out * 0.06, p + out * 0.088, 0.427, 0.427, &"navy", 24)
		_sun(p + out * 0.102, 0.38)


func _sun(center: Vector3, radius: float) -> void:
	_m.ball(center, Vector3(radius * 0.33, radius * 0.33, 0.054), &"gold", 16)
	for i in 16:
		var axis := Vector3.UP.rotated(Vector3.BACK, i * PI / 8.0)
		var point := center + radius * axis * (1.0 if i % 2 == 0 else 0.7)
		var root := center + radius * axis * 0.25
		_m.beam(root, point, radius * 0.07, radius * 0.07, &"gold")


func _standard() -> void:
	var pole := Vector3(0, 7.72, 1.98)
	_m.cylinder(pole - Vector3.RIGHT, pole + Vector3.RIGHT, 0.047, 0.047, &"oak")
	for side: float in [-1.0, 1.0]:
		_m.ball(pole + Vector3.RIGHT * side, Vector3.ONE * 0.089, &"gold")
		_m.box(pole + Vector3(side * 0.61, 0, -0.23), Vector3(0.08, 0.08, 0.56), &"iron")
	# Folded cloth with a pointed tail and a gilt welt.
	for i in 14:
		var x := (i - 7) / 7.0
		var y := (i - 6) / 7.0
		var a := pole + Vector3(x * 0.68, -0.02, 0.049 * cos(x * 11.0))
		var b := pole + Vector3(y * 0.68, -0.02, 0.049 * cos(y * 11.0))
		var c := b + Vector3(0, -3.56 + absf(y) * 0.68, 0.084)
		var d := a + Vector3(0, -3.56 + absf(x) * 0.68, 0.084)
		_m.quad(a, d, c, b, &"navy")
		_m.beam(c, d, 0.044, 0.044, &"gold")
		if i == 0:
			_m.beam(a, d, 0.035, 0.035, &"gold")
		elif i == 13:
			_m.beam(b, c, 0.035, 0.035, &"gold")
	_sun(pole + Vector3(0, -1.42, 0.096), 0.512)


func _lantern(host: Node3D) -> void:
	var p := Vector3(0, 2.68, 2.13)
	_m.beam(Vector3(0, 3.25, 1.6), Vector3(0, 3.25, 2.2), 0.068, 0.068, &"iron")
	_m.cylinder(p + Vector3.UP * 0.21, p + Vector3.UP * 0.59, 0.207, 0.026, &"iron", 6)
	_m.cylinder(p - Vector3.UP * 0.33, p - Vector3.UP * 0.2, 0.065, 0.21, &"gold", 6)
	for i in 6:
		var q := p + Vector3.BACK.rotated(Vector3.UP, i * PI / 3) * 0.167
		_m.beam(q + Vector3.UP * 0.23, q - Vector3.UP * 0.22, 0.032, 0.032, &"iron")
	_lamps.frame = _m.frame
	_lamps.cylinder(p - Vector3.UP * 0.215, p + Vector3.UP * 0.219, 0.158, 0.158, &"linen", 6)
	var light := OmniLight3D.new()
	light.position = _m.frame * p
	light.light_color = Color("ffbc79")
	light.light_energy = 1.7
	light.omni_range = 3.5
	light.distance_fade_enabled = true
	light.distance_fade_begin = 26.0
	host.add_child(light)


func _wing(side: float) -> void:
	# Low stone returns on the flanks, stepped towards the nearest gardens.
	for column in 4:
		var center := Vector3(side * (6.34 + 0.656 * column), 0.0, 0.0)
		var count := 8 - column
		for row in count:
			var p := center + Vector3.UP * (row * 0.333 + 0.106)
			_m.box(p, Vector3(0.649, 0.33, _rng.randf_range(0.56, 0.63)), STONE[_rng.randi() % STONE.size()])
		var h := count * 0.333
		_m.box(center + Vector3.UP * h, Vector3(0.705, 0.15, 0.78), &"trim")
		_m.collider(center + Vector3.UP * h / 2, Vector3(0.656, h + 0.12, 0.61))


func _rose(side: float) -> void:
	_trail(PackedVector3Array([
		Vector3(6.5 * side, -0.04, 0.36), Vector3(6.28 * side, 1.46, 0.64),
		Vector3(6.03 * side, 2.45, 1.13), Vector3(5.77 * side, 3.2, 1.55),
		Vector3(5.68 * side, 4.51, 1.45), Vector3(5.41 * side, 5.46 + side, 1.57)
	]), &"rose", 1.05)
	_trail(PackedVector3Array([
		Vector3(3.39 * side, -0.03, 1.04), Vector3(3.51 * side, 1.21, 1.28),
		Vector3(3.68 * side, 2.06, 1.45), Vector3(3.83 * side, 3.41, 1.63),
		Vector3(3.47 * side, 4.24, 1.21), Vector3(2.91 * side, 5.64, 1.06),
		Vector3(2.36 * side, 6.51, 1.02), Vector3((1.51 + side * 0.59) * side, 7.21, 1.06)
	]), &"white", 0.84)
	_pot(Vector3(3.89 * side, -0.04, 1.97), 0.79, true, &"lavender")
