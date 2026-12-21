class_name Tiamat
extends RedDragon
## Locomotion and attacks run independently. A head can finish its cast
## while the body banks, but may not spend twice in the same six seconds.

const MAX_HP := 6150.0
const ROUND_TIME := 6.0
const HEADS: Array[StringName] = [&"red", &"blue", &"green", &"black", &"white"]
const TIMES := {
	&"presence": 2.0, &"word": 2.0, &"claw_left": 1.12, &"claw_right": 1.12,
	&"tail": 1.65, &"bite": 1.44, &"breath": 3.0,
}
const COMBO: Array[StringName] = [&"claw_left", &"claw_right", &"tail"]

var attack: StringName = &"idle"
var active_head: StringName = &"red"
var phase := 0.0
var legendary_actions := 5
var words := 3

var _heads := TiamatPose.new()
var _breath := TiamatBreath.new()
var _melee := TiamatMelee.new()
var _voice := TiamatVoice.new()
var _guard := TiamatGuard.new()
var _spent: Array[StringName] = []
var _head_cursor := 0
var _retreats: Dictionary[int, float] = {}
var _reacted: Dictionary[int, bool] = {}
var _aim := Vector3.INF
var _round := 0.0
var _rest := 0.0
var _presence_in := 0.0
var _word_in := 0.0
var _ground_time := 0.0
var _combo := -1
var _combo_in := 0.0
var _flyby := false
var _skulls: Dictionary[StringName, CollisionShape3D] = {}
var _response := TiamatResponse.new()
var _limbs: Array[Hurtbox] = []


## Sample two points on the skin's skeleton. Keep the capsule length fixed
## so a bend in the neck never rebuilds a Jolt shape during combat.
class Hurtbox extends CollisionShape3D:
	var start: int
	var end: int

	func _init(rig: Skeleton3D, a: String, b: String, radius: float) -> void:
		start = rig.find_bone(a)
		end = rig.find_bone(b)
		var segment := CapsuleShape3D.new()
		segment.radius = radius
		var length := rig.get_bone_global_rest(start).origin.distance_to(rig.get_bone_global_rest(end).origin)
		segment.height = length + radius * 1.4
		shape = segment

	func fit(rig: Skeleton3D) -> void:
		var a := rig.to_global(rig.get_bone_global_pose(start).origin)
		var b := rig.to_global(rig.get_bone_global_pose(end).origin)
		global_transform = Transform3D(Basis(Quaternion(Vector3.UP, a.direction_to(b))), (a + b) * 0.5)


func _init() -> void:
	faction = &"tiamat"
	pose = _heads
	# The inherited fighter grid subscribes on tree entry.
	combatant.free()
	combatant = _guard
	combatant.weapon_kind = &""
	_motion.pass_range = 28.0


func _setup_breath() -> void:
	var sheet := combatant.sheet
	sheet.stats.set_base_value(&"max_hp", MAX_HP)
	sheet.stats.set_base_value(&"hp", MAX_HP)
	sheet.tags.add_tag(&"weapon.magical")
	_guard.repelled.connect(_response.deflect)
	_guard.lost_action.connect(_lose_action)
	for side in ["L", "R"]:
		_limbs.append(Hurtbox.new(pose.skeleton, "Fore" + side + "Elbow", "Fore" + side + "Hand", 0.45))
		_limbs.append(Hurtbox.new(pose.skeleton, "Hind" + side + "Hock", "Hind" + side + "Foot", 0.51))
	for head in HEADS:
		var neck := ("" if head == &"red" else String(head).capitalize()) + "Neck"
		_limbs.append(Hurtbox.new(pose.skeleton, neck + "01", neck + "05", 0.85))
		_limbs.append(Hurtbox.new(pose.skeleton, neck + "05", neck + "09", 0.68))
		if head == &"red":
			continue
		var skull := CollisionShape3D.new()
		skull.name = String(head).capitalize() + "Skull"
		skull.shape = _head.shape
		add_child(skull)
		_skulls[head] = skull
	for limb in _limbs:
		add_child(limb)
	for component in [_breath, _melee, _voice, _response]:
		add_child(component)
		component.setup(self)


func _ready() -> void:
	super._ready()
	if pose.skeleton:
		_heads.perform(0.0, attack, phase, active_head, _aim)
		_fit_skulls()


func _fit_skulls() -> void:
	_update_head()
	for limb in _limbs:
		limb.fit(pose.skeleton)
	for head in _skulls:
		var axis := _heads.jaw_direction(head)
		_skulls[head].global_position = _heads.jaw_point(head) - axis * 1.4 + model.global_basis.y * 0.33


func _lose_action() -> void:
	legendary_actions = maxi(0, legendary_actions - 1)


func _advance_round(delta: float) -> void:
	_round += delta
	while _round + 0.000001 >= ROUND_TIME:
		_round -= ROUND_TIME
		legendary_actions = 5
		_spent.clear()
		_reacted.clear()
		_retreats.clear()
		var sheet := combatant.sheet
		if sheet.get_stat(&"hp") < MAX_HP:
			sheet.stats.add_to_base_value(&"hp", 300.0)
			_response.regenerate()
	_rest -= delta
	_combo_in -= delta
	_presence_in -= delta
	_word_in -= delta


func _begin(kind: StringName, head: StringName, aim: Vector3) -> void:
	attack = kind
	phase = 0.0
	active_head = head
	_aim = aim
	match kind:
		&"breath", &"bite":
			_spent.append(head)
			_head_cursor = (HEADS.find(head) + 1) % HEADS.size()
			legendary_actions -= 2 if kind == &"breath" else 1
			if kind == &"breath":
				_sound.inhale()
		&"presence":
			_presence_in = 24.0
		&"word":
			words -= 1
			_word_in = ROUND_TIME


func _finish(interrupted := false) -> void:
	attack = &"idle"
	phase = 0.0
	_rest = 0.55 if interrupted else 0.14
	if interrupted:
		_combo = -1
		_sound.growl()


func _choose_head(lines_only := false) -> StringName:
	for offset in HEADS.size():
		var head := HEADS[(_head_cursor + offset) % HEADS.size()]
		if head not in _spent and (not lines_only or head in [&"black", &"blue"]):
			return head
	return &""


func _start_combo(point: Vector3) -> void:
	_begin(COMBO[_combo], &"red", point)
	_combo += 1
	if _combo == COMBO.size():
		_combo = -1
		_combo_in = 2.0


## There are no enemy turns in real time. Allow a separate opportunity
## bite against each opponent backing out from under the talons. It
## cannot cancel an attack in progress or spend a legendary action.
func _opportunity(point: Vector3, reach: float, angle: float) -> bool:
	var id := target.get_instance_id()
	var previous := _retreats.get(id, reach) as float
	_retreats[id] = reach
	if previous >= 5.2 or reach < 5.2 or reach > 8.0 or angle > .75 or _reacted.has(id):
		return false
	if attack != &"idle" or _rest > 0.0 or state != &"idle":
		return false
	_reacted[id] = true
	_combo = -1
	attack = &"bite"
	active_head = &"black" if to_local(point).x < 0 else &"white"
	phase = 0.0
	_aim = point
	return true


func _ground_ai(delta: float) -> void:
	if not target:
		_ground_time = 0.0
		_combo = -1
		if state == &"walk":
			_enter(&"idle")
		return
	_ground_time += delta
	var point := vital_point(target)
	var offset := point - global_position
	var reach := offset.slide(Vector3.UP).length()
	var yaw := atan2(offset.x, offset.z)
	var angle := absf(angle_difference(rotation.y, yaw))
	if _opportunity(point, reach, angle) or attack != &"idle" or _rest > 0.0:
		return
	if state == &"walk" and (reach <= 34.0 or angle > 0.45):
		_enter(&"idle")
	if _combo >= 0:
		if reach < 6.0:
			_start_combo(point)
			return
		_combo = -1
	if _word_in <= 0 and words > 0 and offset.length() <= TiamatVoice.WORD_RANGE \
			and target.get_node("Combatant").sheet.get_stat(&"hp") <= 500.0 \
			and not combatant.sheet.tags.has_tag(&"state.silenced"):
		_begin(&"word", &"red", point)
		return
	if _presence_in <= 0.0 and offset.length() < TiamatVoice.PRESENCE_RANGE:
		_begin(&"presence", &"red", point)
		return
	if _ground_time >= 24.0 or offset.y > 13.0 or _motion.blocked:
		_enter(&"takeoff", 0.3)
		return
	if angle > 2.0 and reach <= 27.0 and _combo_in <= 0.0:
		_combo_in = 3.0
		_begin(&"tail", &"red", point)
		return
	rotation.y = rotate_toward(rotation.y, yaw, 0.96 * delta)
	if angle > 0.30:
		return
	if reach > 34.0:
		if reach > 50.0 and _ground_time > 2.0:
			_enter(&"takeoff", 0.3)
			return
		if state != &"walk":
			_enter(&"walk", 0.3)
		if reach > 43.0:
			return
	var head := _choose_head(reach > 34.0)
	if reach < 5.2 and _combo_in <= 0.0:
		_combo = 0
		_start_combo(point)
	elif reach >= 5.2 and reach < 13.0 and legendary_actions > 0 and not head.is_empty():
		_begin(&"bite", head, point)
	elif reach >= 13.0 and legendary_actions >= 2 and not head.is_empty():
		if state == &"walk":
			_enter(&"idle")
		_begin(&"breath", head, point)


func _air_ai() -> void:
	if state != &"flight":
		return
	if state_time == 0.0:
		_flyby = false
		_motion.pass_target = vital_point(target) if target else Vector3.INF
	if not target or attack != &"idle":
		return
	var point := vital_point(target)
	if state_time < 4.0 and _presence_in <= 0 and global_position.distance_to(point) < TiamatVoice.PRESENCE_RANGE:
		_begin(&"presence", &"red", point)
	elif not _flyby and state_time >= 6.50 and state_time < 8.25 and legendary_actions >= 2:
		_flyby = true
		_begin(&"breath", _choose_head(), point)


func _locomotion(delta: float) -> void:
	if state_time >= DURATION[state]:
		match state:
			&"takeoff": _enter(&"flight")
			&"flight":
				if _motion.can_land():
					_enter(&"landing")
				else:
					state_time = 0.0
			&"landing":
				_ground_time = 0.0
				_enter(&"idle")
			_: state_time = 0.0
	if state in [&"idle", &"walk"]:
		_ground_ai(delta)
	else:
		_air_ai()
	var previous := state_time
	var duration: float = DURATION[state]
	state_time = minf(duration, state_time + delta)
	var origin := global_position
	_motion.advance(delta, state, state_time / duration, duration)
	velocity = (global_position - origin) / delta
	if state != &"flight":
		_cues(previous)
	elif floori((previous - 0.22) / 2.0) < floori((state_time - 0.22) / 2.0):
		_sound.wingbeat()


func _actions(delta: float) -> void:
	# Commit the line before release so sidesteps can clear the attack.
	if attack == &"breath" and target and (phase < 0.24 or state == &"flight"):
		_aim = vital_point(target)
	_heads.perform(delta, attack, phase, active_head, _aim if attack != &"idle" else Vector3.INF)
	_fit_skulls()
	var mouth := _heads.jaw_point(active_head)
	var axis := _heads.jaw_direction(active_head)
	var charge := 0.0
	fire_strength = 0.0
	if attack == &"breath":
		charge = smoothstep(0.0, 0.23, phase) * (1.0 - smoothstep(0.25, 0.34, phase))
		fire_strength = smoothstep(0.25, 0.30, phase) * (1.0 - smoothstep(0.68, 0.75, phase))
	_breath.charge(active_head, mouth, charge)
	_breath.advance(delta, active_head, mouth, axis, fire_strength)
	_sound.advance(delta, mouth, 0.0)
	_melee.advance(delta, attack, phase, active_head, mouth, axis)
	_voice.advance(delta, attack, phase, mouth)


func _physics_process(delta: float) -> void:
	if combatant.action == &"death":
		_discorporate(delta)
		return
	_advance_round(delta)
	_scan(delta)
	combatant.advance(delta, state in [&"idle", &"walk"])
	if attack != &"idle":
		phase = minf(1.0, phase + delta / TIMES[attack])
		if combatant.action in [&"deflected", &"recoil"] or (attack == &"word" and combatant.sheet.tags.has_tag(&"state.silenced")):
			_finish(true)
		elif phase >= 1.0:
			_finish()
	_locomotion(delta)
	pose.advance(delta, _motion.pitch, _motion.bank)
	_actions(delta)


func _discorporate(delta: float) -> void:
	if _fall_time == 0:
		collision_layer = 0
		# Fall against the trunk. The folding limbs must not prop up a corpse.
		for limb in _limbs:
			limb.disabled = true
		for skull in _skulls.values():
			skull.disabled = true
		_head.disabled = true
		target = null
		attack = &"death"
		_sound.roar()
		_response.discorporate()
		_dead_meshes.assign(model.find_children("*", "MeshInstance3D", true, false))
		velocity.y = minf(velocity.y, 0.0)
	_fall_time += delta
	phase = minf(1.0, _fall_time / 2.5)
	velocity.y -= 16.0 * delta
	velocity.x = move_toward(velocity.x, 0.0, delta * 6.0)
	velocity.z = move_toward(velocity.z, 0.0, delta * 6.0)
	move_and_slide()
	var collapse := smoothstep(0.0, 2.3, _fall_time)
	pose.advance(delta, _motion.pitch * (1.0 - collapse), lerpf(_motion.bank, 1.35, collapse))
	model.position.y = -2.0 * collapse
	_actions(delta)
	if _fall_time > 2.5:
		for mesh in _dead_meshes:
			mesh.transparency = smoothstep(2.5, 5.0, _fall_time)
	if _fall_time >= 5.0:
		queue_free()
