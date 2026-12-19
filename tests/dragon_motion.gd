extends SceneTree
## godot --headless --fixed-fps 60 -s res://tests/dragon_motion.gd
## Real Jolt terrain queries, deterministic root travel independent of rendering.

const Motion := preload("res://scripts/dragon/dragon_motion.gd")
const HZ := 60
var _dragon := CharacterBody3D.new()
var _motion := Motion.new()
var _failed := false
var _peak_yaw := 0.0
var _peak_pitch := 0.0
var _peak_bank := 0.0
var _bank_step := 0.0
var _max_speed := 0.0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, detail: String) -> void:
	if not condition:
		push_error(detail)
		_failed = true


func _box(size: Vector3, point: Vector3, layer: int) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	var box := CollisionShape3D.new()
	box.shape = shape
	body.collision_layer = layer
	body.position = point
	body.add_child(box)
	root.add_child(body)
	return body


func _run() -> void:
	var floor_body := _box(Vector3(180, 1, 180), Vector3.DOWN * 0.5, 1)
	root.add_child(_dragon)
	_motion.setup(_dragon, false)
	await physics_frame
	await physics_frame
	var space := _dragon.get_world_3d().direct_space_state
	_check(not Motion.ground_site(space, Vector3.RIGHT * 89, Vector3.BACK).is_finite(), "Reject cliff")
	for lap in 2:
		_simulate(&"idle", 4)
		_simulate(&"walk", 4)
		_check(absf(_dragon.position.z - 11.16) < 0.03, "Stride distance")
		_simulate(&"takeoff", 3)
		_simulate(&"flight", 16, true)
		_check(_motion.can_land(), "Landing on the home meadow")
		_simulate(&"landing", 3)
		_check(_dragon.position.length() < 0.01, "Return to original ground")
	_check(_peak_bank > 0.34 and _peak_bank <= 0.6, "Bank into corners")
	_check(_max_speed < 21, "Position continuity")
	_check(_peak_yaw < 0.045 and _peak_pitch < 0.06 and _bank_step < 0.045, "Continuous attitude")
	print("Flight peak speed ", _max_speed, ", yaw step ", _peak_yaw, ", pitch step ", _peak_pitch, ", bank ", _peak_bank)
	var tree := _box(Vector3(1, 14, 1), Vector3(0, 7, 12), 2)
	await physics_frame
	await physics_frame
	_simulate(&"walk", 4)
	_check(_motion.blocked and _dragon.position.z < 3.0, "Walk must stop before trunk")
	tree.free()
	_simulate(&"takeoff", 3)
	_motion.advance(1.0 / HZ, &"flight", 0.5, 16.0)
	_check(_motion.can_land(), "Meadow initially clear")
	var crowd := _box(Vector3(12, 3, 12), Vector3.UP * 1.5, 8)
	await physics_frame
	await physics_frame
	_motion.advance(1.0 / HZ, &"flight", 1.0, 16.0)
	_check(not _motion.can_land(), "Abort landing if another body entered the site")
	crowd.free()
	floor_body.free()
	await physics_frame
	_simulate(&"flight", 16)
	_check(not _motion.can_land(), "Stay aloft while terrain is missing")
	var hillside := _box(Vector3(180, 1, 180), Vector3.DOWN * 0.5, 1)
	hillside.rotation.x = 0.055
	await physics_frame
	await physics_frame
	_simulate(&"flight", 16)
	_check(_motion.can_land(), "Find a new approach when terrain is available")
	_simulate(&"landing", 3)
	_check(absf(_motion.pitch - hillside.rotation.x) < 0.003, "Feet match the slope")
	hillside.free()
	_dragon.queue_free()
	quit(int(_failed))


func _simulate(state: StringName, duration: int, check_dive := false) -> void:
	for step in range(1, duration * HZ + 1):
		var prev := _dragon.position
		var yaw := _dragon.rotation.y
		var tilt := _motion.pitch
		var roll := _motion.bank
		_motion.advance(1.0 / HZ, state, float(step) / (duration * HZ), duration)
		_dragon.velocity = (_dragon.position - prev) * HZ
		_bank_step = maxf(_bank_step, absf(_motion.bank - roll))
		_peak_yaw = maxf(_peak_yaw, absf(angle_difference(yaw, _dragon.rotation.y)))
		_peak_pitch = maxf(_peak_pitch, absf(tilt - _motion.pitch))
		_max_speed = maxf(_max_speed, prev.distance_to(_dragon.position) * HZ)
		_peak_bank = maxf(_peak_bank, absf(_motion.bank))
		if check_dive and step in [HZ * 7, HZ * 9]:
			_check(_dragon.position.y > Motion.PASS_HEIGHT + 1.0, "The pass must keep swooping during fire")
			_check(_dragon.velocity.y * (step - HZ * 8) > 0.0, "Descend and recover through the strike")
		if check_dive and step == HZ * 8:
			_check(_dragon.velocity.length() > Motion.CRUISE, "Carry speed into the dive")
			_check(absf(_dragon.position.y - Motion.PASS_HEIGHT) < .05, "Low pass within fire range")
