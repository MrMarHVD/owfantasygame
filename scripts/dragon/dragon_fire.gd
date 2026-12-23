class_name DragonFire
extends Node3D
## Mouth, direction and hit positions are in world space. Both the volume
## and the damage cone stop at the first solid surface under the centre ray.

const RANGE := 92.0
const SPEED := 112.0
const PULSE := 0.25
const NOZZLE := 0.22
const OPENING := 0.09
const VOLUME := preload("res://assets/shaders/dragon_fire.gdshader")
const WAKE := preload("res://assets/shaders/dragon_wake.gdshader")
const BURN := preload("res://data/effects/burning.tres")

static var _eddies: ImageTexture3D
var _dragon: CharacterBody3D
var _caster: Combatant
var _breath := SpellDef.new()
var _jet := MeshInstance3D.new()
var _material := ShaderMaterial.new()
var _throat := OmniLight3D.new()
var _near_jet := OmniLight3D.new()
var _mid := OmniLight3D.new()
var _far_jet := OmniLight3D.new()
var _glow := OmniLight3D.new()
var _cinders := CPUParticles3D.new()
var _wake := CPUParticles3D.new()
var _area := PhysicsShapeQueryParameters3D.new()
var _ray := PhysicsRayQueryParameters3D.new()
var _time := 0.0
var _front := 0.0
var _reach := 0.0
var _power := 0.0
var _pressure := 0.0
var _last_tip := Vector3.ZERO
var _tick := 0.0
var _cooldown := 0.0
var _last_mark := Vector3.INF


func setup(owner_body: CharacterBody3D) -> void:
	_dragon = owner_body
	_caster = owner_body.get_node("Combatant")
	top_level = true
	global_transform = Transform3D.IDENTITY
	# Area pulses use normal spell attribution and the shared burn effect.
	# Repeated projectile reactions would stagger enemies for the whole cast.
	var damage := StatModifier.new()
	damage.stat_id = &"hp"
	damage.value = -100.0
	var pulse := EffectDef.new()
	pulse.duration_policy = EffectDef.DurationPolicy.INSTANT
	pulse.base_changes = [damage]
	_breath.id = &"dragon_fire"
	_breath.targeting = SpellDef.Targeting.AREA
	_breath.target_effects = [pulse, BURN]
	_ray.collision_mask = SpellDelivery.WORLD
	_ray.hit_from_inside = true
	_ray.exclude = [_dragon.get_rid()]
	_area.collision_mask = SpellDelivery.CHARACTERS
	_area.exclude = _ray.exclude
	_area.shape = BoxShape3D.new()
	_build_volume()
	_build_sparks()
	_build_wake()
	for light in [_throat, _near_jet, _mid, _far_jet, _glow]:
		light.light_color = Color("ff8b35")
		light.visible = false
		add_child(light)
	_throat.omni_range = 5.0
	_mid.light_color = Color("ffb658")
	_near_jet.light_color = _mid.light_color


func _build_volume() -> void:
	if not _eddies:
		const SIZE := 48
		var noise := FastNoiseLite.new()
		noise.frequency = 0.14
		noise.fractal_octaves = 3
		var field := noise.get_seamless_image_3d(SIZE, SIZE, SIZE)
		_eddies = ImageTexture3D.new()
		_eddies.create(field[0].get_format(), SIZE, SIZE, SIZE, false, field)
	_material.shader = VOLUME
	_material.set_shader_parameter("eddies", _eddies)
	_material.set_shader_parameter("opening", OPENING)
	_material.set_shader_parameter("nozzle", NOZZLE)
	_material.set_shader_parameter("max_reach", RANGE)
	var shell := CylinderMesh.new()
	shell.height = 2.0
	shell.top_radius = 1.0
	shell.bottom_radius = 1.0
	shell.radial_segments = 24
	shell.rings = 0
	_jet.mesh = shell
	_jet.material_override = _material
	_jet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var bound := (NOZZLE + OPENING * RANGE) * 1.8
	_jet.custom_aabb = AABB(Vector3(-bound, 0, -bound), Vector3(2 * bound, RANGE, 2 * bound))
	_jet.visible = false
	add_child(_jet)


func _build_sparks() -> void:
	var hot := StandardMaterial3D.new()
	hot.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hot.vertex_color_use_as_albedo = true
	hot.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hot.albedo_color = Color(7.0, 2.6, 0.29)
	var spark := SphereMesh.new()
	spark.radial_segments = 5
	spark.rings = 2
	spark.radius = 0.018
	spark.height = 0.16
	spark.material = hot
	_cinders.mesh = spark
	_cinders.emitting = false
	_cinders.amount = 112
	_cinders.lifetime = 0.71
	_cinders.lifetime_randomness = 0.55
	_cinders.initial_velocity_min = 2.5
	_cinders.initial_velocity_max = 11.0
	_cinders.scale_amount_min = 0.25
	_cinders.damping_min = 2.0
	_cinders.damping_max = 4.0
	_cinders.gravity = Vector3.DOWN * 3.0
	_cinders.spread = 68
	_cinders.particle_flag_align_y = true
	_cinders.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var fade := Gradient.new()
	fade.colors = PackedColorArray([Color.WHITE, Color(1, .23, .04, 0)])
	_cinders.color_ramp = fade
	add_child(_cinders)


## Spawn smoke within the jet, then let it rise and disperse independently
## in world space as the muzzle pans past or the dragon flies overhead.
func _build_wake() -> void:
	var smoke := ShaderMaterial.new()
	smoke.shader = WAKE
	smoke.set_shader_parameter("eddies", _eddies)
	var card := QuadMesh.new()
	card.material = smoke
	_wake.mesh = card
	_wake.emitting = false
	_wake.local_coords = false
	_wake.draw_order = CPUParticles3D.DRAW_ORDER_VIEW_DEPTH
	_wake.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_wake.amount = 48
	_wake.lifetime = 2.45
	_wake.lifetime_randomness = .36
	_wake.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_wake.spread = 48
	_wake.damping_min = 1.2
	_wake.damping_max = 2.7
	_wake.gravity = Vector3(.43, 3.8, .17)
	_wake.color_initial_ramp = Gradient.new()
	var fade := Gradient.new()
	fade.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
	_wake.color_ramp = fade
	add_child(_wake)


func advance(delta: float, mouth: Vector3, direction: Vector3, strength: float) -> void:
	_cooldown -= delta
	if strength <= 0.0 or direction.is_zero_approx():
		_front = 0.0
		_tick = 0.0
		_power = 0.0
		_cinders.emitting = false
		_wake.emitting = false
		if _pressure > 0.0:
			_illuminate(delta)
		return

	var old_front := _front
	_front = minf(RANGE, _front + SPEED * delta)
	var axis := direction.normalized()
	var hit := _solid(mouth, mouth + axis * _front)
	_reach = _front if hit.is_empty() else mouth.distance_to(hit.position)
	var end := mouth + axis * _reach
	var base := Vector3.RIGHT if absf(axis.y) > 0.99 else Vector3.UP
	var side := base.cross(axis).normalized()
	var frame := Basis(side, axis, side.cross(axis))
	_jet.transform = Transform3D(frame, mouth)
	_material.set_shader_parameter("reach", _reach)
	_material.set_shader_parameter("contact", 0.0 if hit.is_empty() else 1.0)
	_power = clampf(strength, 0.0, 1.0) if _reach > 0.01 else 0.0
	# The oldest gas trails a sweep of the jaw. Keep the deflection inside
	# the damaging cone, including during fast banking turns.
	var radius := NOZZLE + _reach * OPENING
	_last_tip = end if old_front == 0.0 else _last_tip.lerp(end, 1.0 - exp(-delta * 7.5))
	var drift := (_last_tip - end + Vector3.UP * radius * .15).slide(axis).limit_length(radius * .34)
	_material.set_shader_parameter("drift", Vector2(drift.dot(frame.x), drift.dot(frame.z)))
	_throat.position = mouth + axis * minf(_reach * 0.5, 0.52)
	# Fill the gaps in a long cast with two unshadowed lights. Keep
	# the last light close to the contact point even at full reach.
	_near_jet.position = mouth + axis * _reach * .21 + drift * .044
	_mid.position = mouth + axis * _reach * .46 + drift * .212
	_far_jet.position = mouth + axis * _reach * .70 + drift * .49
	_glow.position = mouth + axis * _reach * .94 + drift * .884
	var span := maxf(8.5, _reach * .175)
	_near_jet.omni_range = span
	_mid.omni_range = span
	_far_jet.omni_range = span
	_glow.omni_range = maxf(9.0, span)
	_illuminate(delta)

	_shed_particles(mouth, frame, drift, hit)
	if not hit.is_empty() and _reach > 0.01 and _power > 0.22 and _cooldown <= 0.0:
		_impact(end, hit.normal, _reach)

	_tick += delta
	while _tick + 0.000001 >= PULSE:
		_tick -= PULSE
		if _power > 0.22:
			_damage(mouth, frame, minf(_reach, old_front + SPEED * (delta - _tick)), drift)


func _shed_particles(mouth: Vector3, frame: Basis, drift: Vector3, hit: Dictionary) -> void:
	_cinders.emitting = _power > .22 and _reach > 1.0
	_wake.emitting = _cinders.emitting
	if not _wake.emitting:
		return
	var radius := NOZZLE + _reach * OPENING
	var axis := frame.y
	# Spread a fixed particle budget along the plume. Once emitted, smoke
	# drifts in world space independently of subsequent turns.
	_wake.transform = Transform3D(frame, mouth + axis * _reach * .62 + drift * .38)
	_wake.emission_box_extents = Vector3(radius * .32, _reach * .27, radius * .32)
	_wake.direction = (axis + Vector3.UP * .38).normalized() * frame
	_wake.initial_velocity_min = minf(_reach * .12, 4.0)
	_wake.initial_velocity_max = minf(_reach * .38, 13.0)
	_wake.scale_amount_min = radius * .60
	_wake.scale_amount_max = radius * 1.31
	_cinders.position = mouth + axis * (_reach - .24) + (drift if hit.is_empty() else Vector3.ZERO)
	_cinders.direction = axis if hit.is_empty() else hit.normal


## Pressure falls behind the closing jaw. Let the last hot gas travel
## away from the mouth before extinguishing the light near the impact.
func _illuminate(delta: float) -> void:
	_time += delta
	_pressure = maxf(_power, _pressure - delta * 1.55)
	_jet.visible = _pressure > .01 and _reach > .01
	_throat.visible = _power > .01
	_mid.visible = _jet.visible and _reach > 6.0
	var extension := smoothstep(24.0, 48.0, _reach)
	_near_jet.visible = _jet.visible and extension > 0.0
	_far_jet.visible = _near_jet.visible
	_glow.visible = _jet.visible and _reach > 0.2
	_material.set_shader_parameter("age", _time)
	_material.set_shader_parameter("power", _pressure)
	_material.set_shader_parameter("tail", 0.0 if _power >= _pressure else 1.0 - _pressure)
	var flicker := 1.0 + 0.11 * sin(23 * _time) + 0.068 * sin(44 * _time)
	_throat.light_energy = 5.5 * _power * flicker
	_mid.light_energy = 10.0 * _pressure * _pressure * (1.0 + .13 * sin(25 * _time - .9))
	_near_jet.light_energy = 9.0 * extension * _pressure * _power * flicker
	_far_jet.light_energy = 11.0 * extension * _pressure * (1.0 + .12 * sin(23 * _time - 1.9))
	_glow.light_energy = 13.0 * _pressure * flicker


func _impact(point: Vector3, normal: Vector3, reach: float) -> void:
	# Scorch only fresh ground or a spot held in the flame for a full second.
	if _cooldown > -0.8 and point.distance_squared_to(_last_mark) < 2.25:
		return
	_cooldown = 0.4
	_last_mark = point
	var radius := clampf(reach * OPENING, 1.25, 2.8)
	WorldImpact.ignite(_dragon.get_parent(), point, radius, 5.0, _dragon)
	var effect := FireballFX.burst(normal, radius)
	effect.top_level = true
	effect.position = point
	_dragon.get_parent().add_child(effect)


func _solid(from: Vector3, to: Vector3) -> Dictionary:
	_ray.from = from
	_ray.to = to
	return get_world_3d().direct_space_state.intersect_ray(_ray)


func _damage(mouth: Vector3, frame: Basis, reach: float, drift: Vector3) -> void:
	if reach <= 0.01:
		return
	var radius := NOZZLE + reach * OPENING + drift.length() + 0.3
	_area.shape.size = Vector3(radius * 2, reach, radius * 2)
	_area.transform = Transform3D(frame, mouth + frame.y * (reach * 0.5))
	var seen := {}
	for hit in get_world_3d().direct_space_state.intersect_shape(_area, 128):
		var body := hit.collider as CharacterBody3D
		if not body or seen.has(body):
			continue
		seen[body] = true
		if not RedDragon.can_attack(body):
			continue
		var foe := body.get_node("Combatant") as Combatant
		var point := RedDragon.vital_point(body)
		var along := frame.y.dot(point - mouth)
		if along < 0.0 or along > reach:
			continue
		# A shoulder can graze the jet even with the chest outside the core.
		var width := (NOZZLE + along * OPENING) * lerpf(0.53, 1.0, _power) + 0.3
		# Match the quadratic bend of the visible gas during a banking pass.
		var s := along / _reach
		if point.distance_squared_to(mouth + frame.y * along + drift * s * s) > width * width:
			continue
		if not _solid(mouth, point).is_empty():
			continue
		if SpellRules.hit(_caster.sheet, foe, _breath) and foe.action != &"death":
			foe.projectile_hit.emit(_dragon, frame.y)
			FireballFX.burn(foe)
