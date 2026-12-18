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
			if u < 0.055:
				continue
			# Thumb lies across the fingers on the inside of the hilt.
			if w > 0.052 and v < -0.009:
				var amount := smoothstep(0.055, 0.108, u)
				points[i] -= Vector3.BACK * amount * 0.047
				points[i] += out * amount * 0.025
				continue
			# Fingers are already slightly hooked in the open mesh.
			var arc := maxf(0.0, u - 0.103) + maxf(0.0, -v) * 0.36
			var angle := minf(arc / 0.026, 3.8)
			var center := 0.036 - 0.087 * smoothstep(0.11, 0.19, u)
			var radius := 0.027 + clampf(v - center, -0.014, 0.014)
			var curl := wrist + along * (0.103 + sin(angle) * radius) + out * (0.009 + cos(angle) * radius) + Vector3.BACK * w
			points[i] = p.lerp(curl, smoothstep(0.062, 0.11, u))
			var bend := Basis(Vector3.BACK, -side * (angle - smoothstep(0.11, 0.19, u) * 1.0))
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
