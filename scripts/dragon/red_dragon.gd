class_name RedDragon
extends CharacterBody3D
## The root follows the terrain and the rig supplies the local pose. Keep
## the air attack on the same wingbeat as the orbit it interrupts.

const HEALTH := 6500.0
const DURATION := {
	&"idle": 4.0, &"breath": 4.0, &"walk": 4.0,
	&"takeoff": 3.0, &"flight": DragonMotion.CIRCUIT, &"landing": 3.0,
}
const AIR_ATTACK := 6.0
const ATTACK_DURATION := 4.0
# The root sits behind the jaw. Keep a few metres in reserve as the head
# follows the target and the tongue of flame travels out to it.
const MAX_ATTACK := DragonFire.RANGE + 7.0
const SIGHT := MAX_ATTACK + 24.0
const MIN_ATTACK := 14.5
const CHEST := Vector3(0, 3.1, -2.4)

var faction: StringName = &"dragon"
var fighter_seed := 0
var start_airborne := false
var combatant := Combatant.new()
var target: CharacterBody3D
var model: Node3D
var state: StringName
var state_time := 0.0
var pose := DragonPose.new()
var fire_strength := 0.0

var _motion := DragonMotion.new()
var _fire: DragonFire
var _sound := DragonAudio.new()
var _head := CollisionShape3D.new()
var _scan_in := 0.0
var _sight := PhysicsShapeQueryParameters3D.new()
var _eyes := PhysicsRayQueryParameters3D.new()
var _fall_time := 0.0
var _dead_meshes: Array[MeshInstance3D] = []


func _ready() -> void:
	pose.attach(self)
	model = pose.model
	if not pose.player or not pose.skeleton:
		set_physics_process(false)
		return
	collision_layer = 8
	collision_mask = 1 | 2
	_build_body()
	_setup_breath()
	add_child(_sound)
	_motion.walk_speed = 2.79
	_motion.setup(self, start_airborne)
	_enter(&"flight" if start_airborne else &"idle", 0.0)
	pose.advance(0.0, 0.0, 0.0)
	_update_head()
	reset_physics_interpolation()


func _setup_breath() -> void:
	_fire = DragonFire.new()
	_fire.name = "Breath"
	add_child(_fire)
	_fire.setup(self)


func _build_body() -> void:
	var sheet := CharacterSheet.new()
	sheet.name = "CharacterSheet"
	add_child(sheet)
	sheet.stats.set_base_value(&"max_hp", HEALTH)
	sheet.stats.set_base_value(&"hp", HEALTH)
	combatant.name = "Combatant"
	combatant.faction = faction
	combatant.armored = true
	add_child(combatant)
	combatant.setup(sheet)
	add_to_group(FighterSenses.GROUP)
	var sphere := SphereShape3D.new()
	sphere.radius = SIGHT
	_sight.shape = sphere
	_sight.collision_mask = SpellDelivery.CHARACTERS
	_sight.exclude = [get_rid()]
	_eyes.collision_mask = SpellDelivery.WORLD
	_eyes.hit_from_inside = true

	var chest := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 1.55
	shape.height = 9.0
	chest.shape = shape
	chest.position = CHEST
	chest.rotation.x = PI * 0.5
	add_child(chest)
	var skull := SphereShape3D.new()
	skull.radius = 0.91
	_head.shape = skull
	add_child(_head)


func _update_head() -> void:
	_head.global_position = pose.mouth - pose.direction * 1.55 + model.global_basis.y * 0.38


func _enter(next: StringName, blend := 0.22) -> void:
	state = next
	state_time = 0.0
	pose.play(state, blend)
	match state:
		&"idle": _sound.growl()
		&"breath": _sound.inhale()
		&"takeoff": _sound.roar()


func _next() -> void:
	match state:
		&"idle": _enter(&"takeoff" if target else &"breath")
		&"breath": _enter(&"idle" if target else &"walk", 0.32)
		&"walk": _enter(&"takeoff", 0.30)
		&"takeoff": _enter(&"flight")
		&"flight":
			if _motion.can_land():
				_enter(&"landing")
			else:
				# The orbit ends on a complete wingbeat. No pose reset is needed.
				state_time = 0.0
		&"landing": _enter(&"idle")


func _physics_process(delta: float) -> void:
	if combatant.action == &"death":
		_fall(delta)
		return
	_scan(delta)
	if target and state in [&"idle", &"walk", &"breath"]:
		_pursue(delta)
	var duration: float = DURATION[state]
	if state_time >= duration:
		_next()
		duration = DURATION[state]
	var previous := state_time
	state_time = minf(duration, state_time + delta)
	if duration - state_time < 0.000001:
		state_time = duration
	var ground := state in [&"idle", &"walk", &"breath"]
	combatant.advance(delta, ground)
	if state == &"flight" and previous == 0.0:
		_motion.pass_target = vital_point(target) if target else Vector3.INF

	var origin := global_position
	_motion.advance(delta, &"idle" if state == &"breath" else state, state_time / duration, duration)
	velocity = (global_position - origin) / delta
	_cues(previous)
	var time := state_time - AIR_ATTACK if state == &"flight" else state_time
	var aim := Vector3.INF
	var tracking := 0.0
	if state in [&"flight", &"breath"] and time > 0.3 and time < 3.6:
		tracking = smoothstep(0.3, 0.97, time) * (1.0 - smoothstep(2.95, 3.6, time))
		if target:
			aim = vital_point(target)
		else:
			# Sweep the far end of the flame across the meadow. Let the actual
			# collision ray shorten the jet over rising ground and cover.
			var sweep := sin((time - 2.0) * 1.65) * 6.0
			var height := -DragonMotion.PASS_HEIGHT if state == &"flight" else 1.2
			aim = to_global(Vector3(sweep, height, DragonFire.RANGE + 12.0))
	pose.advance(delta, _motion.pitch, _motion.bank, aim, tracking)
	_update_head()
	fire_strength = 0.0
	if state in [&"flight", &"breath"] and not combatant.sheet.tags.has_tag(&"state.silenced"):
		fire_strength = smoothstep(1.0, 1.22, time) * (1.0 - smoothstep(2.7, 3.0, time))
	_fire.advance(delta, pose.mouth, pose.direction, fire_strength)
	_sound.advance(delta, pose.mouth, fire_strength)
	if state == &"walk" and _motion.blocked:
		_enter(&"takeoff", 0.30)


func _cues(before: float) -> void:
	match state:
		&"walk":
			# Foot plants occur at the start of the stance portion of each stride.
			var step := floori((state_time - 0.36) / 0.5)
			if step > floori((before - 0.36) / 0.5):
				_sound.footfall(1.0 if step % 4 in [1, 2] else -1.0, step % 2 == 0)
		&"takeoff":
			if before < 0.95 and state_time >= 0.95:
				_sound.lift_off()
			if before < 1.22 and state_time >= 1.22:
				_sound.wingbeat()
		&"flight":
			if floori((before - 0.22) / 2.0) < floori((state_time - 0.22) / 2.0):
				_sound.wingbeat()
			if before < AIR_ATTACK and state_time >= AIR_ATTACK:
				pose.play(&"air_breath")
				_sound.inhale()
			elif before < AIR_ATTACK + ATTACK_DURATION and state_time >= AIR_ATTACK + ATTACK_DURATION:
				pose.play(&"flight")
		&"landing":
			if before < 0.22 and state_time >= 0.22:
				_sound.wingbeat()
			if before < 1.95 and state_time >= 1.95:
				_sound.land()


## Use character layers rather than a faction list. Herds, wolves and
## explorers have combatants but are not members of the fighter group.
static func can_attack(body: CharacterBody3D) -> bool:
	if not is_instance_valid(body) or not body.is_inside_tree() or body.is_queued_for_deletion():
		return false
	if body.is_in_group("player") and body.get("creative_mode") == true:
		return false
	var fighter := body.get_node_or_null("Combatant") as Combatant
	return fighter and fighter.sheet and fighter.action != &"death" and fighter.sheet.get_stat(&"hp") > 0.0


static func vital_point(body: CharacterBody3D) -> Vector3:
	if body is RedDragon:
		return body.to_global(CHEST)
	var height: float = body.strike_height if body is HerdAnimal else 1.0
	return body.global_position + Vector3.UP * height


func _scan(delta: float) -> void:
	_scan_in -= delta
	if _scan_in > 0.0 and (target == null or can_attack(target)):
		return
	_scan_in = 0.22
	var space := get_world_3d().direct_space_state
	_sight.transform.origin = global_position
	_eyes.from = global_position + Vector3.UP * 5.0
	var best: CharacterBody3D
	var best_cost := SIGHT
	var seen := {}
	for hit in space.intersect_shape(_sight, 256):
		var body := hit.collider as CharacterBody3D
		if not body or seen.has(body):
			continue
		seen[body] = true
		if not can_attack(body):
			continue
		var point := vital_point(body)
		var distance := global_position.distance_to(point)
		# Stay committed through an attack unless a much closer threat arrives.
		var cost := distance - (7.0 if body == target else 0.0)
		if cost >= best_cost:
			continue
		_eyes.to = point
		if space.intersect_ray(_eyes).is_empty():
			best_cost = cost
			best = body
	target = best


func _pursue(delta: float) -> void:
	var offset := vital_point(target) - global_position
	var heading := atan2(offset.x, offset.z)
	var turn_speed := 0.20 if state == &"breath" else 0.88
	rotation.y = rotate_toward(rotation.y, heading, turn_speed * delta)
	if state == &"breath" or state_time < 0.45:
		return
	var distance := offset.slide(Vector3.UP).length()
	# The muzzle extends almost twelve metres from the root. Gain separation
	# with a flyby when prey gets underneath the neck or above the wings.
	if distance < MIN_ATTACK or offset.y > 10.0:
		_enter(&"takeoff", 0.30)
	elif absf(angle_difference(rotation.y, heading)) < 0.23:
		if Vector2(distance, offset.y - 4.0).length() <= MAX_ATTACK:
			_enter(&"breath")
		elif state == &"idle":
			_enter(&"walk", 0.32)


func _fall(delta: float) -> void:
	if _fall_time == 0.0:
		collision_layer = 0
		target = null
		fire_strength = 0.0
		pose.player.pause()
		_dead_meshes.assign(model.find_children("*", "MeshInstance3D", true, false))
		velocity.y = minf(velocity.y, 0.0)
	_fall_time += delta
	_fire.advance(delta, pose.mouth, pose.direction, 0.0)
	_sound.advance(delta, pose.mouth, 0.0)
	velocity.y -= 16.0 * delta
	velocity.x = move_toward(velocity.x, 0.0, delta * 6.0)
	velocity.z = move_toward(velocity.z, 0.0, delta * 6.0)
	move_and_slide()
	model.rotation.z = lerp_angle(model.rotation.z, 1.35, 1.0 - exp(-2.0 * delta))
	model.position.y = -2.0 * smoothstep(0.0, 1.35, _fall_time)
	if _fall_time > 3.0:
		for mesh in _dead_meshes:
			mesh.transparency = smoothstep(3.0, 5.0, _fall_time)
	if _fall_time >= 5.0:
		queue_free()


@onready var _fighter_grid := FighterGrid.new(self)


func _notification(what: int) -> void:
	if (what == NOTIFICATION_LOCAL_TRANSFORM_CHANGED or what == NOTIFICATION_TRANSFORM_CHANGED) and _fighter_grid:
		_fighter_grid.update()
