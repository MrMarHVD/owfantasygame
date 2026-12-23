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
		_arch_support(side)
	_m.uv.resize(_m.vertices.size())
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
		var blocks := _rng.randi_range(13, 17)
		var turn := (0.5 * (row % 2) + _rng.randf_range(-0.11, 0.11)) * TAU / blocks
		for block in blocks:
			_ashlar(row, turn + block * TAU / blocks, PI / blocks)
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
			_loop()
	_m.frame = tower
	_m.cylinder(Vector3.UP * 8.48, Vector3.UP * 8.63, 2.02, 2.11, &"walnut", 32)
	_roof()


## The hidden back of each stone sits in the cylindrical mortar core. A worn,
## sloping arris catches light around the separately pitched facing.
func _ashlar(row: int, angle: float, span: float) -> void:
	var radial := Vector3.BACK.rotated(Vector3.UP, angle)
	var across := Vector3.UP.cross(radial)
	var height := Vector3.UP * (row * 0.42 + 0.21)
	var depth := _rng.randf_range(1.636, 1.675)
	var half := depth * cos(span)
	var width := depth * sin(span) - 0.009
	var stone := STONE[_rng.randi() % STONE.size()]
	var rim := PackedVector3Array()
	var front := PackedVector3Array()
	var slope := _rng.randf_range(-0.011, 0.011)
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var chip := _rng.randf_range(0.008, 0.031)
		if _rng.randf() < 0.09:
			chip += _rng.randf_range(0.021, 0.056)
		var p := height + radial * (half - 0.021) + across * (corner.x * width) + Vector3.UP * (corner.y * 0.205)
		rim.append(p)
		front.append(p + radial * (0.041 + corner.x * slope) - (across * corner.x + Vector3.UP * corner.y) * chip)
	_m.quad(front[0], front[1], front[2], front[3], stone)
	for i in 4:
		_m.quad(rim[i-1], rim[i], front[i], front[i-1], stone)
		_m.quad(rim[i], rim[i-1], rim[i-1] - radial * 0.14, rim[i] - radial * 0.14, stone)


## Narrow glazed arrowslits have a splayed reveal and iron cross ties.
func _loop() -> void:
	var center := Vector3(0, 6.87, 1.71)
	_m.box(center + Vector3.DOWN * 0.55, Vector3(0.38, 1.11, 0.046), &"shadow")
	_m.cylinder(center, center + Vector3.BACK * 0.022, 0.19, 0.19, &"shadow", 14)
	_m.box(center + Vector3(0, -1.14, 0.045), Vector3(0.82, 0.14, 0.4), &"trim")
	for side: float in [-1.0, 1.0]:
		for i in 3:
			_m.box(center + Vector3(side * 0.254, -0.18 - i * 0.36, 0), Vector3(0.16, 0.35, 0.31), STONE[i])
		_m.beam(center + Vector3(side * 0.08, -1.09, 0.04), center + Vector3(side * 0.08, 0.16, 0.04),
				0.023, 0.023, &"iron")
		_m.box(center + Vector3(side * 0.246, -0.005, 0.025), Vector3(0.228, 0.079, 0.33), &"trim")
	for y: float in [-0.83, -0.32]:
		_m.box(center + Vector3(0, y, 0.055), Vector3(0.358, 0.018, 0.02), &"iron")
	for i in 9:
		var u := Vector3.RIGHT.rotated(Vector3.BACK, i * PI / 9)
		var v := Vector3.RIGHT.rotated(Vector3.BACK, (i + 1) * PI / 9)
		var key := 0.4 if i == 4 else 0.332
		var z := Vector3.BACK * (0.191 if i == 4 else 0.145)
		_m.quad(center + u * 0.171 + z, center + u * key + z, center + v * key + z, center + v * 0.171 + z, STONE[i % 4])
		for r: float in [0.171, key]:
			_m.quad(center + u * r - z, center + u * r + z, center + v * r + z, center + v * r - z, &"sand")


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


## Three transverse ribs and deeply set joints make the arch read from
## beneath as well as in silhouette at the foot of the hill.
func _vault(u: Vector3, v: Vector3, start: Vector3, stone: StringName) -> void:
	var a := start + u * RADIUS
	var b := start + v * RADIUS
	_m.beam(a + Vector3.FORWARD * 0.92, a + Vector3.BACK * 0.92, 0.022, 0.024, &"mortar")
	for depth: float in [-0.81, 0.0, 0.81]:
		var offset := Vector3.BACK * depth
		_m.beam(a + offset, b + offset, 0.148, 0.148, &"trim")
		_m.beam(a - 0.063 * u + offset, b - 0.063 * v + offset, 0.058, 0.076, stone)
	for side: float in [-1.0, 1.0]:
		var z := Vector3.BACK * side * 1.017
		# The face stones project beyond the arch barrel. Neighbouring blocks
		# differ slightly in depth, leaving a short self-shadow at each join.
		var lip := z * _rng.randf_range(0.94, 0.984)
		var left := u.lerp(v, 0.02)
		var right := u.lerp(v, 0.98)
		var p := start + left * 3.148
		var q := start + right * 3.148
		var r := start + right * 3.58
		var s := start + left * 3.58
		_m.quad(p + lip, s + lip, r + lip, q + lip, stone)
		_m.quad(p + lip, q + lip, q + z * 0.9, p + z * 0.9, &"sand")
		_m.quad(s + lip, p + lip, p + z * 0.9, s + z * 0.9, &"sand")
		_m.beam(start + u * 3.6 + z, start + v * 3.6 + z, 0.062, 0.064, &"trim")
		_m.beam(start + u * 3.482 + z, start + v * 3.482 + z, 0.031, 0.032, &"gold")


func _cornice(side: float) -> void:
	for i in range(-8, 9):
		var p := Vector3(i * 0.35, 7.19, 0.97 * side)
		_m.box(p, Vector3(0.185, 0.157, 0.174), &"cream")
		_m.box(p + Vector3.DOWN * 0.08, Vector3(0.136, 0.08, 0.124), &"limestone")
	for i in range(-5, 6):
		var p := Vector3(i * 0.62, 7.603, 0.57 * side)
		var slope := Basis(Vector3.RIGHT, 0.17 * side)
		_m.box(p, Vector3(0.605, 0.115, 1.14), ROOF[_rng.randi() % 4], slope)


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
		_vault(u, v, start, stone)
		for face: float in [-1.0, 1.0]:
			var z := depth * face
			_m.quad(d + z, start + rise + Vector3.RIGHT * d.x + z,
					start + rise + Vector3.RIGHT * c.x + z, c + z, &"limestone")
			_m.quad(a + z, d + z, c + z, b + z, stone)
			var joint := Vector3.BACK * (z.z + 0.012 * face)
			_m.beam(a + joint, d + joint, 0.018, 0.022, &"mortar")
			for r: float in [3.07, 3.67, 3.79]:
				_m.beam(start + u * r + z, start + v * r + z, 0.126, 0.126, &"trim")
	# Collision stepped along the underside instead of closing the arch.
	for i in 12:
		var x := (i + 0.5) * 0.5 - 3.0
		var y := SPRING + sqrt(RADIUS * RADIUS - x * x)
		_m.collider(Vector3(x, (y + 7.52) / 2, 0), Vector3(0.5, 7.52 - y, 1.86))
	_m.box(Vector3.UP * 7.34, Vector3(7.45, 0.21, 2.12), &"trim")
	_m.box(Vector3.UP * 7.5, Vector3(7.45, 0.13, 2.24), &"slate_blue")
	_m.cylinder(Vector3(-3.5, 7.724, 0), Vector3(3.5, 7.724, 0), 0.118, 0.118, &"slate", 12)
	for side: float in [-1.0, 1.0]:
		var p := Vector3(0, 6.92, side * 1.11)
		var out := Vector3.BACK * side
		_m.cylinder(p - out * 0.27, p, 0.55, 0.51, &"trim", 24)
		_m.cylinder(p, p + out * 0.06, 0.47, 0.47, &"gold", 24)
		_m.cylinder(p + out * 0.06, p + out * 0.088, 0.427, 0.427, &"navy", 24)
		_sun(p + out * 0.102, 0.38)
		_cornice(side)


func _sun(center: Vector3, radius: float) -> void:
	var axis := Vector3.FORWARD if center.z < 0.0 else Vector3.BACK
	_m.ball(center, Vector3(radius * 0.3, radius * 0.3, 0.055), &"gold", 16)
	for i in 16:
		var ray := Vector3.UP.rotated(axis, i * PI / 8.0)
		var point := center + radius * ray * (1.0 if i % 2 == 0 else 0.715)
		var root := center + radius * ray * 0.23
		var shoulder := center + radius * ray * 0.42
		var wing := ray.cross(axis) * radius * 0.061
		var ridge := shoulder + axis * 0.029
		for sign_x: float in [-1.0, 1.0]:
			var edge := shoulder + wing * sign_x
			_m.tri(root, ridge, edge, &"gold")
			_m.tri(edge, ridge, point, &"gold")


func _standard() -> void:
	var pole := Vector3(0, 7.72, 2.03)
	_m.cylinder(pole - Vector3.RIGHT, pole + Vector3.RIGHT, 0.047, 0.047, &"oak")
	for side: float in [-1.0, 1.0]:
		_m.ball(pole + Vector3.RIGHT * side, Vector3.ONE * 0.089, &"gold")
		_m.box(pole + Vector3(side * 0.822, 0, -0.31), Vector3(0.08, 0.08, 0.75), &"iron")
		_m.beam(pole + Vector3(side * 0.822, -0.43, -0.72), pole + Vector3(side * 0.822, 0, -0.1), 0.065, 0.065, &"iron")
	for i in 6:
		_m.box(pole + Vector3((i - 2.5) * 0.25, -0.03, 0.05), Vector3(0.09, 0.16, 0.035), &"navy")
	# Sew the sun and border onto the same curved sheet as the cloth. The
	# material uses UV.y for free length, holding the loops at the pole still.
	var first := _m.vertices.size()
	var first_index := _m.indices.size()
	var hem := 0.0
	for i in 24:
		var x := (i - 12) * 0.06
		var y := x + 0.06
		var a := pole + Vector3(x, -0.09, 0.055)
		var b := pole + Vector3(y, -0.09, 0.055)
		var d := a + Vector3.DOWN * (3.53 - absf(x) + hem)
		hem = _rng.randf_range(-0.016, 0.016)
		var c := b + Vector3.DOWN * (3.53 - absf(y) + hem)
		for j in 8:
			var lo := j * 0.125
			var hi := lo + 0.125
			_m.quad(a.lerp(d, lo), a.lerp(d, hi), b.lerp(c, hi), b.lerp(c, lo), &"navy")
		_m.beam(d, c, 0.042, 0.042, &"gold")
		_m.beam(d + Vector3.UP * 0.13, c + Vector3.UP * 0.13, 0.017, 0.017, &"gold")
		if i % 2 == 0:
			_m.cylinder(d, d + Vector3.DOWN * _rng.randf_range(0.07, 0.12), 0.009, 0.021, &"gold", 5)
		if i in [0, 23]:
			var p := a if i == 0 else b
			var q := d if i == 0 else c
			for j in 8:
				_m.beam(p.lerp(q, j * 0.125), p.lerp(q, (j+1) * 0.125), 0.039, 0.039, &"gold")
	var sun := pole + Vector3(0, -1.41, 0.104)
	_sun(sun, 0.515)
	for i in 32:
		var a := Vector3.UP.rotated(Vector3.BACK, i * TAU / 32)
		var b := Vector3.UP.rotated(Vector3.BACK, (i + 1) * TAU / 32)
		_m.beam(sun + a * 0.554, sun + b * 0.554, 0.017, 0.017, &"gold")
	_m.uv.resize(_m.vertices.size())
	for i in range(first, _m.vertices.size()):
		var p := _m.vertices[i] - (_m.frame * pole)
		var t := clampf((-p.y - 0.09) / (3.53 - absf(p.x)), 0.0, 1.0)
		var x := minf(absf(p.x) / 0.72, 1.0)
		_m.uv[i] = Vector2(1.0 + x, t)
		var fold := sin(p.x * 12.8 + 1.9 * t) * (0.017 + 0.047 * x)
		_m.vertices[i].z += fold + sin(PI * t) * 0.09
		_m.vertices[i].x += t * t * 0.082
	# Recompute normals after draping. Gold threads should catch the light
	# on alternating faces and the wool has deep troughs between the pleats.
	for i in range(first_index, _m.indices.size(), 3):
		var a := _m.indices[i]
		var b := _m.indices[i + 2]
		var c := _m.indices[i + 1]
		var n := (_m.vertices[b] - _m.vertices[a]).cross(_m.vertices[c] - _m.vertices[a]).normalized()
		_m.normals[a] = n
		_m.normals[b] = n
		_m.normals[c] = n


func _lantern(host: Node3D) -> void:
	var p := Vector3(0, 2.68, 2.13)
	_m.beam(Vector3(0, 3.25, 1.6), Vector3(0, 3.25, 2.34), 0.068, 0.068, &"iron")
	_m.beam(Vector3(0, 2.74, 1.66), Vector3(0, 3.25, 2.01), 0.046, 0.046, &"iron")
	_m.ball(Vector3(0, 3.25, 2.35), Vector3.ONE * 0.07, &"gold")
	for height: float in [-0.22, 0.22]:
		var rim := p + Vector3.UP * height
		_m.cylinder(rim, rim + Vector3.UP * 0.027, 0.214, 0.213, &"gold", 6)
	_m.cylinder(p - Vector3.UP * 0.33, p - Vector3.UP * 0.46, 0.083, 0.018, &"iron", 6)
	_m.ball(p - Vector3.UP * 0.44, Vector3.ONE * 0.044, &"gold")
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


## Clustered shafts pick up each stone rib where it meets the drum.
func _arch_support(side: float) -> void:
	for z: float in [-0.81, 0.0, 0.81]:
		var foot := Vector3(3.095 * side, 0.01, z)
		var radius := 0.105 if z == 0 else 0.135
		_m.box(foot + Vector3(side * 0.17, 1.51, 0), Vector3(0.308, 3.05, 0.325), &"limestone")
		_m.cylinder(foot + Vector3(side * 0.042, -0.08, 0), foot + Vector3.UP * 0.34, 0.184, 0.175, &"sand", 10)
		_m.cylinder(foot + Vector3.UP * 0.34, foot + Vector3.UP * 0.46, 0.186, radius, &"trim", 10)
		for i in 3:
			var base := foot + Vector3.UP * (0.46 + 0.797 * i)
			_m.cylinder(base, base + Vector3.UP * 0.795, radius, radius, STONE[i], 12)
		_m.cylinder(foot + Vector3.UP * 2.8, foot + Vector3.UP * 2.86, radius + 0.02, radius + 0.025, &"trim", 10)
		_m.cylinder(foot + Vector3.UP * 2.86, foot + Vector3.UP * 3.06, radius, 0.217, &"cream", 10)
		_m.box(foot + Vector3.UP * 3.117, Vector3(0.497, 0.137, 0.47), &"trim")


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
	# The older cane has gone over the coping and seeded the shaded side.
	if side > 0:
		_trail(PackedVector3Array([
			Vector3(5.54, 0.06, 1.46), Vector3(5.19, 0.47, 1.67),
			Vector3(4.55, 0.64, 1.69), Vector3(4.18, 1.01, 1.62),
			Vector3(3.62, 1.73, 1.27)
		]), &"pink", 0.74)
		_trail(PackedVector3Array([
			Vector3(2.85, 6.29, 1.01), Vector3(2.54, 7.36, 1.09),
			Vector3(2.23, 7.65, 1.04), Vector3(1.77, 7.64, 0.38),
			Vector3(1.38, 7.65, -0.88), Vector3(1.16, 7.31, -1.14),
			Vector3(1.42, 6.69, -1.12)
		]), &"pink", 0.96)
	else:
		_trail(PackedVector3Array([
			Vector3(-3.16, 0.06, -1.11), Vector3(-3.51, 0.52, -1.24),
			Vector3(-3.23, 1.14, -1.04), Vector3(-3.42, 1.52, -1.16),
			Vector3(-3.23, 2.02, -1.09), Vector3(-3.32, 2.7, -1.08),
			Vector3(-3.56, 3.32, -1.43), Vector3(-4.33, 3.33, -1.79)
		]), &"white", 0.83)
		_trail(PackedVector3Array([
			Vector3(-6.33, 0.1, -0.52), Vector3(-6.14, 1.52, -0.84),
			Vector3(-5.75, 2.48, -1.32), Vector3(-5.64, 3.3, -1.59),
			Vector3(-5.22, 3.8, -1.59), Vector3(-4.52, 3.25, -1.81)
		]), &"white", 1.09)
	_pot(Vector3(3.89 * side, -0.04, 1.97), 0.79, true, &"lavender")
