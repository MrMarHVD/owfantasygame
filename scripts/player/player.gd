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
const FLIGHT_TAP_WINDOW := 0.30
const FLIGHT_SPEED := 9.0
const FLIGHT_BOOST := 24.0
const TURN_SPEED := 10.0          ## how fast the model turns to face movement (1/s)
const STEP_HEIGHT := 0.35
const STAND_HEIGHT := 1.8
const SNEAK_HEIGHT := 1.2
const STAND_DEPTH := 0.65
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
const IMPACT_TIME := 0.14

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
var _heavy_pressed := false
var sword_drawn := false  ## Physical weapon selected, including the bow and felling axe.
var bow: BowHands
var spells: SpellHands

var _aim_blend := 0.0
@onready var _orbit_fov := _orbit.fov
@onready var _eyes_fov := _eyes.fov

var _water := SwimMotion.new()
var _stowed_spells: Array[StringName] = []
var _ground_snap: float
var is_swimming: bool:
	get:
		return _water.swimming
var water_level: float:
	get:
		return _water.level

var creative_mode := "--creative" in OS.get_cmdline_user_args()
var flying := false
var _flight_tap_time := 0.0
var is_sneaking := false
var is_walk_toggled := false
var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)

var _camera_yaw := 0.0
var _camera_pitch := deg_to_rad(-12.0)
var active_form: CharacterBody3D
var _target_zoom := 3.4
var _zoom_delay := 0.0
var _camera_height := CAMERA_HEIGHT_STANDING
var _impact_remaining := 0.0
var _model_yaw := 0.0
var _turn_rate := 0.0
var _air_time := 0.0
var _was_on_floor := true
var _capsule: CapsuleShape3D


func _ready() -> void:
	_ground_snap = floor_snap_length
	_capsule = collision_shape.shape.duplicate()
	collision_shape.shape = _capsule
	_set_capsule_height(STAND_HEIGHT)
	animator.setup(animation_player)
	combatant.setup($CharacterSheet)
	spells = SpellHands.new(self)
	combatant.axe_stopped.connect(animator.stop_chop)
	combatant.landed.connect(_on_landed)
	combatant.blade_blood.connect(animator.stain_blade)
	BladeAudio.equip(combatant)
	camera_rig.top_level = true
	camera_rig.global_position = global_position + Vector3.UP * _camera_height
	_model_yaw = model.rotation.y
	_camera_yaw = _model_yaw + PI
	spring_arm.add_excluded_object(get_rid())
	if not _is_headless():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_orbit.cull_mask &= ~PlayerAppearance.SLEEVE_LAYER
	_eyes.cull_mask = _orbit.cull_mask & ~PlayerAppearance.HEAD_LAYER
	camera.make_current()


func set_first_person(enabled: bool) -> void:
	# A queued turn can start without another input. Keep the eye camera
	# out of the rotating body until the sword is free again.
	if enabled and _orbit_sword() and combatant.action not in [&"ready", &"guard"]:
		return
	if not enabled:
		model.update_eye_view(_eyes, 1.0, false)
	first_person = enabled
	camera = _eyes if enabled else _orbit
	animator.first_person = enabled
	_camera_pitch = maxf(_camera_pitch, deg_to_rad(-89.0) if enabled else PITCH_MIN)
	_update_camera(0.0)
	camera.make_current()


func _can_equip() -> bool:
	if is_swimming or duel_over or combatant.action != &"ready" or spells.casting():
		return false
	if is_sneaking:
		_toggle_sneak()
	return not is_sneaking


## Spells fill individual hands. Encounters fall back to the sword when
## the final hand is cleared. Removing a lost item also cancels its cast.
func equip_spell(id: StringName, left: bool) -> bool:
	if id != &"":
		if not SpellRules.granted(id) or $Inventory.bag.quantity(id) == 0 or not _can_equip():
			return false
	if id == spells.spell(left):
		id = &""
	if id == &"" and spells.spell(left) == &"":
		return true
	if not spells.equipped() and (sword_drawn or opponent):
		_stow_weapon()
		sword_drawn = false
		combatant.using_axe = false
		combatant.weapon_kind = &"longsword"
	_attack_pressed = false
	spells.equip(id, left)
	if opponent and not spells.equipped():
		animator.equip_longsword()
	return true


func equip_weapon(weapon: StringName) -> void:
	if opponent and (weapon != &"sword" or not spells.equipped()):
		return
	if weapon not in [&"axe", &"sword", &"shortsword", &"battleaxe", &"bow", &""] or not _can_equip():
		return
	spells.clear()
	if sword_drawn and (bow or weapon in [&"", &"bow"]):
		_stow_weapon()
	sword_drawn = weapon != &"" and not opponent
	combatant.using_axe = weapon == &"axe"
	combatant.weapon_kind = &"longsword" if weapon in [&"sword", &"axe", &""] else weapon
	if sword_drawn or opponent:
		_draw_weapon()
	_attack_pressed = false


## Keep the selection across a swim, but discard any half-drawn shot.
func _stow_weapon() -> void:
	if bow:
		bow.sheathe()
		bow = null
	else:
		animator.sheathe_longsword()


func _draw_weapon() -> void:
	if combatant.weapon_kind == &"bow":
		animator.finish_swim()
		bow = BowHands.new(self)
	else:
		animator.equip_weapon(combatant.weapon_kind, combatant.using_axe)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_mouse_capture"):
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			if bow:
				bow.cancel()
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		if (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return
	if active_form:
		_camera_input(event)
		return
	if event.is_action_pressed("toggle_view") and combatant.action != &"death":
		set_first_person(not first_person)
	var axe := event.is_action_pressed("toggle_axe")
	if axe or event.is_action_pressed("toggle_sword"):
		var weapon := &"axe" if axe else &"sword"
		var same := sword_drawn and combatant.weapon_kind == &"longsword" and axe == combatant.using_axe
		equip_weapon(&"" if same else weapon)
	# Only unhandled presses reach the game, including on the tick the pack closes.
	if spells.equipped():
		if event.is_action_pressed("attack") or event.is_action_pressed("guard"):
			spells.press(event.is_action_pressed("attack"))
	elif bow:
		if event.is_action_pressed("guard"):
			bow.cancel()
		elif event.is_action_pressed("attack"):
			bow.press()
		elif event.is_action_released("attack"):
			bow.release()
	elif not is_swimming and (opponent or sword_drawn):
		var heavy := event.is_action_pressed("heavy_attack") and _orbit_sword()
		if heavy or event.is_action_pressed("attack"):
			_attack_pressed = true
			_heavy_pressed = heavy
	_camera_input(event)
	if OcoptonHold.held(self):
		return
	if creative_mode and event.is_action_pressed("jump") and not duel_over and combatant.action != &"death":
		_flight_tap()
	if not flying and event.is_action_pressed("sneak") and _water.immersion < STAND_DEPTH \
			and not opponent and not sword_drawn and not spells.equipped():
		_toggle_sneak()
	if event.is_action_pressed("walk_toggle"):
		is_walk_toggled = not is_walk_toggled


func _camera_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion := event as InputEventMouseMotion
		var sensitivity := MOUSE_SENSITIVITY * (1.0 - 0.28 * _aim_blend)
		rotate_camera(-motion.relative.x * sensitivity, -motion.relative.y * sensitivity)
	if event.is_action_pressed("zoom_in") or event.is_action_pressed("zoom_out"):
		set_zoom(_target_zoom + (-ZOOM_STEP if event.is_action_pressed("zoom_in") else ZOOM_STEP))
		_zoom_delay = ZOOM_STEP / ZOOM_SPEED
	if event is InputEventMouseButton and event.pressed:
		var button := (event as InputEventMouseButton).button_index
		if button == MOUSE_BUTTON_WHEEL_UP:
			set_zoom(_target_zoom - ZOOM_STEP)
		elif button == MOUSE_BUTTON_WHEEL_DOWN:
			set_zoom(_target_zoom + ZOOM_STEP)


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

	_flight_tap_time = maxf(0.0, _flight_tap_time - delta)
	var was_swimming := is_swimming
	_water.sample(self, delta)
	if flying:
		if combatant.action == &"death" or duel_over or (is_swimming and velocity.y <= 0.0):
			_stop_flight()
		else:
			# Allow an upward launch to clear the swimming threshold.
			_water.swimming = false
	if is_sneaking and _water.immersion >= STAND_DEPTH:
		_toggle_sneak()
	if was_swimming != is_swimming:
		if is_swimming:
			_start_swim()
		else:
			_leave_swim()
	if flying:
		_flight_step(delta, move_direction, -camera_basis.z)
		return
	if is_swimming:
		_swim_step(delta, move_direction, -camera_basis.z)
		return

	if opponent or sword_drawn or spells.equipped() or combatant.action == &"death":
		_armed_step(delta, move_direction, -camera_basis.z)
		spells.advance(delta)
		if bow:
			bow.advance(delta)
		elif sword_drawn:
			combatant.sample_blade(animator.blade_segment())
		return

	spells.advance(delta)
	combatant.advance(delta)
	var mobility := combatant.sheet.get_stat(&"move_speed") * _water.wade_speed
	var target_speed := _target_speed() * move_direction.length() * mobility
	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	var target_velocity := move_direction.normalized() * target_speed if target_speed > 0.0 else Vector3.ZERO

	if is_on_floor():
		var rate := GROUND_ACCELERATION if target_velocity.length() > horizontal.length() else GROUND_DECELERATION
		horizontal = horizontal.move_toward(target_velocity, rate * delta)
		if Input.is_action_just_pressed("jump"):
			if is_sneaking:
				_toggle_sneak()
			velocity.y = JUMP_VELOCITY * _water.wade_speed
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


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_flight_tap_time = 0.0
		if bow:
			bow.cancel()


## The first press still jumps. Only a second distinct press switches modes.
func _flight_tap() -> void:
	if _flight_tap_time <= 0.0:
		_flight_tap_time = FLIGHT_TAP_WINDOW
		return
	_flight_tap_time = 0.0
	if flying:
		_stop_flight()
		return
	start_flight()


## Also used by previews that place the player at an aerial viewpoint.
func start_flight() -> void:
	if not creative_mode or flying:
		return
	if is_sneaking:
		_toggle_sneak()
		if is_sneaking:
			return
	flying = true
	target_locked = false
	floor_snap_length = 0.0
	combatant.cancel_action()
	velocity.y = JUMP_VELOCITY


func _stop_flight() -> void:
	flying = false
	_flight_tap_time = 0.0
	floor_snap_length = _ground_snap
	# Drop boost momentum before handing control back to normal air steering.
	velocity = Vector3(velocity.x, 0, velocity.z).limit_length(SPRINT_SPEED)


## Travel on the camera's horizontal plane so looking down to place actors
## never sends the player into the ground. Keep the normal collision capsule.
func _flight_step(delta: float, direction: Vector3, aim: Vector3) -> void:
	var boost := Input.is_action_pressed("sprint")
	var speed := FLIGHT_BOOST if boost else FLIGHT_SPEED
	var climb := Input.get_axis("sneak", "jump") * (12.0 if boost else 6.0)
	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	horizontal = horizontal.move_toward(direction * speed, maxf(50.0, horizontal.length() * 8.0) * delta)
	velocity = horizontal + Vector3.UP * move_toward(velocity.y, climb, 36.0 * delta)
	move_and_slide()
	if is_on_floor():
		_stop_flight()
	_update_air_state(delta)
	_update_facing(delta, aim)
	if _attack_pressed and sword_drawn and not bow:
		combatant.request_attack(&"heavy" if _heavy_pressed else &"")
	_attack_pressed = false
	combatant.advance(delta, is_on_floor())
	spells.advance(delta)
	if bow:
		bow.advance(delta)
	elif sword_drawn or (opponent and not spells.equipped()):
		animator.update_combat(combatant.action, combatant.elapsed,
				model.global_basis.inverse() * get_real_velocity(), is_on_floor(), delta, combatant.follow_up())
		if sword_drawn:
			combatant.sample_blade(animator.blade_segment())
	elif not spells.equipped():
		animator.update_state(delta, 0.0, false, flying, 0.0)


func _start_swim() -> void:
	# Floor snapping would pin the swimmer to a receding bank.
	floor_snap_length = 0.0
	_air_time = 0.0
	_was_on_floor = false
	target_locked = false
	combatant.cancel_action()
	if spells.equipped():
		_stowed_spells.assign([spells.spell(true), spells.spell(false)])
		spells.clear()
	elif sword_drawn or opponent:
		_stow_weapon()


func _leave_swim() -> void:
	if not flying:
		floor_snap_length = _ground_snap
	if sword_drawn or opponent:
		_draw_weapon()
	for i in _stowed_spells.size():
		if _stowed_spells[i] != &"":
			equip_spell(_stowed_spells[i], i == 0)
	_stowed_spells.clear()


func _swim_step(delta: float, direction: Vector3, aim: Vector3) -> void:
	_attack_pressed = false
	spells.advance(delta)
	combatant.advance(delta, false)
	if duel_over or combatant.action == &"death":
		direction = Vector3.ZERO
	var fast := Input.is_action_pressed("sprint") and not direction.is_zero_approx()
	var speed := SwimMotion.FAST_SPEED if fast and combatant.spend_sprint(delta) else SwimMotion.SPEED
	velocity = _water.swim_velocity(delta, velocity, direction, speed * combatant.sheet.get_stat(&"move_speed"))
	_move_with_step_up(delta, is_on_floor())
	_update_facing(delta, aim if first_person else direction)
	animator.update_swim(delta, model.global_basis.inverse() * get_real_velocity(), first_person)


func enter_duel(target: CharacterBody3D) -> void:
	if sword_drawn:
		equip_weapon(&"")
	opponent = target
	spells.clear()
	animator.equip_longsword()


func _orbit_sword() -> bool:
	return not first_person and not bow and not spells.equipped() and not combatant.using_axe \
			and (opponent != null or sword_drawn)


## Use actual forward travel, so sprinting into a wall or holding Shift
## from rest cannot launch a running cut.
func _light_attack(direction: Vector3, aim: Vector3) -> void:
	if not _orbit_sword():
		combatant.request_attack()
	elif combatant.action == &"dodge":
		combatant.request_attack(&"thrust")
	elif (combatant.action == &"ready" and Input.is_action_pressed("sprint")
			and direction.dot(aim) > 0.6 and get_real_velocity().dot(aim) > RUN_SPEED):
		combatant.request_attack(&"running_cut")
	else:
		combatant.request_attack(&"light")


func _armed_input(grounded: bool, direction: Vector3, aim: Vector3) -> void:
	var light := _attack_pressed and not _heavy_pressed
	if not grounded:
		if light and _orbit_sword():
			combatant.request_attack(&"plunge")
		return
	if Input.is_action_just_pressed("dodge"):
		combatant.request_dodge(direction)
	elif Input.is_action_just_pressed("parry"):
		combatant.request_parry()
	elif _attack_pressed and _heavy_pressed and _orbit_sword():
		combatant.request_attack(&"heavy")
	elif (Input.is_action_just_pressed("jump") and combatant.action == &"ready"
			and (not light or _orbit_sword())):
		velocity.y = JUMP_VELOCITY * _water.wade_speed
		if light:
			combatant.request_attack(&"plunge")
	elif light:
		_light_attack(direction, aim)


## Let the player correct aim at the start, then commit before release.
## A held plunge can still track while descending.
func _can_turn() -> bool:
	if combatant.action in [&"ready", &"guard", &"parry"]:
		return true
	if not combatant.winding_up():
		return false
	match combatant.action:
		&"heavy", &"spin": return combatant.elapsed < 0.20
		&"running_cut": return combatant.elapsed < 0.12
		&"plunge": return not is_on_floor()
	return true


## Aiming is independent of travel. Freeze facing once the blade becomes live.
func _armed_step(delta: float, direction: Vector3, aim: Vector3) -> void:
	var grounded := is_on_floor()
	var active := not duel_over and combatant.action != &"death" and (_is_headless() or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED)
	if active and opponent and Input.is_action_just_pressed("lock_target"):
		target_locked = not target_locked
	if target_locked:
		var offset := opponent.global_position - global_position
		aim = Vector3(offset.x, 0, offset.z).normalized()
		var heading := atan2(-aim.x, -aim.z)
		var turn := angle_difference(_camera_yaw, heading) * (1.0 - exp(-12.0 * delta))
		if _orbit_sword() or (spells.equipped() and not first_person):
			# Circle relative to the opponent, independently of camera lag.
			direction = direction.rotated(Vector3.UP, heading - _camera_yaw)
			turn = clampf(turn, -7.0 * delta, 7.0 * delta)
			var height: float = opponent.strike_height if opponent is HerdAnimal else 1.10
			var rise := opponent.global_position.y + height - camera_rig.global_position.y
			var distance := Vector2(offset.x, offset.z).length()
			var pitch := clampf(atan2(rise, maxf(distance, 1.5)), -0.5, 0.25)
			_camera_pitch = lerpf(_camera_pitch, pitch, 1.0 - exp(-5.0 * delta))
		_camera_yaw = wrapf(_camera_yaw + turn, -PI, PI)
	if not active:
		direction = Vector3.ZERO
	var ranged := bow != null or spells.equipped()
	combatant.set_guard(active and grounded and not ranged and Input.is_action_pressed("guard"))
	if not active:
		spells.cancel_input()
		if bow:
			bow.cancel()
	elif ranged:
		if grounded and not spells.casting() and Input.is_action_just_pressed("dodge"):
			if combatant.request_dodge(direction) and bow:
				bow.cancel()
		elif grounded and combatant.action == &"ready" and Input.is_action_just_pressed("jump"):
			velocity.y = JUMP_VELOCITY * _water.wade_speed
	else:
		_armed_input(grounded, direction, aim)
	_attack_pressed = false
	combatant.advance(delta, grounded)
	if not duel_over and _can_turn():
		_update_facing(delta, aim)
	elif first_person:
		# Do not spin a committed strike by turning the view mid-swing.
		var facing := _model_yaw + PI
		_camera_yaw = facing + clampf(angle_difference(facing, _camera_yaw), -0.65, 0.65)
	var mobility := combatant.sheet.get_stat(&"move_speed") * _water.wade_speed
	var motion := combatant.movement_velocity(model.global_basis.z)
	if combatant.action in [&"ready", &"guard"]:
		var speed := WALK_SPEED if is_walk_toggled or combatant.action == &"guard" else RUN_SPEED
		var sprint := grounded and not direction.is_zero_approx() and Input.is_action_pressed("sprint")
		if bow and bow.drawing():
			speed = WALK_SPEED
		elif sprint and combatant.action == &"ready" and (not opponent or combatant.spend_sprint(delta)):
			speed = SPRINT_SPEED
		var acceleration := GROUND_ACCELERATION if grounded else AIR_ACCELERATION
		motion = Vector3(velocity.x, 0, velocity.z).move_toward(direction * speed * mobility, acceleration * delta)
	elif combatant.action == &"plunge" and (not grounded or velocity.y > 0.0):
		# Keep the jump arc. Steering has the same limited authority as a normal jump.
		motion = Vector3(velocity.x, 0, velocity.z).move_toward(direction * RUN_SPEED * mobility, AIR_ACCELERATION * delta)
	if duel_over:
		motion = Vector3.ZERO
	velocity.x = motion.x
	velocity.z = motion.z
	velocity.y -= gravity * delta
	_move_with_step_up(delta, grounded)
	if combatant.action == &"death" and not spells.equipped() and (bow or not (sword_drawn or opponent)):
		# The empty-hand collapse needs no drawn weapon or combat rig.
		animator.update_spells(delta, Vector3.ZERO, is_on_floor(), &"", &"", false, -1.0,
				combatant.action, combatant.elapsed)
	elif not ranged:
		animator.update_combat(combatant.action, combatant.elapsed,
				model.global_basis.inverse() * get_real_velocity(), is_on_floor(), delta, combatant.follow_up(), opponent)


func _on_landed(clip: StringName) -> void:
	if not first_person and clip in [&"heavy", &"spin", &"plunge"]:
		_impact_remaining = IMPACT_TIME


func _process(delta: float) -> void:
	# A short vertical kick local to the orbit lens. Never perturb aim or the spring arm.
	_impact_remaining = maxf(0.0, _impact_remaining - delta)
	var phase := 1.0 - _impact_remaining / IMPACT_TIME
	_orbit.v_offset = -0.05 * sin(phase * PI) * (1.0 - phase)
	if first_person and combatant.action == &"death":
		set_first_person(false)
	# Tighten the lens during the draw without moving the camera or its aim ray.
	if bow or _aim_blend > 0.0:
		var aiming := bow != null and bow.drawing()
		_aim_blend = lerpf(_aim_blend, 1.0 if aiming else 0.0, 1.0 - exp(-delta * 8.0))
		if not aiming and _aim_blend < 0.001:
			_aim_blend = 0.0
		_orbit.fov = _orbit_fov - 14.0 * _aim_blend
		_eyes.fov = _eyes_fov - 18.0 * _aim_blend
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
	velocity.y = _water.limit_descent(velocity.y, delta)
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
		var reveal := smoothstep(deg_to_rad(70.0), deg_to_rad(82.0), -_camera_pitch)
		model.update_eye_view(_eyes, reveal, sword_drawn or opponent or spells.equipped())
		var down := smoothstep(0.38, 1.45, -_camera_pitch)
		var eye_height := 1.04 if is_sneaking else 1.61
		if is_swimming:
			eye_height = 1.59
		_camera_height = minf(eye_height, lerpf(_camera_height, eye_height, 1.0 - exp(-delta * 16)))
		var forward := -Basis(Vector3.UP, _camera_yaw).z
		follow = global_position + Vector3.UP * _camera_height + forward * ((0.16 if is_swimming else 0.09) + 0.13 * down)
	camera_rig.global_position = follow
	camera_rig.rotation = Vector3(0.0, _camera_yaw, 0.0)
	camera_pitch.rotation = Vector3(_camera_pitch, 0.0, 0.0)
	var offset := 1.16 if active_form else SHOULDER_OFFSET
	shoulder.position = Vector3(offset * clampf(spring_arm.spring_length / 3.0, 0.4, 1.0), 0.0, 0.0)
	spring_arm.spring_length = lerpf(spring_arm.spring_length, _target_zoom, 1.0 - exp(-delta * 10.0))


func _is_headless() -> bool:
	return DisplayServer.get_name() == "headless"
