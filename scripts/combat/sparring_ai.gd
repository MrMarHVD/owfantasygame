extends CharacterBody3D
## A sparring partner alternates pressure and retreat using only visible distance,
## facing and its own resources. Both fighters use the same action clock.

@onready var model: Node3D = $Model
@onready var animator: PlayerAnimator = $Model/AnimationTree
@onready var combatant: Combatant = $Combatant
var target: CharacterBody3D
var duel_over := false
var _pause := 1.5
var _guard_time := 0.0
var _strikes := 0


func _ready() -> void:
	combatant.setup($CharacterSheet)
	animator.setup($Model/AnimationPlayer)
	animator.equip_longsword()


func _physics_process(delta: float) -> void:
	var offset := target.global_position - global_position
	offset.y = 0.0
	var direction := offset.normalized()
	if combatant.action in [&"ready", &"guard"] or combatant.winding_up():
		model.rotation.y = lerp_angle(model.rotation.y, atan2(direction.x, direction.z), 1.0 - exp(-10.0 * delta))
	var motion := Vector3.ZERO
	if not duel_over and is_on_floor():
		motion = direction * _choose_speed(delta, offset.length())
	combatant.advance(delta)
	if combatant.action not in [&"ready", &"guard"] and not duel_over:
		motion = combatant.movement_velocity(model.global_basis.z)
	velocity.x = motion.x
	velocity.z = motion.z
	velocity.y -= get_gravity().length() * delta
	move_and_slide()
	animator.update_combat(combatant.action, combatant.elapsed, model.global_basis.inverse() * get_real_velocity(), is_on_floor(), delta)


func _choose_speed(delta: float, distance: float) -> float:
	if combatant.action not in [&"ready", &"guard"]:
		return 0.0
	_pause = maxf(_pause - delta, 0.0)
	_guard_time = maxf(_guard_time - delta, 0.0)
	var tired := combatant.sheet.get_stat(&"stamina") < 220.0
	combatant.set_guard(_guard_time > 0.0 and not tired)
	if tired or _pause > 0.0:
		return -1.5 if distance < 2.15 else 0.0
	if distance > 1.72:
		return 2.6
	if combatant.request_attack():
		_strikes += 1
		_pause = 0.85
		if _strikes % 2 == 0:
			_guard_time = 0.55
	return 0.0
