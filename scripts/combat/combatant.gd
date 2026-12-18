class_name Combatant
extends Node
## Shared longsword rules. The controller supplies requests, advances time,
## moves the body, poses the sword and finally samples its blade each tick.

signal axe_stopped(time: float)
signal impact(kind: StringName)
signal struck(attacker: Combatant, point: Vector3, direction: Vector3, damage_type: StringName, damage: float)

const CHOP := preload("res://data/combat/chop.tres")
var using_axe := false

const MOVES: Array[MoveDef] = [
	preload("res://data/combat/longsword/cut_left.tres"),
	preload("res://data/combat/longsword/cut_right.tres"),
	preload("res://data/combat/longsword/thrust.tres"),
]
const DURATION := {
	&"parry": 0.62, &"recoil": 0.65, &"guard_break": 0.70, &"block": 0.20,
	&"dodge": 0.45, &"hit": 0.30,
}
const REGEN_DELAY := 0.6
const BUFFER := 0.15
const BLOCK_COST := 200.0
const EPSILON := 0.000001

@export var has_blood := true
@export var armored := false

var sheet: CharacterSheet
var action: StringName = &"ready"
var elapsed := 0.0
var dodge_direction := Vector3.ZERO

var _guard_held := false
var _next_move := 0
var _move: MoveDef
var _queued := false
var _regen_delay := 0.0
var _regen_paused := false
var _previous_time := 0.0
var _blade := PackedVector3Array()
var _targets := {}


func setup(character_sheet: CharacterSheet) -> void:
	sheet = character_sheet
	sheet.stats.stat_changed.connect(_on_stat_changed)
	if sheet.get_stat(&"hp") <= 0.0:
		_change(&"death")


func _on_stat_changed(id: StringName, _old: float, value: float) -> void:
	if id == &"hp" and value <= 0.0 and action != &"death":
		_guard_held = false
		_change(&"death")


func _change(next: StringName) -> void:
	action = next
	elapsed = 0.0
	_previous_time = 0.0
	_move = null
	_queued = false
	_targets.clear()
	_update_regen()


func _update_regen() -> void:
	var pause := action != &"ready" or _regen_delay > EPSILON
	if pause == _regen_paused:
		return
	_regen_paused = pause
	if pause:
		sheet.stats.add_modifier(StatModifier.create(&"stamina_regen", StatModifier.Op.MUL, 0.0), self)
	else:
		sheet.stats.remove_modifiers_from_source(self)


func _pay(amount: float) -> bool:
	if sheet.get_stat(&"stamina") < amount:
		return false
	sheet.stats.add_to_base_value(&"stamina", -amount)
	_regen_delay = REGEN_DELAY
	_update_regen()
	return true


func spend_sprint(delta: float) -> bool:
	return action == &"ready" and delta > 0.0 and _pay(100.0 * delta)


func set_guard(held: bool) -> void:
	if action == &"death":
		return
	_guard_held = held
	if held and action == &"ready":
		_change(&"guard")
	elif not held and action == &"guard":
		_change(&"ready")


func request_attack() -> bool:
	var next: MoveDef = CHOP if using_axe else MOVES[_next_move]
	if _move and elapsed + EPSILON >= _move.duration() - BUFFER:
		if _queued or sheet.get_stat(&"stamina") < next.stamina_cost:
			return false
		_queued = true
		return true
	if action not in [&"ready", &"guard"] or not _pay(next.stamina_cost):
		return false
	_change(next.clip)
	_move = next
	if not using_axe:
		_next_move = (_next_move + 1) % MOVES.size()
	return true


func request_parry() -> bool:
	if action not in [&"ready", &"guard"] or not _pay(100.0):
		return false
	_change(&"parry")
	return true


func request_dodge(direction: Vector3) -> bool:
	if action not in [&"ready", &"guard"] or not _pay(250.0):
		return false
	dodge_direction = Vector3(direction.x, 0.0, direction.z).normalized()
	if dodge_direction.is_zero_approx():
		dodge_direction = -_forward()
	_change(&"dodge")
	return true


func advance(delta: float) -> void:
	_regen_delay = maxf(0.0, _regen_delay - delta)
	_previous_time = elapsed
	elapsed += delta
	var duration: float = _move.duration() if _move else DURATION.get(action, INF)
	if elapsed + EPSILON >= duration:
		var attack := _queued
		_change(&"guard" if _guard_held else &"ready")
		if attack:
			request_attack()
	_update_regen()


## Integrate a smooth step over the physics interval to avoid frame-rate
## dependent displacement. Lunge starts just before the blade becomes live.
func movement_velocity(forward: Vector3) -> Vector3:
	var delta := elapsed - _previous_time
	if delta <= 0.0:
		return Vector3.ZERO
	if action == &"dodge":
		var duration: float = DURATION[action]
		return dodge_direction * 2.5 * (smoothstep(0.0, duration, elapsed) - smoothstep(0.0, duration, _previous_time)) / delta
	if _move:
		var start := _move.wind_up * 0.5
		var end := _move.wind_up + _move.active
		return forward * _move.lunge * (smoothstep(start, end, elapsed) - smoothstep(start, end, _previous_time)) / delta
	return Vector3.ZERO


func winding_up() -> bool:
	return _move != null and elapsed < _move.wind_up


func _forward() -> Vector3:
	var model := get_parent().get_node("Model") as Node3D
	var facing := model.global_basis.z if model.is_inside_tree() else model.basis.z
	return Vector3(facing.x, 0, facing.z).normalized()


func sample_blade(segment: PackedVector3Array) -> void:
	var previous := _blade
	_blade = segment.duplicate()
	if not _move or segment.size() != 2 or elapsed <= _previous_time:
		return
	var end := _move.wind_up + _move.active
	if elapsed < _move.wind_up or _previous_time > end:
		return
	if previous.size() != 2:
		previous = segment
	var start_weight := maxf(0.0, inverse_lerp(_previous_time, elapsed, _move.wind_up))
	var end_weight := minf(1.0, inverse_lerp(_previous_time, elapsed, end))
	var contact := BladeSweep.trace(get_parent(), previous, segment, start_weight, end_weight, using_axe)
	if contact.is_empty() or _targets.has(contact.collider):
		return
	if using_axe:
		if not _targets.is_empty():
			return
		if contact.collider is StaticBody3D:
			_targets[contact.collider] = true
			axe_stopped.emit(elapsed)
			var body: StaticBody3D = contact.collider
			var shape := body.shape_owner_get_owner(body.shape_find_owner(contact.shape))
			if shape and shape.has_meta("chop"):
				shape.get_meta("chop").call(contact.position, get_parent().global_position)
			return
	var target := contact.collider.get_node_or_null("Combatant") as Combatant
	if target and target.sheet:
		_targets[contact.collider] = true
		var offset: Vector3 = get_parent().global_position - contact.collider.global_position
		target.receive_strike(self, _move, offset, contact.position, segment[1] - previous[1])


## Offset points from the defender to the attacker, independent of blade angle.
func receive_strike(attacker: Combatant, move: MoveDef, offset: Vector3, point: Vector3, sweep := Vector3.ZERO) -> void:
	if action == &"death":
		return
	if action == &"dodge" and elapsed + EPSILON >= 0.08 and elapsed <= 0.25 + EPSILON:
		return
	var direction := Vector3(offset.x, 0, offset.z).normalized()
	var frontal := _forward().dot(direction) >= 0.5 - EPSILON
	if frontal and action == &"parry" and elapsed + EPSILON >= 0.05 and elapsed <= 0.22 + EPSILON:
		attacker._change(&"recoil")
		_change(&"guard" if _guard_held else &"ready")
		impact.emit(&"parry")
		return
	var reaction := &"hit"
	if frontal and action in [&"guard", &"block"]:
		if _pay(BLOCK_COST):
			_change(&"block")
			impact.emit(&"block")
			return
		_pay(sheet.get_stat(&"stamina"))
		reaction = &"guard_break"
	sheet.stats.add_to_base_value(&"hp", -move.damage)
	if action != &"death":
		_change(reaction)
	if has_blood and not armored and move.damage > 0.0 and is_inside_tree():
		Wound.apply(get_parent().get_node("Model"), point, sweep, move.damage_type != &"slashing")
	struck.emit(attacker, point, -direction, move.damage_type, move.damage)
	impact.emit(action)
