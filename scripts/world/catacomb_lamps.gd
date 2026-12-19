class_name CatacombLamps
extends RefCounted
## Pairs of bronze wick bowls graze opposite walls. The Oreum suspend their
## own spirit lamps from the old calendar seals, leaving the aisles clear.

const Flame := preload("res://scripts/world/oreic_torch.gd")
const AURA := preload("res://assets/shaders/catacomb_motes.gdshader")
const HUES := {&"lab": Color("768aff"), &"archive": Color("96adff"), &"sanctum": Color("bb82ff")}
const HEART := 3.29
static var _motes: MultiMesh


static func build(room: Node3D, site_seed: int, kind: StringName, doors: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = site_seed ^ 0xFE42
	var batch := CityMesh.new()
	var rotation := Basis(Vector3.UP, PI * .5 * rng.randi_range(0, 1))
	var offset := rng.randf_range(2.78, 3.19) * (-1 if rng.randi() & 1 else 1)
	for i in 2:
		var wall := Transform3D(rotation, rotation * Vector3(offset, 2.69, -5.91))
		_lamp(room, batch, wall, rng, false)
		rotation = rotation.rotated(Vector3.UP, PI)

	# A connecting passage belongs to its south or west chamber, never both.
	for i in 2:
		if doors & (1 << i):
			var flank := 1 if rng.randi() & 1 else -1
			var heading := Basis(Vector3.UP, -PI * .5 * i)
			var center := Vector3(flank * 1.61, 2.26, -7.2 if flank == 1 else -9.8)
			var facing := heading * Basis(Vector3.UP, -flank * PI * .5)
			_lamp(room, batch, Transform3D(facing, heading * center), rng, true)

	if HUES.has(kind):
		_censer(batch, CatacombVault.crown_height(site_seed, kind))
		_souls(room, HUES[kind], rng.randf() * TAU)
	batch.instantiate(room, "Bronzework", OreicFurnishings.material())


## A cast backplate, riveted knee brace, fluted oil cup and serrated crown.
## Local +Z faces into the chamber. Shrink the passage fittings above eye level.
static func _lamp(room: Node3D, m: CityMesh, mount: Transform3D, rng: RandomNumberGenerator,
		passage: bool) -> void:
	var scale := .68 if passage else 1.0
	m.frame = mount.scaled_local(Vector3.ONE * scale)
	m.box(Vector3(0, -.13, -.065), Vector3(.18, .42, .19), &"iron")
	m.box(Vector3(0, -.13, .031), Vector3(.14, .38, .022), &"gold")
	for y: float in [-.34, .08]:
		m.box(Vector3(0, y, .018), Vector3(.132, .132, .048), &"iron", Basis(Vector3.BACK, PI/4))
		m.cylinder(Vector3(0, y, .039), Vector3(0, y, .067), .037, .023, &"gold", 8)
	m.beam(Vector3(0, -.3, 0), Vector3(0, -.155, .314), .04, .042, &"iron")
	m.beam(Vector3(0, -.15, 0), Vector3(0, -.15, .375), .063, .051, &"iron")
	m.frame = m.frame.translated_local(Vector3.BACK * .348)
	m.lathe(Vector3.ZERO, [Vector2(0, -.24), Vector2(.042, -.21), Vector2(.032, -.18),
			Vector2(.047, -.125), Vector2(.114, -.103), Vector2(.161, -.057),
			Vector2(.18, -.021), Vector2(.174, 0), Vector2(.15, 0), Vector2(.14, -.023),
			Vector2(0, -.019)], &"iron", 16, {0: &"gold", 3: &"gold", 6: &"gold", 9: &"shadow"})
	for i in 8:
		var out := Vector3.BACK.rotated(Vector3.UP, TAU * i / 8)
		var across := out.cross(Vector3.UP) * .02
		var lip := out * .172 - Vector3.UP * .023
		m.tri(lip - across, lip + across, out * .189 + Vector3.UP * .061, &"gold")
		m.beam(out * .083 - Vector3.UP * .12, lip, .015, .019, &"gold")
	var light := Flame.new()
	room.add_child(light)
	light.install(m.frame.origin + Vector3.UP * .216, rng.randf() * 60.0, not passage)
	if passage:
		light.omni_range = 4.25
		light.omni_attenuation = 1.52
		light.light_color = Color("ff9a57")


## Three suspension rods carry a pierced iron canopy. A second set of
## drooping leaves frames the luminous core without blocking the view below.
static func _censer(m: CityMesh, ceiling: float) -> void:
	var hook := Vector3.UP * (ceiling - .15)
	var base := Vector3.UP * HEART
	m.frame = Transform3D.IDENTITY
	m.lathe(hook, [Vector2(0, -.13), Vector2(.071, -.04), Vector2(.063, .046),
			Vector2(.19, .112), Vector2(.21, .18), Vector2(0, .18)], &"iron", 16, {0: &"gold", 3: &"gold"})
	m.lathe(base, [Vector2(0, .301), Vector2(.392, .216), Vector2(.492, .232),
			Vector2(.482, .271), Vector2(.392, .295), Vector2(.226, .41), Vector2(.076, .447),
			Vector2(.038, .54), Vector2(0, .606)], &"iron", 24, {1: &"gold", 3: &"gold", 5: &"gold"})
	for i in 12:
		var ray := Vector3.BACK.rotated(Vector3.UP, TAU * i / 12)
		var side := Vector3.UP.cross(ray)
		var root := base + ray * .464 + Vector3.UP * .247
		var left := root - side * .065
		var right := root + side * .065
		var fold := root + ray * .036 + Vector3.DOWN * .146
		var tip := base + ray * .325 + Vector3.DOWN * (.42 if i % 2 else .15)
		m.tri(left, fold, right, &"gold")
		m.tri(left, tip, fold, &"iron")
		m.tri(fold, tip, right, &"iron")
		m.beam(root, base + ray * .201 + Vector3.UP * .426, .022, .022, &"gold")
		if i % 4 == 0:
			var end := hook + ray * .077
			m.cylinder(root, end, .019, .013, &"iron", 6)
			for t: float in [.08, .29, .77, .93]:
				m.cylinder(root.lerp(end, t), root.lerp(end, t + .025), .034, .03, &"gold", 8)


## Reuse the same cloud in each occupied chamber. The shader moves the
## standard quad vertices, so supply conservative local bounds for culling.
static func _souls(room: Node3D, hue: Color, phase: float) -> void:
	if not _motes:
		_motes = MultiMesh.new()
		_motes.transform_format = MultiMesh.TRANSFORM_3D
		_motes.mesh = QuadMesh.new()
		_motes.instance_count = 64
		_motes.custom_aabb = AABB(Vector3(-3, -2.7, -3), Vector3(6, 3.5, 6))
		for i in _motes.instance_count:
			_motes.set_instance_transform(i, Transform3D.IDENTITY)
	var glow := OmniLight3D.new()
	glow.name = "SpiritLamp"
	glow.position.y = HEART
	glow.light_color = hue
	glow.omni_range = 8.45
	glow.omni_attenuation = .79
	glow.light_energy = 5.1
	glow.distance_fade_enabled = true
	glow.distance_fade_begin = 21.0
	glow.distance_fade_length = 8.0
	room.add_child(glow)
	var dust := MultiMeshInstance3D.new()
	dust.name = "Wisps"
	dust.multimesh = _motes
	dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := ShaderMaterial.new()
	material.shader = AURA
	material.set_shader_parameter(&"tint", hue)
	dust.material_override = material
	material.set_shader_parameter(&"phase", phase)
	dust.visibility_range_end = 32.0
	glow.add_child(dust)
