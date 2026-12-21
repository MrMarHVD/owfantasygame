class_name LightningBolt
extends Node3D
## A sustained discharge. Both casters supply the posed palm and current aim
## every physics tick. The same first contact drives the arc and all damage.

const ID := &"lightning_bolt"
const INTERVAL := 0.25
const WORLD := 1 | 2
const CHARACTERS := 4 | 8

var _caster: CharacterBody3D
var _source: Combatant
var _spell: SpellDef
var _fx := LightningBoltFX.new()
var _ray := PhysicsRayQueryParameters3D.new()
var _elapsed := 0.0
var _pulses := 0


## The caller has already paid for the first pulse on completing the windup.
static func begin(caster: CharacterBody3D, spell: SpellDef) -> LightningBolt:
	var bolt := LightningBolt.new()
	bolt.name = "LightningBolt"
	bolt._caster = caster
	bolt._source = caster.get_node("Combatant")
	bolt._spell = spell
	bolt._ray.exclude = [caster.get_rid()]
	bolt._ray.hit_from_inside = true
	bolt.top_level = true
	caster.add_child(bolt)
	bolt.add_child(bolt._fx)
	SpellAudio.lightning_start(caster)
	return bolt


func stop() -> void:
	if is_queued_for_deletion():
		return
	hide()
	SpellAudio.lightning_stop(_caster)
	queue_free()


func advance(delta: float, origin: Vector3, aim_point: Vector3) -> bool:
	if is_queued_for_deletion() or _source.action != &"ready" or _source.sheet.tags.has_tag(&"state.silenced") \
			or _source.sheet.get_stat(&"hp") <= 0.0 or not aim_point.is_finite():
		stop()
		return false
	# A fully extended palm can be on the wrong side of a thin wall.
	var chest := _caster.global_position + Vector3.UP * 1.25
	var hit := _trace(chest, origin, WORLD)
	var end := origin + origin.direction_to(aim_point) * _spell.cast_range
	if hit.is_empty():
		hit = _trace(origin, end, WORLD | CHARACTERS)
	else:
		origin = chest
	if not hit.is_empty():
		end = hit.position
	_elapsed += delta
	while _elapsed + 0.000001 >= _pulses * INTERVAL:
		if _pulses > 0 and not SpellRules.pay(_source.sheet, _spell):
			stop()
			return false
		_pulses += 1
		if not hit.is_empty():
			SpellAudio.impact(_caster.get_parent(), ID, end)
		if hit.get("collider") is CharacterBody3D:
			_strike(hit.collider, end, origin.direction_to(end))
	_fx.update_arc(origin, end, not hit.is_empty())
	return true


func _trace(start: Vector3, end: Vector3, mask: int) -> Dictionary:
	if start.is_equal_approx(end):
		return {}
	_ray.from = start
	_ray.to = end
	_ray.collision_mask = mask
	return get_world_3d().direct_space_state.intersect_ray(_ray)


func _strike(body: CharacterBody3D, contact: Vector3, direction: Vector3) -> void:
	var target := body.get_node_or_null("Combatant") as Combatant
	if not target or not _source.can_harm(target) or (_source.faction == &"" and body.is_in_group("player_allies")):
		return
	if not SpellRules.hit(_source.sheet, target, _spell):
		return
	if target.action != &"death":
		ElectrocutionFX.apply(body, target.sheet, contact)
		target.projectile_hit.emit(_caster, direction)
