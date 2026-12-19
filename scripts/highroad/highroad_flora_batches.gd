extends RefCounted
## Tight cells keep nearby 3D geometry cheap. Beyond the crossover a single
## MultiMesh per sector holds the three orthographic views of every species.

const MODELS := preload("res://assets/models/vegetation/highroad_flora.glb")
const ATLAS := preload("res://assets/textures/vegetation/highroad_flora.png")
const SHADER := preload("res://assets/shaders/highroad_flora.gdshader")
# Sheet order from tools/blender/highroad_flora/build.py.
const SPECIES := [&"anemone", &"maidenhair", &"ginger", &"poppy", &"wild_carrot",
	&"quaking_grass", &"pennywort", &"houseleek", &"harebell", &"marigold", &"horsetail", &"meadowsweet"]
const DETAIL := 10.5
const REACH := 56.0


static func emit(parent: Node3D, colonies: Dictionary) -> void:
	var models := MODELS.instantiate()
	var near := _material(false)
	var far := _cards()
	var sectors := {}
	var offsets := {}
	for kind: StringName in colonies:
		var plant := models.get_node(NodePath(kind)) as MeshInstance3D
		var mesh := plant.mesh.duplicate() as ArrayMesh
		mesh.surface_set_material(0, near)
		var bounds := mesh.get_aabb()
		var extent := bounds.size[bounds.size.max_axis_index()] * 1.06
		var center := bounds.get_center() / extent
		var data := Color(center.x, center.y, center.z, SPECIES.find(kind))
		var cells := {}
		for tr: Transform3D in colonies[kind]:
			var p := Vector2(tr.origin.x, tr.origin.z)
			cells.get_or_add(Vector2i((p / 5.0).floor()), []).append(tr)
			var tile := Vector2i((p / 32.0).floor())
			sectors.get_or_add(tile, []).append(Transform3D(tr.basis.scaled(Vector3.ONE * extent), tr.origin))
			offsets.get_or_add(tile, []).append(data)
		for transforms: Array in cells.values():
			var instance := HighroadForestFloor.plant_batch(mesh, transforms)
			instance.set_meta(&"species", kind)
			parent.add_child(instance)
	models.free()
	for tile: Vector2i in sectors:
		var batch := HighroadForestFloor.plant_batch(far, sectors[tile], Vector2.ZERO, true)
		for i in sectors[tile].size():
			batch.multimesh.set_instance_custom_data(i, offsets[tile][i])
		parent.add_child(batch)


static func _material(distant: bool) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter(&"distant", distant)
	mat.set_shader_parameter(&"atlas", ATLAS)
	mat.set_shader_parameter(&"detail_end", DETAIL)
	mat.set_shader_parameter(&"fade_end", REACH if distant else DETAIL)
	return mat


static func _cards() -> ArrayMesh:
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	builder.set_material(_material(true))
	var across := [Vector3.RIGHT, Vector3.FORWARD, Vector3.RIGHT]
	var up := [Vector3.UP, Vector3.UP, Vector3.FORWARD]
	for axis in 3:
		for uv: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.ZERO, Vector2.ONE, Vector2.DOWN]:
			builder.set_normal(across[axis].cross(up[axis]))
			builder.set_uv(uv + Vector2(axis, 0))
			builder.set_color(Color.WHITE)
			builder.add_vertex(across[axis] * (uv.x - .5) + up[axis] * (.5 - uv.y))
	var mesh := builder.commit()
	# The vertex shader adds the distance-view centre relative to each root.
	mesh.custom_aabb = AABB(Vector3(-.75, -.55, -.75), Vector3(1.5, 1.6, 1.5))
	return mesh
