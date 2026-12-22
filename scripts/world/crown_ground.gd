extends RefCounted
## A single surveyed surface. Share normals across patch boundaries and
## retain the same +X to +Z diagonal for collision and planting.
const Plan := preload("res://scripts/world/crown_plan.gd")
const SURFACE := preload("res://assets/shaders/terrain_material.tres")
const CELLS := 64
const SIDE := CELLS + 1
const SIZE := CELLS * Plan.STEP


static func build(parent: Node3D) -> void:
	var material := ShaderMaterial.new()
	material.shader = preload("res://assets/shaders/crown_ground.gdshader")
	for key in ["grass_albedo", "grass_normal", "grass_roughness", "dirt_albedo", "dirt_normal",
			"rock_albedo", "rock_normal", "macro_noise", "caustics"]:
		material.set_shader_parameter(key, SURFACE.get_shader_parameter(key))
	material.set_shader_parameter("trail", preload("res://assets/textures/highroad_lane/rocky_trail_02_diff_2k.jpg"))
	material.set_shader_parameter("rut", preload("res://assets/textures/highroad_lane/rocky_trail_02_nor_gl_2k.jpg"))
	material.set_shader_parameter("block", preload("res://assets/textures/highroad_village/sandstone_cracks_diff_1k.jpg"))
	material.set_shader_parameter("cut", preload("res://assets/textures/highroad_village/sandstone_cracks_nor_gl_1k.jpg"))
	var cover := ImageTexture.create_from_image(load("res://data/crown/cover.res"))
	material.set_shader_parameter("cover", cover)
	material.set_shader_parameter("grid", Vector2(cover.get_size()) * Plan.STEP)
	var indices := PackedInt32Array()
	for j in CELLS:
		for i in CELLS:
			var k := j * SIDE + i
			indices.append_array(PackedInt32Array([k, k+1, k+SIDE, k+1, k+SIDE+1, k+SIDE]))
	var terrain := StaticBody3D.new()
	terrain.name = "Survey"
	parent.add_child(terrain)
	for z in range(-Plan.HALF_Z, Plan.HALF_Z, int(SIZE)):
		for x in range(-Plan.HALF_X, Plan.HALF_X, int(SIZE)):
			_patch(terrain, material, x, z, indices)


static func _patch(parent: StaticBody3D, material: Material, x: int, z: int, indices: PackedInt32Array) -> void:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	points.resize(SIDE * SIDE)
	normals.resize(points.size())
	var step := Plan.STEP
	var highest := Plan.SEA_BED
	for j in SIDE:
		for i in SIDE:
			var u := x + i * step
			var v := z + j * step
			var h := Plan.get_height(u, v)
			highest = maxf(highest, h)
			points[j * SIDE + i] = Vector3(u, h, v)
			normals[j * SIDE + i] = Vector3(Plan.get_height(u - step, v) - Plan.get_height(u + step, v),
					step * 2, Plan.get_height(u, v - step) - Plan.get_height(u, v + step)).normalized()
	if highest <= Plan.SEA_BED:
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var patch := MeshInstance3D.new()
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	patch.mesh = mesh
	patch.material_override = material
	parent.add_child(patch)
	if highest > -4:
		var solid := CollisionShape3D.new()
		solid.shape = mesh.create_trimesh_shape()
		parent.add_child(solid)
