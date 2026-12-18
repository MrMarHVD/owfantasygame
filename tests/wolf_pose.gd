extends SceneTree
## Run with godot --headless --path . -s res://tests/wolf_pose.gd

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		_failed = true


func _run() -> void:
	var model := preload("res://scenes/characters/wolf_model.tscn").instantiate()
	root.add_child(model)
	var rig := model.get_node("Anatomy/WolfRig/Skeleton3D") as Skeleton3D
	var head := rig.find_bone("Head")
	var jaw := rig.find_bone("Jaw")
	var paw := rig.find_bone("WristL")
	var coats := {}
	for seed_value in 100:
		model.set_coat(seed_value)
		var first: int = model.coat_index
		coats[first] = true
		model.set_coat(seed_value)
		_check(first == model.coat_index, "Coat changed for identical seed")
	_check(coats.size() == 6, "Not all coats selected")
	for state in [&"idle", &"walk", &"sniff", &"hit", &"lunge", &"bite", &"snap", &"death"]:
		var gape := 0.0
		var reach := 0.0
		var height := 0.0
		var lowest := INF
		var muzzle := Vector3.ZERO
		for frame in 72:
			model.update_pose(state, 1.0 / 60.0, 1.55 if state == &"walk" else 0.0)
			muzzle = rig.get_bone_global_pose(head) * Vector3(0, -.019, .286)
			_check(muzzle.is_finite(), "Invalid head transform")
			reach = maxf(reach, muzzle.z)
			gape = maxf(gape, rig.get_bone_pose_rotation(jaw).get_angle())
			var pad := rig.get_bone_global_pose(paw) * Vector3(0, -.171, .04)
			height = maxf(height, pad.y)
			lowest = minf(lowest, pad.y)
		print(state, " muzzle ", muzzle, " reach ", reach, " gape ", gape, " paw ", lowest, " to ", height)
		if state in [&"lunge", &"bite", &"snap"]:
			_check(gape > .56 and rig.get_bone_pose_rotation(jaw).get_angle() < .01, "Bite must open then close")
			_check(reach > 1.09 if state != &"snap" else reach < 1.02, "Wrong attack reach")
		else:
			_check(gape < .01, "Unrequested bite")
		if state == &"walk":
			_check(height > .045 and lowest > -.01 and lowest < .008, "Check paw clearance")
		if state == &"sniff":
			_check(muzzle.y > .012 and muzzle.y < .095, "Nose must reach grass")
		if state == &"death":
			_check(model.head_position().y < .25, "Wolf did not collapse")
	quit(1 if _failed else 0)
