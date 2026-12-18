class_name DragonFire
extends Node3D
## Mouth, direction and hit positions are in world space. Both the volume
## and the damage cone stop at the first solid surface under the centre ray.

const RANGE := 23.0
const SPEED := 68.0
const PULSE := 0.25
const NOZZLE := 0.22
const OPENING := 0.14
const VOLUME := preload("res://assets/shaders/dragon_fire.gdshader")
const BURN := preload("res://data/effects/burning.tres")

static var _eddies: ImageTexture3D
var _dragon: CharacterBody3D
var _caster: Combatant
var _breath := SpellDef.new()
var _jet := MeshInstance3D.new()
var _material := ShaderMaterial.new()
var _throat := OmniLight3D.new()
var _glow := OmniLight3D.new()
var _cinders := CPUParticles3D.new()
var _area := PhysicsShapeQueryParameters3D.new()
var _ray := PhysicsRayQueryParameters3D.new()
var _time := 0.0
var _front := 0.0
var _power := 0.0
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
	for light in [_throat, _glow]:
		light.light_color = Color("ff8b35")
		light.visible = false
		add_child(light)
	_throat.omni_range = 5.0
	_glow.omni_range = 9.0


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
	var shell := CylinderMesh.new()
	shell.height = 2.0
	shell.top_radius = 1.0
	shell.bottom_radius = 1.0
	shell.radial_segments = 24
	shell.rings = 0
	_jet.mesh = shell
	_jet.material_override = _material
	_jet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var bound := (NOZZLE + OPENING * RANGE) * 1.5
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


func advance(delta: float, mouth: Vector3, direction: Vector3, strength: float) -> void:
	_cooldown -= delta
	if strength <= 0.0 or direction.is_zero_approx():
		_front = 0.0
		_tick = 0.0
		if _power > 0.0:
			_cinders.emitting = false
			_illuminate(delta, move_toward(_power, 0.0, delta * 6.0))
		return

	var old_front := _front
	_front = minf(RANGE, _front + SPEED * delta)
	var axis := direction.normalized()
	var hit := _solid(mouth, mouth + axis * _front)
	var reach := _front if hit.is_empty() else mouth.distance_to(hit.position)
	var end := mouth + axis * reach
	var base := Vector3.RIGHT if absf(axis.y) > 0.99 else Vector3.UP
	var side := base.cross(axis).normalized()
	var frame := Basis(side, axis, side.cross(axis))
	_jet.transform = Transform3D(frame, mouth)
	_material.set_shader_parameter("reach", reach)
	_throat.position = mouth + axis * minf(reach * 0.5, 0.52)
	_glow.position = mouth + axis * reach * 0.82
	_illuminate(delta, clampf(strength, 0.0, 1.0) if reach > 0.01 else 0.0)
	_cinders.emitting = _power > 0.22 and reach > 1.0
	_cinders.position = end - 0.24 * axis
	_cinders.direction = axis if hit.is_empty() else hit.normal
	if not hit.is_empty() and reach > 0.01 and _power > 0.22 and _cooldown <= 0.0:
		_impact(end, hit.normal, reach)

	_tick += delta
	while _tick + 0.000001 >= PULSE:
		_tick -= PULSE
		if _power > 0.22:
			_damage(mouth, frame, minf(reach, old_front + SPEED * (delta - _tick)))


func _illuminate(delta: float, power: float) -> void:
	_time += delta
	_power = power
	_jet.visible = power > 0.0
	_throat.visible = _jet.visible
	_glow.visible = _jet.visible
	_material.set_shader_parameter("age", _time)
	_material.set_shader_parameter("power", power)
	var flicker := power * (1.0 + 0.11 * sin(23 * _time) + 0.068 * sin(44 * _time))
	_throat.light_energy = 5.5 * flicker
	_glow.light_energy = 13.0 * flicker


func _impact(point: Vector3, normal: Vector3, reach: float) -> void:
	# Scorch only fresh ground or a spot held in the flame for a full second.
	if _cooldown > -0.8 and point.distance_squared_to(_last_mark) < 2.25:
		return
	_cooldown = 0.4
	_last_mark = point
	var effect := FireballFX.burst(normal, clampf(reach * OPENING, 1.25, 2.8))
	effect.top_level = true
	effect.position = point
	_dragon.get_parent().add_child(effect)


func _solid(from: Vector3, to: Vector3) -> Dictionary:
	_ray.from = from
	_ray.to = to
	return get_world_3d().direct_space_state.intersect_ray(_ray)


func _damage(mouth: Vector3, frame: Basis, reach: float) -> void:
	if reach <= 0.01:
		return
	var radius := NOZZLE + reach * OPENING
	_area.shape.size = Vector3(radius * 2, reach, radius * 2)
	_area.transform = Transform3D(frame, mouth + frame.y * (reach * 0.5))
	var seen := {}
	for hit in get_world_3d().direct_space_state.intersect_shape(_area, 128):
		var body := hit.collider as CharacterBody3D
		if not body or seen.has(body):
			continue
		seen[body] = true
		var foe := body.get_node_or_null("Combatant") as Combatant
		if not foe or not foe.sheet or foe.action == &"death":
			continue
		if body.is_in_group("player") and body.get("creative_mode") == true:
			continue
		if not (body is HerdAnimal or _caster.can_harm(foe)):
			continue
		var height: float = body.strike_height if body is HerdAnimal else 1.0
		var point := body.global_position + Vector3.UP * height
		var along := frame.y.dot(point - mouth)
		if along < 0.0 or along > reach:
			continue
		# A shoulder can graze the jet even with the chest outside the core.
		var width := (NOZZLE + along * OPENING) * lerpf(0.53, 1.0, _power) + 0.3
		if point.distance_squared_to(mouth + frame.y * along) > width * width:
			continue
		if not _solid(mouth, point).is_empty():
			continue
		if SpellRules.hit(_caster.sheet, foe, _breath) and foe.action != &"death":
			foe.projectile_hit.emit(_dragon, frame.y)
			FireballFX.burn(foe)
