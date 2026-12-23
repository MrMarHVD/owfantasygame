class_name CatacombVault
extends RefCounted
## The chamber owns its north and east tunnels. Opposing jambs meet the
## same spring line, regardless of the height of the vault behind them.

const SIDE := 6.0
const GATE := 1.7
const HEAD := 3.3
const SPRING := 4.65
const LENGTH := 5.0
const ARCH_STONES := 15
const RISE := 1.12
const SIDES := [-1.0, 1.0]
const STONE := [&"slate", &"slate_light", &"cobble_dark", &"mountain", &"slate_blue"]
const SLOT_X := 3.45
const SLOT_Y := [0.55, 1.46, 2.37]

static var _finish: ShaderMaterial
var _rng := RandomNumberGenerator.new()
var _wall := CityMesh.new()
var _floor := CityMesh.new()
var _rise: float
var _seams := PackedVector3Array()


static func material() -> ShaderMaterial:
	if not _finish:
		_finish = ShaderMaterial.new()
		_finish.shader = preload("res://assets/shaders/catacomb_vault.gdshader")
		bind_stone(_finish)
		_finish.set_shader_parameter(&"gravel", preload("res://assets/textures/highroad_lane/rocky_trail_02_diff_2k.jpg"))
	return _finish


static func bind_stone(finish: ShaderMaterial) -> void:
	finish.set_shader_parameter(&"sandstone", preload("res://assets/textures/highroad_village/sandstone_cracks_diff_1k.jpg"))
	finish.set_shader_parameter(&"cut", preload("res://assets/textures/highroad_village/sandstone_cracks_nor_gl_1k.jpg"))
	finish.set_shader_parameter(&"rock", preload("res://assets/textures/terrain/mossy_rock_diff_2k.jpg"))
	finish.set_shader_parameter(&"grit", preload("res://assets/textures/terrain/mossy_rock_nor_gl_2k.jpg"))
	finish.set_shader_parameter(&"fracture", preload("res://assets/textures/highroad/fracture.png"))
	finish.set_shader_parameter(&"noise_field", preload("res://assets/textures/player/detail_noise.tres"))


static func crown_height(seed_value: int, kind: StringName) -> float:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value ^ 0xCE71
	var rise := 2.64 if kind in [&"sanctum", &"chapel"] else rng.randf_range(1.24, 2.29)
	return SPRING + rise - 0.24


static func build(room: Node3D, seed_value: int, kind: StringName, doors: int) -> void:
	var vault := CatacombVault.new()
	vault._rng.seed = seed_value ^ 0xCE71
	vault._rise = crown_height(seed_value, kind) + 0.24 - SPRING
	vault._construct(room, doors, kind)


func _construct(room: Node3D, doors: int, kind: StringName) -> void:
	_pave(12.0, 12.0)
	room.set_meta(&"floor_seams", _seams)
	for i in 4:
		var direction := Basis(Vector3.UP, -PI * 0.5 * i)
		_wall.frame = Transform3D(direction, Vector3.ZERO)
		_vault(room if i == 3 and kind in [&"vestibule", &"gallery"] else null)
		_wall.frame = _wall.frame.translated_local(Vector3.FORWARD * SIDE)
		if doors & (1 << i):
			_gateway(kind == &"vestibule" and i == 2)
			if i < 2:
				_tunnel()
		else:
			_recesses()
	_wall.frame = Transform3D.IDENTITY
	_wall.collider(Vector3(0, SPRING + _rise + 0.06, 0), Vector3(12, 0.12, 12))
	var shell := _wall.instantiate(room, "Vault", material())
	shell.set_instance_shader_parameter(&"passages", doors)
	var paving := _floor.instantiate(room, "Flagstones", material(), 1)
	preload("res://scripts/world/underground_blast.gd").install(paving)
	preload("res://scripts/world/underground_blast.gd").install(shell)


## A strip of weathered stone. Shared vertices soften the transition
## between exposed bedding planes while keeping the silhouettes chipped.
static func skin(m: CityMesh, rings: Array[PackedVector3Array], tint: StringName) -> void:
	var size := rings[0].size()
	var color := CityMesh._swatches[tint]
	for j in rings.size():
		var row := rings[j]
		var start := m.vertices.size()
		var before := rings[maxi(j - 1, 0)]
		var after := rings[mini(j + 1, rings.size() - 1)]
		for i in size:
			var along := row[(i + 1) % size] - row[i - 1]
			var across := after[i] - before[i]
			var n := along.cross(across).normalized()
			m.vertices.append(m.frame * row[i])
			m.normals.append(m.frame.basis * n)
			m.colors.append(color)
		if j:
			m.join_rings(start, start - size, size)


## Long edges spall in short flakes. A recessed shoulder and a narrower
## chipped rim catch light from different directions on the same block.
func _slab(m: CityMesh, p: Vector3, w: float, h: float, depth: float, tint: StringName) -> void:
	var u := w * 0.5 - 0.008
	var v := h * 0.5 - 0.008
	var chip := minf(minf(u, v) * 0.76, 0.33)
	var a := _rng.randf_range(0.024, chip)
	var b := _rng.randf_range(0.024, chip)
	var c := _rng.randf_range(0.024, chip)
	var d := _rng.randf_range(0.024, chip)
	var edge := PackedVector3Array([
		Vector3(-u + a, -v, 0), Vector3(u - b, -v, 0), Vector3(u, -v + b, 0), Vector3(u, v - c, 0),
		Vector3(u - c, v, 0), Vector3(-u + d, v, 0), Vector3(-u, v - d, 0), Vector3(-u, -v + a, 0)])
	var foot := PackedVector3Array()
	var shoulder := PackedVector3Array()
	var rim := PackedVector3Array()
	var cut := minf(minf(u, v) * 0.31, 0.149 if m == _wall else 0.085)
	var scale := Vector3(cut / u, cut / v, 0)
	var relief := minf(depth * 0.66, cut)
	var tip := Vector3.BACK * depth
	# Matching subdivision counts on opposite sides let a fault travel
	# across a slab from any edge without threading through a corner.
	for i in 8:
		var parts := 1
		if i % 2 == 0:
			parts = clampi(ceili((u if i % 4 == 0 else v) * 3.2), 1, 6)
		for step in parts:
			var t := (step + _rng.randf_range(-0.21, 0.21)) / parts if step else 0.0
			var point := edge[i].lerp(edge[(i + 1) % 8], t)
			var retreat := point * scale
			var flake := _rng.randf_range(0.18, 1.38)
			var loss := _rng.randf_range(0.05, 0.42)
			foot.append(p + point - retreat * (flake * 0.13))
			shoulder.append(p + point - retreat * (flake * 0.37) + tip - Vector3.BACK * relief * (loss + 0.53))
			rim.append(p + point - retreat * flake + tip - Vector3.BACK * relief * loss)
	if m == _floor and _wall.frame == Transform3D.IDENTITY:
		_seams.append_array(m.frame * foot)
	skin(m, [foot, shoulder, rim], tint)
	if minf(w, h) > 0.5 and _rng.randf() < 0.42:
		_fracture(m, rim, tint, relief)
	else:
		var top := p + tip + Vector3.BACK * relief * _rng.randf_range(-0.23, 0.25)
		for i in rim.size():
			m.tri(top, rim[i - 1], rim[i], tint)


## Fracture the upper surface into two ragged faces separated by a
## continuous V-cut. Both sides of the split share its deepest points.
func _fracture(m: CityMesh, rim: PackedVector3Array, tint: StringName, relief: float) -> void:
	var count := rim.size()
	var half := count >> 1
	var start := _rng.randi_range(0, half - 1)
	var a := rim[start]
	var b := rim[start + half]
	var sideways := Vector3.BACK.cross(a.direction_to(b))
	var width := _rng.randf_range(0.004, 0.021)
	var extent := _rng.randf_range(0.34, 1.38)
	var low := a
	var lips := PackedVector3Array([a, a])
	for i in range(1, half + 1):
		var t := float(i) / half
		var split := a.lerp(b, t) + sideways * _rng.randf_range(-0.093, 0.093)
		var half_width := width * _rng.randf_range(0.48, 1.5) * smoothstep(0.0, 0.3, extent - t)
		var cut := minf(half_width * _rng.randf_range(1.1, 2.7), relief)
		var deep := split - Vector3.BACK * cut if i < half else b
		for side in 2:
			var signum := 1 if side == 0 else -1
			var point := split - sideways * half_width * signum if i < half else b
			var last := lips[side]
			var j := (start + signum * i) % count
			var u := rim[(j - signum) % count]
			var v := rim[j]
			if side:
				if i > 1:
					m.tri(u, last, v, tint)
					m.tri(last, low, deep, &"slate")
				if i < half:
					m.tri(last, point, v, tint)
					m.tri(last, deep, point, &"slate")
			else:
				if i > 1:
					m.tri(u, v, last, tint)
					m.tri(low, last, deep, &"slate")
				if i < half:
					m.tri(last, v, point, tint)
					m.tri(last, point, deep, &"slate")
			lips[side] = point
		low = deep


func _stone() -> StringName:
	return STONE[_rng.randi_range(0, STONE.size() - 1)]


## Lay unworked stones in offset courses, with a common drift in the
## bedding. Large flat stones break up the smaller pieces at random.
func _stack(x: float, y: float, width: float, height: float, relief: float) -> void:
	var old := _wall.frame
	var left := x - width * 0.5
	var right := x + width * 0.5
	var lo := y
	while lo < y + height:
		var hi := lo + _rng.randf_range(0.32, 1.05)
		if hi > y + height - 0.28:
			hi = y + height
		var a := left
		while a < right:
			var b := a + _rng.randf_range(0.59, 2.29)
			if b > right - 0.43:
				b = right
			var center := Vector3((a + b) * 0.5, (lo + hi) * 0.5, -0.016)
			var h := hi - lo
			if h > 0.53 and _rng.randf() < 0.27:
				var split := _rng.randf_range(0.29, 0.72) * h
				var lower := center - Vector3.UP * (h - split) * 0.5
				_wall.frame = old.translated_local(lower).rotated_local(Vector3.BACK, _rng.randf_range(-0.14, 0.14))
				_slab(_wall, Vector3.ZERO, b - a, split, _rng.randf_range(0.092, relief), _stone())
				center.y += split * 0.5
				h -= split
			var drift := _rng.randf_range(-0.084, 0.084)
			_wall.frame = old.translated_local(center).rotated_local(Vector3.BACK, drift)
			_slab(_wall, Vector3.ZERO, b - a, h + 0.034, _rng.randf_range(0.068, relief), _stone())
			a = b
		lo = hi
	_wall.frame = old


func _backing(center: Vector3, size: Vector3) -> void:
	_wall.collider(center, size)
	_wall.occlude_wall(center, size)
	# Extend below the lowest paving joint and over the spring of the vault.
	var extend := 0.8 if center.y < size.y * 0.5 + 0.01 else 0.0
	var face := center + Vector3.BACK * size.z * 0.5 - Vector3.UP * extend * 0.5
	bedding(_wall, face, size.x, size.y + extend, &"shadow", Basis(Vector3.RIGHT, PI / 2))


func _gateway(flat: bool) -> void:
	for side: float in SIDES:
		var x := (SIDE + GATE) * 0.5 * side
		_backing(Vector3(x, SPRING * 0.5, -0.12), Vector3(SIDE - GATE, SPRING, 0.24))
		_stack(x, 0, SIDE - GATE, SPRING, 0.194)
		# Twin leaning uprights beneath a broken capstone.
		var old := _wall.frame
		var lean := side * _rng.randf_range(-0.064, 0.061)
		_wall.frame = old.translated_local(Vector3(side * 2.274, 1.635, 0)).rotated_local(Vector3.BACK, lean)
		_slab(_wall, Vector3.ZERO, 0.88, 3.48, 0.423, &"slate_light")
		_wall.collider(Vector3(0, 0, 0.17), Vector3(0.83, 3.4, 0.34))
		_wall.frame = old
	if not flat:
		_arch()
		return
	_backing(Vector3(0, 0.5 * (HEAD + SPRING), -0.132), Vector3(2 * GATE, SPRING - HEAD, 0.264))
	# Split the lintel on a different fault with differently slipped ends.
	var divide := _rng.randf_range(-1.23, 1.23)
	for side: float in SIDES:
		var end := side * _rng.randf_range(2.68, 2.93)
		var h := _rng.randf_range(0.74, 1.15)
		_slab(_wall, Vector3((end + divide) * 0.5, HEAD + h * 0.5, 0), absf(end - divide) + 0.09, h,
				_rng.randf_range(0.39, 0.55), &"cobble_dark")
	_stack(0, 4.12, GATE * 2, SPRING - 4.12, 0.224)


## Shared outer edges join the seven hewn openings into one rock face.
## The sides of the recesses recede a metre behind the inner wall.
func _recesses() -> void:
	_wall.collider(Vector3(0, 2.32, -0.12), Vector3(12, 4.66, 0.24))
	_wall.occlude_wall(Vector3(0, 2.32, -1.018), Vector3(12, 4.66, 0.24))
	_wall.box(Vector3(0, 2.32, -1.14), Vector3(12, 4.86, 0.28), &"shadow")
	# The excavations stop short of the floor. Their lips and the verge
	# of the adjoining capstone share an uninterrupted lower foundation.
	_wall.box(Vector3(0, -0.4, -0.49), Vector3(12, 0.801, 1.01), &"slate")
	_wall.box(Vector3(0, 4.77, -0.49), Vector3(12, 0.24, 1.01), &"slate")
	var edges := [0.0, 1.29, 2.20, 3.31]
	for side: float in SIDES:
		for j in 3:
			var center := Vector3(side * SLOT_X, SLOT_Y[j] + 0.285, 0)
			_recess(center, Vector2(1.225, 0.285), 1.55, edges[j], edges[j + 1], false)
		_wall.box(Vector3(side * 5.5, 2.33, -0.5), Vector3(1, 4.68, 1), &"shadow")
		_stack(side * 5.5, 0, 1.0, SPRING, 0.28)
		# Partially detached strata between adjacent excavations. Leave
		# gaps and slide individual fragments down their bedding plane.
		var old := _wall.frame
		var y := _rng.randf_range(-0.21, 0.19)
		var slope := _rng.randf_range(-0.28, 0.28)
		while y < 3.15:
			var h := _rng.randf_range(0.19, 0.84)
			if _rng.randf() < 0.74:
				var center := Vector3(side * _rng.randf_range(1.23, 1.62), y + h * 0.5, -0.027)
				_wall.frame = old.translated_local(center).rotated_local(Vector3.BACK, slope)
				_slab(_wall, Vector3.ZERO, _rng.randf_range(0.43, 0.91), h, _rng.randf_range(0.19, 0.314), _stone())
			y += h * 0.88
		_wall.frame = old
	_recess(Vector3(0, 1.54, 0), Vector2(0.75, 1.13), 1.9, 0.0, 3.31, true)
	_wall.box(Vector3(0, 3.98, -0.5), Vector3(10, 1.34, 1), &"shadow")
	_stack(0, 3.31, 10, SPRING - 3.31, 0.281)


func _recess(center: Vector3, half: Vector2, width: float, base: float, cap: float, upright: bool) -> void:
	var rows: Array[PackedVector3Array] = []
	for j in 8:
		rows.append(PackedVector3Array())
	var count := 64 if upright else 40
	var power := _rng.randf_range(2.85, 5.14) if upright else _rng.randf_range(4.5, 8.3)
	var peak := _rng.randf_range(0.18, 0.55)
	var drift := _rng.randf_range(-0.12, 0.12)
	var phase := _rng.randf_range(0, TAU)
	var reach := _rng.randf_range(0.01, 0.067)
	for i in count:
		var angle := TAU * i / count
		var d := Vector2(cos(angle), sin(angle))
		var to_edge := d / maxf(absf(d.x), absf(d.y))
		var boundary := Vector3(center.x + width * to_edge.x, lerpf(base, cap, 0.5 + 0.5 * to_edge.y), 0)
		# Keep the beds level where the remains rest. Above the bed the
		# surviving arch and the softer bands of its lip weather separately.
		var arc := d / pow(pow(absf(d.x), power) + pow(absf(d.y), power), 1.0 / power)
		var x := arc.x * half.x
		var y := arc.y * half.y
		var wave := sin(angle * 4.0 + phase) + 0.6 * sin(angle * 9.0 - phase)
		var weather := Vector3(d.x, maxf(d.y, 0.0), 0)
		if upright:
			y += peak * maxf(0, 1.0 - absf(arc.x)) if y > 0 else 0.0
			x += drift * arc.y
		var throat := center + Vector3(x, y, 0) + weather * (0.039 * wave + reach)
		var lip := throat + weather * _rng.randf_range(0.012, 0.093)
		if d.y > 0:
			throat.y = minf(throat.y, cap - 0.068)
			lip.y = minf(lip.y, cap - 0.039)
		var ridge := _rng.randf_range(0.14, 0.228) + wave * 0.036
		# Splintered chips and shelves of harder rock interrupt the course.
		var notch := _rng.randf_range(0.109, 0.232) if _rng.randf() < 0.136 else 0.0
		var bank := smoothstep(0.1, 0.7, absf(d.x)) if upright else 0.0
		var forward := ridge + 0.073 * bank - notch
		rows[0].append(boundary)
		rows[1].append(lip.lerp(boundary, 0.82) + Vector3.BACK * (forward - 0.042))
		rows[2].append(lip.lerp(boundary, 0.53) + Vector3.BACK * (forward + _rng.randf_range(-0.1, 0.05)))
		rows[3].append(lip.lerp(boundary, 0.31) + Vector3.BACK * (ridge - notch * 0.72))
		rows[4].append(lip.lerp(boundary, 0.1) + Vector3.BACK * (ridge - 0.055))
		rows[5].append(lip + Vector3.BACK * _rng.randf_range(-0.078, 0.034))
		rows[6].append(throat + Vector3.FORWARD * _rng.randf_range(0.31, 0.65))
		rows[7].append(throat + Vector3.FORWARD * 1.024)
	skin(_wall, rows, &"cobble_dark")


static func bedding(batch: CityMesh, center: Vector3, width: float, length: float,
		finish: StringName, axes := Basis.IDENTITY) -> void:
	# Mortar needs intermediate vertices to follow a blast depression.
	var nx := ceili(width / 0.5)
	var nz := ceili(length / 0.5)
	var dx := axes.x * width / nx
	var dz := axes.z * length / nz
	var origin := center - (axes.x * width + axes.z * length) * 0.5
	for i in nx:
		for j in nz:
			var corner := origin + dx * i + dz * j
			batch.quad(corner, corner + dz, corner + dz + dx, corner + dx, finish)


func _pave(width: float, length: float) -> void:
	var old := _floor.frame
	# Give axial rays a small overlap at rotated chamber seams.
	_floor.collider(Vector3.DOWN * 0.17, Vector3(width + 0.012, 0.34, length + 0.012))
	bedding(_floor, Vector3.DOWN * 0.054, width, length, &"soil")
	var plane := old.rotated_local(Vector3.RIGHT, -PI * 0.5)
	var y := -length * 0.5
	while y < length * 0.5:
		var end := y + _rng.randf_range(0.65, 2.11)
		if end > length * 0.5 - 0.48:
			end = length * 0.5
		var x := -width * 0.5
		while x < width * 0.5:
			var edge := x + _rng.randf_range(0.75, 2.73)
			if edge > width * 0.5 - 0.59:
				edge = width * 0.5
			var p := Vector3((x + edge) * 0.5, (y + end) * 0.5, -0.054)
			_floor.frame = plane.translated_local(p).rotated_local(Vector3.BACK, _rng.randf_range(-0.125, 0.125))
			_slab(_floor, Vector3.ZERO, edge - x, end - y, _rng.randf_range(0.047, 0.068), _stone())
			x = edge
		y = end
	_floor.frame = old


func _vault(skylight: Node3D) -> void:
	var previous := PackedVector3Array()
	for i in 9:
		var angle := i * PI / 16
		var span := SIDE * cos(angle)
		var height := SPRING + _rise * sin(angle)
		var row := PackedVector3Array()
		for j in 13:
			var p := Vector3(span * (j / 6.0 - 1.0), height, -span)
			if i == 8:
				p = Vector3.UP * (height - 0.24)
			elif i > 0 and j > 0 and j < 12:
				p.y -= _rng.randf_range(0.03, 0.417)
				p.x += _rng.randf_range(-0.046, 0.046) * span
				p.z += _rng.randf_range(-0.14, 0.14)
			row.append(p)
			if i > 0 and j > 0:
				if skylight and i == 5 and j in [6, 7]:
					if j == 7:
						_breach(skylight, [previous[5], previous[6], previous[7], p, row[6], row[5]])
					continue
				_wall.tri(previous[j - 1], previous[j], p, &"slate")
				if i < 8:
					_wall.tri(previous[j - 1], p, row[j - 1], &"slate")
		previous = row


## Continue the broken vault up into a narrow, tapered light well. The
## irregular lip is shared with the roof so it seals at every vault height.
func _breach(room: Node3D, rim: Array[Vector3]) -> void:
	var sky := CityMesh.new()
	sky.frame = _wall.frame
	var center := Vector3(0, SPRING + _rise + .78, -4.21)
	for i in rim.size():
		var a := rim[i - 1]
		var b := rim[i]
		var top_a := center + (a - Vector3.FORWARD * 3.78).slide(Vector3.UP) * .68
		var top_b := center + (b - Vector3.FORWARD * 3.78).slide(Vector3.UP) * .68
		_wall.quad(a, b, top_b, top_a, &"mountain")
		sky.tri(center, top_a, top_b, &"slate")
	var light := StandardMaterial3D.new()
	light.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	light.albedo_color = Color(3.6, 2.8, 1.8)
	sky.instantiate(room, "Fissure", light, 0)
	var beam := SpotLight3D.new()
	beam.name = "Daybreak"
	beam.position = _wall.frame * Vector3(0, SPRING + _rise * .77 - .44, -3.78)
	beam.basis = Basis.looking_at(Vector3(.48, -1, .15).normalized())
	beam.light_color = Color("ffdfac")
	beam.light_energy = 11.
	beam.light_volumetric_fog_energy = 3.5
	beam.spot_range = 10.
	beam.spot_angle = 16.
	beam.spot_attenuation = .58
	beam.shadow_enabled = true
	beam.distance_fade_enabled = true
	beam.distance_fade_begin = 14.
	beam.distance_fade_shadow = 14.
	beam.distance_fade_length = 6.
	room.add_child(beam)


func _tunnel() -> void:
	var gate := _wall.frame
	_floor.frame = gate.translated_local(Vector3.FORWARD * LENGTH * 0.5)
	_pave(2 * GATE, LENGTH)
	_barrel()
	for side: float in SIDES:
		_wall.frame = gate.translated_local(Vector3(GATE * side, 0, -2.5)).rotated_local(Vector3.UP, -side * PI / 2)
		_backing(Vector3(0, HEAD * 0.5, -0.12), Vector3(LENGTH, HEAD, 0.24))
		_stack(0, 0, LENGTH, HEAD, 0.122)
	_wall.frame = gate


## Both ends of a tunnel use an identical bearing line. The eroded
## wedge stones outside it have independently chipped, slipped edges.
func _curve(i: int) -> Vector3:
	var angle := PI * i / ARCH_STONES
	return Vector3(cos(angle) * GATE, HEAD + sin(angle) * RISE, 0)


func _arch() -> void:
	for i in ARCH_STONES:
		var p := _curve(i)
		var q := _curve(i + 1)
		var top := Vector3(p.x, SPRING + 0.03, 0)
		var end := Vector3(q.x, SPRING + 0.03, 0)
		_wall.quad(p, top, end, q, &"shadow")
		var underside := maxf(p.y, q.y)
		_wall.collider(Vector3((p.x + q.x) * 0.5, (SPRING + underside) * 0.5, -0.06),
				Vector3(p.x - q.x, SPRING - underside, 0.12))
		var depth := _rng.randf_range(0.167, 0.351)
		if _rng.randf() < 0.15:
			depth = 0.043
		var spring := Vector3.UP * HEAD
		var a := (p - spring).normalized()
		var b := (q - spring).normalized()
		var r := p + a * _rng.randf_range(0.34, 0.57)
		var s := q + b * _rng.randf_range(0.34, 0.57)
		var color := &"cobble_dark" if i % 3 else &"slate_light"
		var edge := PackedVector3Array([p, r, s, q])
		var foot := PackedVector3Array()
		var shoulder := PackedVector3Array()
		var rim := PackedVector3Array()
		var center := (p + q + r + s) * 0.25
		for j in 4:
			for step in 3:
				var corner := edge[j].lerp(edge[(j + 1) % 4], step / 3.0)
				var retreat := (center - corner) * _rng.randf_range(0.12, 0.54)
				foot.append(corner)
				shoulder.append(corner + retreat * 0.37 + Vector3.BACK * depth * _rng.randf_range(0.32, 0.62))
				rim.append(corner + retreat + Vector3.BACK * depth * _rng.randf_range(0.71, 0.98))
		skin(_wall, [foot, shoulder, rim], color)
		for j in rim.size():
			_wall.tri(rim[j - 1], rim[j], center + Vector3.BACK * depth, color)


## Taper the sides of a roughly quadrilateral stone. Irregular lips catch
## the shafts of light and the exposed mortar shows through missing blocks.
func _block(points: Array[Vector3], inward: Vector3, depth: float, tint: StringName) -> void:
	var center := (points[0] + points[1] + points[2] + points[3]) * 0.25
	var edge := PackedVector3Array()
	for point in points:
		edge.append(point.lerp(center, _rng.randf_range(0.04, 0.19))
				+ inward * depth * _rng.randf_range(0.61, 1.0))
	for i in 4:
		_wall.quad(points[i - 1], points[i], edge[i], edge[i - 1], tint)
		_wall.tri(edge[i - 1], edge[i], center + inward * depth, tint)


func _barrel() -> void:
	for i in ARCH_STONES:
		var p := _curve(i)
		var q := _curve(i + 1)
		var tangent := p.direction_to(q)
		var inward := Vector3.BACK.cross(tangent)
		var end := Vector3.FORWARD * LENGTH
		_wall.quad(p, q, q + end, p + end, &"shadow")
		var basis := Basis(tangent, inward, Vector3.BACK)
		_wall.collider((p + q + end) * 0.5 - inward * 0.08,
				Vector3(p.distance_to(q), 0.19, LENGTH), basis)
		var lo := 0.0
		while lo < LENGTH:
			var hi := lo + _rng.randf_range(0.48, 1.07)
			if hi > LENGTH - 0.34:
				hi = LENGTH
			var start := Vector3.FORWARD * lo
			var stop := Vector3.FORWARD * hi
			var depth := _rng.randf_range(0.048, 0.166)
			if _rng.randf() < 0.12:
				depth *= 0.18
			var color := &"mortar" if _rng.randf() < 0.25 else _stone()
			_block([p + start, q + start, q + stop, p + stop], inward, depth, color)
			lo = hi
