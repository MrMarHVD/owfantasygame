extends SceneTree
## Verify the actual imported skeleton and material in the live scene tree.

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var model := preload("res://scenes/characters/sheep_model.tscn").instantiate()
	root.add_child(model)
	var rig := model.get_node("Anatomy/EweRig/Skeleton3D") as Skeleton3D
	var skin := rig.get_node("Sheep") as MeshInstance3D
	var coat := skin.get_surface_override_material(skin.mesh.surface_find_by_name("Fleece")) as ShaderMaterial
	var colours := {}
	for seed_value in 100:
		model.set_coat(seed_value)
		colours[coat.get_shader_parameter("tint")] = true
		var variation: int = model.coat_index
		model.set_coat(seed_value)
		if model.coat_index != variation:
			quit(1)
			return
	var failed := colours.size() != 5
	var walk_range := Vector2(INF, -INF)
	for state in [&"idle", &"walk", &"graze", &"hit", &"death"]:
		for frame in 60:
			model.update_pose(state, 1.0 / 60.0, 0.85 if state == &"walk" else 0.0)
			if state == &"walk":
				var hoof := rig.get_bone_global_pose(rig.find_bone("KneeL")) * Vector3(0, -0.25, 0.019)
				walk_range = Vector2(minf(walk_range.x, hoof.y), maxf(walk_range.y, hoof.y))
		var muzzle := rig.get_bone_global_pose(rig.find_bone("Head")) * Vector3(0, -0.17, 0.27)
		print(state, " muzzle ", muzzle, " head ", model.head_position())
		if state == &"graze" and (muzzle.y < -0.012 or muzzle.y > 0.06):
			failed = true
		if state == &"death" and model.head_position().y > 0.34:
			failed = true
	print("Forehoof height range ", walk_range)
	quit(1 if failed or walk_range.x < -0.01 or walk_range.y < 0.02 else 0)
