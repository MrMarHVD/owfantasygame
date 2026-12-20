extends RefCounted
## Continuous outwash terrain, with denser sampling along the stream banks.

const SCANS := preload("res://assets/shaders/terrain_material.tres")
const SHADER := preload("res://assets/frostfall/ground.gdshader")
const PATCH := 64


func build(root: Node3D, land: RefCounted) -> void:
	var material := _material()
	var across := _axis(16.0, 96, 44.0, 96, 64)
	var along := _axis(50.0, 160, 86.0, 48, 48)
	var width := across.size()
	# Match Godot collision welding so Jolt sees shared patch edges identically.
	var weld := Vector3.ONE * 0.0001
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var detail := PackedVector2Array()
	vertices.resize(width * along.size())
	normals.resize(vertices.size())
	detail.resize(vertices.size())
	for j in along.size():
		var z := along[j] + 0.0625
		for i in width:
			var x := across[i]
			var sample: Vector2 = land.surface(x, z)
			var k := j * width + i
			vertices[k] = Vector3(x, sample.x, z).snapped(weld)
			detail[k] = Vector2(sample.y, sample.x - land.level(z))

	# Differentiate before splitting into cullable patches. A shared row of
	# both positions and normals avoids changing the light at a patch edge.
	for j in along.size():
		for i in width:
			var k := j * width + i
			var east := vertices[k + mini(width - i - 1, 1)] - vertices[k - mini(i, 1)]
			var south := vertices[k + (width if j < along.size() - 1 else 0)] - vertices[k - (width if j else 0)]
			normals[k] = south.cross(east).normalized()

	var faces := PackedVector3Array()
	var indices := PackedInt32Array()
	for j in PATCH:
		for i in PATCH:
			var k := j * (PATCH + 1) + i
			indices.append_array([k, k + 1, k + PATCH + 1, k + 1, k + PATCH + 2, k + PATCH + 1])
	for j in range(0, along.size() - 1, PATCH):
		for i in range(0, width - 1, PATCH):
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			var points := PackedVector3Array()
			var shading := PackedVector3Array()
			var uvs := PackedVector2Array()
			for row in range(j, j + PATCH + 1):
				var first := row * width + i
				points.append_array(vertices.slice(first, first + PATCH + 1))
				shading.append_array(normals.slice(first, first + PATCH + 1))
				uvs.append_array(detail.slice(first, first + PATCH + 1))
			arrays[Mesh.ARRAY_INDEX] = indices
			arrays[Mesh.ARRAY_VERTEX] = points
			arrays[Mesh.ARRAY_NORMAL] = shading
			arrays[Mesh.ARRAY_TEX_UV] = uvs
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			mesh.surface_set_material(0, material)
			var tile := MeshInstance3D.new()
			tile.mesh = mesh
			root.add_child(tile)
			faces.append_array(mesh.get_faces())

	var body := StaticBody3D.new()
	body.name = "Moraine"
	body.collision_mask = 0
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)
	root.add_child(body)


func _axis(near: float, inner: int, mid: float, middle: int, outer: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var total := inner + middle + outer
	for i in range(-total, total + 1):
		var j := absi(i)
		var distance := near * j / inner
		if j > inner + middle:
			distance = lerpf(mid, 181.0, float(j - inner - middle) / outer)
		elif j > inner:
			distance = lerpf(near, mid, float(j - inner) / middle)
		out.append(signi(i) * distance)
	return out


func _material() -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = SHADER
	for key in ["rock_albedo", "rock_normal", "macro_noise"]:
		material.set_shader_parameter(key, SCANS.get_shader_parameter(key))
	material.set_shader_parameter("trail", preload("res://assets/textures/highroad_lane/rocky_trail_02_diff_2k.jpg"))
	material.set_shader_parameter("trail_normal", preload("res://assets/textures/highroad_lane/rocky_trail_02_nor_gl_2k.jpg"))
	material.set_shader_parameter("trail_arm", preload("res://assets/textures/highroad_lane/rocky_trail_02_arm_1k.jpg"))
	return material
