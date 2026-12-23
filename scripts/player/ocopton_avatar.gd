class_name OcoptonAvatar
extends Ocopton
## The actual boss with camera-driven steering in place of the AI. Target
## queries and release run in physics, never in the input event callback.

signal dissolved

const SUMMON := &"summon_skeleton"
const Loadout := preload("res://scripts/player/ocopton_loadout.gd")
const Aim := preload("res://scripts/player/ocopton_aim.gd")

var player: CharacterBody3D
var selected_slot := -1
var aim_valid := false
var status_text := ""
var preview := Aim.new()
var _confirm := false
var _notice_time := 0.0
var _synced := Vector3.ZERO


func _ready() -> void:
	super._ready()
	combatant.intruder = null
	combatant.add_to_group(&"controlled_forms")
	player.tree_exiting.connect(queue_free)
	_synced = player.global_position
	add_child(preview)
	preview.setup(self, player.camera)


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if death_progress >= 1.0:
		dissolved.emit()


func notice(message: String) -> void:
	cancel_aim()
	status_text = message
	_notice_time = 1.4


func handle_input(event: InputEvent) -> bool:
	if event is InputEventKey and event.pressed:
		var key: Key = event.keycode if event.keycode else event.physical_keycode
		if key >= KEY_0 and key <= KEY_9:
			if not event.echo:
				select_slot((key - KEY_0 + 9) % 10)
			return true
	if event.is_action_pressed("guard") or (selected_slot >= 0 and event.is_action_pressed("toggle_mouse_capture")):
		cancel_aim()
		return true
	if event.is_action_pressed("attack") and (Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or player._is_headless()):
		select_slot(selected_slot)
		return true
	for action in [&"inventory", &"spellbook", &"creative_menu", &"inspect_fighter", &"pick_up"]:
		if event.is_action_pressed(action):
			notice("O   ·   Return to human form to use this")
			return true
	return false


func _defend() -> void:
	# The ward belongs to the player, including its timing.
	pass


func cooldown(id: StringName) -> float:
	return _melee_wait if id in STRIKES else _cooldowns.get(id, 0.0)


func is_active(id: StringName) -> bool:
	if id in STRIKES:
		return _tentacles.active and _tentacles.kind == id
	match id:
		WITHER: return _wither != null
		WARD: return _ward.active
		SIPHON: return _siphon.active
	return _cast != null and _cast.id == id


func _spell(id: StringName) -> SpellDef:
	match id:
		CHAIN: return OcoptonChain.SPELL
		WITHER: return MassWither.SPELL
		SUMMON: return AptyneSummon.SPELL
		FIRE, STORM: return combatant.sheet.database.get_spell(id)
	return null


func _reach(id: StringName) -> float:
	if id in STRIKES:
		return OcoptonTentacles.RANGE
	if id == SIPHON:
		return AptyneSiphon.RANGE
	if id == WARD:
		return 0.0
	return _spell(id).cast_range


func _blocked(id: StringName) -> String:
	if combatant.action != &"ready":
		return "Recovering"
	if combatant.sheet.tags.has_tag(&"state.silenced"):
		return "Silenced"
	if cooldown(id) > 0.0:
		return "Ready in %.1f s" % cooldown(id)
	if id in STRIKES:
		return "Tendrils occupied" if _tentacles.active else ""
	var left := _wither != null or (_ward.active and not _ward_right) or _left_wait > 0.0
	var right := _ward_right or _cast != null or _siphon.active or cast_release > 0.0
	if id == WARD:
		if left and right:
			return "Both hands occupied"
	elif id == WITHER:
		if left:
			return "Left hand occupied"
	elif right:
		return "Right hand occupied"
	var cost := 0.0
	match id:
		SIPHON: cost = AptyneSiphon.COST
		WARD: cost = OcoptonWard.COST
		_: cost = _spell(id).costs[&"mana"]
	return "Not enough mana" if combatant.sheet.get_stat(&"mana") < cost else ""


func cancel_aim() -> void:
	_confirm = false
	selected_slot = -1
	aim_valid = false
	status_text = ""
	_notice_time = 0.0
	preview.clear()


func select_slot(slot: int) -> void:
	if slot < 0 or slot >= Loadout.IDS.size() or combatant.action == &"death":
		return
	if selected_slot == slot:
		_confirm = true
		return
	cancel_aim()
	var id: StringName = Loadout.IDS[slot]
	if is_active(id) and id in [WITHER, CHAIN, SIPHON]:
		if id == WITHER:
			_end_field()
		else:
			_break_link()
		return
	status_text = _blocked(id)
	if not status_text.is_empty():
		_notice_time = 1.2
		return
	selected_slot = slot
	status_text = Loadout.HINTS[slot]


func _update_aim() -> void:
	var id: StringName = Loadout.IDS[selected_slot]
	status_text = _blocked(id)
	if not status_text.is_empty():
		preview.clear()
		aim_valid = false
	else:
		aim_valid = preview.update(id, _reach(id))
		status_text = Loadout.HINTS[selected_slot] if aim_valid else preview.reason
	if not _confirm:
		return
	_confirm = false
	if aim_valid and _commit(id, preview.point, preview.target):
		cancel_aim()


func _commit(id: StringName, point: Vector3, foe: CharacterBody3D) -> bool:
	if id == WITHER:
		return _begin_field(point)
	if id == WARD:
		return _raise_ward(_wither != null or _left_wait > 0)
	if id in STRIKES:
		if not _tentacles.begin_at(point, id, foe):
			return false
		_melee_wait = 3.35
	elif id == SIPHON:
		if not is_instance_valid(foe) or not _siphon.begin(self, foe.combatant):
			return false
		target = foe
		cast_spell = SIPHON
	else:
		if id == SUMMON:
			if not _summon.begin(self, point - global_position, 1.0):
				return false
			point = _summon._point
		target = foe
		_aim = point
		_cast = _spell(id)
		SpellAudio.cast(self, BOLT if id == CHAIN else (&"hush" if id == SUMMON else id))
	ability_started.emit(id)
	return true


func _drive(delta: float) -> void:
	# A ferry, map visit or world transition moves the streaming anchor.
	if not player.global_position.is_equal_approx(_synced):
		_interrupt()
		cancel_aim()
		global_position = player.global_position
		velocity = Vector3.ZERO
		reset_physics_interpolation()
	if _notice_time > 0:
		_notice_time -= delta
		if _notice_time <= 0:
			status_text = ""
	if selected_slot >= 0:
		_update_aim()
	var basis_view := Basis(Vector3.UP, player._camera_yaw)
	var forward := -basis_view.z
	if combatant.action == &"ready" and not combatant.sheet.tags.has_tag(&"state.silenced"):
		_advance_hands(delta, forward)
	var movement := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction := basis_view * Vector3(movement.x, 0, movement.y)
	var speed := 6.5 if Input.is_action_pressed("sprint") else 3.8
	if combatant.action != &"ready" or _siphon.active or _cast == AptyneSummon.SPELL:
		speed = 0.0
	elif _wither:
		speed *= .4
	var face := forward
	if (_chain or _siphon.active) and is_instance_valid(target):
		face = (target.global_position - global_position).slide(Vector3.UP)
	elif selected_slot < 0 and not _cast and not _wither and not _tentacles.active and not _ward.active \
			and cast_release <= 0 and not direction.is_zero_approx():
		face = direction
	_face_direction(face, delta)
	aim_pitch = clampf(player._camera_pitch, -.53, .53)
	combatant.advance(delta, is_on_floor())
	var horizontal := velocity.slide(Vector3.UP).move_toward(
			direction * speed * combatant.sheet.get_stat(&"move_speed"), 17.0 * delta)
	velocity = horizontal + Vector3.UP * velocity.y + get_gravity() * delta
	if is_on_floor() and Input.is_action_just_pressed("jump") and speed > 0:
		velocity.y = 4.6
	move_and_slide()
	_synced = global_position
	player.global_position = _synced
	player.model.global_rotation.y = global_rotation.y


## Steer the floating body independently of the optical aim ray. Preserve
## the direction of an ongoing half-turn when the input straddles ±PI.
func _face_direction(face: Vector3, delta: float) -> void:
	if face.is_zero_approx():
		return
	var gap := angle_difference(rotation.y, atan2(face.x, face.z))
	if absf(gap) > PI - .08 and absf(_yaw_rate) > .5:
		gap = absf(gap) * signf(_yaw_rate)
	var limit := 9.5 if selected_slot >= 0 or _cast else 7.2
	var desired := clampf(gap * 10.0, -limit, limit)
	_yaw_rate = lerpf(_yaw_rate, desired, 1.0 - exp(-22.0 * delta))
	rotation.y += _yaw_rate * delta


func _advance_hands(delta: float, forward: Vector3) -> void:
	if _siphon.active:
		if _siphon.advance(delta):
			cast_charge = _siphon.charge()
		else:
			_end_siphon()
	elif _cast == OcoptonChain.SPELL:
		if not is_instance_valid(target) or target.is_queued_for_deletion() or target.combatant.action == &"death":
			_break_link()
		else:
			_channel(delta, forward)
	elif _cast:
		# Aimed missiles hit intervening obstacles, and area spells keep the
		# confirmed point even if the camera turns during their windup.
		_advance_cast(delta, forward, false)


func retire() -> void:
	cancel_aim()
	_interrupt()
	_summon.dismiss()
	collision_layer = 0
	collision_mask = 0
	set_physics_process(false)
	queue_free()
