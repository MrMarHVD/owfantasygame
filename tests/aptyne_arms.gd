extends SceneTree
## godot --headless --path . -s res://tests/aptyne_arms.gd

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, reason: String) -> void:
	if not ok:
		push_error(reason)
		_failed = true


func _run() -> void:
	var model := Node3D.new()
	root.add_child(model)
	for path in [Aptyne.MODEL, Aptyne.ROBE]:
		model.add_child(load(path).instantiate())
	var arms := AptyneArms.new()
	arms.setup(model)
	for side in ["L", "R"]:
		var rig := model.get_node("Arm_" + side) as Skeleton3D
		for prefix in ["Sleeve_", "Hand_", "Nails_"]:
			var part := rig.get_node(prefix + side) as MeshInstance3D
			_check(part.get_node(part.skeleton) == rig and part.skin.get_bind_count() == rig.get_bone_count(),
					"Missing arm skin on " + part.name)
			for i in part.mesh.get_surface_count():
				var surface := part.mesh.surface_get_arrays(i)
				var w: PackedFloat32Array = surface[Mesh.ARRAY_WEIGHTS]
				_check(w.size() == surface[Mesh.ARRAY_VERTEX].size() * 4, "Missing weights")
				for j in range(0, w.size(), 4):
					_check(absf(w[j] + w[j+1] + w[j+2] + w[j+3] - 1.0) < 0.0001, "Invalid weights")

	var left := model.get_node("Arm_L/Palm") as Node3D
	var right := model.get_node("Arm_R/Palm") as Node3D
	arms.pose(0, Vector3.ZERO, &"", 0, 0, 0, 0, 0)
	var idle := right.position
	arms.pose(0, Vector3.BACK * 4.5, &"", 0, 0, 0, 0, 0)
	_check(right.position.z < idle.z - 0.15, "Arms should trail a forward glide")
	arms.pose(0, Vector3.ZERO, &"fireball", 0.64, 0, 0, 0, 0)
	_check(left.position.distance_to(right.position) < 0.26, "Hands should gather together")
	for spell in [&"fireball", &"spark_lance", &"ice_storm", &"siphon", &"lightning_bolt"]:
		arms.pose(0, Vector3.ZERO, spell, 1, 0, 0, 0, 0)
		var cast := right.position
		_check(cast.z > 0.55 and cast.y > 1.4, "Short cast reach for " + spell)
		if spell == &"ice_storm":
			_check(left.position.x - cast.x > 0.65, "Missing outward sweep")
		elif spell == &"spark_lance":
			_check(left.position.y < cast.y - 0.20, "Missing bracing arm")
		elif spell in [&"siphon", &"lightning_bolt"]:
			arms.pose(0.52, Vector3.ZERO, spell, 1, 0, 0, 0, 0)
			_check(right.position.distance_to(cast) > 0.02, "Stationary channel")
		else:
			arms.pose(0, Vector3.ZERO, spell, 0, 1, 0, 0, 0)
			_check(right.position.is_equal_approx(cast), "Jump at spell release")
	# Freeze the pose clock to isolate drag on the cloth, wrist and elbow.
	var rig := model.get_node("Arm_R") as Skeleton3D
	var cuff := rig.find_bone("Cuff")
	arms.pose(0, Vector3.ZERO, &"", 0, 0, 0, 0, 0)
	var still := rig.get_bone_pose_rotation(cuff)
	for i in 60:
		arms.follow_air(Vector3.BACK * 4, Vector3.ZERO, 0.0, 1.0 / 60)
	arms.pose(0, Vector3.ZERO, &"", 0, 0, 0, 0, 0)
	var blown := rig.get_bone_pose_rotation(cuff)
	_check(still.angle_to(blown) > 0.10 and right.position.z - idle.z > 0.05, "Missing wind response")
	arms.follow_air(Vector3.ZERO, Vector3.ZERO, 0.0, 1.0 / 60)
	arms.pose(0, Vector3.ZERO, &"", 0, 0, 0, 0, 0)
	_check(blown.angle_to(rig.get_bone_pose_rotation(cuff)) < 0.01, "Cuff snapped at end of gust")
	if not _failed:
		print("Aptyne skin weights, glide and five cast poses passed")
	quit(int(_failed))
