class_name FireballFX
extends Node3D
## Firelight, rolling flame and incandescent cinders. The delivery system
## owns the moving projectile. Impact and burn lifetimes are independent.

const FLAME := preload("res://assets/shaders/magic/fireball.gdshader")
const BURN_NAME := &"Burning"
static var _noise: Texture2D
static var _char: Texture2D
static var _coals: Texture2D
static var _spark: SphereMesh

var _light: OmniLight3D
var _energy: float
var _time := 0.0
var _flames: Array[ShaderMaterial] = []
var _target: Combatant
var _blast_radius := 0.0
var _normal: Vector3
var _scorch: Decal


static func hand() -> Node3D:
	var fire := FireballFX.new()
	fire.name = "PalmFlame"
	fire._core(.21)
	var tongues := fire._wisps(8, .31, Vector2(.125, .24), 1.0, .74)
	tongues.local_coords = true
	tongues.emission_sphere_radius = .038
	tongues.initial_velocity_min = .23
	tongues.initial_velocity_max = .41
	tongues.gravity = Vector3.UP * 1.2
	fire._embers(8, .42, .003, .63)
	fire._illuminate(.42, 1.25)
	return fire


static func projectile() -> Node3D:
	var fire := FireballFX.new()
	fire.name = "Fireball"
	fire._core(.52)
	# World-space emission leaves a turbulent wake as the projectile moves.
	var wake := fire._wisps(23, .18, Vector2(.49, .56), 1.02, .78)
	wake.emission_sphere_radius = .076
	wake.gravity = Vector3.UP * 4.0
	fire._embers(24, .26, .009, 1.55)
	fire._illuminate(3.2, 4.25)
	return fire


static func burst(normal: Vector3, radius: float) -> Node3D:
	var fire := FireballFX.new()
	fire.name = "Fireburst"
	fire._normal = normal.normalized()
	fire._blast_radius = radius
	var axis := Vector3.UP if normal.is_zero_approx() else fire._normal
	var blast := fire._wisps(17, .66, Vector2(1.0, 1.16) * radius * .54, 1.13, .86)
	blast.one_shot = true
	blast.explosiveness = .89
	blast.direction = axis
	blast.spread = 104
	blast.initial_velocity_min = radius * 1.34
	blast.initial_velocity_max = radius * 3.2
	blast.damping_min = radius * 3.0
	blast.damping_max = radius * 4.5
	var smoke := fire._wisps(11, 1.5, Vector2.ONE * radius * .6, .18, .36)
	smoke.one_shot = true
	smoke.explosiveness = .66
	smoke.direction = axis
	smoke.spread = 83
	smoke.initial_velocity_min = .6
	smoke.initial_velocity_max = 2.3
	smoke.gravity = Vector3(.65, 1.45, .2)
	var sparks := fire._embers(58, .92, .012, radius * 3.7)
	sparks.one_shot = true
	sparks.direction = axis
	sparks.spread = 92
	sparks.explosiveness = .87
	sparks.gravity = Vector3.DOWN * 9.8
	fire._illuminate(10.0, radius * 3.1)
	fire._light.position = axis * .47
	return fire


## One emitter per victim. Reapplying the effect refreshes its gameplay tag.
static func burn(target: Combatant) -> void:
	var body := target.get_parent() as Node3D
	if body.has_node(NodePath(BURN_NAME)) or target.action == &"death" or not target.sheet.tags.has_tag(&"burning"):
		return
	var fire := FireballFX.new()
	fire.name = BURN_NAME
	fire._target = target
	var animal := body as HerdAnimal
	fire.position.y = animal.strike_height if animal else .96
	var flames := fire._wisps(22, .58, Vector2(.40, .78), .97, .87)
	flames.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	flames.emission_box_extents = Vector3(.34, .18, .54) if animal else Vector3(.3, .32, .22)
	flames.initial_velocity_min = .42
	flames.initial_velocity_max = 1.22
	fire._embers(14, .72, .006, 1.8)
	fire._illuminate(.98, 1.95)
	body.add_child(fire)


func _illuminate(energy: float, reach: float) -> void:
	_energy = energy
	_light = OmniLight3D.new()
	_light.light_color = Color("ff8b38")
	_light.light_energy = energy
	_light.omni_range = reach
	add_child(_light)


func _process(delta: float) -> void:
	_time += delta
	if _target and (_target.action == &"death" or not _target.sheet.tags.has_tag(&"burning")):
		queue_free()
		return
	if _blast_radius > 0.0:
		_cool_impact()
		if not _light:
			return
	var flicker := 1.0 + .11 * sin(29 * _time) + .07 * sin(47 * _time + 1.3)
	_light.light_energy = _energy * flicker * scale.x * (exp(-7 * _time) if _blast_radius > 0.0 else 1.0)
	for material in _flames:
		material.set_shader_parameter("age", _time)


## Stop updating the lights and particles as soon as the smoke clears.
## The decal alone smoulders and fades for the remainder.
func _cool_impact() -> void:
	if _scorch:
		_scorch.emission_energy = 3.8 * exp(-.95 * _time) * (1.0 + .14 * sin(16 * _time))
		_scorch.modulate.a = 1.0 - smoothstep(7.5, 11.0, _time)
	if _time < 2.25:
		return
	if _light:
		for child in get_children():
			if child != _scorch:
				child.queue_free()
		_light = null
		_flames.clear()
	if _time >= 11.0 or not _scorch:
		queue_free()


func _physics_process(_delta: float) -> void:
	set_physics_process(false)
	if _blast_radius <= 0.0:
		return
	var point := global_position
	if _normal.is_zero_approx():
		# A body hit leaves a mark beneath the victim, never in midair.
		var ray := PhysicsRayQueryParameters3D.create(point, point + Vector3.DOWN * _blast_radius, 3)
		var hit := get_world_3d().direct_space_state.intersect_ray(ray)
		if hit.is_empty():
			return
		point = hit.position
		_normal = hit.normal
	_scorch = Decal.new()
	_scorch.texture_albedo = _char
	_scorch.texture_emission = _coals
	_scorch.normal_fade = .68
	_scorch.size = Vector3(1.56, .26, 1.56) * _blast_radius
	add_child(_scorch)
	_scorch.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, _normal)), point)


## Bake the carbon and finer hot fissures from one noise field, shared by
## every impact. Projecting it as a decal follows slopes and tree bark.
static func _bake_scorch(noise: Image) -> void:
	const SIZE := 128
	var charred := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var coals := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	for y in SIZE:
		for x in SIZE:
			var grain := noise.get_pixel(x, y).r
			var detail := noise.get_pixel(x * 5 % SIZE, y * 5 % SIZE).r
			var r := (Vector2(x, y) / SIZE * 2.0 - Vector2.ONE).length()
			var opacity := 1.0 - smoothstep(.28, .9, r + .62 * (grain - .5) + .23 * (detail - .5))
			opacity *= 1.0 - smoothstep(.85, 1.0, r)
			var fissure := (1.0 - smoothstep(.0, .047, absf(grain - .52))) * smoothstep(.44, .68, detail)
			charred.set_pixel(x, y, Color(.13, .075, .05, opacity * .92))
			coals.set_pixel(x, y, Color(1.0, .29, .025, 1.0) * fissure * opacity)
	charred.generate_mipmaps()
	coals.generate_mipmaps()
	_char = ImageTexture.create_from_image(charred)
	_coals = ImageTexture.create_from_image(coals)


func _flame_card(size: Vector2, heat: float, density: float) -> QuadMesh:
	if not _noise:
		var noise := FastNoiseLite.new()
		noise.frequency = .067
		noise.fractal_octaves = 4
		var field := noise.get_seamless_image(128, 128)
		_bake_scorch(field)
		field.generate_mipmaps()
		_noise = ImageTexture.create_from_image(field)
	var material := ShaderMaterial.new()
	material.shader = FLAME
	material.set_shader_parameter("turbulence", _noise)
	material.set_shader_parameter("heat", heat)
	material.set_shader_parameter("density", density)
	_flames.append(material)
	var quad := QuadMesh.new()
	quad.size = size
	quad.material = material
	return quad


func _core(diameter: float) -> void:
	var heart := MeshInstance3D.new()
	heart.mesh = _flame_card(Vector2.ONE * diameter, 1.14, 1.0)
	heart.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(heart)


func _particles(count: int, lifetime: float) -> CPUParticles3D:
	var motes := CPUParticles3D.new()
	motes.amount = count
	motes.lifetime = lifetime
	motes.lifetime_randomness = .29
	motes.direction = Vector3.UP
	motes.spread = 25
	motes.gravity = Vector3.UP * 2.15
	motes.scale_amount_min = .55
	motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	motes.emission_sphere_radius = .16
	motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var fade := Gradient.new()
	fade.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
	motes.color_ramp = fade
	add_child(motes)
	return motes


func _wisps(count: int, lifetime: float, size: Vector2, heat: float, density: float) -> CPUParticles3D:
	var motes := _particles(count, lifetime)
	motes.mesh = _flame_card(size, heat, density)
	motes.draw_order = CPUParticles3D.DRAW_ORDER_VIEW_DEPTH
	motes.color_initial_ramp = Gradient.new()
	return motes


func _embers(count: int, lifetime: float, radius: float, speed: float) -> CPUParticles3D:
	if not _spark:
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.vertex_color_use_as_albedo = true
		material.albedo_color = Color(6.0, 1.25, .085)
		_spark = SphereMesh.new()
		_spark.radius = 1.0
		_spark.height = 5.0
		_spark.radial_segments = 5
		_spark.rings = 2
		_spark.material = material
	var motes := _particles(count, lifetime)
	motes.mesh = _spark
	motes.particle_flag_align_y = true
	motes.scale_amount_min = radius * .31
	motes.scale_amount_max = radius
	motes.initial_velocity_min = speed * .42
	motes.initial_velocity_max = speed
	motes.emission_sphere_radius = radius * 10
	motes.spread = 43
	return motes
