extends SceneTree
## Sample hand casts in both cameras at 120 Hz, independent of delivery.
## godot --headless --path . --fixed-fps 60 -s res://tests/spell_pose.gd

const DT := 1.0 / 120
var _failed := false
var _player: CharacterBody3D
var _animator: PlayerAnimator
var _rig: Skeleton3D


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failed = true
		push_error(message)


func _run() -> void:
	_player = load("res://scenes/player/player.tscn").instantiate()
	root.add_child(_player)
	_player.set_physics_process(false)
	for frame in 4:
		await physics_frame
	_animator = _player.animator
	_rig = _player.model.skeleton
	for first_person in [false, true]:
		_player.set_first_person(first_person)
		_player._update_camera(1)
		for left in [true, false]:
			for id in [&"fireball", &"ice_storm"]:
				_cast(id, left, Vector3.ZERO)
				_cast(id, left, Vector3.BACK * 6.5)
				_cast(id, left, Vector3.LEFT * 3.8)
	for frame in 120:
		_animator.update_spells(DT, Vector3.ZERO, true, &"fireball", &"", true, -1, &"death", frame * DT)
	_check(_rig.get_bone_global_pose(_rig.find_bone("Head")).origin.y < .35, "Caster should collapse on death")
	_animator.sheathe_spells()
	_check(_animator.active, "Sheathing should restore locomotion")
	print("Spell pose checks ", "FAILED" if _failed else "passed")
	quit(1 if _failed else 0)


func _cast(id: StringName, left: bool, velocity: Vector3) -> void:
	var side := "Left" if left else "Right"
	var label := "%s %s %s" % [side, id, velocity]
	var wrist := _rig.find_bone(side + "Hand")
	var elbow := _rig.find_bone(side + "LowerArm")
	var socket := _animator.spell_socket(left)
	var charge := roundi((.36 if id == &"fireball" else .55) / DT)
	var max_bend := 0.0
	var max_turn := 0.0
	var highest := 0.0
	var last := Quaternion.IDENTITY
	var visible := true
	for frame in range(-48, charge + 46):
		var phase := float(frame) / charge if frame <= charge else 1 + (frame - charge) * DT / .32
		if frame < 0 or phase >= 2.0:
			phase = -1
		_animator.update_spells(DT, velocity, true, id, id, left, phase)
		var hand := _rig.get_bone_global_pose(wrist)
		var forearm := hand.origin - _rig.get_bone_global_pose(elbow).origin
		var rotation := hand.basis.get_rotation_quaternion()
		var palm := socket.global_position
		if frame >= 0:
			max_bend = maxf(max_bend, rad_to_deg(forearm.angle_to(hand.basis.y)))
			max_turn = maxf(max_turn, rad_to_deg(last.angle_to(rotation)))
			highest = maxf(highest, palm.y)
			visible = visible and _player.camera.is_position_in_frustum(palm)
			var separation := _rig.to_global(hand.origin).distance_to(palm)
			_check(absf(separation - .131) < .001, label + " detached hand effect")
		if frame == charge:
			_check(palm.z > .55 and palm.x * (1 if left else -1) > 0, label + " wrong release position")
			if id == &"ice_storm":
				_check(highest - palm.y > .45, label + " missing downward stroke")
			else:
				_check(palm.y > 1.3, label + " fire throw too low")
		last = rotation
	if velocity.is_zero_approx():
		_check(visible, label + " left the default camera view")
	_check(max_turn < 15, label + " hand snapped")
	_check(max_bend < 68, label + " excessive wrist bend")
