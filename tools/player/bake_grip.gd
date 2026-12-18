extends SceneTree
## Run headless after bake_player.gd. Curl the skinned hand mesh around the
## grip in the palm plane. Retain the seam vertices, UVs and wrist weights.

func _initialize() -> void:
	var hands: ArrayMesh = load("res://assets/models/player/baked/hands.res")
	var closed := ArrayMesh.new()
	for surface in hands.get_surface_count():
		var arrays := hands.surface_get_arrays(surface)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
		for i in points.size():
			var p := points[i]
			var side := signf(p.x)
			var wrist := PlayerRig.bone_head("LeftHand" if side > 0 else "RightHand")
			var along := Vector3(side * 0.53, -0.848, 0).normalized()
			var out := Vector3(side * 0.848, 0.53, 0).normalized()
			var u := along.dot(p - wrist)
			var v := out.dot(p - wrist)
			var w := (p - wrist).z
			if u < 0:
				continue
			# Keep the thumb on the near side of the wrap. Blend continuously
			# across its web to avoid a crease where the palm meets the fingers.
			var thumb := smoothstep(0.043, 0.066, w) * (1.0 - smoothstep(-0.034, -0.010, v))
			var palm := smoothstep(0.0, 0.10, u)
			var angle := clampf((u - 0.096) / 0.022, 0.0, 3.70)
			var center := -0.004 - 0.037 * smoothstep(0.116, 0.18, u)
			var radius := 0.027 + clampf(v - center, -0.012, 0.013)
			var curl := Vector2(0.063 + sin(angle) * radius, -0.040 + cos(angle) * radius)
			var flat := Vector2(u - 0.033 * palm, v - 0.01 * palm)
			var finger := flat.lerp(curl, smoothstep(0.072, 0.097, u))
			var thumb_pos := Vector2(u * 0.58, v + 0.005)
			var section := finger.lerp(thumb_pos, thumb)
			points[i] = wrist + along * section.x + out * section.y + Vector3.BACK * (w + palm * (0.054 - thumb * 0.049))
			var bend := Basis(Vector3.BACK, -side * (angle - smoothstep(0.11, 0.19, u)) * (1.0 - thumb))
			normals[i] = bend * normals[i]
			if not tangents.is_empty():
				var j := i * 4
				var tangent := bend * Vector3(tangents[j], tangents[j+1], tangents[j+2])
				for k in 3:
					tangents[j+k] = tangent[k]
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_NORMAL] = normals
		if not tangents.is_empty():
			arrays[Mesh.ARRAY_TANGENT] = tangents
		closed.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		closed.surface_set_name(surface, hands.surface_get_name(surface))
		closed.surface_set_material(surface, hands.surface_get_material(surface))
	quit(ResourceSaver.save(closed, "res://assets/models/weapons/grip_hands.res"))
