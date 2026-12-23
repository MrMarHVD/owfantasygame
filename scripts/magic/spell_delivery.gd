class_name SpellDelivery
extends Node3D
## A released spell lives in world space. Physics determines both the visual
## contact point and the set of bodies reached by each blast or storm pulse.

const ExplosionFX := preload("res://scripts/magic/explosion_fx.gd")
const Impulse := preload("res://scripts/combat/body_impulse.gd")

## Spells with standalone delivery logic provide their own hand and launch methods.
const LEARNED := {
	&"brace": preload("res://scripts/magic/brace.gd"),
	&"mend": preload("res://scripts/magic/mend.gd"),
	&"spark_lance": preload("res://scripts/magic/spark_lance.gd"),
	&"rally": preload("res://scripts/magic/rally.gd"),
	&"hush": preload("res://scripts/magic/hush.gd"),
	&"second_sight": preload("res://scripts/magic/second_sight.gd"),
}

const WORLD := 1 | 2
const CHARACTERS := 4 | 8
const FIRE_SPEED := 20.0
const FIRE_RADIUS := 2.2
const EXPLOSION_SPEED := 25.0
const EXPLOSION_RADIUS := 3.4
const STORM_RADIUS := 3.6
const STORM_DURATION := 3.0
const PULSES := 5
const IN_FLIGHT := &"incoming_spells"

var _caster: CharacterSheet
var _spell: SpellDef
var _sweep: ShapeCast3D
var _speed: float
var _radius: float
var _direction: Vector3
var _remaining: float
var _elapsed := 0.0
var _pulses := 0


static func hand(id: StringName) -> Node3D:
	if id == LightningBolt.ID:
		return LightningBoltFX.hand()
	if id == &"explosion":
		return ExplosionFX.hand()
	if id == &"fireball":
		return FireballFX.hand()
	if id == &"ice_storm":
		return IceStormFX.hand()
	return LEARNED[id].hand()


static func launch(player: CharacterBody3D, spell: SpellDef, origin: Vector3, aim_point: Vector3) -> void:
	if LEARNED.has(spell.id):
		LEARNED[spell.id].launch(player, spell, origin, aim_point)
		return
	if spell.id not in SpellRules.STARTERS and spell.id != &"explosion":
		return
	var delivery := SpellDelivery.new()
	delivery._caster = player.get_node("CharacterSheet")
	delivery._spell = spell
	delivery.top_level = true
	delivery.position = player.global_position + Vector3.UP * 1.25
	player.get_parent().add_child(delivery)
	delivery.add_to_group(IN_FLIGHT)
	if spell.id == &"ice_storm":
		delivery._start_storm(player.global_position, origin, aim_point)
	else:
		delivery._launch_projectile(player, origin, aim_point)


## Read the actual flight path or storm footprint, including spells cast
## before a defender turned to face their source.
func threatens(body: CharacterBody3D) -> bool:
	if is_queued_for_deletion() or not is_instance_valid(_caster) or not _caster.is_inside_tree():
		return false
	if _caster.get_parent() == body or _caster.get_stat(&"hp") <= 0.0:
		return false
	var attacker := _caster.get_parent().get_node_or_null("Combatant") as Combatant
	if attacker and not attacker.can_harm(body.get_node("Combatant")):
		return false
	var chest := body.global_position + Vector3.UP * 1.2
	if not _sweep:
		var center := global_position + Vector3.UP * .6
		return _pulses < PULSES and center.distance_to(chest) <= STORM_RADIUS and _ray(center, chest).is_empty()
	var distance := (chest - global_position).dot(_direction)
	if distance <= 0.0 or distance > minf(_remaining, _speed * .75):
		return false
	var closest := global_position + _direction * distance
	return closest.distance_to(chest) <= _radius and _ray(global_position, chest).is_empty()


func _launch_projectile(player: CharacterBody3D, origin: Vector3, aim_point: Vector3) -> void:
	var explosive := _spell.id == &"explosion"
	_speed = EXPLOSION_SPEED if explosive else FIRE_SPEED
	_radius = EXPLOSION_RADIUS if explosive else FIRE_RADIUS
	_direction = origin.direction_to(aim_point)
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
	_remaining = _spell.cast_range
	add_child(ExplosionFX.projectile() if explosive else FireballFX.projectile())
	reset_physics_interpolation()


func _travel(motion: Vector3) -> bool:
	_sweep.target_position = motion
	_sweep.force_shapecast_update()
	if not _sweep.is_colliding():
		global_position += motion
		return false
	var point := _sweep.get_collision_point(0)
	var normal := _sweep.get_collision_normal(0)
	var collider := _sweep.get_collider(0) as CollisionObject3D
	if collider is CharacterBody3D:
		normal = Vector3.ZERO
	# Resolve exposed targets before the blast can breach their cover.
	_damage(point + normal * .04, _radius, collider)
	if _spell.id == &"explosion":
		WorldImpact.explode(get_parent(), point, _radius, false, _caster.get_parent(), normal, collider)
	else:
		WorldImpact.fire(get_parent(), point, _caster.get_parent(), normal)
	queue_free()
	return true


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to, WORLD)
	query.hit_from_inside = true
	return get_world_3d().direct_space_state.intersect_ray(query)


## The range is measured from the caster's feet to the centre on the ground.
## Casting from an extended hand or over a ledge must not increase it.
func _storm_ground(feet: Vector3, start: Vector3, point: Vector3) -> Dictionary:
	var ground := {}
	var near := start
	var far := point
	# Try the intended spot first. Only a change in elevation needs a
	# search back along the unobstructed line for a reachable surface.
	for i in 12:
		var probe := far if i == 0 else near.lerp(far, 0.5)
		var below := probe
		below.y = feet.y - _spell.cast_range - 0.02
		var hit := _ray(probe + Vector3.UP * 0.02, below)
		if hit.is_empty() or feet.distance_to(hit.position) > _spell.cast_range:
			far = probe
		elif i == 0:
			return hit
		else:
			near = probe
			ground = hit
	return ground


func _start_storm(feet: Vector3, origin: Vector3, aim_point: Vector3) -> void:
	# Limit horizontal reach before projecting onto terrain. A chest-height
	# lock and a ground-level reticle should reach equally far on flat land.
	var point := aim_point
	var offset := aim_point - global_position
	var distance := maxf(Vector2(offset.x, offset.z).length(), absf(offset.y))
	if distance > _spell.cast_range:
		point = global_position + offset * (_spell.cast_range / distance)
	var blocker := _ray(global_position, origin)
	if blocker.is_empty():
		blocker = _ray(origin, point)
	else:
		origin = global_position
	if not blocker.is_empty():
		point = blocker.position + blocker.normal * 0.05
	var ground := _storm_ground(feet, origin, point)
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
		var step := minf(_remaining, _speed * delta)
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
	WorldImpact.extinguish(self, global_position, STORM_RADIUS)
	_damage(global_position + Vector3.UP * 0.6, STORM_RADIUS)


func _damage(center: Vector3, radius: float, direct: CollisionObject3D = null) -> void:
	var area := SphereShape3D.new()
	area.radius = radius
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = area
	query.transform.origin = center
	query.collision_mask = CHARACTERS
	query.exclude = [_caster.get_parent().get_rid()]
	var attacker := _caster.get_parent().get_node_or_null("Combatant") as Combatant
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
		if attacker and not attacker.can_harm(target):
			continue
		var height: float = body.strike_height if body is HerdAnimal else 1.0
		var chest := body.global_position + Vector3.UP * height
		if body != direct and not _ray(center, chest).is_empty():
			continue
		if _spell.id == &"explosion":
			_concussion(target, body, chest - center, body == direct)
		elif SpellRules.hit(_caster, target, _spell) and target.action != &"death":
			if _sweep:
				target.projectile_hit.emit(_caster.get_parent(), _direction)
				FireballFX.burn(target)
			else:
				IceStormFX.chill(target)


## Direct strikes take full force even on a large creature's extremities.
## Pressure falls smoothly to zero at the rim. Move through the normal
## collision solver so the shove stops against surviving walls.
func _concussion(target: Combatant, body: CharacterBody3D, offset: Vector3, direct: bool) -> void:
	var strength := 1.0 if direct else 1.0 - smoothstep(.45, _radius, offset.length())
	if not SpellRules.hit(_caster, target, _spell, strength) or target.action == &"death":
		return
	var direction := offset.slide(Vector3.UP)
	if direction.is_zero_approx():
		direction = _direction.slide(Vector3.UP)
	direction = direction.normalized()
	target.projectile_hit.emit(_caster.get_parent(), direction)
	if not body is RedDragon and not direction.is_zero_approx():
		Impulse.push(body, target, direction * (2.65 * strength))


## Visual tails can outlive their damage source, but never their scene.
func _place(effect: Node3D, point: Vector3) -> void:
	effect.top_level = true
	effect.position = point
	get_parent().add_child(effect)
