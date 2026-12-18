class_name OreicFurnishings
extends RefCounted
## One opaque batch per room, including the worn fabrics, metal and wood.
## Keep both central patrol lanes clear of furniture.

const Tatters := preload("res://scripts/world/oreic_tatters.gd")
const Gate := preload("res://scripts/world/oreic_gate.gd")
const Torch := preload("res://scripts/world/oreic_torch.gd")
const SIDES := [-1.0, 1.0]
const DYES := [&"navy", &"walnut", &"terracotta", &"iron", &"wood"]
static var _finish: ShaderMaterial


static func material() -> ShaderMaterial:
	if not _finish:
		_finish = ShaderMaterial.new()
		_finish.shader = preload("res://assets/shaders/oreic_finish.gdshader")
		_finish.set_shader_parameter(&"strata", preload("res://assets/textures/player/detail_noise.tres"))
		_finish.set_shader_parameter(&"pores", preload("res://assets/textures/terrain/mossy_rock_nor_gl_2k.jpg"))
		_finish.set_shader_parameter(&"linen", preload("res://assets/textures/clothing/linen_normal.png"))
	return _finish


static func build(room: Node3D, site_seed: int, kind: StringName, door: bool) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = site_seed ^ hash(kind)
	var m := CityMesh.new()
	var finish := material()
	if door and kind != &"hall":
		var gate := Gate.new()
		room.add_child(gate)
		gate.install(m, finish, rng)
	if kind == &"hall":
		_hall(room, m, rng)
	else:
		for side: float in SIDES:
			m.frame = Transform3D(Basis(Vector3.UP, -side * PI * 0.5), Vector3(side * 4.67, 0, 1.8 if kind == &"jail" else 0.0))
			_sconce(room, m, rng)
		if kind == &"lab" or (kind != &"jail" and rng.randf() < 0.75):
			m.frame = Transform3D.IDENTITY
			_carpet(m, 1.2, 3.6, rng)
		if kind not in [&"lab", &"jail"]:
			_furnish(m, kind, rng)
	m.instantiate(room, "OreicFurnishings", finish)


static func _hall(room: Node3D, m: CityMesh, rng: RandomNumberGenerator) -> void:
	m.frame = Transform3D.IDENTITY
	_carpet(m, 2.08, 4.68, rng)
	for x: float in SIDES:
		for z: float in SIDES:
			var corner := Vector3(x, 0, z)
			m.frame = Transform3D(Basis(Vector3.UP, atan2(-x, -z)), corner * 4.83)
			# The ceiling height varies. Bury the end of each timber in the vault.
			m.box(Vector3(0, 2.18, 0), Vector3(0.4, 4.36, 0.38), &"walnut")
			m.box(Vector3(0, 0.35, 0), Vector3(0.64, 0.7, 0.64), &"slate")
			m.collider(Vector3(0, 1.83, 0), Vector3(0.65, 3.66, 0.65))
			m.box(Vector3(0, 3.04, 0), Vector3(2.91, 0.106, 0.115), &"wood")
			for h: float in [0.18, 0.67, 2.91, 3.15]:
				var w := 0.67 if h < 1.0 else 0.45
				m.box(Vector3(0, h, 0), Vector3(w, 0.1, w), &"iron")
				m.box(Vector3(0, h, 0), Vector3(w + 0.015, 0.021, w + 0.015), &"gold")
			for s: float in SIDES:
				m.beam(Vector3(0, 2.88, 0), Vector3(1.23 * s, 3.87, 0), 0.18, 0.22, &"wood")
				m.frame = m.frame.translated_local(Vector3(s * 0.82, 3.04, 0.0))
				Tatters.hanging(m, 0.48, rng)
				m.frame = m.frame.translated_local(Vector3(-s * 0.82, -3.04, 0.0))
			m.frame = m.frame.translated_local(Vector3.BACK * 0.20)
			_sconce(room, m, rng, true)


static func _sconce(room: Node3D, m: CityMesh, rng: RandomNumberGenerator, hall := false) -> void:
	# A deeply set brace reaches uneven rock behind the plate.
	if not hall:
		m.box(Vector3(0, 1.41, -0.33), Vector3(0.16, 0.29, 0.67), &"iron")
	m.box(Vector3(0, 1.41, 0), Vector3(0.24, 0.53, 0.059), &"iron")
	for h: float in [1.21, 1.61]:
		m.cylinder(Vector3(0, h, 0.02), Vector3(0, h, 0.071), 0.056, 0.022, &"gold", 6)
	m.beam(Vector3(0, 1.31, 0.02), Vector3(0, 1.54, 0.32), 0.048, 0.062, &"iron")
	m.beam(Vector3(0, 1.54, 0.02), Vector3(0, 1.54, 0.32), 0.057, 0.057, &"iron")
	var foot := Vector3(0, 1.11, 0.21)
	var top := Vector3(0, 1.98, 0.47)
	var tilt := top - foot
	m.cylinder(foot, top, 0.037, 0.066, &"oak")
	m.cylinder(foot + tilt * 0.43, foot + tilt * 0.55, 0.069, 0.069, &"iron")
	m.cylinder(foot + tilt * 0.72, top, 0.071, 0.105, &"shadow")
	for h: float in [0.73, 0.88, 0.96]:
		var radius := 0.085 + (h - 0.73) * 0.125
		m.cylinder(foot + tilt * h, foot + tilt * (h + 0.035), radius, radius, &"gold" if h < 0.8 else &"iron")
	var light := Torch.new()
	room.add_child(light)
	light.install(m.frame * (top + Vector3.UP * 0.213), rng.randf_range(0.0, 60.0), hall)


## Veins of stitching remain where the pile and selvedge have worn away.
static func _carpet(m: CityMesh, w: float, d: float, rng: RandomNumberGenerator) -> void:
	m.box(Vector3(0, 0.008, 0), Vector3((w - 0.17) * 2, 0.016, (d - 0.17) * 2), &"navy")
	var origin := m.frame
	for edge in 4:
		m.frame = origin.rotated_local(Vector3.UP, PI * 0.5 * edge)
		var end := edge % 2 == 0
		var width := w if end else d
		var depth := d if end else w
		Tatters.hem(m, width, depth, end, rng)
		var length := (width - 0.21) / 6.0
		for i in range(-6, 6):
			if rng.randf() > 0.17:
				m.box(Vector3((i + 0.5) * length, 0.017, depth - 0.21),
						Vector3(length, 0.004, 0.031), &"sand")
	m.frame = origin
	for side: float in SIDES:
		for i in range(-int(d * 4) + 1, int(d * 4)):
			if rng.randf() > 0.21:
				CityBedroom._diamond(m, Vector3(side * (w - 0.31), 0.019, i * 0.25), 0.052, 0.109, &"lavender")
	for i in range(-1, 2):
		var center := Vector3(0, 0.018, i * d * 0.59)
		var r := minf(w * 0.68, d * 0.24) * (1.0 if i == 0 else 0.65)
		for j in 8:
			var ray := Vector3.BACK.rotated(Vector3.UP, j * TAU / 8)
			var across := Vector3.UP.cross(ray) * 0.128 * r
			var knee := center + ray * (r * 0.32)
			var tip := center + ray * (r if j % 2 == 0 else r * 0.72)
			m.tri(center, tip, knee + across, &"gold")
			m.tri(center, knee - across, tip, &"lavender")
		CityBedroom._diamond(m, center + Vector3.UP * 0.003, 0.17 * r, 0.33 * r, &"linen")


static func _furnish(m: CityMesh, kind: StringName, rng: RandomNumberGenerator) -> void:
	var mirror := -1.0 if rng.randf() < 0.5 else 1.0
	var wood := &"walnut" if rng.randf() < 0.5 else &"wood"
	for side: float in SIDES:
		var x := side * mirror
		var back := Transform3D(Basis.IDENTITY, Vector3(x * 3.2, 0, -4.56))
		var front := Transform3D(Basis(Vector3.UP, -x * PI / 2.0), Vector3(x * 4.53, 0, 3.13))
		m.frame = back
		match kind:
			&"quarters":
				CityBedroom._bed(m, rng, 1.32, wood, &"navy")
				m.frame = back.translated_local(Vector3.RIGHT * x)
				CityBedroom._stand(m, wood, side < 0)
				m.frame = front
				if side < 0:
					CityBedroom._wardrobe(m, wood, rng.randf_range(1.8, 2.12))
				else:
					CityBedroom._coffer(m, wood, true)
			&"archive":
				_bookshelf(m, rng)
				m.frame = front.translated_local(Vector3.BACK * 1.36)
				if side < 0:
					_table(m, wood, rng, true)
				else:
					m.frame = front
					_bookshelf(m, rng)
			&"armory":
				_rack(m, rng)
				m.frame = front
				if side < 0:
					CityBedroom._coffer(m, wood, false)
					m.frame = front.translated_local(Vector3.RIGHT * 0.84)
					CityKitchen._jar(m, rng, Vector3.BACK * 0.32, 0.59)
				else:
					CityBedroom._wardrobe(m, wood, 1.97)
			&"mess":
				if side < 0:
					CityDining._sideboard(m, wood, rng)
				else:
					CityKitchen._pantry(m, rng, wood)
				m.frame = front.translated_local(Vector3.BACK * 1.36)
				_table(m, wood, rng, false)


static func _table(m: CityMesh, wood: StringName, rng: RandomNumberGenerator, study: bool) -> void:
	var center := m.frame
	CityDining._table(m, 1.79, wood, &"navy")
	for side: float in SIDES:
		var facing := center.rotated_local(Vector3.UP, -side * PI / 2)
		for place: float in SIDES:
			m.frame = facing.translated_local(Vector3(place * 0.4, 0, rng.randf_range(-0.88, -0.72)))
			m.frame = m.frame.rotated_local(Vector3.UP, rng.randf_range(-0.13, 0.13))
			CityDining._seat(m, 0.44, wood, false)
			if not study and rng.randf() < 0.61:
				m.frame = facing.translated_local(Vector3(place * 0.4, CityDining.TOP, -0.27))
				CityDining._vessel(m, Vector3.ZERO, 0.087, 0.132, 0.033, 0.018, &"terracotta", &"walnut", 10)
	m.frame = center.translated_local(Vector3.UP * (CityDining.TOP + 0.009))
	if study:
		CityBedroom._books(m, Vector3(0, 0, 0.65))
		for i in 3:
			m.box(Vector3(0.073 * i, 0.004 * i, -0.07 * i), Vector3(0.38, 0.003, 0.45),
					&"sand" if i < 2 else &"linen", Basis(Vector3.UP, rng.randf_range(-0.4, 0.4)))
		CityKitchen._jar(m, rng, Vector3(-0.15, 0, -0.65), 0.194)
	else:
		# Rough earthenware replaces the matching place settings of a townhouse.
		CityKitchen._jar(m, rng, Vector3(0, 0, 0.28), 0.25)
		CityDining._vessel(m, Vector3(0, 0, -0.27), 0.041, 0.057, 0.119, 0.09, &"terracotta", &"walnut", 9)


static func _bookshelf(m: CityMesh, rng: RandomNumberGenerator) -> void:
	m.collider(Vector3(0, 1.15, 0.22), Vector3(2.0, 2.3, 0.44))
	m.box(Vector3(0, 1.15, 0.033), Vector3(1.94, 2.28, 0.066), &"shadow")
	for x: float in [-0.92, 0.0, 0.92]:
		m.box(Vector3(x, 1.15, 0.23), Vector3(0.08, 2.3, 0.38), &"walnut")
	for i in 6:
		var y := 0.09 + i * 0.427
		m.box(Vector3(0, y, 0.238), Vector3(1.96, 0.067, 0.413), &"wood")
		if i == 5:
			m.box(Vector3(0, y + 0.072, 0.24), Vector3(2.0, 0.08, 0.45), &"walnut")
			continue
		for side: float in SIDES:
			var x := 0.047
			if rng.randf() < 0.26:
				CityBedroom._books(m, Vector3(0.606 * side, y + 0.0335, 0.24))
				x = 0.484
			while x < 0.745:
				var w := rng.randf_range(0.055, 0.112)
				var h := rng.randf_range(0.223, 0.344)
				var dye: StringName = DYES[rng.randi_range(0, DYES.size() - 1)]
				var spine := Vector3(side * (x + w * 0.5), y + 0.034, rng.randf_range(0.21, 0.251))
				m.box(spine + Vector3.UP * h * 0.5, Vector3(w - 0.003, h, 0.25), dye)
				for band: float in [0.16, 0.8]:
					m.box(spine + Vector3(0, h * band, 0.127), Vector3(w - 0.005, 0.012, 0.007), &"gold")
				x += w


static func _rack(m: CityMesh, rng: RandomNumberGenerator) -> void:
	m.collider(Vector3(0, 1.14, 0.32), Vector3(2.08, 2.28, 0.64))
	for side: float in SIDES:
		m.box(Vector3(side, 0.8, 0.18), Vector3(0.108, 1.6, 0.16), &"wood")
		m.box(Vector3(side, 0.075, 0.32), Vector3(0.178, 0.15, 0.64), &"walnut")
		m.box(Vector3(side, 1.59, 0.18), Vector3(0.12, 0.084, 0.174), &"iron")
	for y: float in [0.12, 1.34]:
		m.box(Vector3(0, y, 0.23), Vector3(2.08, 0.14, 0.13), &"walnut")
		m.box(Vector3(0, y, 0.414), Vector3(2.08, 0.073, 0.06), &"iron")
	for i in range(-4, 5):
		if rng.randf() < 0.16:
			continue
		var base := Vector3(i * 0.207, 0.0, 0.344)
		var neck := base + Vector3.UP * rng.randf_range(1.81, 2.11)
		m.cylinder(base, neck, 0.024, 0.021, &"oak", 6)
		m.cylinder(neck - Vector3.UP * 0.13, neck, 0.035, 0.031, &"iron", 7)
		m.cylinder(neck, neck + Vector3.UP * 0.097, 0.024, 0.077, &"slate_light", 4)
		m.cylinder(neck + Vector3.UP * 0.097, neck + Vector3.UP * 0.36, 0.077, 0.0, &"slate_light", 4)
	for side: float in SIDES:
		var center := Vector3(side * 0.47, 1.07, 0.456)
		m.cylinder(center, center + Vector3.BACK * 0.085, 0.41, 0.4, &"iron", 16)
		m.cylinder(center + Vector3.BACK * 0.085, center + Vector3.BACK * 0.11, 0.372, 0.363, &"navy", 16)
		m.ball(center + Vector3.BACK * 0.113, Vector3(0.14, 0.14, 0.09), &"iron", 12, 5)
		for i in 12:
			var p := center + Vector3.UP.rotated(Vector3.BACK, TAU * i / 12) * 0.34
			m.cylinder(p + Vector3.BACK * 0.11, p + Vector3.BACK * 0.131, 0.019, 0.012, &"gold", 5)
