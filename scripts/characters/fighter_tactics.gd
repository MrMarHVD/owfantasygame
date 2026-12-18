class_name FighterTactics
extends RefCounted
## One swordsman's decisions, evaluated only while an opponent is visible.
## Movement is desired ground velocity. The actor owns steering and root motion.
## No opponent input, queued move, hit confirmation or hidden stats are read.

const SPRINT := 6.5
const FORMATION_INTERVAL := 0.17
const STRIKE_RANGE := 1.66

var _rng := RandomNumberGenerator.new()
var _seeded := false
var _knight := false
var _side := 1.0
var _opening := true
var _resting := false
var _pause := 0.0
var _guard := 0.0
var _defence_cooldown := 0.0
var _seen_action: StringName
var _seen_time := 0.0
var _response_delay := 0.0
var _rush_time := 0.0
var _answered := false
var _can_link := false
var _formation_timer := 0.0
var _flank := 0.0


func reset() -> void:
	_opening = true
	_seen_action = &""
	_rush_time = 0.0
	_guard = 0.0
	_can_link = false
	_formation_timer = 0.0
	_flank = 0.0


func decide(actor: CharacterBody3D, target: CharacterBody3D, delta: float) -> Vector3:
	var fighter: Combatant = actor.combatant
	var foe: Combatant = target.combatant
	if not _seeded:
		_rng.seed = actor.fighter_seed
		_knight = actor.faction == &"knight"
		_seeded = true
	if _opening:
		_side = -1.0 if _rng.randf() < 0.5 else 1.0
		_pause = _rng.randf_range(0.26, 0.80) if _knight else _rng.randf_range(0.15, 0.57)
		_opening = false
	_pause = maxf(0.0, _pause - delta)
	_guard = maxf(0.0, _guard - delta)
	_defence_cooldown = maxf(0.0, _defence_cooldown - delta)
	var offset := target.global_position - actor.global_position
	offset.y = 0.0
	var distance := offset.length()
	var direction := offset.normalized()
	var tangent := Vector3(direction.z, 0.0, -direction.x)
	var facing: float = actor.model.global_basis.z.dot(direction)
	var stamina := fighter.sheet.get_stat(&"stamina")
	_observe(foe, facing, delta)
	_formation_timer -= delta
	if _formation_timer <= 0.0:
		_flank = _find_flank(actor, target, distance, direction, tangent)
		_formation_timer = FORMATION_INTERVAL
	if fighter.action not in [&"ready", &"guard"]:
		_rush_time = 0.0
		_try_link(fighter, foe, distance, facing, stamina)
		return Vector3.ZERO

	# Withdraw early enough to defend, then rebuild a reserve.
	if _resting:
		_resting = stamina < (480.0 if _knight else 390.0)
	else:
		_resting = stamina < (290.0 if _knight else 220.0)
	if _knight and _evade_rush(fighter, target, direction, tangent, distance, stamina, delta):
		return Vector3.ZERO
	if _can_answer(foe, target, direction, distance):
		_answer(fighter, foe, tangent * _side, stamina)
	fighter.set_guard(_guard > 0.0)
	if fighter.action != &"ready":
		return -direction * 0.7 if distance < 1.15 else Vector3.ZERO

	if _flank != 0.0:
		return tangent * _flank * 2.55 + direction * clampf((distance - 2.55) * 2.2, -1.8, 2.6)

	var exposed := _exposed(foe)
	if _resting or facing < 0.84 or (_pause > 0.0 and not exposed and distance < 3.2):
		var measure := 2.75 if _resting else 2.03
		var radial := clampf((distance - measure) * 2.6, -1.72, 1.85)
		return direction * radial + tangent * _side * 1.12
	return _press(actor, fighter, foe, distance, direction, delta, stamina, exposed)


## Each new visible tell has one reaction time, including occasional late reads.
## A turn away or change of target loses the read entirely.
func _observe(foe: Combatant, facing: float, delta: float) -> void:
	if facing < 0.45:
		_seen_action = &""
		return
	if _seen_action != foe.action:
		_seen_action = foe.action
		_seen_time = 0.0
		_answered = false
		_response_delay = _rng.randf_range(0.17, 0.32) if _knight else _rng.randf_range(0.19, 0.36)
	_seen_time += delta


## Read sustained closing speed before the running cut starts. An attacker
## who checks their run can bait out this expensive sidestep.
func _evade_rush(fighter: Combatant, target: CharacterBody3D, direction: Vector3,
		tangent: Vector3, distance: float, stamina: float, delta: float) -> bool:
	if _seen_action != &"ready" or target.velocity.dot(-direction) < 4.2:
		_rush_time = 0.0
		return false
	_rush_time += delta
	if _rush_time < 0.17 or distance > 3.55 or _defence_cooldown > 0.0 or stamina < 515.0:
		return false
	_rush_time = 0.0
	if _rng.randf() < 0.45 and fighter.request_dodge(tangent * _side):
		_pause = 0.49
		_defence_cooldown = 1.1
		return true
	return false


func _can_answer(foe: Combatant, target: CharacterBody3D, direction: Vector3, distance: float) -> bool:
	if _answered or _defence_cooldown > 0.0 or _seen_action == &"" or _seen_time < _response_delay:
		return false
	if not foe.winding_up() or distance > 2.05 + foe.active_move().lunge:
		return false
	return foe.action == &"spin" or target.model.global_basis.z.dot(-direction) > 0.35


func _answer(fighter: Combatant, foe: Combatant, side: Vector3, stamina: float) -> void:
	_answered = true
	_defence_cooldown = _rng.randf_range(0.68, 1.2)
	var roll := _rng.randf()
	var overhead := foe.action == &"heavy"
	var linear := overhead or foe.action == &"thrust"
	if linear and stamina >= 400.0 and (roll < 0.43 or stamina < foe.active_move().block_cost):
		if fighter.request_dodge(side):
			_guard = 0.0
			_pause = 0.48
			return
	# A clean parry against a fast cut is risky. A late response may miss
	# the short window entirely. Raise the guard against slower sweeps.
	if not overhead and foe.action != &"spin" and roll > (0.68 if _knight else 0.88):
		if fighter.request_parry():
			_guard = 0.0
			_pause = 0.30
			return
	if stamina >= foe.active_move().block_cost and roll < (0.87 if _knight else 0.64):
		_guard = 0.47 if overhead or foe.action == &"spin" else 0.29
		_pause = _guard


func _exposed(foe: Combatant) -> bool:
	if _seen_time < 0.12:
		return false
	if _seen_action in [&"guard_break", &"recoil", &"deflected"]:
		return true
	# Read a missed swing after seeing the blade go past.
	var move := foe.active_move()
	return move != null and _seen_time > move.wind_up + move.active + 0.07


func _press(actor: CharacterBody3D, fighter: Combatant, foe: Combatant, distance: float,
		direction: Vector3, delta: float, stamina: float, exposed: bool) -> Vector3:
	var speed := actor.get_real_velocity().dot(direction)
	var charge := distance > 2.8 and stamina > 530.0 and (not _knight or distance > 4.8)
	if charge and fighter.spend_sprint(delta):
		return direction * SPRINT
	var opener := &"light"
	if distance > 2.05 and distance <= 2.8 and speed > 4.0:
		opener = &"running_cut"
	elif exposed and distance <= 1.99:
		opener = &"thrust" if distance > 1.48 else &"light"
	elif _seen_action == &"guard" and _seen_time > 0.21 and stamina >= 370.0 and distance < 1.9:
		opener = &"heavy"
	elif distance > STRIKE_RANGE:
		return direction * (2.8 if _knight else 3.35)
	elif _rng.randf() < (0.32 if _knight else 0.15):
		opener = &"thrust"
	elif stamina > 470.0 and _rng.randf() < (0.17 if _knight else 0.30):
		opener = &"heavy"
	if fighter.request_attack(opener):
		_side *= -1.0
		_can_link = opener != &"heavy"
		_pause = fighter.active_move().duration() + _rng.randf_range(0.14, 0.58)
	return Vector3.ZERO


## Decide once as the blade goes live. If the target has slipped outside
## reach or an ally is in the arc, leave space instead of committing again.
func _try_link(fighter: Combatant, foe: Combatant, distance: float, facing: float, stamina: float) -> void:
	if not _can_link or fighter.winding_up():
		return
	_can_link = false
	if not fighter.active_move() or _flank != 0.0 or facing < 0.78 or distance > 2.05:
		return
	if stamina < (410.0 if _knight else 310.0) or _rng.randf() > (0.53 if _knight else 0.77):
		return
	var variant := &"light"
	if distance > 1.78:
		variant = &"thrust"
	elif stamina >= 475.0 and (foe.action == &"guard" or _rng.randf() < 0.39):
		variant = &"heavy"
	if fighter.request_attack(variant):
		_pause = _rng.randf_range(1.16, 1.63)


## Yield the near line to a closer ally or one already swinging. Go around
## their outside shoulder and re-enter from a different angle.
func _find_flank(actor: CharacterBody3D, target: CharacterBody3D, distance: float,
		direction: Vector3, tangent: Vector3) -> float:
	if distance > 5.0:
		return 0.0
	for ally in actor.get_tree().get_nodes_in_group(&"faction_fighters"):
		if ally == actor or ally.faction != actor.faction or ally.target != target:
			continue
		var to_target: Vector3 = target.global_position - ally.global_position
		to_target.y = 0.0
		var reach := to_target.length()
		if reach > 3.15 or direction.dot(to_target.normalized()) < 0.35 or ally.combatant.action == &"death":
			continue
		if not ally.combatant.active_move() and (reach > distance + 0.2 or (
				absf(reach - distance) <= 0.2 and ally.fighter_seed > actor.fighter_seed)):
			continue
		var lateral := tangent.dot(to_target)
		return signf(lateral) if absf(lateral) > 0.1 else _side
	return 0.0
