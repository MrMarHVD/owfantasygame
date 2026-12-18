extends TestCase


func test_baked_eye_weights_and_pivots() -> void:
	var model := track(load("res://scenes/player/player_model.tscn").instantiate())
	var skeleton := model.get_node("Skeleton3D") as Skeleton3D
	var head := skeleton.get_node("Head") as MeshInstance3D
	var seen := {}
	for surface in head.mesh.get_surface_count():
		var material := head.mesh.surface_get_material(surface).resource_name
		var arrays := head.mesh.surface_get_arrays(surface)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var binds: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		for i in points.size():
			var point := points[i]
			var expected := "LeftEye" if point.x > 0 else "RightEye"
			if material == "eye" or material == "cornea":
				var bone := skeleton.find_bone(expected)
				assert_true(bone >= 0, expected)
				if bone < 0:
					return
				var bind := binds[4 * i]
				if head.skin.get_bind_name(bind) != expected or weights[4 * i] < 0.999:
					assert_true(false, "Non-rigid or swapped " + material)
					return
				var rest := skeleton.get_bone_global_rest(bone)
				var local := head.skin.get_bind_pose(bind) * point
				if not (rest * local).is_equal_approx(point) or absf(local.length() - 0.0122) > 0.002:
					assert_true(false, "Incorrect eye pivot or bind for " + expected)
					return
				seen[expected + material] = true
			else:
				for k in 4:
					if weights[4 * i + k] > 0 and String(head.skin.get_bind_name(binds[4 * i + k])).ends_with("Eye"):
						assert_true(false, "Gaze deforms " + material)
						return
	assert_eq(seen.size(), 4, "Both eyeballs and corneas must be bound")
	var left := skeleton.find_bone("LeftEye")
	var right := skeleton.find_bone("RightEye")
	assert_eq(skeleton.get_bone_parent(left), skeleton.find_bone("Head"))
	assert_eq(skeleton.get_bone_parent(right), skeleton.find_bone("Head"))
	var before := skeleton.get_bone_pose(right)
	var pivot := skeleton.get_bone_pose(left)
	skeleton.set_bone_pose_rotation(left, skeleton.get_bone_pose_rotation(left) * Quaternion(Vector3.RIGHT, 0.3))
	var after := skeleton.get_bone_pose(left)
	assert_true(after.origin.is_equal_approx(pivot.origin))
	assert_false(after.basis.y.is_equal_approx(pivot.basis.y))
	assert_true(before.is_equal_approx(skeleton.get_bone_pose(right)))


func test_clothes_and_locomotion_preserve_gaze_control() -> void:
	var skeleton := track(PlayerRig.build_skeleton()) as Skeleton3D
	for path in PlayerAppearance.DEFAULT_GARMENTS:
		var garment := load(path) as GarmentDef
		GarmentEquipper.add_bones(skeleton, garment)
		for bind in garment.skin.get_bind_count():
			var bone := skeleton.find_bone(garment.skin.get_bind_name(bind))
			assert_true(bone >= 0, "Missing garment bind")
			if bone >= 0:
				var neutral := skeleton.get_bone_global_rest(bone) * garment.skin.get_bind_pose(bind)
				assert_true(neutral.is_equal_approx(Transform3D.IDENTITY), "Garment rest moved")
	var library := load("res://assets/models/player/player_animations.res") as AnimationLibrary
	for clip in library.get_animation_list():
		var animation := library.get_animation(clip)
		for index in animation.get_track_count():
			var target := String(animation.track_get_path(index))
			assert_false(target.ends_with("Eye"), "Locomotion overrides gaze in " + clip)
