class_name FighterTactics
extends RefCounted
## One melee fighter's decisions, evaluated only while an opponent is visible.
## Movement is desired ground velocity. The actor owns steering and root motion.
## No opponent input, queued move, hit confirmation or hidden stats are read.

const SPRINT := 6.5
const FORMATION_INTERVAL := 0.17
# Comfortable cut distance, including part of the step into contact.
const STRIKE_RANGE := {&"longsword": 1.66, &"shortsword": 1.36, &"battleaxe": 1.98}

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
var _draw_time := 0.0
var _answered := false
var _can_link := false
var _formation_timer := 0.0
var _flank := 0.0


func reset() -> void:
	_opening = true
	_seen_action = &""
	_rush_time = 0.0
	_draw_time = 0.0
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
	var reach: float = STRIKE_RANGE[fighter.weapon_kind]
	var shield := fighter.weapon_kind == &"shortsword"
	if fighter.action not in [&"ready", &"guard"]:
		_rush_time = 0.0
		if shield and fighter.action == &"block":
			# Turn a deflection into a thrust before the opponent resets.
			if fighter.elapsed >= 0.09 and facing > 0.85 and distance < reach + 0.32 and _flank == 0.0 \
					and stamina >= 280.0 and fighter.request_attack(&"light"):
				_guard = 0.0
				_pause = 0.88
		else:
			_try_link(fighter, foe, distance, facing, stamina, reach)
		return Vector3.ZERO

	# Withdraw early enough to defend, then rebuild a reserve.
	var cut_cost := Combatant.weapon_move(fighter.weapon_kind, &"cut_left").stamina_cost
	if _resting:
		_resting = stamina < cut_cost + (300.0 if _knight else 210.0)
	else:
		_resting = stamina < cut_cost + (110.0 if _knight else 40.0)
	if fighter.weapon_kind == &"battleaxe" and distance < 4.0 \
			and _seen_time > 0.16 and target.velocity.dot(-direction) > 4.4 and stamina >= 300.0:
		_guard = 0.6
	if foe.weapon_kind == &"bow":
		_read_bow(fighter, target, direction, tangent, distance, stamina, delta)
	elif _knight and not shield and _evade_rush(fighter, target, direction, tangent, distance, stamina, delta):
		return Vector3.ZERO
	if _can_answer(foe, target, direction, distance):
		_answer(fighter, foe, tangent * _side, stamina)
	fighter.set_guard(_guard > 0.0)
	if fighter.action != &"ready":
		if shield and fighter.action == &"guard":
			# Advance behind the shield, with room to counter.
			return direction * clampf((distance - 1.12) * 2.1, -0.65, 2.45)
		return -direction * 0.7 if distance < 1.15 else Vector3.ZERO

	if _flank != 0.0:
		return tangent * _flank * 2.55 + direction * clampf((distance - 2.55) * 2.2, -1.8, 2.6)

	var exposed := _exposed(foe)
	if _resting or facing < 0.84 or (_pause > 0.0 and not exposed and distance < 3.2):
		var measure := 2.75 if _resting else reach + 0.37
		var radial := clampf((distance - measure) * 2.6, -1.72, 1.85)
		return direction * radial + tangent * _side * 1.12
	return _press(actor, fighter, foe, distance, direction, delta, stamina, exposed, reach)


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


## Read the bend of a visible bow aimed down this lane. Keep the shield
## raised after release for the estimated flight time. A feint also works.
func _read_bow(fighter: Combatant, target: CharacterBody3D, direction: Vector3,
		tangent: Vector3, distance: float, stamina: float, delta: float) -> void:
	if _seen_action == &"" or target.model.global_basis.z.dot(-direction) < 0.94 \
			or not target.bow.drawing():
		_draw_time = 0.0
		return
	_draw_time += delta
	if _draw_time < _response_delay or distance < 1.6:
		return
	if fighter.weapon_kind == &"shortsword" and stamina >= 80.0:
		if target.bow.power() >= 0.54:
			_guard = 0.12 + distance / target.bow.SPEED
	elif target.bow.power() >= 0.97 and _defence_cooldown <= 0.0 and stamina > 520.0:
		_defence_cooldown = 1.25
		if _rng.randf() < (0.51 if _knight else 0.31):
			fighter.request_dodge(tangent * _side)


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
	if not foe.winding_up() or distance > STRIKE_RANGE[foe.weapon_kind] + 0.39 + foe.active_move().lunge:
		return false
	return foe.action == &"spin" or target.model.global_basis.z.dot(-direction) > 0.35


func _answer(fighter: Combatant, foe: Combatant, side: Vector3, stamina: float) -> void:
	_answered = true
	_defence_cooldown = _rng.randf_range(0.68, 1.2)
	var roll := _rng.randf()
	var overhead := foe.action == &"heavy"
	var linear := overhead or foe.action == &"thrust"
	var move := foe.active_move()
	var cost := fighter.guard_cost(move)
	var cover := maxf(0.24, move.wind_up + move.active - _seen_time)
	if fighter.weapon_kind == &"shortsword" and stamina >= cost and roll < 0.82:
		_guard = cover
		_pause = cover
		return
	if linear and stamina >= 400.0 and (roll < 0.43 or stamina < cost):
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
	if stamina >= cost and roll < (0.87 if _knight else 0.64):
		_guard = cover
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
		direction: Vector3, delta: float, stamina: float, exposed: bool, reach: float) -> Vector3:
	var speed := actor.get_real_velocity().dot(direction)
	var run := Combatant.weapon_move(fighter.weapon_kind, &"running_cut")
	var rush_range := reach + run.lunge - 0.46
	var charge := distance > rush_range and stamina > run.stamina_cost + 305.0 \
			and (not _knight or distance > 4.8 or foe.weapon_kind == &"bow")
	if charge and fighter.spend_sprint(delta):
		return direction * SPRINT
	var heavy := Combatant.weapon_move(fighter.weapon_kind, &"heavy")
	var axe := fighter.weapon_kind == &"battleaxe"
	var opener := &"light"
	if axe and (foe.weapon_kind == &"bow" or foe.get_parent().get("is_mage")):
		# Chase a retreating target far enough to still connect after wind-up.
		reach = 1.32
	if axe and distance < 1.05:
		# The edge passes outside a chest pressed against the haft.
		# Step back on a diagonal to make space for the next swing.
		return -direction * 2.85 + Vector3(direction.z, 0, -direction.x) * _side * 1.1
	if distance > (2.76 if axe else reach + 0.39) and distance <= rush_range and speed > 4.0:
		opener = &"running_cut"
	elif exposed and distance <= reach + 0.33:
		opener = &"thrust" if distance > reach - 0.18 else &"light"
	elif _seen_action == &"guard" and _seen_time > 0.21 and stamina >= heavy.stamina_cost + 60.0 \
			and distance < reach + 0.24:
		opener = &"heavy"
	elif distance > reach:
		return direction * (2.8 if _knight else 3.35)
	elif axe and foe.weapon_kind == &"shortsword" and _rng.randf() < 0.62:
		opener = &"thrust"
	elif axe and stamina > heavy.stamina_cost + 135.0 and _rng.randf() < 0.38:
		# The axe can power through a light hit late in its wind-up.
		opener = &"heavy"
	elif _rng.randf() < (0.32 if _knight else 0.15):
		opener = &"thrust"
	elif not axe and stamina > heavy.stamina_cost + 160.0 and _rng.randf() < (0.17 if _knight else 0.30):
		opener = &"heavy"
	if fighter.request_attack(opener):
		_side *= -1.0
		_can_link = opener != &"heavy"
		_pause = fighter.active_move().duration() + _rng.randf_range(0.14, 0.58)
	return Vector3.ZERO


## Decide once as the blade goes live. If the target has slipped outside
## reach or an ally is in the arc, leave space instead of committing again.
func _try_link(fighter: Combatant, foe: Combatant, distance: float, facing: float,
		stamina: float, reach: float) -> void:
	if not _can_link or fighter.winding_up():
		return
	_can_link = false
	if fighter.weapon_kind == &"battleaxe" and distance < 0.85:
		return
	if not fighter.active_move() or _flank != 0.0 or facing < 0.78 or distance > reach + 0.39:
		return
	var reserve := Combatant.weapon_move(fighter.weapon_kind, &"thrust").stamina_cost
	if stamina < reserve + (190.0 if _knight else 90.0) or _rng.randf() > (0.53 if _knight else 0.77):
		return
	var spin := Combatant.weapon_move(fighter.weapon_kind, &"spin")
	var variant := &"light"
	if distance > reach + 0.12:
		variant = &"thrust"
	elif stamina >= spin.stamina_cost + 205.0 and (foe.action == &"guard" or _rng.randf() < 0.39):
		variant = &"heavy"
	if fighter.request_attack(variant):
		var current := fighter.active_move()
		# Estimate how long this weapon's next blow will take. A broken
		# chain leaves an opening, just as an interrupted opener does.
		var next := spin
		if variant != &"heavy":
			var clip := &"thrust" if variant == &"thrust" else &"cut_right"
			next = Combatant.weapon_move(fighter.weapon_kind, clip)
		_pause = current.active + current.recovery + next.duration() + _rng.randf_range(0.08, 0.42)


## Yield the near line to a closer ally or one already swinging. Go around
## their outside shoulder and re-enter from a different angle.
func _find_flank(actor: CharacterBody3D, target: CharacterBody3D, distance: float,
		direction: Vector3, tangent: Vector3) -> float:
	if distance > 5.0:
		return 0.0
	for ally in FighterGrid.nearby(actor.get_tree(), target.global_position, 3.15):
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
