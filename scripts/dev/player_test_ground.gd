extends StaticBody3D
## Dev ground for scenes/dev/player_test.tscn: a mesh + heightmap collider that
## follow WorldGen.get_height over SIZE x SIZE metres around the origin, plus a
## few boxes (step, ledge to sneak under) to exercise the controller.

const SIZE := 200
const CELL := 1.0


func _ready() -> void:
	collision_layer = 1
	collision_mask = 0
	var samples := SIZE + 1
	var heights := PackedFloat32Array()
	heights.resize(samples * samples)
	var half := SIZE * CELL * 0.5
	for row in samples:
		for column in samples:
			heights[row * samples + column] = WorldGen.get_height(column * CELL - half, row * CELL - half)

	var shape := HeightMapShape3D.new()
	shape.map_width = samples
	shape.map_depth = samples
	shape.map_data = heights
	var collider := CollisionShape3D.new()
	collider.shape = shape
	add_child(collider)

	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in samples:
		for column in samples:
			var x := column * CELL - half
			var z := row * CELL - half
			surface.set_normal(WorldGen.get_normal(x, z))
			surface.set_uv(Vector2(x, z) * 0.25)
			surface.add_vertex(Vector3(x, heights[row * samples + column], z))
	for row in SIZE:
		for column in SIZE:
			var a := row * samples + column
			surface.add_index(a)
			surface.add_index(a + 1)
			surface.add_index(a + samples)
			surface.add_index(a + 1)
			surface.add_index(a + samples + 1)
			surface.add_index(a + samples)
	var ground := MeshInstance3D.new()
	ground.mesh = surface.commit()
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.36, 0.45, 0.25)
	material.roughness = 0.95
	var checker := NoiseTexture2D.new()
	checker.seamless = true
	var noise := FastNoiseLite.new()
	noise.frequency = 0.05
	checker.noise = noise
	material.albedo_texture = checker
	ground.mesh.surface_set_material(0, material)
	add_child(ground)

	_add_box(Vector3(4.0, 0.0, 6.0), Vector3(2.0, 0.25, 2.0))     # low step (should step up)
	_add_box(Vector3(-4.0, 0.0, 6.0), Vector3(2.0, 0.6, 2.0))     # too high to step
	_add_ceiling(Vector3(-12.0, 0.0, -12.0), Vector3(3.0, 0.3, 3.0), 1.4)  # sneak-only gap


func _add_box(at: Vector3, size: Vector3) -> void:
	var ground_height := WorldGen.get_height(at.x, at.z)
	_add_static_box(Vector3(at.x, ground_height + size.y * 0.5 - 0.05, at.z), size + Vector3(0, 0.1, 0))


func _add_ceiling(at: Vector3, size: Vector3, clearance: float) -> void:
	var ground_height := WorldGen.get_height(at.x, at.z)
	_add_static_box(Vector3(at.x, ground_height + clearance + size.y * 0.5, at.z), size)


func _add_static_box(center: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 2
	body.collision_mask = 0
	body.position = center
	var shape := BoxShape3D.new()
	shape.size = size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)
	var mesh_instance := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh_instance.mesh = box
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.5, 0.45, 0.4)
	mesh_instance.material_override = material
	body.add_child(mesh_instance)
	add_child(body)
