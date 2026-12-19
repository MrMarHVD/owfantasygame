extends SceneTree
## Export the actual baked armour on the released-hand skeleton to relic_study.py.
## Pose each part with the same bind weights used for animation in Godot.


func _initialize() -> void:
	for i in RustArmor.DESIGNS.size():
		var file := FileAccess.open("res://.godot/relic%d.bin" % i, FileAccess.WRITE)
		var pose := _pose(i)
		_export(file, SkeletonBody.MESH, pose, true)
		for slot in ArmorLoadout.SLOTS:
			_export(file, RustArmor.skeleton_mesh(slot, i), pose)
		file.close()
	quit()


func _pivot(joint: String, rotation: Basis) -> Transform3D:
	var p := PlayerRig.bone_head(joint)
	return Transform3D(rotation, p - rotation * p)


func _pose(i: int) -> Array[Transform3D]:
	var pose: Array[Transform3D] = []
	var step := -.17 if i == 1 else .129
	for joint in PlayerRig.BONE_ORDER:
		var parent := PlayerRig.BONE_ORDER.find(PlayerRig.bone_parent(joint))
		var transform := pose[parent] if parent >= 0 else Transform3D.IDENTITY
		var side := 1 if joint.begins_with("Left") else -1
		if joint == "Spine":
			transform *= _pivot(joint, Basis(Vector3.BACK, .065 * (i - 1)))
		elif joint == "Chest":
			transform *= _pivot(joint, Basis(Vector3.RIGHT, .106) * Basis(Vector3.UP, .037 * (1 - i)))
		elif joint.ends_with("UpperLeg"):
			transform *= _pivot(joint, Basis(Vector3.RIGHT, side * step))
		elif joint.ends_with("Foot"):
			transform *= _pivot(joint, Basis(Vector3.RIGHT, -side * step) * Basis(Vector3.UP, side * .18))
		elif joint.ends_with("UpperArm"):
			transform *= _pivot(joint, Basis(Vector3.BACK, -side * (.492 + .038 * i + .069 * side)))
		elif joint.ends_with("LowerArm"):
			transform *= _pivot(joint, Basis(Vector3.RIGHT, -.35 + .14 * side))
		elif joint == "Head":
			transform *= _pivot(joint, Basis(Vector3.UP, .21 - .087 * i) * Basis(Vector3.BACK, .09 * (i-1)))
		pose.append(transform)
	return pose


func _export(file: FileAccess, mesh: ArrayMesh, pose: Array[Transform3D], released := false) -> void:
	var arrays := mesh.surface_get_arrays(0)
	var shape := mesh.surface_get_blend_shape_arrays(0)[0] if released else arrays
	var points: PackedVector3Array = shape[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = shape[Mesh.ARRAY_NORMAL]
	var joints: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for i in points.size():
		var p := Vector3.ZERO
		var n := Vector3.ZERO
		for k in 4:
			var w := weights[4*i+k]
			if w > 0:
				var transform := pose[joints[4*i+k]]
				p += transform * points[i] * w
				n += transform.basis * normals[i] * w
		points[i] = p
		normals[i] = n.normalized()
	file.store_32(points.size())
	file.store_32(indices.size())
	for field in [points, normals, arrays[Mesh.ARRAY_COLOR], indices]:
		file.store_buffer(field.to_byte_array())
