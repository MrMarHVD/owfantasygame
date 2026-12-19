extends RefCounted
## A chest garment hides the whole torso, including both arms. Copy the exposed
## triangles from the wearer's torso, preserving the exact seam at each wrist.

static func append_to(mesh: ImporterMesh, torso: ArrayMesh, skin: Skin, binds: Dictionary,
		start: float) -> int:
	var surface := torso.surface_find_by_name("skin")
	var arrays := torso.surface_get_arrays(surface)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var elbow := PlayerRig.bone_head("LeftLowerArm")
	var axis := elbow.direction_to(PlayerRig.bone_head("LeftHand"))
	var remap := {}
	var order := PackedInt32Array()
	var selected := PackedInt32Array()
	for i in range(0, indices.size(), 3):
		var center := (points[indices[i]] + points[indices[i+1]] + points[indices[i+2]]) / 3.0
		center.x = absf(center.x)
		if center.x < elbow.x - 0.08 or (center - elbow).dot(axis) < start:
			continue
		for j in 3:
			var index := indices[i+j]
			if not remap.has(index):
				remap[index] = order.size()
				order.append(index)
			selected.append(remap[index])

	# Compact all channels together, including the four influences per vertex.
	for channel in Mesh.ARRAY_INDEX:
		var source = arrays[channel]
		if source == null:
			continue
		var stride: int = source.size() / points.size()
		var compact = source.slice(0, 0)
		compact.resize(order.size() * stride)
		for i in order.size():
			for j in stride:
				compact[i * stride + j] = source[order[i] * stride + j]
		arrays[channel] = compact
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	for i in bones.size():
		bones[i] = binds[skin.get_bind_name(bones[i])]
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_INDEX] = selected
	mesh.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, torso.surface_get_material(surface), "skin")
	return selected.size() / 3
