class_name AptyneSiphon
extends RefCounted
## Aptyne-only channel. The caster stays exposed and loses its link as
## soon as either combatant dies, cover intervenes or the victim escapes.

const RANGE := 6.0
const COOLDOWN := 11.0
const WINDUP := 0.45
const COST := 24.0
const INTERVAL := 0.2
const PULSES := 13
const DRAIN := 20.0
const MEDALLION := Vector3(0, 1.55, 0.2173)

var active := false
var _caster: Aptyne
var _source: Combatant
var _target: Combatant
var _rig: Skeleton3D
var _chest := -1
var _fx: AptyneSiphonFX
var _ray := PhysicsRayQueryParameters3D.new()
var _elapsed := 0.0
var _pulses := 0


func begin(caster: Aptyne, target: Combatant) -> bool:
	if active or not is_instance_valid(caster) or not is_instance_valid(target):
		return false
	_caster = caster
	_source = caster.get_node_or_null("Combatant") as Combatant
	_target = target
	if not _source or not _source.sheet or _source.sheet.get_stat(&"mana") < COST:
		return false
	_rig = target.get_parent().get_node_or_null("Model/Skeleton3D") as Skeleton3D
	_chest = _rig.find_bone("UpperChest") if _rig else -1
	_ray.collision_mask = 1 | 2 | 4 | 8
	_ray.exclude = [_caster.get_rid()]
	_ray.hit_from_inside = true
	if not _connected():
		return false
	_fx = AptyneSiphonFX.new()
	caster.add_child(_fx)
	_elapsed = 0.0
	_pulses = 0
	active = true
	return true


func charge() -> float:
	return minf(_elapsed / WINDUP, 1.0) if active else 0.0


func cancel() -> void:
	if active and is_instance_valid(_fx):
		_fx.finish()
	active = false


func _connected() -> bool:
	if not is_instance_valid(_caster) or not _caster.is_inside_tree() or _caster.is_queued_for_deletion():
		return false
	if not is_instance_valid(_target) or not _target.is_inside_tree() or not _target.sheet:
		return false
	if _source.action != &"ready" or _source.sheet.tags.has_tag(&"state.silenced"):
		return false
	if _target.action == &"death" or not _source.can_harm(_target):
		return false
	var victim := _target.get_parent() as Node3D
	if not victim or victim.is_queued_for_deletion():
		return false
	if victim.global_position.distance_squared_to(_caster.global_position) > RANGE * RANGE:
		return false
	_ray.from = _caster.model.to_global(MEDALLION)
	# Track the chest as the victim turns, dodges or bends with a swing.
	if _chest >= 0 and is_instance_valid(_rig):
		_ray.to = _rig.to_global(_rig.get_bone_global_pose(_chest) * Vector3(0.04, 0.03, 0.09))
	else:
		_ray.to = victim.global_position + Vector3.UP * 1.35
	var hit := _caster.get_world_3d().direct_space_state.intersect_ray(_ray)
	return hit.is_empty() or hit.collider == victim


## Return true while the caster must continue holding the channel pose.
func advance(delta: float) -> bool:
	if not active or not _connected():
		cancel()
		return false
	if _elapsed < WINDUP and _elapsed + delta >= WINDUP:
		if _source.sheet.get_stat(&"mana") < COST:
			cancel()
			return false
		_source.sheet.stats.add_to_base_value(&"mana", -COST)
	_elapsed += delta
	_fx.update_stream(_ray.to, _ray.from, charge(), delta)
	# Quantise from absolute channel time to keep the same drain at any FPS.
	while _elapsed + 0.000001 >= WINDUP + (_pulses + 1) * INTERVAL:
		if SpellRules.warded(_source.sheet, _target):
			cancel()
			return false
		_pulses += 1
		var before := _target.sheet.get_stat(&"hp")
		_target.sheet.stats.add_to_base_value(&"hp", -DRAIN)
		var lost := before - _target.sheet.get_stat(&"hp")
		if lost > 0.0:
			_source.sheet.stats.add_to_base_value(&"hp", lost)
			if _pulses == 1 and _target.action != &"death":
				_target.struck.emit(_source, _ray.to, _ray.to.direction_to(_ray.from), &"siphon", lost)
		if _target.action == &"death" or _pulses == PULSES:
			cancel()
			return false
	return true
