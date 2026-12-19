extends HerdAnimal
## A solitary forager. The herd controller handles combat, flight, distant
## simulation and the transition to ragdoll. All terrain queries stay local.

const Valley := preload("res://scripts/world/alpine/valley.gd")
const Bush := preload("res://scripts/world/alpine/currant.gd")
const REACH := 1.35

var land: Valley
var bushes: Array[Bush]
var _bush: Bush
var _inspect := 0.0
var _last_observer := Vector3.INF
var _sated := 0.0
var _bite_in := 0.0
var _detour := 0.0


func start(center: Vector3, member_seed: int, player: Node3D) -> void:
	model.height_query = land.height
	super.start(center, member_seed, player)
	state = &"sniff"
	var aim := bushes[0].global_position - global_position
	rotation.y = atan2(aim.x, aim.z)
	_ground()


func _physics_process(delta: float) -> void:
	_sated -= delta
	if state != &"death" and state != &"hit" and _panic <= 0.0:
		_inspect -= delta
		if _inspect <= 0.0:
			_inspect = 0.2
			_watch()
		if state == &"alert":
			var offset := _player.global_position - global_position
			rotation.y = rotate_toward(rotation.y, atan2(offset.x, offset.z), delta * 1.5)
			_ground()
		elif state == &"eat":
			_bite_in -= delta
			if _bite_in <= 0.0:
				_bush.browse()
				_bite_in = _rng.randf_range(1.0, 1.7)
				if not _bush.ripe():
					_sated = _rng.randf_range(12.0, 25.0)
					_rest()
	super._physics_process(delta)


## Sneaking lets the player observe a meal without startling the animal.
func _watch() -> void:
	var distance := _player.global_position.distance_to(global_position)
	if distance > 11.0:
		_last_observer = Vector3.INF
		return
	var quiet: bool = _player.get("is_sneaking") == true
	if quiet and distance > 5.0:
		return
	var sight := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP,
			_player.global_position + Vector3.UP, 3)
	if not get_world_3d().direct_space_state.intersect_ray(sight).is_empty():
		return
	if distance < (3.0 if quiet else 6.5):
		_start_flight(_player)
	elif _player.global_position.distance_to(_last_observer) > 1.25:
		# Resume foraging if a watcher stays still. A fresh approach
		# draws the bear's attention again.
		_last_observer = _player.global_position
		state = &"alert"
		_speed = 0.0
		_remaining = 3.5


func _rest() -> void:
	state = &"sniff" if _rng.randf() < .74 else &"idle"
	_remaining = _rng.randf_range(2.0, 5.0)
	_speed = 0.0


func _pick_destination() -> void:
	_detour = 0.0
	_bush = null
	if _sated <= 0.0:
		var nearest := INF
		for candidate in bushes:
			var distance := global_position.distance_to(candidate.global_position)
			if candidate.ripe() and distance < nearest and distance > REACH - .14:
				nearest = distance
				_bush = candidate
		if _bush:
			_goal = _bush.global_position
			_remaining = nearest * 1.6 + 6.0
			state = &"walk"
			return
	super._pick_destination()


func _valid_destination(point: Vector3) -> bool:
	return _safe_stride(point) and not land.blocked(point.x, point.z)


func _bank_ahead(point: Vector3) -> bool:
	return absf(point.x - land.river_x(point.z)) < land.width(point.z) + 1.2


func _safe_stride(point: Vector3) -> bool:
	return not _bank_ahead(point) and land.slope(point.x, point.z) < .53 \
			and absf(point.x) < 395 and point.z > -475 and point.z < 215


## Turn around trunks before contact. Keep the first successful side until
## the path to the goal opens so the bear doesn't oscillate behind a tree.
func _walk(delta: float) -> void:
	var offset := (_goal - global_position).slide(Vector3.UP)
	var distance := offset.length() - (REACH if _bush else .4)
	var heading := offset.normalized()
	var angle := atan2(heading.x, heading.z)
	if distance <= .08:
		_speed = 0.0
		if not _bush or not _bush.ripe():
			_rest()
			return
		rotation.y = rotate_toward(rotation.y, angle, delta * 1.65)
		_ground()
		if absf(angle_difference(rotation.y, angle)) < .06:
			state = &"eat"
			_bite_in = 1.4
			_remaining = 10.0
		return
	var probe := minf(1.35, distance)
	if test_move(global_transform, heading * probe):
		if _detour == 0.0:
			_detour = 1.0 if _rng.randf() < .5 else -1.0
		var bypass := false
		for turn: float in [.82, 1.42, -.82, -1.42]:
			var side := heading.rotated(Vector3.UP, turn * _detour)
			if _valid_destination(global_position + side * probe) and not test_move(global_transform, side * probe):
				angle += turn * _detour
				heading = side
				bypass = true
				break
		if not bypass:
			_sated = 6.0
			_rest()
			return
	rotation.y = rotate_toward(rotation.y, angle, delta * 1.65)
	var pace := minf(_walk_speed(), distance * 2.7) * maxf(0, global_basis.z.dot(heading))
	_speed = move_toward(_speed, pace, delta * 2.1)
	var step := global_basis.z * minf(_speed * delta, distance)
	if not _safe_stride(global_position + step) or move_and_collide(step):
		_sated = 6.0
		_rest()
	_ground()


func _ground() -> void:
	var p := global_position
	global_position.y = land.height(p.x, p.z)
	var normal := Vector3(land.height(p.x - .6, p.z) - land.height(p.x + .6, p.z), 1.2,
			land.height(p.x, p.z - .6) - land.height(p.x, p.z + .6))
	var up := global_basis.inverse() * normal.normalized()
	var right := up.cross(Vector3.BACK).normalized()
	model.basis = Basis(right, up, right.cross(up))
