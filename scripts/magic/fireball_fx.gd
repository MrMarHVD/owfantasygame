class_name FireballFX
extends Node3D
## Firelight, rolling flame and incandescent cinders. The delivery system
## owns the moving projectile. Impact and burn lifetimes are independent.

const FLAME := preload("res://assets/shaders/magic/fireball.gdshader")
const BURN_NAME := &"Burning"
const PATCHES := &"fire_scorches"
const PATCH_LIMIT := 24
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
var _patch: FireballFX
var _mark_age := 0.0
var _surface_age := -1.0
var _afterglow := -1.0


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


## Keep the base of the fire attached to a moving victim. The smoke and sparks
## break free in world space, so they trail behind a running or flying target.
static func burn(target: Combatant) -> void:
	var body := target.get_parent() as Node3D
	if body.has_node(NodePath(BURN_NAME)) or target.action == &"death" or not target.sheet.tags.has_tag(&"burning"):
		return
	var fire := FireballFX.new()
	fire.name = BURN_NAME
	fire._target = target
	var anchors := PackedVector3Array()
	var size := 1.0
	if body is RedDragon:
		fire.position = body.CHEST
		size = 2.8
		for side in [-1.0, 1.0]:
			for z in [-2.5, -1.3, 0.0, 1.3, 2.5]:
				anchors.append(Vector3(1.24 * side, .36, z))
				anchors.append(Vector3(.66 * side, 1.23, z))
	elif body is HerdAnimal:
		fire.position.y = body.strike_height
		size = clampf(body.strike_height, .67, 1.15)
		for side in [-1.0, 1.0]:
			for z in [-.53, -.24, .09, .46]:
				anchors.append(Vector3(.32 * side, 0, z) * size)
				anchors.append(Vector3(.14 * side, .25, z) * size)
	else:
		fire.position.y = .96
		for side in [-1.0, 1.0]:
			anchors.append(Vector3(.16 * side, -.49, 0))
			anchors.append(Vector3(.18 * side, -.22, .09))
			anchors.append(Vector3(.26 * side, .14, 0))
			anchors.append(Vector3(.32 * side, .38, 0))
			anchors.append(Vector3(.12 * side, .30, -.16))
			anchors.append(Vector3(.12 * side, .21, .17))
	fire._kindle(anchors, size)
	body.add_child(fire)


## The caller owns the lifetime, so a fresh strike can renew the field
## without spawning another light or resetting the rising smoke.
static func ground_flames(anchors: PackedVector3Array, radius: float) -> FireballFX:
	var fire := FireballFX.new()
	fire.name = "GroundFlames"
	var density := clampf(anchors.size() / 16.0, .6, 5.0)
	var size := clampf(radius * .56, .75, 1.55)
	fire._kindle(anchors, size, density)
	# Low sheets of fire spread along the fuel between taller, broken jets.
	var bed := fire._wisps(roundi(17 * density), .42, Vector2(.82, .51) * size, .86, .8)
	bed.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINTS
	bed.emission_points = anchors
	bed.gravity = Vector3(.39, .86, -.15)
	bed.initial_velocity_min = .1
	bed.initial_velocity_max = .42
	bed.spread = 52
	bed.preprocess = .36
	fire._light.position.y = .6
	fire._light.omni_range = radius + 3.0
	fire._energy = clampf(radius * 1.55, 1.0, 5.0)
	return fire


func move_flames(anchors: PackedVector3Array) -> void:
	for layer in get_children():
		if layer is CPUParticles3D:
			layer.emission_points = anchors


func smother() -> void:
	_set_emitting(false)
	_afterglow = 0.0


## The same rising combustion layers serve clothes, hide and scorched terrain.
func _kindle(anchors: PackedVector3Array, size: float, density := 1.0) -> void:
	var tongues := _wisps(roundi(24 * density), .55, Vector2(.39, .84) * size, 1.01, .9)
	tongues.local_coords = _target != null
	tongues.initial_velocity_min = .38 * size
	tongues.initial_velocity_max = 1.13 * size
	tongues.gravity = Vector3.UP * 1.93 * size
	var smoke := _wisps(roundi(11 * sqrt(density)), 1.72, Vector2(.72, .98) * size, .12, .27)
	smoke.position.y = .33 * size
	smoke.initial_velocity_min = .62 * size
	smoke.initial_velocity_max = 1.06 * size
	smoke.gravity = Vector3(.54, .81, -.14)
	var sparks := _embers(roundi(13 * sqrt(density)), 1.07, .006 * size, 1.64 * size)
	sparks.gravity = Vector3(.5, .84, -.1)
	for layer in [tongues, smoke, sparks]:
		layer.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINTS
		layer.emission_points = anchors
	_illuminate(1.28 * size, 2.65 * size)
	_light.position.y = .24 * size


func _illuminate(energy: float, reach: float) -> void:
	_energy = energy
	_light = OmniLight3D.new()
	_light.light_color = Color("ff8b38")
	_light.light_energy = energy
	_light.omni_range = reach
	_light.distance_fade_enabled = true
	_light.distance_fade_begin = 29.0
	_light.distance_fade_length = 12.0
	add_child(_light)


func _process(delta: float) -> void:
	_time += delta
	if _target and (_target.action == &"death" or not _target.sheet.tags.has_tag(&"burning")):
		# Release the name immediately so a new burn can start while this
		# one's last smoke is still drifting. Never extend the damage tag.
		name = "DyingEmbers"
		_target = null
		smother()
	var fuel := 1.0
	if _afterglow >= 0.0:
		_afterglow += delta
		fuel = 1.0 - smoothstep(0, .54, _afterglow)
		if _afterglow > 1.75:
			queue_free()
			return
	if _blast_radius > 0.0:
		_cool_impact(delta)
		if not _light:
			return
		fuel = exp(-7 * _time)
	if _surface_age >= 0.0:
		if _surface_age < 7.5 and _surface_age + delta >= 7.5:
			_set_emitting(false)
		_surface_age += delta
		fuel = 1.0 - smoothstep(2.3, 6.8, _surface_age)
	var flicker := 1.0 + .11 * sin(29 * _time) + .07 * sin(47 * _time + 1.3) + .09 * sin(9 * _time)
	_light.light_energy = _energy * flicker * scale.x * fuel
	for material in _flames:
		material.set_shader_parameter("age", _time)
		if _surface_age >= 0.0 or _afterglow >= 0.0:
			material.set_shader_parameter("fuel_left", fuel)


func _set_emitting(enabled: bool) -> void:
	for child in get_children():
		if child is CPUParticles3D:
			child.emitting = enabled


func _cool_impact(delta: float) -> void:
	if _scorch:
		_mark_age += delta
		_scorch.emission_energy = 3.8 * exp(-.24 * _mark_age) * (1.0 + .14 * sin(16 * _time))
		_scorch.modulate.a = 1.0 - smoothstep(13.0, 21.0, _mark_age)
		if _patch and _mark_age > 9.4:
			_patch.queue_free()
			_patch = null
	if _time < 2.25:
		return
	if _light:
		for child in get_children():
			if child != _scorch and child != _patch:
				child.queue_free()
		_light = null
		_flames.clear()
	if _mark_age >= 21.0 or not _scorch:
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

	# Reheat an existing patch during a sustained jet. Keep the short hit
	# flash independent, so fresh hits still have an immediate response.
	var oldest: FireballFX
	var count := 0
	for other: FireballFX in get_tree().get_nodes_in_group(PATCHES):
		if other.is_queued_for_deletion() or other.get_world_3d() != get_world_3d():
			continue
		var offset := point - other._scorch.global_position
		if _normal.dot(other._normal) > .88 and absf(offset.dot(_normal)) < .2 \
				and offset.length() < .48 * minf(_blast_radius, other._blast_radius):
			other._ignite()
			return
		count += 1
		if not oldest or other._mark_age > oldest._mark_age:
			oldest = other
	if count >= PATCH_LIMIT:
		oldest.queue_free()
	add_to_group(PATCHES)
	_scorch = scorch(1.56 * _blast_radius, .26 * _blast_radius)
	add_child(_scorch)
	_scorch.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, _normal)), point)
	_ignite()


static func scorch(diameter: float, depth: float) -> Decal:
	turbulence()
	var mark := Decal.new()
	mark.texture_albedo = _char
	mark.texture_emission = _coals
	mark.normal_fade = .68
	mark.size = Vector3(diameter, depth, diameter)
	return mark


func _ignite() -> void:
	_mark_age = 0.0
	if _patch:
		_patch._set_emitting(true)
		_patch._surface_age = 0.0
		return
	# Probe the contact plane once. Fire clings to rough slopes and bark,
	# without floating over the edge of a ledge or through the side of a wall.
	var origin := _scorch.global_position
	var anchors := PackedVector3Array([_normal * .055])
	var ray := PhysicsRayQueryParameters3D.new()
	ray.collision_mask = 3
	for i in range(1, 13):
		var offset := Vector3.RIGHT.rotated(Vector3.UP, 2.4 * i) * sqrt(i / 12.0) * _blast_radius * .44
		var point := _scorch.to_global(offset)
		ray.from = point + _normal * .26
		ray.to = point - _normal * .26
		var hit := get_world_3d().direct_space_state.intersect_ray(ray)
		if not hit.is_empty() and _normal.dot(hit.normal) > .55:
			anchors.append(hit.position - origin + hit.normal * .055)
	_patch = FireballFX.new()
	_patch.name = "SurfaceFire"
	_patch._surface_age = 0.0
	_patch._kindle(anchors, clampf(_blast_radius * .54, .72, 1.55))
	_patch.top_level = true
	_patch.position = origin
	add_child(_patch)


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


static func turbulence() -> Texture2D:
	if not _noise:
		var noise := FastNoiseLite.new()
		noise.frequency = .067
		noise.fractal_octaves = 4
		var field := noise.get_seamless_image(128, 128)
		_bake_scorch(field)
		field.generate_mipmaps()
		_noise = ImageTexture.create_from_image(field)
	return _noise


func _flame_card(size: Vector2, heat: float, density: float) -> QuadMesh:
	var material := ShaderMaterial.new()
	material.shader = FLAME
	material.set_shader_parameter("turbulence", turbulence())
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
