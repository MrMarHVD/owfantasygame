extends RefCounted
## Subalpine spruce, fir and open-crowned mountain pine. Live branches
## dissolve into relit silhouettes from the project's baked conifer atlas.

const SPACING := 4.0
const TILE_SIZE := 64
const DETAIL := Vector4(-2.0, -1.0, 49.0, 56.0)
const DISTANT := Vector4(DETAIL.z, DETAIL.w, 1300.0, 1400.0)
const NEEDLES := preload("res://assets/textures/vegetation/leaf_cluster_conifer.png")
const ATLAS := preload("res://assets/textures/vegetation/tree_atlas.png")

enum Species { SPRUCE, FIR, PINE }


## Refresh the visible prefix of each detail batch only after camera motion.
## ForestBatch keeps the same root order between the mesh and shadow passes.
class Groves extends Node3D:
	var batches: Array[ForestBatch] = []
	var last_eye := Vector3.INF

	func _process(_delta: float) -> void:
		var camera := get_viewport().get_camera_3d()
		if camera and last_eye.distance_squared_to(camera.global_position) >= ForestBatch.STEP ** 2:
			last_eye = camera.global_position
			for batch in batches:
				batch.update_focus(last_eye)


class Tile:
	var trees: Array[PackedFloat32Array] = [PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array()]
	var distant := PackedFloat32Array()


func build(parent: Node3D, land: RefCounted) -> void:
	var forest := Groves.new()
	forest.name = "Evergreens"
	parent.add_child(forest)
	var meshes := _grow_trees()
	var crown := QuadMesh.new()
	crown.size = Vector2(16, 24)
	crown.center_offset = Vector3(0, 10, 0)
	var material := ShaderMaterial.new()
	material.shader = preload("res://scripts/world/alpine/forest_crown.gdshader")
	material.set_shader_parameter("atlas", ATLAS)
	crown.material = material

	var tiles := _scatter(land)
	for coord: Vector2i in tiles:
		var tile: Tile = tiles[coord]
		var center := _center(coord)
		for species in tile.trees.size():
			var buffer := tile.trees[species]
			if buffer.is_empty():
				continue
			var batch := ForestBatch.new()
			batch.position = center
			batch.multimesh = _multimesh(meshes[species], buffer, false)
			batch.prepare(buffer, DETAIL, TILE_SIZE)
			batch.set_instance_shader_parameter("lod_fade_range", DETAIL)
			forest.add_child(batch)
			forest.batches.append(batch)
		var stand := MultiMeshInstance3D.new()
		stand.position = center
		stand.multimesh = _multimesh(crown, tile.distant, true)
		stand.set_instance_shader_parameter("lod_fade_range", DISTANT)
		stand.extra_cull_margin = 12.0
		forest.add_child(stand)


func _multimesh(mesh: Mesh, buffer: PackedFloat32Array, custom_data: bool) -> MultiMesh:
	var group := MultiMesh.new()
	group.transform_format = MultiMesh.TRANSFORM_3D
	group.use_custom_data = custom_data
	group.mesh = mesh
	group.instance_count = buffer.size() / (16 if custom_data else 12)
	group.buffer = buffer
	return group


func _center(coord: Vector2i) -> Vector3:
	return Vector3(coord.x + 0.5, 0, coord.y + 0.5) * TILE_SIZE


func _scatter(land: RefCounted) -> Dictionary:
	var tiles := {}
	var rng := RandomNumberGenerator.new()
	var aspect := FastNoiseLite.new()
	aspect.seed = land.seed + 552
	aspect.frequency = 0.024
	aspect.fractal_octaves = 2
	for row in range(-124, 59):
		for column in range(-104, 104):
			# Clearing a cell should never reshuffle its neighbours.
			rng.seed = WorldGen.chunk_seed(Vector2i(column, row), land.seed + 5541)
			var x := (column + rng.randf_range(0.08, 0.92)) * SPACING
			var z := (row + rng.randf_range(0.08, 0.92)) * SPACING
			var cover: float = land.tree_cover(x, z)
			if rng.randf() >= cover:
				continue
			var site := _surface(land, x, z)
			var slope := Vector2(site.x, site.z).length()
			var alpine := smoothstep(76, 160, site.y)
			if rng.randf() < maxf(alpine, smoothstep(0.57, 1.18, slope)):
				continue

			# Cool spires collect on sheltered benches. The sun-facing
			# slopes carry warmer, shorter pines and smaller regeneration.
			var exposure := aspect.get_noise_2d(x, z) + rng.randf_range(-0.27, 0.27)
			exposure += 0.11 * slope + 0.25 * site.x - 0.10 * site.z
			var species := Species.SPRUCE
			if exposure < -0.11:
				species = Species.FIR
			elif exposure > 0.36:
				species = Species.PINE
			var growth := rng.randf_range(0.63, 1.18) * (1.0 - alpine * 0.43)
			growth *= lerpf(0.82, 1.0, cover)
			if rng.randf() < 0.17:
				growth *= rng.randf_range(0.22, 0.57)
			var width := growth * rng.randf_range(0.72, 1.04)
			var coord := Vector2i(floori(x / TILE_SIZE), floori(z / TILE_SIZE))
			if not tiles.has(coord):
				tiles[coord] = Tile.new()
			var tile: Tile = tiles[coord]
			var root := Vector3(x, site.y - 0.12, z) - _center(coord)
			var angle := rng.randf() * TAU
			var c := cos(angle) * width
			var s := sin(angle) * width
			tile.trees[species].append_array([
				c, 0, s, root.x, 0, growth, 0, root.y, -s, 0, c, root.z])

			var cell := 1.0 if species == Species.FIR else 0.0
			var hue := clampf(0.43 + exposure, 0.0, 1.0)
			tile.distant.append_array([
				width, 0, 0, root.x, 0, growth, 0, root.y, 0, 0, width, root.z,
				cell, float(rng.randi() % 2), hue, rng.randf_range(0.81, 1.18)])
	return tiles


## X/Z carry the surface gradient, Y the elevation. Match ground.gd's
## coarse triangles on the outer hills so saplings never float on ridges.
func _surface(land: RefCounted, x: float, z: float) -> Vector3:
	if absf(x) <= 80:
		return Vector3(land.height(x + 0.5, z) - land.height(x - 0.5, z),
				land.height(x, z), land.height(x, z + 0.5) - land.height(x, z - 0.5))
	var step_x := 3.4
	var step_z := 2.0 if z < -150 or z > 100 else 0.5
	var start := 80.0 * signf(x)
	var x0 := start + floorf((x - start) / step_x) * step_x
	var z0 := floorf(z / step_z) * step_z
	# The opposite corner anchors the lower triangle beyond the diagonal.
	if (x - x0) / step_x + (z - z0) / step_z > 1.0:
		x0 += step_x
		z0 += step_z
		step_x = -step_x
		step_z = -step_z
	var base: float = land.height(x0, z0)
	var dx: float = (land.height(x0 + step_x, z0) - base) / step_x
	var dz: float = (land.height(x0, z0 + step_z) - base) / step_z
	return Vector3(dx, base + (x - x0) * dx + (z - z0) * dz, dz)


func _grow_trees() -> Array[ArrayMesh]:
	var bark := VegetationLibrary.bark_material("spruce", preload("res://assets/shaders/bark.gdshader"))
	bark.set_shader_parameter("weathering", preload("res://assets/textures/vegetation/Bark001_1K-JPG_Color.jpg"))
	bark.set_shader_parameter("bark_roughness", preload("res://assets/textures/vegetation/Bark012_1K-JPG_Roughness.jpg"))
	var needles := ShaderMaterial.new()
	needles.shader = preload("res://assets/shaders/foliage.gdshader")
	needles.set_shader_parameter("leaf_texture", NEEDLES)
	needles.set_shader_parameter("leaf_normal", preload("res://assets/textures/vegetation/leaf_cluster_conifer_normal.png"))
	needles.set_shader_parameter("cool_tint", Color(0.8, 0.97, 1.16))
	needles.set_shader_parameter("translucency", 0.81)
	needles.set_shader_parameter("leaf_specular", 0.14)
	var trees: Array[ArrayMesh] = []
	for species in [Species.SPRUCE, Species.FIR, Species.PINE]:
		var shape := TreeSpecies.SPRUCE.duplicate(true)
		var tint := Color(0.91, 0.97, 1.05)
		var growth_seed := 707
		# The decimated wood still carries a full crown of fine sprays.
		shape.leaf_size = 0.81
		shape.leaf_density = 8.1
		shape.branch_start = 0.13
		if species == Species.FIR:
			growth_seed = 808
			shape.length_ratio[1] = 0.21
			shape.down_angle[1] = 92.0
			shape.down_angle_top = 49.0
			shape.gravity[1] = 0.15
			tint = Color(0.80, 0.94, 1.17)
		elif species == Species.PINE:
			growth_seed = 540
			shape.height = Vector2(15.4, 18.0)
			shape.branch_start = 0.27
			shape.children = [55, 8]
			shape.whorl_size = 4
			shape.angle_jitter = 1.0
			shape.down_angle[1] = 86.0
			shape.trunk_lean = 0.044
			shape.wobble[0] = 0.02
			shape.tip_lift[1] = 0.78
			tint = Color(1.01, 1.03, 0.91)
		var material := needles.duplicate()
		material.set_shader_parameter("tint", tint)
		var tree := TreeGenerator.new().generate(shape, growth_seed, TreeGenerator.Lod.FAR)
		trees.append(TreeGenerator.build_mesh(tree, bark, material))
	return trees
