extends "res://scripts/characters/wild_wolf.gd"
## Only the pack test scene uses this controller.

var _bite := MoveDef.new()
var _cooldown := 0.0
var _clock := 0.0
var _resolved := false
var _steer_time := 0.0
var _turn := 0.0


func start(center: Vector3, member_seed: int, player: Node3D) -> void:
	super.start(center, member_seed, player)
	_bite.damage_type = &"pierce"
	_cooldown = 1.0 + get_index() * 0.85


## A diagonal step can clip a narrow inlet even when the far tip is dry.
func _clear_step(step: Vector3) -> bool:
	if _bank_ahead(global_position + step):
		return false
	var near := global_position + step * 0.4
	return WorldGen.get_water_level(near.x, near.z) == -INF


## Try the direct approach, then follow a dry bank while it still closes
## distance to the player. Wait facing the player if they swim out of reach.
func _pursuit_turn(offset: Vector3) -> float:
	var forward := offset.normalized()
	if _clear_step(forward * 1.25):
		return 0.0
	for angle in [PI / 4.0, PI * 0.4]:
		for side in [1.0, -1.0]:
			var turn: float = angle * side
			var flank := forward.rotated(Vector3.UP, turn) * 1.25
			if (offset - flank).length_squared() >= offset.length_squared():
				continue
			if _clear_step(flank):
				return turn
	return INF


func _physics_process(delta: float) -> void:
	if state == &"death":
		super._physics_process(delta)
		return
	combatant.advance(delta)
	_cooldown -= delta
	var target: Combatant = _player.combatant
	var offset := (_player.global_position - global_position) * Vector3(1, 0, 1)
	_speed = 0.0
	if combatant.action in [&"hit", &"recoil"]:
		state = &"hit"
		_cooldown = 0.6
	elif target.action == &"death":
		state = &"idle"
	elif state in [&"lunge", &"snap"]:
		_clock += delta
		if _clock >= _bite.duration():
			state = &"idle"
			_cooldown = _rng.randf_range(0.85, 1.55)
	else:
		var angle := atan2(offset.x, offset.z)
		var chasing := offset.length() > 1.37
		_steer_time -= delta
		if chasing and _steer_time <= 0.0:
			_turn = _pursuit_turn(offset)
			_steer_time = 0.2
		if chasing and is_finite(_turn):
			angle += _turn
		rotation.y = rotate_toward(rotation.y, angle, delta * 4.0)
		state = &"idle"
		if (not chasing or is_finite(_turn)) and absf(angle_difference(rotation.y, angle)) < 0.24:
			if chasing:
				state = &"walk"
				var before := global_position
				move_and_collide(global_basis.z * _walk_speed() * delta)
				_speed = before.distance_to(global_position) / delta
			elif _cooldown <= 0.0:
				var close := offset.length() < 1.17
				state = &"snap" if close else &"lunge"
				_bite.clip = state
				_bite.damage = 90 if close else 140
				_bite.wind_up = 0.18 if close else 0.35
				_bite.active = 0.08
				_bite.recovery = 0.22 if close else 0.43
				_clock = delta
				_resolved = false
	_ground()
	model.update_pose(state, delta, _speed)
	$Head.position = model.transform * model.head_position()
	if state in [&"lunge", &"snap"] and not _resolved and _clock >= _bite.wind_up and _clock <= _bite.wind_up + _bite.active:
		# Compare the animated muzzle against the upright player's capsule.
		var muzzle: Vector3 = model.to_global(model.muzzle_position())
		var axis := _player.global_position
		axis.y = clampf(muzzle.y, axis.y + 0.3, axis.y + 1.5)
		if muzzle.distance_to(axis) <= 0.39:
			_resolved = true
			target.receive_strike(combatant, _bite, -offset, muzzle)
