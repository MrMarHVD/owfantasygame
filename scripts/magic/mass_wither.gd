class_name MassWither
extends Node
## One occupied hand sustains a fixed seal. Only entry depends on position.
## Once caught, opponents stay suspended until concentration ends.

const SPELL: SpellDef = preload("res://data/combat/mass_wither.tres")
const RADIUS := 5.0
const HALF_HEIGHT := 1.6
const INTERVAL := 0.4
const PULSES := 12
const UPKEEP := 8.0
const SCAN_INTERVAL := 0.08
const KIND := &"wither"

var center: Vector3
var victims: Array[CharacterBody3D] = []
var _source: Combatant
var _normal: Vector3
var _query := PhysicsShapeQueryParameters3D.new()
var _fx: WitherFX
var _elapsed := 0.0
var _scan_in := 0.0
var _pulses := 0
var _stopped := false


static func begin(caster: CharacterBody3D, point: Vector3) -> MassWither:
	if not is_instance_valid(caster) or not caster.is_inside_tree() \
			or caster.is_in_group("player") or not point.is_finite():
		return null
	var source := caster.get_node_or_null("Combatant") as Combatant
	if not _ready_to_cast(source) or source.sheet.get_stat(&"mana") < SPELL.costs[&"mana"]:
		return null
	var space := caster.get_world_3d().direct_space_state
	var floor_ray := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 0.8,
			point + Vector3.DOWN * 3.0, SpellDelivery.WORLD)
	var floor_hit := space.intersect_ray(floor_ray)
	if floor_hit.is_empty() or floor_hit.normal.y < 0.75:
		return null
	if not _reachable(caster, floor_hit.position):
		return null
	var field := MassWither.new()
	field.name = "MassWither"
	field._source = source
	field.center = floor_hit.position
	field._normal = floor_hit.normal
	var cylinder := CylinderShape3D.new()
	cylinder.radius = RADIUS
	cylinder.height = 2.0 * HALF_HEIGHT
	field._query.shape = cylinder
	field._query.transform = Transform3D(Basis(Quaternion(Vector3.UP, field._normal)), field.center)
	field._query.collision_mask = SpellDelivery.CHARACTERS
	field._query.exclude = [caster.get_rid()]
	caster.add_child(field)
	field._fx = WitherFX.new()
	caster.get_parent().add_child(field._fx)
	field._fx.setup(field.center, RADIUS, field._normal)
	return field


static func _ready_to_cast(source: Combatant) -> bool:
	return is_instance_valid(source) and source.action == &"ready" and source.sheet \
			and source.sheet.get_stat(&"hp") > 0.0 and not source.sheet.tags.has_tag(&"state.silenced")


static func _reachable(caster: CharacterBody3D, focus: Vector3) -> bool:
	if caster.is_queued_for_deletion() or caster.global_position.distance_to(focus) > SPELL.cast_range:
		return false
	var ray := PhysicsRayQueryParameters3D.create(caster.global_position + Vector3.UP * 1.4,
			focus + Vector3.UP * 0.8, SpellDelivery.WORLD)
	ray.hit_from_inside = true
	return caster.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func charge() -> float:
	return minf(_elapsed / SPELL.cast_time, 1.0)


func advance(delta: float, origin: Vector3) -> bool:
	if _stopped:
		return false
	if not _ready_to_cast(_source) or not _reachable(get_parent(), center):
		stop()
		return false
	var charging := _elapsed + 0.000001 < SPELL.cast_time
	_elapsed += delta
	if _elapsed + 0.000001 >= SPELL.cast_time:
		if charging and not _pay(SPELL.costs[&"mana"]):
			stop()
			return false
		# Prune fallen or despawned actors before either damage or the visual update.
		for i in range(victims.size() - 1, -1, -1):
			if not is_instance_valid(victims[i]) or not _hostile(victims[i]):
				_release(i)
		_scan_in -= delta
		if _scan_in <= 0.0:
			_scan_in = SCAN_INTERVAL
			_capture()
		while _elapsed + 0.000001 >= SPELL.cast_time + (_pulses + 1) * INTERVAL:
			if not _pay(UPKEEP):
				stop()
				return false
			_pulse()
			_pulses += 1
			if _pulses == PULSES:
				stop()
				return false
	_fx.update_field(delta, origin, charge(), victims)
	return true


func _pay(amount: float) -> bool:
	if _source.sheet.get_stat(&"mana") < amount:
		return false
	_source.sheet.stats.add_to_base_value(&"mana", -amount)
	return true


func _hostile(body: CharacterBody3D) -> bool:
	if not is_instance_valid(body) or not body.is_inside_tree() or body.is_queued_for_deletion():
		return false
	var target := body.get_node_or_null("Combatant") as Combatant
	return target and target.sheet and target.action != &"death" and _source.can_harm(target)


func _capture() -> void:
	var space := (get_parent() as CharacterBody3D).get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(center + Vector3.UP * 0.8, center, SpellDelivery.WORLD)
	ray.hit_from_inside = true
	var limit := 64
	var hits := space.intersect_shape(_query, limit)
	while hits.size() == limit:
		limit *= 2
		hits = space.intersect_shape(_query, limit)
	for hit in hits:
		var body := hit.collider as CharacterBody3D
		if not _hostile(body) or victims.has(body):
			continue
		# Check feet against the tilted circle, not the outer edge of a capsule.
		var offset := body.global_position - center
		if absf(offset.dot(_normal)) > HALF_HEIGHT or offset.slide(_normal).length_squared() > RADIUS * RADIUS:
			continue
		ray.to = body.global_position + Vector3.UP * 0.8
		if not ray.from.is_equal_approx(ray.to) and not space.intersect_ray(ray).is_empty():
			continue
		if SpellRules.warded(_source.sheet, body.get_node("Combatant")):
			continue
		if OcoptonHold.apply(body, self, KIND, INTERVAL * PULSES + 0.3):
			victims.append(body)


func _pulse() -> void:
	_fx.pulse()
	for i in range(victims.size() - 1, -1, -1):
		var body := victims[i]
		var target := body.get_node("Combatant") as Combatant
		if SpellRules.hit(_source.sheet, target, SPELL) and target.action == &"death":
			WitherDust.dissolve(body)
			_release(i)


func _release(index: int) -> void:
	var body := victims[index]
	victims.remove_at(index)
	if is_instance_valid(body):
		OcoptonHold.release(body, self, KIND)


func _exit_tree() -> void:
	_clear()


func stop() -> void:
	_clear()
	queue_free()


func _clear() -> void:
	if _stopped:
		return
	_stopped = true
	while not victims.is_empty():
		_release(victims.size() - 1)
	if is_instance_valid(_fx) and _fx.is_inside_tree():
		_fx.finish()
