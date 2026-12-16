class_name GrassMeshBuilder
extends RefCounted
## Builds grass clump meshes: several tapered, curved blades around the origin.
## UV.y runs 0 at the root to 1 at the tip (the shader uses it for wind and
## shading); COLOR.r is a per-blade random value for colour variation.


## blade_count blades, each with `segments` quads up to a single tip vertex.
static func build_clump(blade_count: int, segments: int, clump_radius: float, base_width: float, max_height: float, seed_value: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()

	for blade in blade_count:
		var angle := rng.randf() * TAU
		var distance := sqrt(rng.randf()) * clump_radius
		var root := Vector3(cos(angle) * distance, 0.0, sin(angle) * distance)
		var facing := rng.randf() * TAU
		var height := rng.randf_range(0.45, 1.0) * max_height
		var width := base_width * rng.randf_range(0.75, 1.25)
		# Blades lean outward from the clump centre and curve over.
		var lean_direction := Vector3(cos(angle), 0.0, sin(angle)).rotated(Vector3.UP, rng.randf_range(-0.6, 0.6))
		var lean := rng.randf_range(0.1, 0.45) * height
		var side := Vector3(cos(facing), 0.0, sin(facing))
		var blade_random := rng.randf()
		var first_vertex := vertices.size()

		for level in segments + 1:
			var t := float(level) / segments
			var center := root + Vector3.UP * (t * height) + lean_direction * (lean * t * t)
			# Slope of the curve, for the blade's face normal.
			var tangent := (Vector3.UP * height + lean_direction * (2.0 * lean * t)).normalized()
			var face_normal := side.cross(tangent).normalized()
			if face_normal.dot(lean_direction) < 0.0:
				face_normal = -face_normal
			if level == segments:
				vertices.append(center)
				normals.append(face_normal)
				uvs.append(Vector2(0.5, t))
				colors.append(Color(blade_random, 0.0, 0.0))
			else:
				var half_width := width * 0.5 * (1.0 - t * 0.85)
				# Rounded normals: tilt edge normals sideways for a softer blade.
				vertices.append(center - side * half_width)
				normals.append((face_normal - side * 0.4).normalized())
				uvs.append(Vector2(0.0, t))
				colors.append(Color(blade_random, 0.0, 0.0))
				vertices.append(center + side * half_width)
				normals.append((face_normal + side * 0.4).normalized())
				uvs.append(Vector2(1.0, t))
				colors.append(Color(blade_random, 0.0, 0.0))

		for level in segments - 1:
			var bottom_left := first_vertex + level * 2
			indices.append_array([bottom_left, bottom_left + 2, bottom_left + 1, bottom_left + 1, bottom_left + 2, bottom_left + 3])
		var last_left := first_vertex + (segments - 1) * 2
		indices.append_array([last_left, last_left + 2, last_left + 1])

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
