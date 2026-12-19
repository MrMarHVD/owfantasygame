extends RefCounted
## Run while the attacker is close. Approach a screened hiding place quietly,
## then stay down until the danger passes. Replan if the attacker comes round.

enum State { CALM, RUN, SNEAK, COWER }
const RUN_SPEED := 4.5
const BRAKE := 13.0
const CLOSE := 4.5
const ARRIVAL := 0.22

var state := State.CALM
var facing := Vector3.ZERO
var _actor: CharacterBody3D
var _escape := preload("res://scripts/characters/villager_escape.gd").new()
var _source: Node3D
var _threat := Vector3.ZERO
var _remaining := 0.0
var _course_check := 0.0
var _cover_check := 0.0
var _route := PackedVector3Array()
var _flight_distance := 0.0
var _start := Vector3.ZERO


func setup(actor: CharacterBody3D) -> void:
	_actor = actor
	_escape.setup(actor)
	_flight_distance = 9.0 + float(hash([actor.fighter_seed, &"flight"]) % 6)


func alarm(origin: Vector3, source: Node3D) -> void:
	_start = _actor.global_position
	_threat = origin
	_source = source
	_remaining = 8.0 + _flight_distance * 0.35
	_route.clear()
	_course_check = 0.0
	_cover_check = 0.0
	state = State.RUN


func motion(forward: Vector3, delta: float) -> Vector3:
	_remaining -= delta
	_course_check -= delta
	_cover_check -= delta
	if _course_check <= 0.0:
		_choose(forward)
	if state == State.COWER or state == State.CALM:
		return Vector3.ZERO
	var speed := RUN_SPEED if state == State.RUN else PlayerAnimator.SNEAK_WALK_SPEED
	if not _route.is_empty():
		var offset := (_route[0] - _actor.global_position).slide(Vector3.UP)
		if offset.length() <= ARRIVAL:
			_route.remove_at(0)
			_course_check = 0.0
			return Vector3.ZERO
		facing = offset.normalized()
		speed = minf(speed, sqrt(2.0 * BRAKE * (offset.length() - ARRIVAL)))
	return facing * speed * smoothstep(.25, .93, forward.dot(facing))


func _choose(forward: Vector3) -> void:
	_course_check = .18
	var tracked := is_instance_valid(_source) and _source.is_inside_tree()
	if tracked:
		_threat = _source.global_position
	var position := _actor.global_position
	var close := position.distance_squared_to(_threat) < CLOSE * CLOSE
	if _remaining <= 0.0 and (not tracked or not close):
		state = State.CALM
		_source = null
		_route.clear()
		return
	if _escape.hidden(_threat):
		_cower(forward)
		return
	if not _route.is_empty() and not _escape.clear_to(_route[0]):
		_route.clear()
	if _route.is_empty() and _cover_check <= 0:
		_cover_check = .8
		_route = _escape.cover(_threat)
	if not _route.is_empty():
		state = State.RUN if close else State.SNEAK
		return
	var far_enough := (_start - position).slide(Vector3.UP).length() >= _flight_distance
	if not close and far_enough:
		_cower(forward)
		return
	facing = _escape.flee(_threat)
	if facing.is_zero_approx():
		_cower(forward)
	else:
		state = State.RUN


func _cower(forward: Vector3) -> void:
	state = State.COWER
	facing = forward
	_route.clear()
	_course_check = .5
