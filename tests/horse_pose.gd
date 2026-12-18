extends SceneTree
## Run with godot --headless --path . -s res://tests/horse_pose.gd


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var model := preload("res://scenes/characters/horse_model.tscn").instantiate()
	root.add_child(model)
	var rig := model.get_node("Anatomy/HorseRig/Skeleton3D") as Skeleton3D
	for state in [&"idle", &"walk", &"graze", &"hit", &"death"]:
		for frame in 60:
			model.update_pose(state, 1.0 / 60.0, 1.4 if state == &"walk" else 0.0)
		var muzzle := rig.get_bone_global_pose(rig.find_bone("Head")) * Vector3(0, -0.505, 0.3)
		print(state, " muzzle ", muzzle)
		if state == &"graze" and (muzzle.y < -0.01 or muzzle.y > 0.07):
			push_error("Grazing must bring the muzzle to grass level")
			quit(1)
			return
		if state in [&"idle", &"walk", &"hit"] and muzzle.y < 1.15:
			push_error("Head did not return to standing height")
			quit(1)
			return
		if state == &"death" and model.head_position().y > 0.45:
			push_error("Horse did not collapse")
			quit(1)
			return
	quit()
