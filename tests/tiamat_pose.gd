extends SceneTree
## godot --headless --fixed-fps 60 -s res://tests/tiamat_pose.gd
## Measure the actual imported bone sockets, independently of combat hit radii.

const DT := 1.0 / 60.0
var _failed := false
var _actor := CharacterBody3D.new()
var _pose := TiamatPose.new()


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		_failed = true


func _bone(label: String) -> Vector3:
	var rig := _pose.skeleton
	return rig.to_global(rig.get_bone_global_pose(rig.find_bone(label)).origin)


func _strike(action: StringName, head: StringName, target: Vector3) -> void:
	for frame in 61:
		_pose.advance(DT, 0, 0)
		_pose.perform(DT, action, frame / 60.0, head, target)
		if frame != 33:
			continue
		if action == &"tail":
			var nearest := INF
			for i in range(3, 18):
				var a := _bone("Tail%02d" % i)
				var b := _bone("Tail%02d" % (i + 1))
				var p := Geometry3D.get_closest_point_to_segment(target, a, b)
				nearest = minf(nearest, target.distance_to(p))
			_check(nearest < .6, "Tail missed by %f" % nearest)
		elif action == &"bite":
			_check(_pose.jaw_point(head).distance_to(target) < .25, "%s bite missed" % head)
		else:
			var claw := "ForeLToe1Claw" if action == &"claw_left" else "ForeRToe1Claw"
			_check(_bone(claw).distance_to(target) < .2, "%s missed" % claw)


func _run() -> void:
	root.add_child(_actor)
	_actor.position = Vector3(-76, 21, 45)
	_actor.rotation.y = .72
	_pose.attach(_actor)
	_pose.play(&"idle", 0)
	for head in TiamatPose.HEADS:
		_strike(&"bite", head, _actor.to_global(Vector3(0, 1, 9)))
	for sign_x in [-1, 1]:
		_strike(&"claw_left" if sign_x < 0 else &"claw_right", &"red",
			_actor.to_global(Vector3(sign_x, 1, 3)))
		_strike(&"tail", &"red", _actor.to_global(Vector3(4 * sign_x, 1, -18)))
		_strike(&"tail", &"red", _actor.to_global(Vector3(sign_x, 1, 3)))

	# Death or a parry can interrupt a bite on the exact contact frame.
	var aim := _actor.to_global(Vector3(0, 1, 8))
	_pose.advance(DT, 0, 0)
	_pose.perform(DT, &"bite", .55, &"blue", aim)
	var previous := _pose.jaw_point(&"blue")
	_pose.advance(DT, 0, 0)
	_pose.perform(DT, &"idle", 0, &"blue", Vector3.INF)
	_check(_pose.jaw_point(&"blue").distance_to(previous) < .4, "Interrupted bite popped")
	var worst := 0.0
	_pose.play(&"flight")
	for head in TiamatPose.HEADS:
		for frame in 181:
			var t := float(frame) / 180
			var point := _actor.to_global(Vector3(7 * sin(t * TAU), -9, 37))
			_pose.advance(DT, .12 * sin(t * TAU), .39 * cos(t * TAU))
			_pose.perform(DT, &"breath", t, head, point)
			if t >= .25 and t <= .75:
				var offset := point - _pose.jaw_point(head)
				var direction := _pose.jaw_direction(head)
				_check(direction.is_normalized() and offset.dot(direction) > 0, "Invalid " + head + " aim")
				worst = maxf(worst, offset.cross(direction).length())
	_check(worst < .025, "Muzzle deviated during the bank")
	print("Tiamat maximum breath aim error ", worst, " m")
	_actor.free()
	quit(int(_failed))
