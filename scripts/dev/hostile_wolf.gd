extends "res://scripts/characters/wild_wolf.gd"
## Only the pack test scene uses this controller.

var _bite := MoveDef.new()
var _cooldown := 0.0
var _clock := 0.0
var _resolved := false


func start(center: Vector3, member_seed: int, player: Node3D) -> void:
	super.start(center, member_seed, player)
	_bite.damage_type = &"pierce"
	_cooldown = 1.0 + get_index() * 0.85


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
		rotation.y = rotate_toward(rotation.y, angle, delta * 4.0)
		state = &"idle"
		if absf(angle_difference(rotation.y, angle)) < 0.24:
			if offset.length() > 1.37:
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
