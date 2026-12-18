extends SceneTree
## Build the single draw skinned mesh from sculpt_skeleton.py's intermediate
## vertex stream (rest XYZ, joint, exposure, material or thumb tag) and triangles.

const OUTPUT := "res://assets/models/characters/skeleton.res"


func _initialize() -> void:
	var file := FileAccess.open("res://.godot/bones.bin", FileAccess.READ)
	var vertex_count := file.get_32()
	var triangle_count := file.get_32()
	var points := PackedVector3Array()
	var relaxed := PackedVector3Array()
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
		relaxed.append(_release(p, bone, kind == 3))
		rest.append_array([p.x, p.y, p.z, 0.0])
		colors.append(Color(exposure, float(kind == 1), float(kind == 2)))
		# The cage follows both chest bones. All other joints are rigid.
		var blend := smoothstep(1.265, 1.425, p.y) if bone == 2 else 0.0
		bones.append_array([bone, 3, 0, 0])
		weights.append_array([1.0 - blend, blend, 0.0, 0.0])
	var normals := PackedVector3Array()
	var relaxed_normals := PackedVector3Array()
	var indices := PackedInt32Array()
	normals.resize(vertex_count)
	relaxed_normals.resize(vertex_count)
	for i in triangle_count:
		var a := file.get_32()
		var b := file.get_32()
		var c := file.get_32()
		var normal := (points[b] - points[a]).cross(points[c] - points[a]).normalized()
		normals[a] += normal
		normals[b] += normal
		normals[c] += normal
		normal = (relaxed[b] - relaxed[a]).cross(relaxed[c] - relaxed[a]).normalized()
		relaxed_normals[a] += normal
		relaxed_normals[b] += normal
		relaxed_normals[c] += normal
		indices.append_array([a, c, b]) # Godot front faces wind clockwise.
	var rest_normals := PackedFloat32Array()
	for i in vertex_count:
		var n := normals[i].normalized()
		normals[i] = n
		relaxed_normals[i] = relaxed_normals[i].normalized()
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
	var shape := []
	shape.resize(Mesh.ARRAY_MAX)
	shape[Mesh.ARRAY_VERTEX] = relaxed
	shape[Mesh.ARRAY_NORMAL] = relaxed_normals
	importer.set_blend_shape_mode(Mesh.BLEND_SHAPE_MODE_NORMALIZED)
	importer.add_blend_shape("Release")
	importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [shape], {}, material, "Bone", flags)
	importer.generate_lods(25.0, 60.0, [])
	print("Bone mesh ", triangle_count, " triangles, ", importer.get_surface_lod_count(0), " LODs")
	quit(ResourceSaver.save(importer.get_mesh(), OUTPUT, ResourceSaver.FLAG_COMPRESS))


## Unroll each finger around the sword axis, conserving the length of the
## centreline. Vary the resting curl from index to little finger.
func _release(p: Vector3, bone: int, thumb: bool) -> Vector3:
	if bone != 9 and bone != 13:
		return p
	var origin := PlayerRig.bone_head(PlayerRig.BONE_ORDER[bone])
	var along := Vector3(signf(p.x) * .53, -.848, 0).normalized()
	var out := Vector3(signf(p.x) * .848, .53, 0).normalized()
	var local := p - origin
	var u := local.dot(along)
	var v := local.dot(out)
	if thumb:
		# The thumb sits on the opposite side of the handle. Swing
		# it away from the grip as the curled fingers open.
		var base := along * .011 - out * .005 + Vector3.BACK * .019
		var turn := Basis(out, -.38 * signf(p.x))
		return origin + base + turn * (local - base) - out * .004
	var finger := clampi(roundi((.082 - local.z) / .018), 0, 3)
	var reach := .067 - .0013 * finger
	var section := Vector2(u - reach, v + .040)
	var angle := atan2(section.x, section.y)
	if angle < -PI / 2:
		angle += TAU
	if angle <= 0.0:
		return p
	var ratio := .48 + .055 * finger
	var extra := .023 * (1.0 / ratio - 1.0)
	var released := Vector2(sin(angle * ratio), cos(angle * ratio)) * (section.length() + extra)
	var shift := released - Vector2(0.0, extra) - section
	return p + along * shift.x + out * shift.y
