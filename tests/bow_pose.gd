extends SceneTree
## godot --headless -s res://tests/bow_pose.gd
## Exercise the release point in world space, including steep and off-axis shots.

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, reason: String) -> void:
	if not ok and not _failed:
		push_error(reason)
		_failed = true


func _run() -> void:
	var model := preload("res://scenes/player/player_model.tscn").instantiate() as PlayerAppearance
	root.add_child(model)
	model.transform = Transform3D(Basis(Vector3.UP, .81), Vector3(3, 2, 5))
	var rig := model.skeleton
	var hands := rig.get_node("Hands") as MeshInstance3D
	var open := hands.mesh
	var pose := BowPose.new(rig)
	pose.update(.2, Vector3.ZERO, true, &"ready", 0, Vector3.BACK)
	_check(rig.has_node("QuiverHook/Quiver") and hands.mesh != open, "Bow loadout incomplete")
	for pitch in [-1.3, -.6, 0, .6, 1.3]:
		for yaw in [-.45, 0, .45]:
			_cycle(pose, Vector3.BACK.rotated(Vector3.RIGHT, pitch).rotated(Vector3.UP, yaw))
	pose.sheathe()
	_check(hands.mesh == open and not rig.has_node("Bow") and not rig.has_node("Arrow")
			and not rig.has_node("QuiverHook"), "Sheathing must release the gear and restore the hands")
	model.free()
	if not _failed:
		print("Bow draw, aim, hand contact and recovery passed")
	quit(int(_failed))


func _cycle(pose: BowPose, aim: Vector3) -> void:
	var left := pose._global("LeftLowerArm").origin
	var right := pose._global("RightLowerArm").origin
	var frames := {&"nock": 31, &"draw": 37, &"hold": 6, &"release": 25}
	for phase: StringName in frames:
		for i in range(frames[phase] + 1):
			var t: float = float(i) / frames[phase]
			pose.update(1.0 / 60, Vector3.ZERO, true, phase, t, aim)
			var elbow_l := pose._global("LeftLowerArm").origin
			var elbow_r := pose._global("RightLowerArm").origin
			_check(elbow_l.distance_to(left) < .145 and elbow_r.distance_to(right) < .145,
					"Elbow flip at %s %.2f, aim %s" % [phase, t, aim])
			left = elbow_l
			right = elbow_r
			if phase == &"release":
				_check(not pose._arrow.visible, "A second arrow remained in the hand")
			if phase not in [&"draw", &"hold"]:
				continue
			var finger := pose._global("RightHand") * pose._right.affine_inverse()
			var cord := pose._bow.get_node("UpperCord") as MeshInstance3D
			var joint := cord.global_transform * Vector3(0, -.5, 0)
			_check(pose._arrow.visible and pose._arrow.basis.z.dot(aim) > .9999, "Arrow aim diverged")
			_check(joint.distance_to(pose.nock_position()) < .001 and
					pose._rig.to_global(finger.origin).distance_to(joint) < .002, "Nock, fingers and string separated")
