class_name OreicLab
extends RefCounted
## A single distillery, archive desk and resting place. Positions are local
## to the laboratory. The seats and tools share anchors with the Aptyne poses.

const SIDES := [-1.0, 1.0]
const BINDINGS := [&"navy", &"walnut", &"leaf_dark", &"terracotta", &"iron"]

var _bench: Vector3
var _desk: Vector3
var _bowl: Vector3
var _rng := RandomNumberGenerator.new()
var _body := CityMesh.new()
var _glass := CityMesh.new()
var _glow := CityMesh.new()


## Keep the crucible, writing surface, lights and chair poses registered
## even when the laboratory occupies the corners of a larger vault.
static func build(room: Node3D, site_seed: int, seats := DenRoutine.SEATS,
		cabinet := Vector3(0, 0, -4.18), patina := {}) -> void:
	var lab := OreicLab.new()
	lab.generate(site_seed, seats, cabinet)
	age(lab._body, patina)
	lab.install(room)


## Only generate private vertex buffers here. CityMesh warms its palette when
## this lab is constructed, before the job starts.
func generate(site_seed: int, seats := DenRoutine.SEATS, cabinet := Vector3(0, 0, -4.18)) -> void:
	_rng.seed = site_seed ^ 0x0AE1C
	_bench = seats[0] + Vector3.FORWARD * 0.8
	_desk = seats[1] + Vector3.FORWARD * 0.8
	_bowl = _bench + Vector3(0, 0.914, 0.23)
	_table(_bench, &"slate")
	_table(_desk, &"oak")
	_seat(_bench + Vector3.BACK * 0.8)
	_seat(_desk + Vector3.BACK * 0.8)
	_seat(seats[2], true)
	_still()
	_archive()
	_cabinet(cabinet)


## Change pigments while keeping the material code that drives grain,
## oxide and cloth wear. The flame and liquid batches keep their own colours.
static func age(batch: CityMesh, pigments: Dictionary) -> void:
	for key in pigments:
		var source := CityMesh._swatches[key]
		var target: Color = pigments[key]
		target.a = source.a
		var index := batch.colors.find(source)
		while index >= 0:
			batch.colors[index] = target
			index = batch.colors.find(source, index + 1)


func install(room: Node3D) -> void:
	var root := Node3D.new()
	root.name = "OreicLab"
	room.add_child(root)
	_body.instantiate(root, "Apothecary", OreicFurnishings.material())
	var glass := StandardMaterial3D.new()
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.albedo_color = Color(0.58, 0.86, 1.0, 0.22)
	glass.roughness = 0.12
	glass.metallic_specular = 0.95
	glass.rim_enabled = true
	glass.rim = 0.86
	glass.clearcoat_enabled = true
	_glass.instantiate(root, "BlownGlass", glass).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var reaction := ShaderMaterial.new()
	reaction.shader = preload("res://assets/shaders/oreic_reaction.gdshader")
	reaction.set_shader_parameter(&"bowl", Vector2(_bowl.x, _bowl.z))
	_glow.instantiate(root, "Reaction", reaction).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_vapour(root)
	_lamp(root, _bowl + Vector3(0, 0.25, -0.24), Color("957aff"), 1.85)
	_lamp(root, _desk + Vector3(0.74, 1.23, -0.18), Color("ffbb70"), 1.4)


func _lamp(root: Node3D, point: Vector3, tint: Color, power: float) -> void:
	var light := OmniLight3D.new()
	light.position = point
	light.light_color = tint
	light.light_energy = power
	light.omni_range = 2.6
	light.distance_fade_enabled = true
	light.distance_fade_begin = 16.0
	root.add_child(light)


## Revolve alternating height/radius pairs, including flared lips, hollow
## mouths and the return down the inside of the mixing crucible.
func _turn(batch: CityMesh, at: Vector3, section: PackedFloat32Array, mat: StringName, sides := 16) -> void:
	var last := Vector3.RIGHT
	for i in sides:
		var angle := TAU * (i + 1) / sides
		var radial := Vector3(cos(angle), 0, sin(angle))
		for j in range(2, section.size(), 2):
			var a := at + Vector3.UP * section[j - 2]
			var b := at + Vector3.UP * section[j]
			var lo := section[j - 1]
			var hi := section[j + 1]
			if lo == 0:
				batch.tri(a, b + last * hi, b + radial * hi, mat)
			elif hi == 0:
				batch.tri(a + last * lo, b, a + radial * lo, mat)
			else:
				batch.quad(a + last * lo, b + last * hi, b + radial * hi, a + radial * lo, mat)
		last = radial


func _disc(at: Vector3, radius: float, height: float, mat: StringName) -> void:
	_body.cylinder(at, at + Vector3.UP * height, radius, radius, mat, 16)


func _table(base: Vector3, finish: StringName) -> void:
	# Set the collision edge back from the lip to leave knee room.
	_body.collider(base + Vector3(0, 0.39, -0.06), Vector3(2.36, 0.78, 0.84))
	_body.box(base + Vector3.UP * 0.695, Vector3(2.36, 0.07, 0.96), &"walnut")
	for plank in 5:
		var length := _rng.randf_range(2.314, 2.36)
		_body.box(base + Vector3(0, 0.755, (plank - 2) * 0.192), Vector3(length, 0.05, 0.19), finish)
	_bench_marks(base)
	for side: float in SIDES:
		_body.box(base + Vector3(0, 0.724, 0.481 * side), Vector3(2.37, 0.011, 0.008), &"gold")
		for end: float in SIDES:
			var foot := base + Vector3(0.99 * side, 0, 0.34 * end)
			_turn(_body, foot, [0, 0.082, 0.05, 0.09, 0.12, 0.062, 0.21, 0.074, 0.47, 0.046,
					0.53, 0.082, 0.58, 0.065, 0.66, 0.09], &"walnut", 8)
			_disc(foot + Vector3.UP * 0.185, 0.076, 0.021, &"gold")
			_body.beam(foot + Vector3.UP * 0.36, foot + Vector3(-side * 0.3, 0.67, 0), 0.05, 0.07, &"wood")
			_body.box(base + Vector3(1.12 * side, 0.721, 0.43 * end), Vector3(0.13, 0.089, 0.11), &"iron")
		# Shallow specimen drawers with a brass cartouche and dark drop pull.
		var drawer := base + Vector3(0.83 * side, 0.59, 0.20 + _rng.randf_range(0.0, 0.085))
		_body.box(drawer, Vector3(0.53, 0.14, 0.52), &"walnut")
		_body.box(drawer + Vector3.BACK * 0.263, Vector3(0.495, 0.105, 0.019), &"wood")
		_body.box(drawer + Vector3.BACK * 0.275, Vector3(0.053, 0.053, 0.006), &"gold", Basis(Vector3.BACK, PI / 4))
		_body.ball(drawer + Vector3.BACK * 0.30, Vector3(0.019, 0.02, 0.035), &"iron")
	_body.box(base + Vector3(0, 0.20, -0.34), Vector3(1.98, 0.075, 0.065), &"wood")


## Burn marks and scored boards stay in the same opaque surface as the
## table. Preserve the exact height of the work stations and the key ledge.
func _bench_marks(base: Vector3) -> void:
	var lip := base + Vector3(0, 0.782, 0.479)
	var limit := 0.50 if base == _desk else 1.02
	for i in 15:
		var chip := lip + Vector3.RIGHT * _rng.randf_range(-1.02, limit)
		var width := _rng.randf_range(0.003, 0.012)
		var end := chip + Vector3(_rng.randf_range(-0.067, 0.067), 0, _rng.randf_range(-0.108, -0.015))
		_body.tri(chip, chip + Vector3.RIGHT * width, end, &"shadow")
		_body.tri(chip, chip + Vector3.DOWN * _rng.randf_range(0.012, 0.047),
				chip + Vector3.RIGHT * width, &"shadow")
	# A replacement strap nailed over the split by the left drawer.
	var patch := lip + Vector3.LEFT * 0.79
	_body.box(patch + Vector3.FORWARD * 0.134, Vector3(0.058, 0.006, 0.28), &"iron")
	_body.box(patch + Vector3(0, -0.054, 0.003), Vector3(0.058, 0.106, 0.006), &"iron")
	for i in 3:
		_disc(patch + Vector3(0, 0.003, -0.028 - 0.11 * i), 0.01, 0.004, &"slate_light")
	# Incomplete rings from old ink pots and flasks, interrupted by flecks.
	for mark in [Vector3(0.374, 0.782, 0.18), Vector3(-0.39, 0.782, 0.239)]:
		var radius := _rng.randf_range(0.067, 0.117)
		for i in 24:
			var p := Vector3.BACK.rotated(Vector3.UP, TAU * i / 24)
			var q := p.rotated(Vector3.UP, TAU / 24)
			var center: Vector3 = base + mark
			if _rng.randf() < 0.19:
				_disc(center + p * radius * 1.34, _rng.randf_range(0.004, 0.011), 0.001, &"shadow")
				continue
			var width := _rng.randf_range(0.004, 0.015)
			_body.quad(center + p * radius, center + p * (radius + width),
					center + q * (radius + width), center + q * radius, &"shadow")


func _seat(base: Vector3, high_back := false) -> void:
	_body.frame = Transform3D(Basis(Vector3.UP, PI / 2 if high_back else 0.0), base)
	for x: float in SIDES:
		for z: float in SIDES:
			var leg := Vector3(0.188 * x, 0, 0.188 * z)
			_body.cylinder(leg * 1.2, leg + Vector3.UP * 0.39, 0.031, 0.05, &"wood", 8)
			_disc(leg * 1.19, 0.036, 0.045, &"iron")
		_body.box(Vector3(x * 0.21, 0.16, 0), Vector3(0.028, 0.034, 0.438), &"wood")
	_body.box(Vector3(0, 0.38, 0), Vector3(0.55, 0.07, 0.54), &"walnut")
	_body.box(Vector3(0, 0.41, 0), Vector3(0.555, 0.011, 0.545), &"gold")
	_body.ball(Vector3(0, 0.435, 0), Vector3(0.30, 0.045, 0.30), &"navy", 16, 8)
	if high_back:
		for side: float in SIDES:
			var post := Vector3(0.28 * side, 0.36, 0.26)
			var tip := post + Vector3(0, 0.86, 0.14)
			_body.beam(post, tip, 0.062, 0.062, &"walnut")
			_body.ball(tip, Vector3(0.05, 0.085, 0.05), &"gold")
			_body.beam(tip, Vector3(0, 1.38, 0.42), 0.07, 0.066, &"wood")
		_body.box(Vector3(0, 0.92, 0.35), Vector3(0.51, 0.53, 0.04), &"navy", Basis(Vector3.RIGHT, 0.16))
	_body.frame = Transform3D.IDENTITY


func _still() -> void:
	var top := _bench + Vector3.UP * 0.78
	var crucible := top + Vector3.BACK * 0.23
	_turn(_body, crucible, [0, 0.095, 0.02, 0.095, 0.032, 0.068, 0.063, 0.112, 0.125, 0.132,
			0.15, 0.128, 0.15, 0.118, 0.056, 0.074, 0.04, 0], &"iron", 24)
	_turn(_body, crucible, [0.14, 0.132, 0.156, 0.135, 0.156, 0.118, 0.144, 0.118], &"gold", 24)
	_glow.cylinder(_bowl - Vector3.UP * 0.025, _bowl, 0.113, 0.119, &"lavender", 32)
	for side: float in SIDES:
		_body.ball(crucible + Vector3(side * 0.136, 0.126, 0), Vector3(0.032, 0.015, 0.019), &"gold")

	# A heated double-bulb alembic. The vapour climbs the swan neck into
	# the condenser, then runs through five turns to the receiving flask.
	var boiler := top + Vector3(-0.69, 0, -0.128)
	_turn(_body, boiler, [0, 0.255, 0.046, 0.245, 0.086, 0.204, 0.09, 0], &"iron", 20)
	_disc(boiler + Vector3.UP * 0.046, 0.251, 0.016, &"gold")
	_glow.ball(boiler + Vector3.UP * 0.112, Vector3(0.174, 0.047, 0.174), &"gold", 16, 6)
	for i in 8:
		var axis := Vector3.BACK.rotated(Vector3.UP, i * TAU / 8)
		_body.beam(boiler + axis * 0.21 + Vector3.UP * 0.07,
				boiler + axis * 0.16 + Vector3.UP * 0.252, 0.027, 0.032, &"iron")
	_turn(_glass, boiler, [0.15, 0.098, 0.196, 0.157, 0.275, 0.195, 0.365, 0.202, 0.455, 0.17,
			0.535, 0.083, 0.635, 0.076, 0.72, 0.122, 0.78, 0.12, 0.83, 0.097], &"glass", 24)
	_turn(_glow, boiler, [0.152, 0.09, 0.2, 0.151, 0.278, 0.186, 0.358, 0.191, 0.39, 0.185, 0.39, 0], &"navy", 24)
	_disc(boiler + Vector3.UP * 0.211, 0.17, 0.022, &"gold")
	_disc(boiler + Vector3.UP * 0.539, 0.089, 0.042, &"gold")
	_turn(_body, boiler, [0.79, 0.122, 0.825, 0.124, 0.86, 0.085, 0.885, 0.041], &"gold")
	var head := boiler + Vector3.UP * 0.86
	var bend := head + Vector3(0.52, 0.16, -0.05)
	var coil := top + Vector3(0.34, 0, -0.178)
	var inlet := coil + Vector3(-0.109, 0.875, 0)
	var previous := head
	for i in range(1, 17):
		var point := head.bezier_interpolate(head + Vector3.UP * 0.44, bend, inlet, i / 16.0)
		_body.cylinder(previous, point, 0.031, 0.031, &"gold")
		previous = point
	for side: float in SIDES:
		var foot := coil + Vector3(side * 0.18, 0, 0)
		_disc(foot, 0.048, 0.019, &"iron")
		_disc(foot, 0.015, 0.94, &"iron")
		_body.ball(foot + Vector3.UP * 0.94, Vector3.ONE * 0.027, &"gold")
	for y: float in [0.41, 0.87]:
		_body.box(coil + Vector3.UP * y, Vector3(0.38, 0.029, 0.034), &"iron")
		_disc(coil + Vector3.UP * y, 0.157, 0.025, &"gold")
	_turn(_glass, coil, [0.43, 0.147, 0.872, 0.147], &"glass", 20)
	for i in range(1, 61):
		var t := i / 60.0
		var point := coil + Vector3.UP * (0.875 - 0.465 * t) + Vector3.LEFT.rotated(Vector3.UP, TAU * 5 * t) * 0.109
		_body.cylinder(previous, point, 0.014, 0.014, &"gold", 7)
		previous = point
	_body.cylinder(coil + Vector3.UP * 0.41, coil + Vector3.UP * 0.282, 0.025, 0.012, &"gold")
	_vial(coil, 0.32, &"lavender", false)
	for i in 3:
		_vial(top + Vector3(0.81 + i * 0.105, 0, -0.20 + i * 0.216),
				_rng.randf_range(0.232, 0.316), [&"navy", &"water", &"lavender"][i])
	for i in 2:
		_vial(top + Vector3(-0.82 + i * 0.198, 0, 0.274), 0.194 + i * 0.085, &"water")


func _vial(base: Vector3, h: float, dye: StringName, cork := true) -> void:
	var frame := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * h), base)
	_glass.frame = frame
	_glow.frame = frame
	_turn(_glass, Vector3.ZERO, [0, 0.201, 0.086, 0.287, 0.40, 0.3, 0.588, 0.22, 0.696, 0.1,
			0.91, 0.092, 0.917, 0.122, 0.97, 0.122, 0.97, 0.078], &"glass", 12)
	var fill := _rng.randf_range(0.22, 0.40)
	_turn(_glow, Vector3.ZERO, [0.03, 0.193, 0.1, 0.264, fill, 0.271, fill, 0], dye, 12)
	if cork:
		_disc(base + Vector3.UP * 0.942 * h, 0.083 * h, 0.123 * h, &"wood")
	_disc(base + Vector3.UP * 0.824 * h, 0.104 * h, 0.052 * h, &"gold")
	_glass.frame = Transform3D.IDENTITY
	_glow.frame = Transform3D.IDENTITY


func _archive() -> void:
	var top := _desk + Vector3.UP * 0.78
	var paper := top + Vector3.BACK * 0.26
	_body.box(paper + Vector3.UP * 0.003, Vector3(0.51, 0.006, 0.398), &"navy")
	for i in 3:
		var angle := _rng.randf_range(-0.17, 0.17) if i != 2 else 0.0
		_body.box(paper + Vector3.UP * (0.0065 + 0.0013 * i), Vector3(0.328, 0.001, 0.358),
				&"cream", Basis(Vector3.UP, angle))
	for row in 6:
		var left := -0.133
		for word in 4:
			var width := _rng.randf_range(0.029, 0.054)
			_body.box(paper + Vector3(left + width / 2, 0.0103, -0.149 + row * 0.013),
					Vector3(width, 0.001, 0.003), &"shadow")
			left += width + 0.012
	var wax := paper + Vector3(0.116, 0.01, -0.123)
	_disc(wax, 0.027, 0.006, &"rose")
	_disc(wax + Vector3.UP * 0.006, 0.013, 0.002, &"terracotta")
	var ink := top + Vector3(0.409, 0, 0.263)
	_turn(_body, ink, [0, 0.072, 0.06, 0.068, 0.086, 0.044, 0.107, 0.044, 0.107, 0], &"glass", 10)
	_disc(ink + Vector3.UP * 0.106, 0.032, 0.003, &"shadow")
	_disc(ink + Vector3.UP * 0.085, 0.049, 0.015, &"gold")
	for i in 3:
		var candle := top + Vector3(0.77, 0, -0.15) + Vector3.BACK.rotated(Vector3.UP, i * TAU / 3) * 0.143
		_disc(candle, 0.098, 0.018, &"iron")
		var h: float = [0.183, 0.282, 0.343][i]
		_disc(candle + Vector3.UP * 0.018, 0.044, h - 0.018, &"linen")
		_disc(candle + Vector3.UP * h, 0.004, 0.018, &"shadow")
		_turn(_glow, candle + Vector3.UP * (h + 0.012), [0, 0, 0.021, 0.016, 0.039, 0.012, 0.077, 0], &"gold", 8)
	# Brass-cornered ledgers with raised spine bands and loose field notes.
	for i in 4:
		var book := top + Vector3(-0.761, 0.033 + 0.066 * i, 0.097)
		_body.frame = Transform3D(Basis(Vector3.UP, _rng.randf_range(-0.21, 0.21)), book)
		var cover: StringName = BINDINGS[_rng.randi_range(0, 4)]
		_body.box(Vector3.ZERO, Vector3(0.37, 0.05, 0.479), &"sand")
		for side: float in SIDES:
			_body.box(Vector3.UP * side * 0.029, Vector3(0.39, 0.008, 0.49), cover)
			_body.box(Vector3(0.18, 0, side * 0.225), Vector3(0.033, 0.066, 0.042), &"gold")
			_body.box(Vector3(-0.194, 0, side * 0.163), Vector3(0.031, 0.066, 0.023), &"gold")
		_body.box(Vector3.LEFT * 0.193, Vector3(0.02, 0.064, 0.49), cover)
		_body.frame = Transform3D.IDENTITY
	for i in 3:
		var note := top + Vector3(0, 0.039, -0.365 + i * 0.092)
		_body.cylinder(note + Vector3.LEFT * 0.293, note + Vector3.RIGHT * 0.29, 0.039, 0.039, &"linen")
		_body.cylinder(note, note + Vector3.RIGHT * 0.021, 0.042, 0.042, &"rose")


func _cabinet(base: Vector3) -> void:
	_body.collider(base + Vector3.UP * 1.1, Vector3(2.16, 2.2, 0.48))
	_body.box(base + Vector3(0, 1.095, -0.224), Vector3(2.15, 2.19, 0.052), &"shadow")
	for x: float in SIDES:
		_body.box(base + Vector3(x * 1.04, 1.095, 0), Vector3(0.08, 2.19, 0.475), &"wood")
		_body.beam(base + Vector3(x * 1.06, 2.21, 0.2), base + Vector3(0, 2.5, 0.2), 0.07, 0.07, &"walnut")
	_body.box(base + Vector3(0, 2.28, 0.203), Vector3(0.203, 0.203, 0.066), &"gold", Basis(Vector3.BACK, PI / 4))
	_body.box(base + Vector3(0, 2.28, 0.209), Vector3(0.172, 0.172, 0.069), &"navy", Basis(Vector3.BACK, PI / 4))
	_body.ball(base + Vector3(0, 2.28, 0.253), Vector3(0.064, 0.064, 0.03), &"gold")
	for row in 4:
		for col in 6:
			var drawer := base + Vector3((col - 2.5) * 0.331, row * 0.202 + 0.112, 0.02)
			_body.box(drawer, Vector3(0.323, 0.197, 0.442), &"walnut")
			_body.box(drawer + Vector3.BACK * 0.227, Vector3(0.293, 0.17, 0.017), &"wood")
			_body.box(drawer + Vector3(0, 0.033, 0.237), Vector3(0.147, 0.049, 0.011), &"gold")
			_body.box(drawer + Vector3(0, 0.033, 0.243), Vector3(0.131, 0.037, 0.004), &"sand")
			_body.ball(drawer + Vector3(0, -0.033, 0.254), Vector3(0.023, 0.021, 0.035), &"iron", 6, 4)
	for i in 4:
		var shelf := base + Vector3.UP * (0.844 + i * 0.45)
		_body.box(shelf, Vector3(2.19, 0.049, 0.522), &"walnut")
		if i == 3:
			break
		for j in 7:
			var item := shelf + Vector3(0.27 * (j - 3), 0.025,_rng.randf_range(-0.04, 0.109))
			var h := _rng.randf_range(0.206, 0.345)
			if j < i + 1:
				_vial(item, h, &"water" if i == 1 else &"navy")
			else:
				_turn(_body, item, [0, 0.083, h * 0.2, 0.106, h * 0.84, 0.096, h, 0.067],
						BINDINGS[_rng.randi_range(0, 4)], 10)
				_disc(item + Vector3.UP * h, 0.078, 0.027, &"gold")


## One billboard pass for the slow steam and specks rising off the liquid.
func _vapour(root: Node3D) -> void:
	var cloud := CityMesh.new()
	for i in 36:
		var first := cloud.vertices.size()
		for uv in [Vector2(-1, -1), Vector2(-1, 1), Vector2(1, 1), Vector2(1, -1)]:
			cloud.vertices.append(Vector3.ZERO)
			cloud.normals.append(Vector3.UP)
			cloud.colors.append(Color(i / 36.0, 0.0, 0, 1))
			cloud.uv.append(uv)
		cloud.indices.append_array([first, first + 1, first + 2, first, first + 2, first + 3])
	var steam := ShaderMaterial.new()
	steam.shader = preload("res://assets/shaders/oreic_vapour.gdshader")
	var node := cloud.instantiate(root, "Vapour", steam)
	node.position = _bowl
	node.custom_aabb = AABB(Vector3(-0.5, -0.15, -0.5), Vector3(1, 1.1, 1))
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = 17.0
