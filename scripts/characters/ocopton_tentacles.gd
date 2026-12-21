class_name OcoptonTentacles
extends Node3D
## A telegraphed, committed stroke. The blade and hit volume advance over
## the same world-space segment, even while the Ocopton turns or drifts.

const Trail := preload("res://scripts/characters/ocopton_tentacle_fx.gd")
const RANGE := 8.5
const HOLD_TIME := 2.2
const HEIGHT := 1.08
const REACH := Vector3.UP * HEIGHT
# Damage, windup, sweep time and width on each side of the cutting edge.
const STRIKES := {
	&"cleave": Vector4(325, .69, .24, .85),
	&"impale": Vector4(410, .79, .19, .54),
	&"bind": Vector4(115, .52, .12, .85),
}

var active := false
var kind: StringName
var charge := 0.0
var _caster: CharacterBody3D
var _source: Combatant
var _move: MoveDef
var _victim: CharacterBody3D
var _gripping := false
var _start := Vector3.ZERO
var _end := Vector3.ZERO
var _width := 0.0
var _age := 0.0
var _struck := {}
var _stroke := Trail.new()
var _query := PhysicsShapeQueryParameters3D.new()
var _ray := PhysicsRayQueryParameters3D.new()


func setup(caster: CharacterBody3D) -> void:
	_caster = caster
	_source = caster.get_node("Combatant")
	_query.shape = BoxShape3D.new()
	_query.collision_mask = SpellDelivery.CHARACTERS
	_query.exclude = [caster.get_rid()]
	_ray.collision_mask = SpellDelivery.WORLD
	_ray.hit_from_inside = true
	add_child(_stroke)


func _opponent(body: CharacterBody3D) -> Combatant:
	if not is_instance_valid(body) or not body.is_inside_tree() or body.is_queued_for_deletion():
		return null
	var target := body.get_node_or_null("Combatant") as Combatant
	if not target or not target.sheet or target.action == &"death" or not _source.can_harm(target):
		return null
	return target


func _wall(from: Vector3, to: Vector3) -> Dictionary:
	if from.is_equal_approx(to):
		return {}
	_ray.from = from
	_ray.to = to
	return get_world_3d().direct_space_state.intersect_ray(_ray)


func begin(target: CharacterBody3D, attack: StringName) -> bool:
	if active or not STRIKES.has(attack) or _source.action != &"ready" or not _opponent(target):
		return false
	var origin := _caster.global_position + REACH
	var aim := target.global_position + REACH
	if origin.distance_to(aim) > RANGE or not _wall(origin, aim).is_empty():
		return false
	kind = attack
	var stats: Vector4 = STRIKES[kind]
	_move = MoveDef.new()
	_move.clip = &"shadow_" + String(kind)
	_move.damage = stats.x
	_move.wind_up = stats.y
	_move.active = stats.z
	_move.recovery = .36
	_move.block_cost = stats.x * 1.07
	_width = stats.w
	_victim = target
	_age = 0.0
	active = true
	_struck.clear()
	# Commit before the tell. Lead a running opponent slightly, then allow
	# them to escape by changing direction, dodging or raising a guard.
	var lead := target.get_real_velocity().slide(Vector3.UP).limit_length(3.0) * .31
	if _wall(origin, aim + lead).is_empty():
		aim = origin + (aim + lead - origin).limit_length(RANGE)
	var forward := (aim - origin).slide(Vector3.UP).normalized()
	if forward.is_zero_approx():
		forward = _caster.global_basis.z
	var across := forward.cross(Vector3.UP)
	match kind:
		&"cleave":
			_move.damage_type = &"slashing"
			_start = aim - across * 2.35
			_end = aim + across * 2.35
		&"impale":
			_move.damage_type = &"piercing"
			_start = origin
			_end = origin + (origin.direction_to(aim) if aim != origin else forward) * RANGE
			var wall := _wall(_start, _end)
			if not wall.is_empty():
				_end = wall.position
		&"bind":
			_move.damage_type = &"blunt"
			_start = aim
			_end = aim
	_stroke.tell(kind, _start, _end, _width)
	advance(0.0)
	return true


func advance(delta: float) -> void:
	if not active:
		return
	if not is_instance_valid(_caster) or _caster.is_queued_for_deletion() or _source.action != &"ready":
		cancel()
		return
	var previous := _age
	_age += delta
	charge = clampf(_age / _move.wind_up, 0.0, 1.0)
	var first := _move.wind_up
	var last := first + _move.active
	var sweep := clampf((_age - first) / _move.active, 0.0, 1.0)
	var tip := _start.lerp(_end, sweep)
	var origin := _caster.global_position + REACH
	var wall := _wall(origin, tip)
	if not wall.is_empty():
		tip = wall.position
	if previous < last and _age >= first:
		if previous < first:
			_stroke.whip()
		var before := clampf((previous - first) / _move.active, 0.0, 1.0)
		_sweep(_start.lerp(_end, before), _start.lerp(_end, sweep))
		if _source.action != &"ready":
			cancel()
			return
		if _age >= last and _struck.is_empty():
			_stroke.miss(tip, not wall.is_empty())
	if _gripping:
		if not _opponent(_victim):
			cancel()
			return
		tip = _victim.global_position + REACH
		if origin.distance_to(tip) > RANGE or not _wall(origin, tip).is_empty():
			cancel()
			return
		last += HOLD_TIME
	var recovery := clampf((_age - last) / _move.recovery, 0.0, 1.0)
	if recovery >= 1.0:
		cancel()
		return
	if _gripping and previous <= last and _age > last:
		OcoptonHold.release(_victim, self, &"bind")
	var mantle := _caster.get_node("Model") as Node3D
	var anchor := mantle.to_global(Vector3(-.30, 1.53, .03))
	_stroke.pose(anchor, tip, _age, charge, recovery, _gripping)


func _sweep(a: Vector3, b: Vector3) -> void:
	if kind == &"bind":
		if not _gripping:
			_strike(_victim, a, b)
		return
	var shape := _query.shape as BoxShape3D
	shape.size = Vector3(2.0 * _width, absf(a.y - b.y) + .9, a.distance_to(b) + 2.0 * _width)
	var along := (b - a).slide(Vector3.UP)
	var frame := Basis.looking_at(along, Vector3.UP) if along.length_squared() > .00001 else Basis.IDENTITY
	_query.transform = Transform3D(frame, (a + b) * .5)
	for hit in get_world_3d().direct_space_state.intersect_shape(_query, 64):
		if hit.collider is CharacterBody3D:
			_strike(hit.collider, a, b)
			if _source.action != &"ready":
				break


func _strike(body: CharacterBody3D, a: Vector3, b: Vector3) -> void:
	var defender := _opponent(body)
	if not defender or _struck.has(body):
		return
	var chest := body.global_position + REACH
	var nearest := a if a == b else Geometry3D.get_closest_point_to_segment(chest, a, b)
	var origin := _caster.global_position + REACH
	if chest.distance_to(nearest) > _width or chest.distance_to(origin) > RANGE or not _wall(origin, chest).is_empty():
		return
	var travel := _start.direction_to(_end) if kind != &"bind" else origin.direction_to(chest)
	var contact := chest - travel * .17
	var hp := defender.sheet.get_stat(&"hp")
	defender.receive_strike(_source, _move, origin - chest, contact, travel)
	if hp <= defender.sheet.get_stat(&"hp"):
		if _source.action in [&"recoil", &"deflected"]:
			_stroke.contact(contact, true)
		return
	_struck[body] = true
	_stroke.contact(contact, false)
	if kind == &"bind" and defender.action != &"death":
		_gripping = OcoptonHold.apply(body, self, &"bind", HOLD_TIME + _move.active) != null


func cancel() -> void:
	if not active:
		return
	if _gripping and is_instance_valid(_victim):
		OcoptonHold.release(_victim, self, &"bind")
	_gripping = false
	_victim = null
	_struck.clear()
	_stroke.finish()
	active = false
	charge = 0.0
