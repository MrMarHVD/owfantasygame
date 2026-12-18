class_name RedDragon
extends CharacterBody3D
## The root follows the terrain and the rig supplies the local pose. Keep
## the air attack on the same wingbeat as the orbit it interrupts.

const HEALTH := 6500.0
const DURATION := {
	&"idle": 4.0, &"breath": 4.0, &"walk": 4.0,
	&"takeoff": 3.0, &"flight": 16.0, &"landing": 3.0,
}
const AIR_ATTACK := 6.0
const ATTACK_DURATION := 4.0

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
var _fire := DragonFire.new()
var _sound := DragonAudio.new()
var _head := CollisionShape3D.new()
var _scan_in := 0.0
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
	_fire.name = "Breath"
	add_child(_fire)
	_fire.setup(self)
	add_child(_sound)
	_motion.walk_speed = 2.79
	_motion.setup(self, start_airborne)
	_enter(&"flight" if start_airborne else &"idle", 0.0)
	pose.advance(0.0, 0.0, 0.0)
	_update_head()
	reset_physics_interpolation()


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

	var chest := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 1.55
	shape.height = 9.0
	chest.shape = shape
	chest.position = Vector3(0, 3.1, -2.4)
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
		&"idle": _enter(&"breath")
		&"breath": _enter(&"walk", 0.32)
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
	if state == &"idle" or state == &"breath":
		_face_prey(delta)
	else:
		target = null

	var origin := global_position
	_motion.advance(delta, &"idle" if state == &"breath" else state, state_time / duration, duration)
	velocity = (global_position - origin) / delta
	_cues(previous)
	pose.advance(delta, _motion.pitch, _motion.bank)
	_update_head()
	var time := state_time - AIR_ATTACK if state == &"flight" else state_time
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


## Track the nearest opposing fighter ahead of the snout. Never turn the
## whole body abruptly or let a target behind it pull the breath backwards.
func _face_prey(delta: float) -> void:
	_scan_in -= delta
	if _scan_in <= 0.0:
		_scan_in = 0.25
		target = null
		var closest := 34.0
		for foe: CharacterBody3D in get_tree().get_nodes_in_group(FighterSenses.GROUP):
			if foe.faction == faction or foe.combatant.action == &"death":
				continue
			var offset := foe.global_position - global_position
			var distance := offset.length()
			if distance > 11.5 and distance < closest and global_basis.z.dot(offset.normalized()) > 0.72:
				closest = distance
				target = foe
	if is_instance_valid(target) and (state == &"idle" or state_time < 2.8):
		var offset := target.global_position - global_position
		var speed := 0.34 if state == &"idle" else 0.11
		rotation.y = rotate_toward(rotation.y, atan2(offset.x, offset.z), speed * delta)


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
