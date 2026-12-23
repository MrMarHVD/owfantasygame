class_name CatacombLamps
extends RefCounted
## The old fire bowls flank the upright recess in a sealed wall. Where
## passages meet on all sides the fires go up on brackets instead.

const Flame := preload("res://scripts/world/oreic_torch.gd")
const NOISE := preload("res://assets/textures/player/detail_noise.tres")
static var _metal: ShaderMaterial
static var _smoke: ShaderMaterial


static func build(room: Node3D, site_seed: int, kind: StringName, doors: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = site_seed ^ 0xFE42
	var batch := CityMesh.new()
	var vents := PackedVector3Array()
	var closed: Array[int] = []
	for i in 4:
		if not (doors & (1 << i)):
			closed.append(i)
	if closed.is_empty():
		for i in 2:
			var turn := Basis(Vector3.UP, i * PI)
			_lamp(room, batch, Transform3D(turn, turn * Vector3(3.45, 2.64, -5.91)), rng, false)
	else:
		var turn := Basis(Vector3.UP, closed[rng.randi_range(0, closed.size()-1)] * -PI/2)
		for side: float in [-1.0, 1.0]:
			var center := Vector3(side * 1.37, 0, -4.5)
			batch.frame = Transform3D(turn, turn * center)
			_brazier(batch, rng)
			vents.append(batch.frame * (Vector3.UP * .73))
			_fire(room, vents[-1], rng, false)
			batch.frame = batch.frame.translated_local(Vector3(-side * .23, 0, -.58))
			_candles(batch, rng, 6 if kind in [&"chapel", &"sanctum"] else 3)
		_haze(room, vents)
		var wall := room.get_node_or_null("Vault") as MeshInstance3D
		if wall:
			wall.set_instance_shader_parameter(&"fires", Vector4(vents[0].x, vents[0].z, vents[1].x, vents[1].z))

	# Each connecting passage belongs to its south or west chamber.
	for i in 2:
		if doors & (1 << i):
			var flank := 1 if rng.randi() & 1 else -1
			var heading := Basis(Vector3.UP, -PI * .5 * i)
			var center := Vector3(flank * 1.61, 2.26, -7.2 if flank == 1 else -9.8)
			var facing := heading * Basis(Vector3.UP, -flank * PI * .5)
			_lamp(room, batch, Transform3D(facing, heading * center), rng, true)
	if not _metal:
		_metal = ShaderMaterial.new()
		_metal.shader = preload("res://assets/shaders/catacomb_bronze.gdshader")
		_metal.set_shader_parameter("scale_map", NOISE)
	batch.instantiate(room, "Bronzework", _metal)


static func _brazier(m: CityMesh, rng: RandomNumberGenerator) -> void:
	m.collider(Vector3.UP * .345, Vector3(.55,.69,.55))
	m.lathe(Vector3.ZERO, [Vector2(0,.407),Vector2(.142,.425),Vector2(.245,.495),
			Vector2(.314,.573),Vector2(.365,.689),Vector2(.385,.701),Vector2(.381,.739),
			Vector2(.339,.742),Vector2(.302,.65),Vector2(0,.621)], &"iron", 20,
			{2:&"gold",5:&"gold",8:&"rose"})
	for i in 3:
		var out := Vector3.BACK.rotated(Vector3.UP, TAU * i/3 + rng.randf_range(-.16,.16))
		var foot := out * rng.randf_range(.293,.34)
		var knee := out * .201 + Vector3.UP * rng.randf_range(.32,.39)
		var cap := out * .342 + Vector3.UP * .68
		m.cylinder(foot - Vector3.UP * .061, knee, .038,.02,&"iron",7)
		m.cylinder(knee, cap, .027,.041,&"gold",7)
		m.cylinder(foot, foot + Vector3.UP * .044,.058,.047,&"gold",7)
		m.beam(knee, Vector3.UP * .33,.028,.033,&"iron")
		m.ball(knee,Vector3(.039,.054,.039),&"gold",7,3)
	for i in 12:
		var out := Vector3.BACK.rotated(Vector3.UP, TAU * i/12)
		m.cylinder(out*.35 + Vector3.UP*.66, out*.37 + Vector3.UP*.66, .022,.016,&"gold",6)
		var coal := out * rng.randf_range(.17,.243) + Vector3.UP * rng.randf_range(.667,.704)
		m.ball(coal, Vector3(.087,.053,.072), &"rose" if i%3 == 1 else &"shadow", 6,3)
	for i in 5:
		var dir := Vector3.RIGHT.rotated(Vector3.UP, i * 1.19)
		var p := Vector3.UP * (.69 + .014*i)
		m.cylinder(p - dir*.21, p + dir*.195, .041,.032,&"shadow", 6)
		m.cylinder(p + dir*.19, p + dir*.211,.033,.026,&"rose", 6)


static func _candles(m: CityMesh, rng: RandomNumberGenerator, count: int) -> void:
	for i in count:
		var base := Vector3(i%3 * .16 - .16, -.038, floori(i/3.0)*.137 + rng.randf_range(-.021,.021))
		var tip := base + Vector3.UP * rng.randf_range(.098,.259)
		m.cylinder(base, tip,.053,.042,&"sand",8)
		m.cylinder(tip, tip + Vector3.UP * .018, .007,.004,&"shadow",5)
		m.ball(tip + Vector3.UP*.037, Vector3(.012,.027,.012), &"white",6,3)
		for j in 2:
			var lip := tip + Vector3.BACK.rotated(Vector3.UP, j * 2.23) * .042
			m.cylinder(lip-Vector3.UP*rng.randf_range(.027,.086),lip,.011,.006,&"cream",5)


static func _fire(room: Node3D, coals: Vector3, rng: RandomNumberGenerator, passage: bool) -> void:
	var light := Flame.new()
	room.add_child(light)
	light.install(coals + Vector3.UP * .216, rng.randf() * 60.0, not passage)
	light.light_color = Color("ffab62")
	# Keep moving shadows close to each flame's pool of light. The glow
	# stays visible down the corridor after the cubemap fades out.
	light.shadow_enabled = true
	light.light_size = .045 if passage else .085
	light.shadow_bias = .035
	light.shadow_normal_bias = .82
	light.distance_fade_shadow = 4.5 if passage else 8.0
	light.distance_fade_length = 3.0
	light.light_volumetric_fog_energy = .58 if passage else .75
	if passage:
		light.omni_range = 4.25
		light.omni_attenuation = 1.52
		light.light_color = Color("ff9a57")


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
	_fire(room, m.frame.origin, rng, passage)


static func _haze(room: Node3D, vents: PackedVector3Array) -> void:
	if not _smoke:
		_smoke = ShaderMaterial.new()
		_smoke.shader = preload("res://assets/shaders/catacomb_smoke.gdshader")
		_smoke.set_shader_parameter("drift", NOISE)
	# All wisps share a draw. The shader lifts the corners from each
	# hearth into camera-facing quads, with the phase in the red channel.
	var cloud := CityMesh.new()
	for i in vents.size() * 12:
		var first := cloud.vertices.size()
		var phase := fposmod(i * .618034, 1.0)
		for uv: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]:
			cloud.vertices.append(vents[i % vents.size()])
			cloud.normals.append(Vector3.UP)
			cloud.colors.append(Color(phase,0,0))
			cloud.uv.append(uv)
		cloud.indices.append_array([first, first+1, first+2, first, first+2, first+3])
	var smoke := cloud.instantiate(room, "Smoke", _smoke)
	smoke.extra_cull_margin = 2.0
	smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	smoke.visibility_range_end = 23.0
