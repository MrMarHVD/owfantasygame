extends CharacterBody3D
## First- and third-person player controller: camera-relative movement, walk/run/sprint,
## sneaking with a crouched capsule, jumping, step-up on small ledges, and an
## orbit camera on a SpringArm3D. Drives PlayerAnimator from the actual motion.
##
## Origin is at the feet. Physics layer 3 (player), collides with terrain, props and characters.

const WALK_SPEED := 1.4
const RUN_SPEED := 3.8
const SPRINT_SPEED := 6.5
const SNEAK_SPEED := 1.4
const GROUND_ACCELERATION := 14.0
const GROUND_DECELERATION := 16.0
const AIR_ACCELERATION := 2.5
const JUMP_VELOCITY := 4.6
const TURN_SPEED := 10.0          ## how fast the model turns to face movement (1/s)
const STEP_HEIGHT := 0.35
const STAND_HEIGHT := 1.8
const SNEAK_HEIGHT := 1.2
const CAPSULE_RADIUS := 0.3

const MOUSE_SENSITIVITY := 0.0025
const PITCH_MIN := deg_to_rad(-70.0)
const PITCH_MAX := deg_to_rad(50.0)
const ZOOM_MIN := 1.2
const ZOOM_MAX := 6.0
const ZOOM_STEP := 0.4
const ZOOM_SPEED := 3.0
const CAMERA_HEIGHT_STANDING := 1.62
const CAMERA_HEIGHT_SNEAKING := 1.15
const SHOULDER_OFFSET := 0.45

@onready var model: Node3D = $Model
@onready var animation_player: AnimationPlayer = $Model/AnimationPlayer
@onready var animator: PlayerAnimator = $Model/AnimationTree
@onready var collision_shape: CollisionShape3D = $CollisionShape3D
@onready var ceiling_check: ShapeCast3D = $CeilingCheck
@onready var camera_rig: Node3D = $CameraRig
@onready var camera_pitch: Node3D = $CameraRig/Pitch
@onready var shoulder: Node3D = $CameraRig/Pitch/Shoulder
@onready var spring_arm: SpringArm3D = $CameraRig/Pitch/Shoulder/SpringArm3D
@onready var _orbit: Camera3D = $CameraRig/Pitch/Shoulder/SpringArm3D/Camera3D

@onready var camera: Camera3D = _orbit
@onready var _eyes: Camera3D = $CameraRig/Pitch/Eyes
var first_person := false

@onready var combatant: Combatant = $Combatant
var opponent: CharacterBody3D
var target_locked := false
var duel_over := false
var _attack_pressed := false
var sword_drawn := false

var is_sneaking := false
var is_walk_toggled := false
var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)

var _camera_yaw := 0.0
var _camera_pitch := deg_to_rad(-12.0)
var _target_zoom := 3.4
var _zoom_delay := 0.0
var _camera_height := CAMERA_HEIGHT_STANDING
var _model_yaw := 0.0
var _turn_rate := 0.0
var _air_time := 0.0
var _was_on_floor := true
var _capsule: CapsuleShape3D


func _ready() -> void:
	_capsule = collision_shape.shape.duplicate()
	collision_shape.shape = _capsule
	_set_capsule_height(STAND_HEIGHT)
	animator.setup(animation_player)
	combatant.setup($CharacterSheet)
	combatant.axe_stopped.connect(animator.stop_chop)
	BladeAudio.equip(combatant)
	camera_rig.top_level = true
	camera_rig.global_position = global_position + Vector3.UP * _camera_height
	_model_yaw = model.rotation.y
	_camera_yaw = _model_yaw + PI
	spring_arm.add_excluded_object(get_rid())
	if not _is_headless():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_eyes.cull_mask = _orbit.cull_mask & ~PlayerAppearance.HEAD_LAYER
	camera.make_current()


func set_first_person(enabled: bool) -> void:
	first_person = enabled
	camera = _eyes if enabled else _orbit
	animator.first_person = enabled
	_camera_pitch = maxf(_camera_pitch, deg_to_rad(-89.0) if enabled else PITCH_MIN)
	_update_camera(0.0)
	camera.make_current()


func equip_weapon(weapon: StringName) -> void:
	if opponent or combatant.action != &"ready" or weapon not in [&"axe", &"sword", &""]:
		return
	if is_sneaking and weapon != &"":
		_toggle_sneak()
		if is_sneaking:
			return
	if weapon == &"" and sword_drawn:
		animator.sheathe_longsword()
	sword_drawn = weapon != &""
	combatant.using_axe = weapon == &"axe"
	if sword_drawn:
		animator.equip_longsword(combatant.using_axe)
	_attack_pressed = false


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_mouse_capture"):
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		if (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return
	if event.is_action_pressed("toggle_view") and combatant.action != &"death":
		set_first_person(not first_person)
	var axe := event.is_action_pressed("toggle_axe")
	if axe or event.is_action_pressed("toggle_sword"):
		var weapon := &"axe" if axe else &"sword"
		equip_weapon(&"" if sword_drawn and axe == combatant.using_axe else weapon)
	if (opponent or sword_drawn) and event.is_action_pressed("attack"):
		_attack_pressed = true
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion := event as InputEventMouseMotion
		rotate_camera(-motion.relative.x * MOUSE_SENSITIVITY, -motion.relative.y * MOUSE_SENSITIVITY)
	if event.is_action_pressed("zoom_in") or event.is_action_pressed("zoom_out"):
		set_zoom(_target_zoom + (-ZOOM_STEP if event.is_action_pressed("zoom_in") else ZOOM_STEP))
		_zoom_delay = ZOOM_STEP / ZOOM_SPEED
	if event is InputEventMouseButton and event.pressed:
		var button := (event as InputEventMouseButton).button_index
		if button == MOUSE_BUTTON_WHEEL_UP:
			set_zoom(_target_zoom - ZOOM_STEP)
		elif button == MOUSE_BUTTON_WHEEL_DOWN:
			set_zoom(_target_zoom + ZOOM_STEP)
	if not opponent and not sword_drawn and event.is_action_pressed("sneak"):
		_toggle_sneak()
	if event.is_action_pressed("walk_toggle"):
		is_walk_toggled = not is_walk_toggled


## Orbits the camera; yaw/pitch deltas in radians.
func rotate_camera(yaw_delta: float, pitch_delta: float) -> void:
	_camera_yaw = wrapf(_camera_yaw + yaw_delta, -PI, PI)
	_camera_pitch = clampf(_camera_pitch + pitch_delta, deg_to_rad(-89.0) if first_person else PITCH_MIN, PITCH_MAX)


func set_zoom(distance: float) -> void:
	if first_person:
		return
	_target_zoom = clampf(distance, ZOOM_MIN, ZOOM_MAX)


func _physics_process(delta: float) -> void:
	var input_vector := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var camera_basis := Basis(Vector3.UP, _camera_yaw)
	var move_direction := camera_basis * Vector3(input_vector.x, 0.0, input_vector.y)
	move_direction.y = 0.0
	if move_direction.length() > 1.0:
		move_direction = move_direction.normalized()

	if opponent or sword_drawn:
		_armed_step(delta, move_direction, -camera_basis.z)
		if sword_drawn:
			combatant.sample_blade(animator.blade_segment())
		return

	combatant.advance(delta)
	var target_speed := _target_speed() * move_direction.length()
	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	var target_velocity := move_direction.normalized() * target_speed if target_speed > 0.0 else Vector3.ZERO

	if is_on_floor():
		var rate := GROUND_ACCELERATION if target_velocity.length() > horizontal.length() else GROUND_DECELERATION
		horizontal = horizontal.move_toward(target_velocity, rate * delta)
		if Input.is_action_just_pressed("jump"):
			if is_sneaking:
				_toggle_sneak()
			velocity.y = JUMP_VELOCITY
			animator.play_jump()
	else:
		horizontal = horizontal.move_toward(target_velocity, AIR_ACCELERATION * delta)
		velocity.y -= gravity * delta

	velocity.x = horizontal.x
	velocity.z = horizontal.z
	var was_on_floor := is_on_floor()
	_move_with_step_up(delta, was_on_floor)

	_update_air_state(delta)
	_update_facing(delta, -camera_basis.z if first_person else move_direction)
	var ground_speed := Vector2(get_real_velocity().x, get_real_velocity().z).length()
	if not is_on_floor():
		ground_speed = Vector2(velocity.x, velocity.z).length()
	animator.update_state(delta, ground_speed, is_sneaking, _air_time > 0.15, _turn_rate)


func enter_duel(target: CharacterBody3D) -> void:
	opponent = target
	animator.equip_longsword()


## Aiming is independent of travel. Freeze facing once the blade becomes live.
func _armed_step(delta: float, direction: Vector3, aim: Vector3) -> void:
	var grounded := is_on_floor()
	var active := not duel_over and (_is_headless() or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED)
	if active and opponent and Input.is_action_just_pressed("lock_target"):
		target_locked = not target_locked
	if target_locked:
		var offset := opponent.global_position - global_position
		aim = Vector3(offset.x, 0, offset.z).normalized()
		_camera_yaw = lerp_angle(_camera_yaw, atan2(-aim.x, -aim.z), 1.0 - exp(-12.0 * delta))
	if not active:
		direction = Vector3.ZERO
	combatant.set_guard(active and grounded and Input.is_action_pressed("guard"))
	if active and grounded:
		if Input.is_action_just_pressed("dodge"):
			combatant.request_dodge(direction)
		elif Input.is_action_just_pressed("parry"):
			combatant.request_parry()
		elif _attack_pressed:
			combatant.request_attack()
		elif Input.is_action_just_pressed("jump") and combatant.action == &"ready":
			velocity.y = JUMP_VELOCITY
	_attack_pressed = false
	combatant.advance(delta, is_on_floor())
	if not duel_over and (combatant.action in [&"ready", &"guard", &"parry"] or combatant.winding_up()):
		_update_facing(delta, aim)
	elif first_person:
		# Do not spin a committed strike by turning the view mid-swing.
		var facing := _model_yaw + PI
		_camera_yaw = facing + clampf(angle_difference(facing, _camera_yaw), -0.65, 0.65)
	var motion := combatant.movement_velocity(model.global_basis.z)
	if combatant.action in [&"ready", &"guard"]:
		var speed := WALK_SPEED if is_walk_toggled or combatant.action == &"guard" else RUN_SPEED
		var sprint := grounded and not direction.is_zero_approx() and Input.is_action_pressed("sprint")
		if sprint and combatant.action == &"ready" and (not opponent or combatant.spend_sprint(delta)):
			speed = SPRINT_SPEED
		var acceleration := GROUND_ACCELERATION if grounded else AIR_ACCELERATION
		motion = Vector3(velocity.x, 0, velocity.z).move_toward(direction * speed, acceleration * delta)
	if duel_over:
		motion = Vector3.ZERO
	velocity.x = motion.x
	velocity.z = motion.z
	velocity.y -= gravity * delta
	_move_with_step_up(delta, grounded)
	animator.update_combat(combatant.action, combatant.elapsed,
			model.global_basis.inverse() * get_real_velocity(), is_on_floor(), delta, combatant.follow_up(), opponent)


func _process(delta: float) -> void:
	if first_person and combatant.action == &"death":
		set_first_person(false)
	# A tap moves one wheel step. Continue at constant speed when held.
	var held := Input.get_axis("zoom_in", "zoom_out")
	var duration := maxf(0.0, delta - _zoom_delay)
	_zoom_delay = maxf(0.0, _zoom_delay - delta)
	if held != 0.0:
		set_zoom(_target_zoom + held * ZOOM_SPEED * duration)
	_update_camera(delta)


func _target_speed() -> float:
	if is_sneaking:
		return SNEAK_SPEED
	if Input.is_action_pressed("sprint"):
		return SPRINT_SPEED
	if is_walk_toggled:
		return WALK_SPEED
	return RUN_SPEED


## move_and_slide, plus a step-up attempt when a low obstacle blocks us on the ground.
func _move_with_step_up(delta: float, was_on_floor: bool) -> void:
	var start := global_transform
	var horizontal_motion := Vector3(velocity.x, 0.0, velocity.z) * delta
	move_and_slide()
	if not was_on_floor or horizontal_motion.length() < 0.001:
		return
	var achieved := (global_position - start.origin) * Vector3(1.0, 0.0, 1.0)
	if achieved.length() > horizontal_motion.length() * 0.6:
		return
	if not is_on_wall():
		return
	# Try: up by STEP_HEIGHT, forward, then back down onto the step.
	var test_transform := start
	var up := Vector3.UP * STEP_HEIGHT
	if test_move(test_transform, up):
		return
	test_transform.origin += up
	if test_move(test_transform, horizontal_motion):
		return
	test_transform.origin += horizontal_motion
	var down_collision := KinematicCollision3D.new()
	if not test_move(test_transform, -up, down_collision):
		return
	var floor_normal := down_collision.get_normal()
	if floor_normal.angle_to(Vector3.UP) > floor_max_angle:
		return
	test_transform.origin += down_collision.get_travel()
	global_transform = test_transform
	apply_floor_snap()


func _update_air_state(delta: float) -> void:
	if is_on_floor():
		if not _was_on_floor and _air_time > 0.35:
			var horizontal_speed := Vector2(velocity.x, velocity.z).length()
			if horizontal_speed < 2.0:
				animator.play_land()
		_air_time = 0.0
	else:
		_air_time += delta
	_was_on_floor = is_on_floor()


func _update_facing(delta: float, move_direction: Vector3) -> void:
	var previous_yaw := _model_yaw
	if move_direction.length() > 0.1:
		var target_yaw := atan2(move_direction.x, move_direction.z)
		var turn_speed := TURN_SPEED if is_on_floor() else TURN_SPEED * 0.3
		_model_yaw = target_yaw if first_person else lerp_angle(_model_yaw, target_yaw, 1.0 - exp(-turn_speed * delta))
	model.rotation.y = _model_yaw
	_turn_rate = lerpf(_turn_rate, angle_difference(previous_yaw, _model_yaw) / maxf(delta, 0.0001), 1.0 - exp(-delta * 8.0))


func _toggle_sneak() -> void:
	if is_sneaking:
		if _is_blocked_overhead():
			return
		is_sneaking = false
		_set_capsule_height(STAND_HEIGHT)
	else:
		is_sneaking = true
		_set_capsule_height(SNEAK_HEIGHT)


func _is_blocked_overhead() -> bool:
	ceiling_check.force_shapecast_update()
	return ceiling_check.is_colliding()


func _set_capsule_height(height: float) -> void:
	_capsule.radius = CAPSULE_RADIUS
	_capsule.height = height
	collision_shape.position = Vector3(0.0, height * 0.5, 0.0)


func _update_camera(delta: float) -> void:
	var target_height := CAMERA_HEIGHT_SNEAKING if is_sneaking else CAMERA_HEIGHT_STANDING
	_camera_height = lerpf(_camera_height, target_height, 1.0 - exp(-delta * 5.0))
	var target := global_position + Vector3.UP * _camera_height
	var follow := camera_rig.global_position
	# Follow horizontally quickly, vertically a little softer (smooths steps and bumps).
	var horizontal_blend := 1.0 - exp(-delta * 18.0)
	var vertical_blend := 1.0 - exp(-delta * 10.0)
	follow.x = lerpf(follow.x, target.x, horizontal_blend)
	follow.z = lerpf(follow.z, target.z, horizontal_blend)
	follow.y = lerpf(follow.y, target.y, vertical_blend)
	if first_person:
		# Keep the viewpoint inside the capsule. No spring lag through walls or
		# bone-driven camera roll when sprinting, attacking or taking a hit.
		var down := smoothstep(0.38, 1.45, -_camera_pitch)
		var eye_height := 1.04 if is_sneaking else 1.61
		_camera_height = minf(eye_height, lerpf(_camera_height, eye_height, 1.0 - exp(-delta * 16)))
		var forward := -Basis(Vector3.UP, _camera_yaw).z
		follow = global_position + Vector3.UP * _camera_height + forward * (0.09 + 0.13 * down)
	camera_rig.global_position = follow
	camera_rig.rotation = Vector3(0.0, _camera_yaw, 0.0)
	camera_pitch.rotation = Vector3(_camera_pitch, 0.0, 0.0)
	shoulder.position = Vector3(SHOULDER_OFFSET * clampf(spring_arm.spring_length / 3.0, 0.4, 1.0), 0.0, 0.0)
	spring_arm.spring_length = lerpf(spring_arm.spring_length, _target_zoom, 1.0 - exp(-delta * 10.0))


func _is_headless() -> bool:
	return DisplayServer.get_name() == "headless"
