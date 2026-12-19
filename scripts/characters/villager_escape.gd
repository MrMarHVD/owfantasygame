extends RefCounted
## Short escape routes on streamed terrain. A hiding place must screen the
## crouched villager from the attacker without relying on a passing character.

const STEP := 0.48
const CROUCH := 1.24
const SIGHT := 1.60
const FLEE_RANGE := 6 * STEP
const TURNS := [0, 1, -1, 2, -2, 3, -3, 4, -4]
var _actor: CharacterBody3D
var _ray := PhysicsRayQueryParameters3D.new()
var _body := PhysicsShapeQueryParameters3D.new()
var _side := 1.0


func setup(actor: CharacterBody3D) -> void:
	_actor = actor
	_side = 1.0 if hash([actor.fighter_seed, &"escape"]) & 1 else -1.0
	_ray.collision_mask = 1 | 2
	_ray.hit_from_inside = true
	_body.shape = actor.get_node("CollisionShape3D").shape
	_body.exclude = [actor.get_rid()]
	_body.collision_mask = actor.collision_mask


func _away(threat: Vector3) -> Vector3:
	var away := (_actor.global_position - threat).slide(Vector3.UP)
	return Vector3.BACK if away.is_zero_approx() else away.normalized()


## Leave room to brake between course checks. Try turning out of trouble to
## either side before stopping at a cliff, wall or another fleeing villager.
func flee(threat: Vector3) -> Vector3:
	var start := _actor.global_position
	var away := _away(threat)
	for turn in TURNS:
		var direction := away.rotated(Vector3.UP, turn * _side * PI / 8)
		if _walk(start, start + direction * FLEE_RANGE).is_finite():
			return direction
	return Vector3.ZERO


func clear_to(goal: Vector3) -> bool:
	var start := _actor.global_position
	var path := (goal - start).slide(Vector3.UP)
	return _walk(start, start + path.limit_length(1.5)).is_finite()


func hidden(threat: Vector3) -> bool:
	return _screened(_actor.global_position, threat)


func can_see(threat: Vector3) -> bool:
	_ray.from = _actor.global_position + Vector3.UP * minf(SIGHT, _actor.current_height)
	_ray.to = threat + Vector3.UP * SIGHT
	return _actor.get_world_3d().direct_space_state.intersect_ray(_ray).is_empty()


func _screened(at: Vector3, threat: Vector3) -> bool:
	var space := _actor.get_world_3d().direct_space_state
	var shoulder := (threat - at).cross(Vector3.UP).normalized() * 0.20
	_ray.to = threat + Vector3.UP * SIGHT
	for offset in [shoulder, -shoulder]:
		_ray.from = at + Vector3.UP * CROUCH + offset
		var hit := space.intersect_ray(_ray)
		if hit.is_empty() or _ray.from.distance_squared_to(hit.position) < 0.04:
			return false
	return true


## Probe sight lines first. Only sweep walking routes to points in shadow.
## Try passing either end of a wall when it blocks the direct approach.
func cover(threat: Vector3) -> PackedVector3Array:
	var start := _actor.global_position
	var away := _away(threat)
	var attempts := 0
	for distance: float in [2.8, 4.8, 7.2]:
		for turn in TURNS:
			var direction := away.rotated(Vector3.UP, turn * _side * PI / 8)
			var goal := start + direction * distance
			if not _screened(goal, threat):
				continue
			var end := _walk(start, goal)
			if end.is_finite() and _screened(end, threat):
				return PackedVector3Array([end])
			var across := direction.cross(Vector3.UP) * _side * 2.6
			for offset in [across, -across]:
				var corner := _walk(start, start.lerp(goal, 0.5) + offset)
				if not corner.is_finite() or (corner - start).dot(away) < -0.3:
					continue
				end = _walk(corner, goal)
				if end.is_finite() and _screened(end, threat):
					return PackedVector3Array([corner, end])
			attempts += 1
			if attempts == 4:
				return PackedVector3Array()
	return PackedVector3Array()


## Follow the local floor with the same support and water limits as IdlePatrol.
## Sweep the actual capsule slightly above the ground to clear walkable slopes.
func _walk(foot: Vector3, goal: Vector3) -> Vector3:
	var space := _actor.get_world_3d().direct_space_state
	var path := (goal - foot).slide(Vector3.UP)
	var count := maxi(1, ceili(path.length() / STEP))
	var stride := path / count
	var lift := Vector3.UP * ((_body.shape as CapsuleShape3D).height * 0.5 + 0.12)
	for i in count:
		var next := foot + stride
		if WorldGen.get_water_level(next.x, next.z) != -INF:
			return Vector3.INF
		_ray.from = next + Vector3.UP * 0.32
		_ray.to = next + Vector3.DOWN * 0.30
		var hit := space.intersect_ray(_ray)
		if hit.is_empty() or hit.normal.y < 0.84:
			return Vector3.INF
		_body.transform.origin = foot + lift
		_body.motion = hit.position - foot
		if space.cast_motion(_body)[0] < 1.0:
			return Vector3.INF
		foot = hit.position
	return foot
