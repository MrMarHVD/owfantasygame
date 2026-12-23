class_name HerdAnimal
extends CharacterBody3D
## Roam a shared patch of pasture. Terrain collision only exists near the
## player, so sample height and pitch directly even for distant herds.

@export var strike_height := 1.25
@export var walk_speed := 1.35
@export var run_speed := 7.2

@onready var model: Node3D = $Model
@onready var combatant: Combatant = $Combatant
var state: StringName = &"idle"
var _home: Vector3
var _rng := RandomNumberGenerator.new()
var _goal: Vector3
var _remaining := 0.0
var _player: Node3D
var _accumulated := 0.0
var _speed := 0.0
var _dry_probe := Vector2.INF

var _threat: Node3D
var _panic := 0.0
var _fan := 0.0
var _steer_in := 0.0
var _escape := Vector3.ZERO


func start(center: Vector3, member_seed: int, player: Node3D) -> void:
	_home = center
	_player = player
	_rng.seed = member_seed
	model.set_coat(member_seed)
	$Head.position = model.head_position()
	rotation.y = _rng.randf_range(-PI, PI)
	_ground()
	_remaining = _rng.randf_range(0.25, 2.5)
	combatant.setup($CharacterSheet)
	combatant.impact.connect(_react)
	combatant.struck.connect(_on_strike)
	combatant.spell_damaged.connect(_alarm_herd)
	if not combatant.sheet.process_ticks:
		combatant.sheet.effects.effect_applied.connect(_update_effect_clock)
		combatant.sheet.effects.effect_removed.connect(_update_effect_clock)


## Keep distant, unaffected herds off the stat clock. An active effect
## needs full-rate ticks even when the animal's motion is throttled.
func _update_effect_clock(_effect: ActiveEffect) -> void:
	combatant.sheet.process_ticks = not combatant.sheet.effects.get_active_effects().is_empty()


func _walk_speed() -> float:
	return walk_speed * combatant.sheet.get_stat(&"move_speed")


func _react(kind: StringName) -> void:
	state = kind
	if state == &"death":
		model.begin_fall(global_basis.z * _speed)
		set_deferred("collision_layer", 0)
		set_deferred("collision_mask", 0)
	_speed = 0.0


## A lethal strike emits impact before struck. Periodic damage has no impulse.
func _on_strike(attacker: Combatant, point: Vector3, direction: Vector3, _type: StringName, damage: float) -> void:
	if state == &"death":
		model.strike(point, direction)
	if damage > 0.0:
		_alarm_herd(attacker)


## Alarm only the group that spawned together. Even a fatal blow startles
## the survivors. The struck animal finishes its flinch before bolting.
func _alarm_herd(attacker: Combatant) -> void:
	var source := attacker.get_parent() as Node3D if is_instance_valid(attacker) else null
	if not source:
		source = _player
	for sibling in get_parent().get_children():
		var member := sibling as HerdAnimal
		if member and member._home == _home and not member.is_in_group("wolves") and member.state != &"death":
			member._start_flight(source)


func _start_flight(source: Node3D) -> void:
	_threat = source
	if _panic <= 0.0:
		# Keep each escape lane stable through successive Ice Storm pulses.
		_fan = _rng.randf_range(-0.56, 0.56)
		_steer_in = 0.0
	_panic = maxf(_panic, _rng.randf_range(3.5, 4.7))
	if state != &"hit":
		state = &"flee"


## Animals can cross steeper ground in a sprint than they choose to graze on.
func _safe_stride(point: Vector3) -> bool:
	return WorldGen.get_water_level(point.x, point.z) == -INF and WorldGen.get_slope_degrees(point.x, point.z) < 28.0


func _escape_route(away: Vector3) -> Vector3:
	var side := 1.0 if _fan >= 0.0 else -1.0
	for angle: float in [_fan, -_fan, side * 0.86, -side * 0.86, side * 1.43, -side * 1.43, side * 1.95, -side * 1.95]:
		var path := away.rotated(Vector3.UP, angle)
		# A short sweep lets the herd split around trees and each other.
		if _safe_stride(global_position + path * 0.12) \
				and _safe_stride(global_position + path * 1.1) and _safe_stride(global_position + path * 2.5) \
				and not test_move(global_transform, path * 1.3):
			return path
	return Vector3.ZERO


func _flee(delta: float) -> void:
	if not is_instance_valid(_threat):
		_panic = 0.0
		_rest()
		return
	var away := (global_position - _threat.global_position).slide(Vector3.UP)
	_panic -= delta
	if _panic <= 0.0:
		if away.length_squared() > 12.0 * 12.0:
			_threat = null
			_rest()
			return
		_panic = 1.2
	_steer_in -= delta
	if _steer_in <= 0.0:
		_escape = _escape_route(away.normalized() if not away.is_zero_approx() else global_basis.z)
		_steer_in = 0.22
	if _escape.is_zero_approx():
		_speed = 0.0
		return
	rotation.y = rotate_toward(rotation.y, atan2(_escape.x, _escape.z), delta * 5.0)
	var forward := global_basis.z
	var alignment := maxf(0.0, forward.dot(_escape))
	var pace := run_speed * combatant.sheet.get_stat(&"move_speed")
	_speed = move_toward(_speed, pace * alignment, delta * 10.0)
	var motion := forward * _speed * delta
	var next := global_position + motion
	if not _safe_stride(next) or _bank_ahead(next + forward) or move_and_collide(motion):
		_speed = 0.0
		_steer_in = 0.0
	_ground()


func _physics_process(delta: float) -> void:
	_accumulated += delta
	var distance := global_position.distance_squared_to(_player.global_position)
	var interval := 0.25 if distance > 10000.0 else (0.08 if distance > 1600.0 else 0.0)
	if _accumulated < interval:
		return
	var dt := _accumulated
	_accumulated = 0.0
	combatant.advance(dt)
	if state == &"death":
		model.update_pose(state, dt, 0.0)
		$Head.position = model.transform * model.head_position()
		if combatant.elapsed + .000001 >= AnimalFall.DURATION:
			set_physics_process(false)
		return
	if _panic > 0.0 and (state != &"hit" or combatant.action == &"ready"):
		state = &"flee"
		_flee(dt)
	elif state == &"hit" and combatant.action == &"ready":
		_pick_destination()
	elif state != &"hit":
		_remaining -= dt
		if _remaining <= 0.0:
			if state == &"walk":
				_rest()
			else:
				_pick_destination()
	if state == &"walk":
		_walk(dt)
	model.update_pose(state, dt, _speed)
	$Head.position = model.transform * model.head_position()


func _rest() -> void:
	state = &"graze" if _rng.randf() < 0.8 else &"idle"
	_remaining = _rng.randf_range(3.0, 9.0)
	_speed = 0.0


func _pick_destination() -> void:
	for attempt in 6:
		var offset := Vector3.BACK.rotated(Vector3.UP, _rng.randf() * TAU)
		_goal = _home + offset * _rng.randf_range(2.0, 10.0)
		if Vector2(_goal.x - global_position.x, _goal.z - global_position.z).length_squared() > 9.0 and _valid_destination(_goal):
			_remaining = _rng.randf_range(5.0, 12.0)
			state = &"walk"
			return
	_rest()


func _valid_destination(point: Vector3) -> bool:
	return WorldGen.get_water_level(point.x, point.z) == -INF and WorldGen.get_slope_degrees(point.x, point.z) < 14.0


## Check the bank a stride ahead even when the destination itself is dry.
## Refresh only after turning or moving the probe by half a metre.
func _bank_ahead(point: Vector3) -> bool:
	var probe := Vector2(point.x, point.z)
	if probe.distance_squared_to(_dry_probe) < 0.25:
		return false
	if WorldGen.get_water_level(point.x, point.z) != -INF:
		return true
	_dry_probe = probe
	return false


func _walk(delta: float) -> void:
	var direction := (_goal - global_position) * Vector3(1, 0, 1)
	if direction.length() < 0.55:
		_rest()
		return
	rotation.y = rotate_toward(rotation.y, atan2(direction.x, direction.z), delta * 1.65)
	var forward := global_basis.z
	var alignment := maxf(0.0, forward.dot(direction.normalized()))
	_speed = move_toward(_speed, _walk_speed() * alignment, delta * 2.0)
	var motion := forward * _speed * delta
	var ahead := global_position + motion
	var return_trip := global_position.slide(Vector3.UP).distance_squared_to(_home.slide(Vector3.UP)) > 100.0
	var max_slope := 28.0 if return_trip else 17.0
	if _bank_ahead(ahead + forward) or WorldGen.get_slope_degrees(ahead.x, ahead.z) > max_slope or move_and_collide(motion):
		_rest()
	_ground()


func _ground() -> void:
	var p := global_position
	global_position.y = WorldGen.get_height(p.x, p.z)
	var up := global_basis.inverse() * WorldGen.get_normal(p.x, p.z, 0.9)
	var right := up.cross(Vector3.BACK).normalized()
	model.basis = Basis(right, up, right.cross(up))
