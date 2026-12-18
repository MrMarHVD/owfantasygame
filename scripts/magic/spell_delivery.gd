class_name SpellDelivery
extends Node3D
## A released spell lives in world space. Physics determines both the visual
## contact point and the set of bodies reached by each blast or storm pulse.

const WORLD := 1 | 2
const CHARACTERS := 4 | 8
const FIRE_SPEED := 20.0
const FIRE_RADIUS := 2.2
const STORM_RADIUS := 3.6
const STORM_DURATION := 3.0
const PULSES := 5

var _caster: CharacterSheet
var _spell: SpellDef
var _sweep: ShapeCast3D
var _direction: Vector3
var _remaining: float
var _elapsed := 0.0
var _pulses := 0


static func launch(player: CharacterBody3D, spell: SpellDef, origin: Vector3, aim_point: Vector3) -> void:
	var delivery := SpellDelivery.new()
	delivery._caster = player.get_node("CharacterSheet")
	delivery._spell = spell
	delivery.top_level = true
	delivery.position = player.global_position + Vector3.UP * 1.25
	player.get_parent().add_child(delivery)
	if spell.id == &"fireball":
		delivery._launch_fire(player, origin, aim_point)
	else:
		delivery._start_storm(origin, aim_point)


func _launch_fire(player: CharacterBody3D, origin: Vector3, aim_point: Vector3) -> void:
	var ball := SphereShape3D.new()
	ball.radius = 0.12
	_sweep = ShapeCast3D.new()
	_sweep.enabled = false
	_sweep.shape = ball
	_sweep.collision_mask = WORLD | CHARACTERS
	_sweep.add_exception(player)
	add_child(_sweep)
	# If the extended hand clipped through a wall, explode on our side.
	if _travel(origin - global_position):
		return
	_direction = origin.direction_to(aim_point)
	_remaining = _spell.cast_range
	add_child(FireballFX.projectile())
	reset_physics_interpolation()


func _travel(motion: Vector3) -> bool:
	_sweep.target_position = motion
	_sweep.force_shapecast_update()
	if not _sweep.is_colliding():
		global_position += motion
		return false
	var point := _sweep.get_collision_point(0)
	var normal := _sweep.get_collision_normal(0)
	if _sweep.get_collider(0) is CharacterBody3D:
		normal = Vector3.ZERO
	_place(FireballFX.burst(normal, FIRE_RADIUS), point)
	SpellAudio.impact(get_parent(), _spell.id, point)
	_damage(point + normal * 0.04, FIRE_RADIUS)
	queue_free()
	return true


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to, WORLD)
	query.hit_from_inside = true
	return get_world_3d().direct_space_state.intersect_ray(query)


func _start_storm(origin: Vector3, aim_point: Vector3) -> void:
	var point := origin + (aim_point - origin).limit_length(_spell.cast_range)
	var blocker := _ray(global_position, origin)
	if blocker.is_empty():
		blocker = _ray(origin, point)
	if not blocker.is_empty():
		point = blocker.position + blocker.normal * 0.05
	# A lock aims at the chest. Project onto the actual surface below it.
	var ground := _ray(point + Vector3.UP * 0.02, point + Vector3.DOWN * 80.0)
	if ground.is_empty():
		queue_free()
		return
	global_position = ground.position
	_place(IceStormFX.storm(ground.normal, STORM_RADIUS, STORM_DURATION), global_position)
	SpellAudio.impact(get_parent(), _spell.id, global_position)
	_pulse()


func _physics_process(delta: float) -> void:
	if not is_instance_valid(_caster) or _caster.get_stat(&"hp") <= 0.0:
		queue_free()
		return
	if _sweep:
		var step := minf(_remaining, FIRE_SPEED * delta)
		_remaining -= step
		if not _travel(_direction * step) and _remaining <= 0.0:
			queue_free()
		return
	_elapsed += delta
	while _pulses < PULSES and _elapsed + 0.00001 >= _pulses * STORM_DURATION / PULSES:
		_pulse()
	if _elapsed + 0.00001 >= STORM_DURATION:
		queue_free()


func _pulse() -> void:
	_pulses += 1
	_damage(global_position + Vector3.UP * 0.6, STORM_RADIUS)


func _damage(center: Vector3, radius: float) -> void:
	var area := SphereShape3D.new()
	area.radius = radius
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = area
	query.transform.origin = center
	query.collision_mask = CHARACTERS
	query.exclude = [_caster.get_parent().get_rid()]
	var seen := {}
	for hit in get_world_3d().direct_space_state.intersect_shape(query, 64):
		# Wildlife can have separate head and body colliders.
		var body := hit.collider as CharacterBody3D
		if not body or seen.has(body):
			continue
		seen[body] = true
		var target := body.get_node_or_null("Combatant") as Combatant
		if not target or not target.sheet or target.action == &"death":
			continue
		var height: float = body.strike_height if body is HerdAnimal else 1.0
		if not _ray(center, body.global_position + Vector3.UP * height).is_empty():
			continue
		if SpellRules.hit(_caster, target, _spell) and target.action != &"death":
			if _sweep:
				FireballFX.burn(target)
			else:
				IceStormFX.chill(target)


## Visual tails can outlive their damage source, but never their scene.
func _place(effect: Node3D, point: Vector3) -> void:
	effect.top_level = true
	effect.position = point
	get_parent().add_child(effect)
