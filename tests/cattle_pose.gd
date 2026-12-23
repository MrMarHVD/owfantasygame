extends SceneTree
## godot --headless --path . -s res://tests/cattle_pose.gd


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var model := preload("res://scenes/characters/cattle_model.tscn").instantiate()
	root.add_child(model)
	var rig := model.get_node("Anatomy/CattleRig/Skeleton3D") as Skeleton3D
	var skin := rig.get_node("Cow") as MeshInstance3D
	var coat := skin.get_surface_override_material(skin.mesh.surface_find_by_name("Coat")) as ShaderMaterial
	var colours := {}
	for seed_value in 100:
		model.set_coat(seed_value)
		var tint: Vector3 = coat.get_shader_parameter("hide_tint")
		model.set_coat(seed_value + 1)
		model.set_coat(seed_value)
		if tint != coat.get_shader_parameter("hide_tint"):
			push_error("Coat changed on respawn")
			quit(1)
			return
		colours[tint] = true
	if colours.size() != 6:
		push_error("Missing coat colours")
		quit(1)
		return
	for state in [&"idle", &"walk", &"graze", &"hit", &"death"]:
		var minimum := INF
		var maximum := -INF
		for frame in 180:
			model.update_pose(state, 1.0 / 60.0, 1.05 if state == &"walk" else 0.0)
			if frame < 80:
				continue
			var mouth := rig.get_bone_global_pose(rig.find_bone("Head")) * Vector3(0, -0.384, 0.39)
			minimum = minf(minimum, mouth.y)
			maximum = maxf(maximum, mouth.y)
		print(state, " mouth height ", minimum, " to ", maximum)
		if state == &"graze" and (minimum < -0.02 or maximum > 0.09):
			push_error("Mouth must reach grass height")
			quit(1)
			return
		if state == &"death" and model.head_position().y > 0.51:
			push_error("Head collider did not fall with body")
			quit(1)
			return
	quit()
