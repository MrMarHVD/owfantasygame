class_name FactionFighter
extends "res://scripts/combat/sparring_ai.gd"
## An autonomous fighter. The creator assigns role, faction and seed
## before entering the tree. All decisions use the shared combat clock.

const MAGE_HEALTH := 600.0

var routine: DenRoutine
var faction: StringName
var fighter_seed: int
var weapon_kind: StringName = &"longsword"
var bow: BowHands
var is_mage := false
var is_soldier := false
var spells: MageHands

var _senses := FighterSenses.new()
var _patrol := preload("res://scripts/characters/idle_patrol.gd").new()
var _tactics: FighterTactics
var _contacts: BladePass
var _probe := PhysicsShapeQueryParameters3D.new()
var _detour_side := 1.0
var _detour_remaining := 0.0
var _blocked := 0.0
var _bypass: Array[Vector3] = []
var _bypass_time := 0.0
var _look_time := 0.0
var _look_goal := 0.0
var _look_yaw := 0.0
var _rng := RandomNumberGenerator.new()
@onready var _rig: Skeleton3D = $Model/Skeleton3D
@onready var _head := _rig.find_bone("Head")


## Resolve contact after *all* fighters have moved, guarded and posed.
class BladePass extends Node:
	func _physics_process(_delta: float) -> void:
		var actor := get_parent() as FactionFighter
		if actor.combatant.active_move():
			actor.combatant.sample_blade(actor.animator.blade_segment())


func _ready() -> void:
	$Combatant.faction = faction
	super._ready()
	collision_mask |= 8 # The duel partner only needed to collide with the player.
	if faction == &"skeleton":
		combatant.has_blood = false
		_open_hands = null # Do not restore flesh when dropping the sword.
	_rng.seed = fighter_seed
	_detour_side = -1.0 if _rng.randf() < 0.5 else 1.0
	var sphere := SphereShape3D.new()
	sphere.radius = 0.30
	_probe.shape = sphere
	_senses.setup(self)
	_patrol.setup(self)
	_probe.collision_mask = 2 if routine and not combatant.intruder else 2 | 4


func _equip() -> void:
	if is_mage:
		combatant.sheet.stats.set_base_value(&"max_hp", MAGE_HEALTH)
		var bag := PlayerInventory.new()
		bag.add("fireball")
		set_meta("inventory", bag)
		spells = MageHands.new(self, bag)
		return
	combatant.weapon_kind = weapon_kind
	if weapon_kind == &"bow":
		bow = BowHands.new(self)
		return
	combatant.blade_blood.connect(animator.stain_blade)
	BladeAudio.equip(combatant)
	animator.equip_weapon(weapon_kind)
	_tactics = FighterTactics.new()
	combatant.weapons_clashed.connect(_on_clash)
	_contacts = BladePass.new()
	_contacts.process_physics_priority = 10
	add_child(_contacts)


func _on_clash(attacker: Combatant, kind: StringName) -> void:
	var weapon := attacker.get_parent().get_node_or_null("Model/AnimationTree") as PlayerAnimator
	if weapon and weapon.blade_segment().size() == 2:
		$BladeAudio.clash(kind, weapon)


func _on_struck(attacker: Combatant, point: Vector3, direction: Vector3, kind: StringName, damage: float) -> void:
	super._on_struck(attacker, point, direction, kind, damage)
	if attacker and attacker.get_parent() is CharacterBody3D:
		_senses.hurt_by(attacker.get_parent())


func _physics_process(delta: float) -> void:
	if combatant.action == &"death":
		if _contacts:
			_contacts.set_physics_process(false)
		if spells:
			spells.extinguish()
		if bow:
			bow.cancel()
		super._physics_process(delta) # Release weapons and hand the posed rig to Jolt.
		return

	var visible_foe := _senses.update(delta, _look_yaw)
	if visible_foe != target or _senses.searching:
		_patrol.interrupt()
	if visible_foe != target:
		combatant.set_guard(false)
		_bypass.clear()
		_blocked = 0.0
		if spells:
			spells.retarget()
		elif bow:
			bow.cancel()
		else:
			_tactics.reset()
		target = visible_foe
	var motion := Vector3.ZERO
	var patrolling := false
	if target:
		# Lead a lateral step slightly. Early commitment leaves a deliberate
		# window to reverse direction or slip the attack.
		var lead := (target.get_real_velocity() * 0.12).limit_length(0.24)
		_turn_toward(target.global_position + lead, delta)
		if is_on_floor():
			if not _bypass.is_empty() and combatant.action == &"ready":
				motion = _follow_bypass(delta)
			elif spells:
				motion = spells.decide(target, delta)
			elif bow:
				motion = bow.decide(target, delta)
			elif combatant.action == &"ready" and _blade_obstructed():
				# A visible head above a rock is not a clear line for a cut.
				# Advance around it before attempting another attack.
				motion = global_position.direction_to(target.global_position).slide(Vector3.UP) * 2.8
			else:
				motion = _tactics.decide(self, target, delta)
	elif _senses.searching:
		_turn_toward(_senses.last_known, delta)
		var offset := _senses.last_known - global_position
		offset.y = 0
		if offset.length() > 0.65 and model.global_basis.z.dot(offset.normalized()) > 0.3:
			motion = offset.normalized() * minf(2.3, offset.length() * 1.5)
	elif routine:
		motion = routine.motion(self, delta)
		_turn_toward(global_position + routine.facing(self), delta)
	elif is_on_floor() and combatant.action == &"ready" and not (spells and spells.casting()):
		patrolling = true
		motion = _patrol.motion(self, model.global_basis.z, delta)
		_turn_toward(global_position + _patrol.facing, delta, true)

	combatant.advance(delta, is_on_floor())
	if combatant.action in [&"ready", &"guard"]:
		motion *= maxf(0.0, combatant.sheet.get_stat(&"move_speed"))
		var horizontal := Vector3(velocity.x, 0, velocity.z)
		var rate := 16.0 if motion.length() > horizontal.length() else 25.0
		if patrolling:
			motion = horizontal.move_toward(motion, 4.8 * delta)
		else:
			motion = horizontal.move_toward(_steer(motion, delta), rate * delta)
	else:
		motion = combatant.movement_velocity(model.global_basis.z)
	# Brake even a committed dodge before the feet cross a bank.
	if not motion.is_zero_approx() and _wet(global_position + motion * delta + motion.normalized() * 0.2):
		motion = Vector3.ZERO
	velocity.x = motion.x
	velocity.z = motion.z
	velocity.y -= get_gravity().length() * delta
	move_and_slide()
	if spells:
		spells.advance(delta)
	elif bow:
		bow.advance(delta)
	else:
		animator.update_combat(combatant.action, combatant.elapsed, model.global_basis.inverse() * get_real_velocity(),
				is_on_floor(), delta, combatant.follow_up(), target)
	_look_around(delta)


func _turn_toward(point: Vector3, delta: float, relaxed := false) -> void:
	var tracking := combatant.winding_up() and combatant.elapsed < 0.20 and combatant.action != &"spin"
	if combatant.action not in [&"ready", &"guard", &"parry"] and not tracking:
		return
	var offset := point - global_position
	var angle := angle_difference(model.global_rotation.y, atan2(offset.x, offset.z))
	var speed := 3.2 if tracking else 6.4
	if relaxed:
		speed = 2.2
	model.rotation.y += clampf(angle * (1.0 - exp(-14.0 * delta)), -speed * delta, speed * delta)


## Vary the gaze while waiting. LongswordPose rewrites the bone every tick,
## so the extra yaw does not accumulate or perturb either wrist.
func _look_around(delta: float) -> void:
	_look_time -= delta
	if target or combatant.action != &"ready":
		_look_goal = 0.0
	elif _look_time <= 0.0:
		_look_goal = _rng.randf_range(-0.64, 0.64)
		_look_time = _rng.randf_range(1.2, 3.0)
	_look_yaw = lerpf(_look_yaw, _look_goal, 1.0 - exp(-8.0 * delta))
	var yaw := Quaternion(Vector3.UP, _look_yaw)
	_rig.set_bone_pose_rotation(_head, _rig.get_bone_pose_rotation(_head) * yaw)


func _blade_obstructed() -> bool:
	if global_position.distance_squared_to(target.global_position) > 3.2 * 3.2:
		return false
	var chest := Vector3.UP * 1.10
	var ray := PhysicsRayQueryParameters3D.create(global_position + chest, target.global_position + chest, 2 | 4)
	return not get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


## Prefer the direct route, then fan out around trees, rocks and banks.
## Hold the chosen side long enough to clear a trunk instead of oscillating.
func _steer(motion: Vector3, delta: float) -> Vector3:
	_detour_remaining -= delta
	if motion.is_zero_approx():
		return motion
	var probe := motion.normalized() * clampf(motion.length() * 0.35, 0.85, 2.3)
	if _clear(probe):
		_blocked = maxf(0.0, _blocked - 0.5 * delta)
		return motion
	if target and _bypass.is_empty() and combatant.action == &"ready":
		_blocked += delta
		if _blocked > 0.75:
			_blocked = 0.0
			_plan_bypass()
	var speed := minf(2.8, motion.length())
	var route := Vector3.ZERO
	var cost := INF
	for side: float in [_detour_side, -_detour_side]:
		var penalty := 1.1 if side != _detour_side and _detour_remaining > 0.0 else 0.0
		for angle: float in [0.55, 1.05, 1.57, 2.1]:
			if angle + penalty >= cost:
				break
			var candidate := probe.rotated(Vector3.UP, side * angle)
			if _clear(candidate):
				route = candidate
				cost = angle + penalty
				_detour_side = side
				break
	_detour_remaining = 0.60
	return route.normalized() * speed


func _clear(offset: Vector3, start := global_position) -> bool:
	if _wet(start + offset) or _wet(start + offset * 0.5):
		return false
	_probe.transform.origin = start + Vector3.UP * 0.78
	_probe.motion = offset
	return get_world_3d().direct_space_state.cast_motion(_probe)[0] >= 1.0


func _wet(point: Vector3) -> bool:
	return WorldGen.get_water_level(point.x, point.z) != -INF


## A shallow enclosure can defeat local steering. Only after repeated
## obstruction, try stepping away from the wall, then around either end.
func _plan_bypass() -> void:
	var start := global_position
	var goal := target.global_position
	var waist := Vector3.UP * 0.78
	var ray := PhysicsRayQueryParameters3D.create(start + waist, goal + waist, 2)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty() or start.distance_to(hit.position) > 3.0:
		return
	var back: Vector3 = hit.normal.slide(Vector3.UP).normalized()
	var tangent := back.cross(Vector3.UP) * _detour_side
	var depth := minf(7.0, (start - goal).dot(back))
	if depth <= 0.1:
		return
	for retreat: float in [0.0, 1.5, 3.0]:
		var base := start + back * retreat
		if retreat > 0 and not _clear(base - start):
			break
		for distance: float in [2.0, 4.0, 6.0]:
			for side in [tangent, -tangent]:
				var edge: Vector3 = base + side * distance
				var end := edge - back * (depth + retreat)
				# Allow room to round both corners without clipping the wall.
				_probe.margin = 0.25
				var clear := _clear(edge - base, base) and _clear(end - edge, edge)
				_probe.margin = 0.0
				if clear:
					if retreat > 0:
						_bypass.append(base)
					_bypass.append(edge)
					_bypass.append(end)
					_bypass_time = 6.0
					return


func _follow_bypass(delta: float) -> Vector3:
	_bypass_time -= delta
	var direct := (target.global_position - global_position).slide(Vector3.UP)
	if _bypass_time <= 0.0 or _clear(direct.limit_length(7.0)):
		_bypass.clear()
		return Vector3.ZERO
	var offset := (_bypass[0] - global_position).slide(Vector3.UP)
	if offset.length() < 0.15:
		_bypass.pop_front()
	return offset.limit_length(0.5) * 5.6


@onready var _fighter_grid := FighterGrid.new(self)


func _notification(what: int) -> void:
	if (what == NOTIFICATION_LOCAL_TRANSFORM_CHANGED or what == NOTIFICATION_TRANSFORM_CHANGED) and _fighter_grid:
		_fighter_grid.update()
