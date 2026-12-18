extends SceneTree
## godot --headless -s res://tests/herd_run.gd
## Measure the actual transformed hoof centres throughout a burst of speed.

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_sample("horse", 7.0, Vector2(0.021, -0.064))
	_sample("cattle", 5.0, Vector2(0.08, -0.025))
	_sample("sheep", 5.0, Vector2(0.019, 0.019))
	quit(int(_failed))


func _sample(species: String, pace: float, toes: Vector2) -> void:
	var model := load("res://scenes/characters/" + species + "_model.tscn").instantiate() as AnimalModel
	root.add_child(model)
	var rig := model._rig
	var last := {}
	var contacts := Vector4i.ZERO
	var clearance := Vector4.ZERO
	var lowest := 0.0
	var slip := 0.0
	var joints := [&"KneeL", &"KneeR", &"HockL", &"HockR"]
	for frame in 360:
		var speed := pace * clampf(minf(frame - 20, 320 - frame) / 30.0, 0, 1)
		var state := &"flee" if frame < 320 else &"idle"
		model.update_pose(state, 1.0 / 60.0, speed)
		for i in joints.size():
			var joint := rig.find_bone(joints[i])
			var hip := rig.get_bone_parent(joint)
			var toe := Vector3(0, -rig.get_bone_global_rest(hip).origin.y, toes.x if i < 2 else toes.y)
			var point := rig.get_bone_global_pose(joint) * (toe - rig.get_bone_rest(joint).origin)
			lowest = minf(lowest, point.y)
			if speed == pace:
				clearance[i] = maxf(clearance[i], point.y)
				var previous: Vector3 = last[i]
				if absf(point.y) < 0.00001 and absf(previous.y) < 0.00001:
					contacts[i] += 1
					slip = maxf(slip, absf(point.z - previous.z + speed / 60.0))
			last[i] = point
	print(species, " contacts ", contacts, " clearance ", clearance, " peak slide ", slip)
	for i in joints.size():
		if contacts[i] < 30 or clearance[i] < 0.11 or slip > 0.01 or lowest < -0.016:
			push_error(species + " lost ground contact or failed to run")
			_failed = true
	if not rig.get_bone_pose_rotation(model._bones.Body).is_equal_approx(Quaternion.IDENTITY):
		push_error(species + " did not settle after stopping")
		_failed = true
	model.free()
