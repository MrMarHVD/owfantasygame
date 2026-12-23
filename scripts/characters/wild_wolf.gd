extends HerdAnimal
## Wild wolves patrol until the player comes close or hits a pack member.
## Only wolves in pursuit pay for continuous steering and bite checks.

const NOTICE := 16.0
const LOSE := 32.0
const LEASH := 56.0
const CHASE_SPEED := 4.2
const EYES := Vector3.UP * 0.78

var _hunting := false
var _alert := 0.0
var _check_in := 0.0
var _bite := MoveDef.new()
var _cooldown := 0.0
var _clock := 0.0
var _resolved := false
var _steer_time := 0.0
var _turn := 0.0


func start(center: Vector3, member_seed: int, player: Node3D) -> void:
	super.start(center, member_seed, player)
	_bite.damage_type = &"piercing"
	_cooldown = 1.0 + (get_index() % 3) * 0.65


func _rest() -> void:
	state = &"sniff" if _rng.randf() < 0.6 else &"idle"
	_remaining = _rng.randf_range(1.5, 5.0)
	_speed = 0.0


func _pick_destination() -> void:
	for sibling in get_parent().get_children():
		if sibling == self:
			break
		if not sibling.is_in_group("wolves") or sibling.state == &"death":
			continue
		var scout: Vector3 = sibling.global_position
		if global_position.distance_squared_to(scout) > 25.0:
			# Approach on a flank rather than steering into another wolf.
			var flank := Vector3.BACK.rotated(Vector3.UP, _rng.randf() * TAU) * 2.0
			var goal := scout + flank
			if _valid_destination(goal):
				_goal = goal
				_remaining = 9.0
				state = &"walk"
				return
		break
	super._pick_destination()


func _prey() -> Combatant:
	var form := _player.get("active_form") as CharacterBody3D
	return form.combatant if form else _player.combatant


## Even a fatal blow alerts the rest of this pack. A ranged attacker can
## draw the wolves out from farther away than their normal detection range.
func _alarm_herd(attacker: Combatant) -> void:
	if _player == self or attacker != _prey():
		return
	for sibling in get_parent().get_children():
		if sibling.is_in_group("wolves") and sibling._home == _home and sibling.state != &"death":
			sibling._alert = 6.0


func _clear_line(point: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(global_position + EYES, point, 1 | 2)
	query.hit_from_inside = true
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _pursue(delta: float) -> bool:
	_alert = maxf(0.0, _alert - delta)
	var distance := global_position.distance_squared_to(_player.global_position)
	if distance > LEASH * LEASH or _player == self or _prey().action == &"death":
		_alert = 0.0
		return false
	if _alert > 0.0:
		return true
	if _hunting:
		return distance < LOSE * LOSE
	_check_in -= delta
	if distance > NOTICE * NOTICE or _check_in > 0.0:
		return false
	_check_in = 0.22
	return _clear_line(_player.global_position + Vector3.UP)


## A diagonal step can clip a narrow inlet even when the far tip is dry.
func _clear_step(step: Vector3) -> bool:
	if _bank_ahead(global_position + step):
		return false
	var near := global_position + step * 0.4
	return WorldGen.get_water_level(near.x, near.z) == -INF \
			and WorldGen.get_slope_degrees(near.x, near.z) < 46.0 \
			and _clear_line(global_position + EYES + step)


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
	if state == &"death" or not _pursue(delta):
		if _hunting and state != &"death":
			_hunting = false
			_rest()
		super._physics_process(delta)
		return
	if not _hunting:
		_hunting = true
		_accumulated = 0.0
		_steer_time = 0.0
	combatant.advance(delta)
	_cooldown -= delta
	var target: Combatant = _prey()
	var offset := (_player.global_position - global_position) * Vector3(1, 0, 1)
	_speed = 0.0
	if combatant.action in [&"hit", &"recoil"]:
		state = &"hit"
		_cooldown = 0.6
	elif state in [&"lunge", &"snap"]:
		_clock += delta
		if _clock >= _bite.duration():
			state = &"idle"
			_cooldown = _rng.randf_range(0.85, 1.55)
	else:
		# A bank tilts the shoulder away from the feet. Near contact aim
		# from the tilted neck, otherwise steep cross-slopes spoil every bite.
		var neck := model.global_basis.y.slide(Vector3.UP) * EYES.y
		var aim := offset - neck * (1.0 - smoothstep(1.5, 3.0, offset.length()))
		var angle := atan2(aim.x, aim.z)
		var chasing := aim.length() > 1.37 and offset.length() > 1.19
		_steer_time -= delta
		if chasing and _steer_time <= 0.0:
			_turn = _pursuit_turn(aim)
			_steer_time = 0.2
		if chasing and is_finite(_turn):
			angle += _turn
		rotation.y = rotate_toward(rotation.y, angle, delta * 4.0)
		state = &"idle"
		if (not chasing or is_finite(_turn)) and absf(angle_difference(rotation.y, angle)) < 0.24:
			if chasing:
				state = &"walk"
				var before := global_position
				var step := global_basis.z * CHASE_SPEED * combatant.sheet.get_stat(&"move_speed") * delta
				var hit := _try_step(step)
				if hit:
					_steer_time = 0.0
					_try_step(hit.get_remainder().slide(hit.get_normal()).slide(Vector3.UP))
				_speed = before.distance_to(global_position) / delta
			elif _cooldown <= 0.0:
				var close := aim.length() < 1.17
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
		if muzzle.distance_to(axis) <= 0.39 and _clear_line(axis):
			_resolved = true
			target.receive_strike(combatant, _bite, -offset, muzzle)


## Steering is throttled. Check the exact footfall even between two probes
## when a turn or a collision can push a wolf over an irregular shoreline.
func _try_step(step: Vector3) -> KinematicCollision3D:
	var foot := global_position + step
	if WorldGen.get_water_level(foot.x, foot.z) != -INF:
		_steer_time = 0.0
		return null
	return move_and_collide(step)
