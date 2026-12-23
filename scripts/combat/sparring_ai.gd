extends CharacterBody3D
## Alternates pressure and retreat using distance, facing, visible wind-ups
## and its own resources. Both fighters use the same action clock.

const SPRINT_SPEED := 6.5

@onready var model: Node3D = $Model
@onready var animator: PlayerAnimator = $Model/AnimationTree
@onready var combatant: Combatant = $Combatant
var target: CharacterBody3D
var duel_over := false
var _pause := 1.5
var _guard_time := 0.0
var _strikes := 0
var _observed := 0.0
var _side := 1.0
var _guard_cooldown := 0.0
var _can_link := false
var _last_opener: StringName
var _fatal_impulse := Vector3.ZERO
var _fatal_point := Vector3.ZERO
var _open_hands: Mesh


func _ready() -> void:
	combatant.setup($CharacterSheet)
	animator.setup($Model/AnimationPlayer)
	_open_hands = $Model/Skeleton3D/Hands.mesh
	_equip()
	combatant.struck.connect(_on_struck)


func _equip() -> void:
	BladeAudio.equip(combatant)
	animator.equip_longsword()


func _on_struck(_attacker: Combatant, point: Vector3, direction: Vector3, _kind: StringName, damage: float) -> void:
	if combatant.action == &"death":
		_fatal_impulse = direction * clampf(damage * 0.16, 36.0, 72.0)
		_fatal_point = point


func _physics_process(delta: float) -> void:
	if combatant.action == &"death":
		var ragdoll := HumanoidRagdoll.new()
		add_child(ragdoll)
		$Model/Skeleton3D/Hands.mesh = _open_hands
		ragdoll.start($Model/Skeleton3D, get_real_velocity(), _fatal_impulse, _fatal_point)
		$CollisionShape3D.disabled = true
		set_physics_process(false)
		return
	var offset := target.global_position - global_position
	offset.y = 0.0
	var direction := offset.normalized()
	var first_person: bool = target.first_person
	var tracking := combatant.winding_up()
	# Commit to the line early enough to let a sidestep beat the overhead.
	if not first_person and tracking:
		tracking = combatant.elapsed < 0.22 and combatant.action != &"spin"
	if combatant.action in [&"ready", &"guard"] or tracking:
		model.rotation.y = lerp_angle(model.rotation.y, atan2(direction.x, direction.z), 1.0 - exp(-10.0 * delta))
	var motion := Vector3.ZERO
	if not duel_over and is_on_floor():
		var tangent := Vector3(direction.z, 0, -direction.x) * _side
		var distance := offset.length()
		var facing := model.global_basis.z.dot(direction)
		if first_person:
			facing = model.global_basis.z.dot(global_position.direction_to(target.global_position))
		var pace := _choose_speed(delta, distance, facing, tangent, first_person)
		motion = direction * pace
		if _pause > 0 and _strikes > 0 and distance < 3.0:
			motion += tangent * (0.78 if first_person else 1.15)
		# Scale the target only. The previous frame's speed already accounts
		# for chill or haste. Committed steps below use their authored travel.
		motion *= maxf(0.0, combatant.sheet.get_stat(&"move_speed"))
		if pace == SPRINT_SPEED:
			var speed := maxf(0.0, velocity.dot(direction))
			motion = direction * move_toward(speed, motion.length(), delta * 14.0)
	combatant.advance(delta, is_on_floor())
	if combatant.action not in [&"ready", &"guard"] and not duel_over:
		motion = combatant.movement_velocity(model.global_basis.z)
	velocity.x = motion.x
	velocity.z = motion.z
	velocity.y -= get_gravity().length() * delta
	move_and_slide()
	animator.update_combat(combatant.action, combatant.elapsed,
			model.global_basis.inverse() * get_real_velocity(), is_on_floor(), delta, combatant.follow_up(), target)


func _choose_speed(delta: float, distance: float, facing: float, tangent: Vector3, first_person: bool) -> float:
	if combatant.action not in [&"ready", &"guard"]:
		if not first_person:
			_observed = 0.0
			_try_return(distance)
		return 0.0
	_can_link = false
	_pause = maxf(_pause - delta, 0.0)
	_guard_time = maxf(_guard_time - delta, 0.0)
	var stamina := combatant.sheet.get_stat(&"stamina")
	var tired := stamina < (220.0 if first_person else 320.0)
	_guard_cooldown = maxf(0.0, _guard_cooldown - delta)
	# React only to sustained, visible wind-up in striking distance.
	# Committed attacks cannot be cancelled. A feint in spacing can
	# draw the guard early and leave the next exchange open.
	var threat := target.get_node("Combatant") as Combatant
	var reach := 2.3
	if not first_person and threat.action in [&"thrust", &"heavy", &"running_cut", &"plunge"]:
		reach = 2.85
	if threat.winding_up() and distance <= reach and facing > 0.5:
		_observed += delta
	else:
		_observed = 0.0
	if _observed >= 0.18 and _guard_cooldown <= 0 and not tired:
		# Step off line on a visible high wind-up. A quick cut can draw
		# out a block first, leaving the following heavy unanswered.
		if not first_person and threat.action in [&"heavy", &"plunge"] and stamina >= 500:
			if combatant.request_dodge(tangent):
				_guard_cooldown = 2.4
				_pause = 0.24
				return 0.0
		_guard_time = 0.52 if threat.action in [&"heavy", &"spin"] else 0.36
		_guard_cooldown = 2.4
		_pause = 0.39
	combatant.set_guard(_guard_time > 0.0 and not tired)
	if _guard_time > 0.0 and not tired:
		return -0.5 if distance < 1.1 else 0.0
	if tired or _pause > 0.0:
		if first_person:
			return -1.5 if distance < 2.15 else 0.0
		return clampf((distance - 2.45) * 2.5, -1.7, 1.1)
	if not first_person:
		return _orbit_speed(delta, distance, facing, stamina, threat)
	if distance > 1.72:
		return 2.6
	if combatant.request_attack():
		_strikes += 1
		_side *= -1.0
		_pause = 0.34 if _strikes % 3 == 1 else 0.93
		if _strikes % 2 == 0:
			_guard_time = 0.55
	return 0.0


## Close on a passive opponent, pressure a sustained guard, or rush a retreat.
## Spend the same stamina as the player. Keep a reserve before engaging again.
func _orbit_speed(delta: float, distance: float, facing: float, stamina: float, threat: Combatant) -> float:
	if facing < 0.85:
		return 0.0

	var opener := &"light"
	var guarded := threat.action == &"guard" and threat.elapsed > 0.2
	if distance > 2.8 and stamina > 450.0 and combatant.spend_sprint(delta):
		return SPRINT_SPEED
	if distance > 2.1 and distance <= 2.8 and get_real_velocity().dot(model.global_basis.z) > 4.0:
		opener = &"running_cut"
	elif _last_opener == &"cut_left" or (guarded and _last_opener != &"heavy"):
		if distance > 1.82:
			return 2.6
		opener = &"heavy"
	elif distance > 1.72:
		return 2.6

	if combatant.request_attack(opener):
		_last_opener = combatant.action
		_strikes += 1
		_side *= -1.0
		_can_link = opener == &"light"
		_pause = 0.94 if opener == &"heavy" else 0.47
		_guard_cooldown = maxf(_guard_cooldown, 0.37)
	return 0.0


## Make this choice once when the first blade goes live. Retreating before
## then can shorten the string. Blocking or parrying cancels a queued return.
func _try_return(distance: float) -> void:
	if not _can_link or combatant.winding_up():
		return
	_can_link = false
	if combatant.action not in [&"cut_left", &"cut_right", &"thrust"] or distance > 2.1:
		return
	var stamina := combatant.sheet.get_stat(&"stamina")
	if stamina < 390.0:
		return
	var turn := stamina >= 500.0 and _strikes % 3 == 1
	if combatant.request_attack(&"heavy" if turn else &"light"):
		_pause = 1.05
		_guard_cooldown = maxf(_guard_cooldown, 0.5)
