extends RefCounted
## Unassigned fighters patrol around their post. Short, checked legs work on
## streamed ground, town floors and inside caves without a baked navigation map.

const RADIUS := 10.0
const STEP := 0.48
var facing := Vector3.ZERO
var _post := Vector3.INF
var _goal := Vector3.INF
var _pause := 0.0
var _scan := 0.0
var _speed := 0.0
var _time_left := 0.0
var _check_in := 0.0
var _rng := RandomNumberGenerator.new()
var _floor_ray := PhysicsRayQueryParameters3D.new()
var _body := PhysicsShapeQueryParameters3D.new()


func setup(actor: CharacterBody3D) -> void:
	_post = actor.global_position
	_rng.seed = hash([actor.fighter_seed, _post.snappedf(0.1), &"patrol"])
	_pause = _rng.randf_range(1.3, 3.8)
	_scan = _rng.randf_range(0.7, 1.5)
	_floor_ray.collision_mask = 1 | 2
	_floor_ray.hit_from_inside = true
	_body.shape = actor.get_node("CollisionShape3D").shape
	_body.exclude = [actor.get_rid()]
	_body.collision_mask = actor.collision_mask


## Keep the post but discard stale destinations after an engagement.
func interrupt() -> void:
	_goal = Vector3.INF
	facing = Vector3.ZERO
	_pause = 1.1
	_scan = 0.65


func motion(actor: CharacterBody3D, forward: Vector3, delta: float) -> Vector3:
	if facing.is_zero_approx():
		facing = forward
	if not _goal.is_finite():
		_pause -= delta
		_scan -= delta
		if _pause <= 0.0:
			_depart(actor, forward)
		elif _scan <= 0.0:
			_scan = _rng.randf_range(1.4, 2.5)
			facing = forward.rotated(Vector3.UP, _rng.randf_range(-0.86, 0.86))
		return Vector3.ZERO

	var offset := (_goal - actor.global_position).slide(Vector3.UP)
	var distance := offset.length()
	_time_left -= delta
	_check_in -= delta
	if distance < 0.19 or _time_left <= 0.0:
		_rest()
		return Vector3.ZERO
	facing = offset / distance
	# Check for a newly blocked path or unloaded terrain. Slow to a stop
	# rather than sidestepping into an unchecked direction.
	if _check_in <= 0.0:
		_check_in = 0.18
		if _clear_steps(actor, facing, 2) < 2:
			_rest()
			return Vector3.ZERO
	var alignment := smoothstep(0.67, 0.98, forward.dot(facing))
	return facing * minf(_speed, distance * 1.85) * alignment


func _rest() -> void:
	_goal = Vector3.INF
	_pause = _rng.randf_range(2.1, 5.3)
	_scan = _rng.randf_range(0.45, 1.1)


func _depart(actor: CharacterBody3D, forward: Vector3) -> void:
	var home := (_post - actor.global_position).slide(Vector3.UP)
	var limit := maxf(RADIUS, home.length())
	var course := home.normalized() if home.length() > RADIUS * 0.55 else forward
	var side := 1.0 if _rng.randf() < 0.5 else -1.0
	var turn := _rng.randf_range(-0.85, 0.85)
	var stride := _rng.randi_range(7, 15)
	for i in 7:
		var direction := course.rotated(Vector3.UP, turn + i * side * TAU / 7.0)
		var steps := stride
		while steps > 2 and (home - direction * STEP * steps).length() > limit:
			steps -= 1
		if steps < 3:
			continue
		# Leave one extra step beyond the stopping point for braking.
		steps = _clear_steps(actor, direction, steps + 1) - 1
		if steps < (5 if i < 3 else 3):
			continue
		facing = direction
		_goal = actor.global_position + facing * STEP * steps
		_speed = _rng.randf_range(1.08, 1.56)
		_time_left = STEP * steps / _speed + 2.3
		_check_in = 0.18
		return
	_rest()


## Follow the local slope with the actor's own capsule, lifting it slightly
## above the floor so the sweep only catches obstructions.
func _clear_steps(actor: CharacterBody3D, direction: Vector3, count: int) -> int:
	var space := actor.get_world_3d().direct_space_state
	var foot := actor.global_position
	var lift := Vector3.UP * ((_body.shape as CapsuleShape3D).height * 0.5 + 0.12)
	for i in count:
		var next := foot + direction * STEP
		if WorldGen.get_water_level(next.x, next.z) != -INF:
			return i
		_floor_ray.from = next + Vector3.UP * 0.32
		_floor_ray.to = next + Vector3.DOWN * 0.30
		var hit := space.intersect_ray(_floor_ray)
		if hit.is_empty() or hit.normal.y < 0.84:
			return i
		_body.transform.origin = foot + lift
		_body.motion = hit.position - foot
		if space.cast_motion(_body)[0] < 1.0:
			return i
		foot = hit.position
	return count
