extends SceneTree
## Build the single draw skinned mesh from sculpt_skeleton.py's intermediate
## vertex stream (rest XYZ, joint, exposure, enamel or eye tag) and triangles.

const OUTPUT := "res://assets/models/characters/skeleton.res"


func _initialize() -> void:
	var file := FileAccess.open("res://.godot/bones.bin", FileAccess.READ)
	var vertex_count := file.get_32()
	var triangle_count := file.get_32()
	var points := PackedVector3Array()
	var colors := PackedColorArray()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var rest := PackedFloat32Array()
	for i in vertex_count:
		var p := Vector3(file.get_float(), file.get_float(), file.get_float())
		var bone := int(file.get_float())
		var exposure := file.get_float()
		var kind := int(file.get_float())
		points.append(p)
		rest.append_array([p.x, p.y, p.z, 0.0])
		colors.append(Color(exposure, float(kind == 1), float(kind == 2)))
		# The cage follows both chest bones. All other joints are rigid.
		var blend := smoothstep(1.265, 1.425, p.y) if bone == 2 else 0.0
		bones.append_array([bone, 3, 0, 0])
		weights.append_array([1.0 - blend, blend, 0.0, 0.0])
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	normals.resize(vertex_count)
	for i in triangle_count:
		var a := file.get_32()
		var b := file.get_32()
		var c := file.get_32()
		var normal := (points[b] - points[a]).cross(points[c] - points[a]).normalized()
		normals[a] += normal
		normals[b] += normal
		normals[c] += normal
		indices.append_array([a, c, b]) # Godot front faces wind clockwise.
	var rest_normals := PackedFloat32Array()
	for i in vertex_count:
		var n := normals[i].normalized()
		normals[i] = n
		rest_normals.append_array([n.x, n.y, n.z, 0.0])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_CUSTOM0] = rest
	arrays[Mesh.ARRAY_CUSTOM1] = rest_normals
	var flags := (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) \
			| (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
	var material := ShaderMaterial.new()
	material.shader = preload("res://assets/shaders/weathered_bone.gdshader")
	material.set_shader_parameter("grain", preload("res://assets/textures/player/detail_noise.tres"))
	var importer := ImporterMesh.new()
	importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, material, "Bone", flags)
	importer.generate_lods(25.0, 60.0, [])
	print("Bone mesh ", triangle_count, " triangles, ", importer.get_surface_lod_count(0), " LODs")
	quit(ResourceSaver.save(importer.get_mesh(), OUTPUT, ResourceSaver.FLAG_COMPRESS))
