extends SceneTree
## Sample both hands in both views without depending on combat, scene timing
## or inventory. These are the wind-up seconds of the six first-tier casts.

const DT := 1.0 / 120
const CAST := {&"brace": .14, &"mend": 1.35, &"spark_lance": .4,
	&"rally": .5, &"hush": .28, &"second_sight": .48}

var _player: CharacterBody3D
var _rig: Skeleton3D
var _failed := false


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
	_rig = _player.model.skeleton
	for eyes in [false, true]:
		_player.set_first_person(eyes)
		_player._update_camera(1)
		for id: StringName in CAST:
			for left in [true, false]:
				for velocity in [Vector3.ZERO, Vector3.BACK * 6.5, Vector3.LEFT * 3.8]:
					_cast(id, left, velocity)
		_interrupt_mend()
	print("Tier gestures ", "FAILED" if _failed else "passed")
	quit(1 if _failed else 0)


func _cast(id: StringName, left: bool, velocity: Vector3) -> void:
	var side := "Left" if left else "Right"
	var label := "%s %s %s %s" % [side, id, velocity, _player.first_person]
	var animator: PlayerAnimator = _player.animator
	var wrist := _rig.find_bone(side + "Hand")
	var elbow := _rig.find_bone(side + "LowerArm")
	var socket := animator.spell_socket(left)
	var charge := roundi(CAST[id] / DT)
	var last := Quaternion.IDENTITY
	var max_bend := 0.0
	var max_turn := 0.0
	var nearest := INF
	var visible := true
	var release := Vector3.ZERO
	var gap := INF
	var peak := 0.0
	var lowest_hips := INF
	var chest := _rig.find_bone("UpperChest")
	var hips := _rig.find_bone("Hips")
	var head := _rig.find_bone("Head")
	var clearance := INF
	for frame in range(-48, charge + 46):
		var phase := float(frame) / charge if frame <= charge else 1 + (frame - charge) * DT / .32
		if frame < 0 or phase >= 2.0:
			phase = -1
		animator.update_spells(DT, velocity, true, id, id, left, phase)
		var hand := _rig.get_bone_global_pose(wrist)
		var rotation := hand.basis.get_rotation_quaternion()
		if frame >= 0:
			var forearm := hand.origin - _rig.get_bone_global_pose(elbow).origin
			max_bend = maxf(max_bend, rad_to_deg(forearm.angle_to(hand.basis.y)))
			max_turn = maxf(max_turn, rad_to_deg(last.angle_to(rotation)))
			visible = visible and _player.camera.is_position_in_frustum(socket.global_position)
			nearest = minf(nearest, _player.camera.global_position.distance_to(socket.global_position))
			gap = minf(gap, animator.spell_socket(not left).position.distance_to(socket.position))
			peak = maxf(peak, socket.position.y)
			lowest_hips = minf(lowest_hips, _rig.get_bone_global_pose(hips).origin.y)
			for pivot in [chest, head]:
				var joint := _rig.get_bone_global_pose(pivot).origin
				clearance = minf(clearance, minf(socket.position.distance_to(joint), hand.origin.distance_to(joint)))
			if frame == charge:
				release = socket.position
		last = rotation
	_check(visible, label + " left the default camera view")
	_check(max_bend < 68, label + " excessive wrist bend")
	_check(max_turn < 15, label + " hand snapped")
	_check(nearest > .24, label + " too close to camera")
	_check(gap > .19, label + " hands overlapped")
	_check(clearance > .16, label + " body clipping risk " + str(clearance))
	_check(release.x * (1 if left else -1) > 0, label + " crossed the centre line")
	match id:
		&"brace":
			_check(lowest_hips < .85 and release.z > .55, label + " missing planted guard")
		&"mend":
			_check(absf(release.x) < .12 and release.z < .4, label + " missed chest")
		&"spark_lance":
			_check(release.z > .78, label + " short thrust")
		&"rally":
			_check(peak > (1.7 if _player.first_person else 1.85), label + " missing upward beat")
		&"hush":
			_check(absf(release.x) > .35, label + " missing outward sweep")
		&"second_sight":
			_check(release.y > 1.52, label + " missing brow arc")


func _interrupt_mend() -> void:
	var animator: PlayerAnimator = _player.animator
	for i in 120:
		animator.update_spells(DT, Vector3.ZERO, true, &"mend", &"", true, i * DT)
	var socket := animator.spell_socket(true)
	var previous := socket.position
	for i in 24:
		animator.update_spells(DT, Vector3.ZERO, true, &"mend", &"", true, -1)
		_check(previous.distance_to(socket.position) < .06, "Interrupted channel snapped")
		previous = socket.position
	_check(previous.x > .2, "Caster did not return to idle")
