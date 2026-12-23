extends SceneTree
## godot --headless --path . -s res://tests/animal_groom.gd

var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		failed = true


func _run() -> void:
	for species in ["sheep", "horse", "cattle", "wolf"]:
		var model: Node3D = load("res://scenes/characters/%s_model.tscn" % species).instantiate()
		root.add_child(model)
		var groom := model.find_child("Groom", true, false) as MeshInstance3D
		var rig := groom.get_node(groom.skeleton) as Skeleton3D
		var material := groom.material_override as ShaderMaterial
		_check(material.render_priority < 0 and groom.visibility_range_end == (18 if species in ["horse", "cattle"] else 14), "Overlay or distance setup")
		for seed_value in [7, 25, 37]:
			model.set_coat(seed_value)
			var coat: ShaderMaterial = model._wool if species == "sheep" else model._coat
			_check(coat.shader.get_shader_uniform_list().size() >= 3, "Missing coat parameters")
			for uniform in coat.shader.get_shader_uniform_list():
				_check(material.get_shader_parameter(uniform.name) == coat.get_shader_parameter(uniform.name), "Coat mismatch")
		var data := groom.mesh.surface_get_arrays(0)
		var triangles: int = data[Mesh.ARRAY_INDEX].size() / 3
		var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
		var locks: PackedVector2Array = data[Mesh.ARRAY_TEX_UV2]
		print(species, " locks ", triangles, " vertices ", vertices.size(), " binds ", groom.skin.get_bind_count())
		_check(triangles > 10000 and triangles <= 24000 and groom.mesh.get_surface_count() == 1, "Groom budget")
		_check(locks.size() == vertices.size(), "Missing strand coordinates")
		var influences: int = data[Mesh.ARRAY_BONES].size() / vertices.size()
		for pose in [&"walk", &"graze" if species != "wolf" else &"lunge", &"hit", &"death"]:
			for frame in 24:
				model.update_pose(pose, 1.0 / 60, 1.0 if pose == &"walk" else 0.0)
			var transforms: Array[Transform3D] = []
			for i in groom.skin.get_bind_count():
				var bone := rig.find_bone(groom.skin.get_bind_name(i))
				_check(bone >= 0, "Missing bone")
				transforms.append(rig.get_bone_global_pose(bone) * groom.skin.get_bind_pose(i))
			for j in range(0, triangles, 43):
				var points := PackedVector3Array()
				var rest := PackedVector3Array()
				var tip := 0
				for corner in 3:
					var v: int = data[Mesh.ARRAY_INDEX][j * 3 + corner]
					if locks[v].y < .1:
						tip += 1
					var p := Vector3.ZERO
					for k in influences:
						var index: int = v * influences + k
						p += (transforms[data[Mesh.ARRAY_BONES][index]] * vertices[v]) * data[Mesh.ARRAY_WEIGHTS][index]
					points.append(p)
					rest.append(vertices[v])
				_check(tip == 1, "Atlas mapping")
				for i in 2:
					var maximum := rest[i].distance_to(rest[2]) + .0002
					_check(points[i].distance_to(points[2]) <= maximum, "Stretching across bones")
		model.free()
	quit(1 if failed else 0)
