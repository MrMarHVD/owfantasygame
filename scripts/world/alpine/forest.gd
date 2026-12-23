extends RefCounted
## Subalpine spruce, fir and open-crowned mountain pine. Live branches
## dissolve into relit silhouettes from the project's baked conifer atlas.

const SPACING := 4.0
# Full canopy cover still leaves space to walk under mature crowns.
const MAX_OCCUPANCY := .48
const TILE_SIZE := 64
const Stand := preload("res://scripts/world/forest_view_batch.gd")
const Conifer := preload("res://scripts/world/alpine/forest_conifer.gd")
const CLOSE := Vector4(-2, -1, 14, 17)
const DETAIL := Vector4(CLOSE.z, CLOSE.w, 59, 62)
const CLOSE_SHADOW := Vector4(-2, -1, 8, 10)
const DETAIL_SHADOW := Vector4(CLOSE_SHADOW.z, CLOSE_SHADOW.w, DETAIL.z, DETAIL.w)
const ROOTS := Vector4(-2, -1, 27, 30)
const DISTANT := Vector4(DETAIL.z, DETAIL.w, 1300.0, 1400.0)
const NEEDLES := preload("res://assets/textures/vegetation/leaf_cluster_conifer.png")
const ATLAS := preload("res://assets/textures/vegetation/tree_atlas.png")

enum Species { SPRUCE, FIR, PINE }

var library := {}


## The crown atlas stays resident. Only stands inside the mesh crossover
## allocate near draws, shadow batches and per-instance shader parameters.
class Groves extends Node3D:
	const Timber := preload("res://scripts/world/blast_timber.gd")
	var stands := {}
	var crowns := {}
	var batches := {}
	var library: Dictionary
	const Daylight := preload("daylight.gd")
	var view := Stand.View.new(Daylight.SUN_DIRECTION, 12)

	## Remove a severed trunk from every representation, including the crown
	## atlas and the source buffers used to re-open a stand after travelling.
	func fell(host: Node3D, point: Vector3, radius: float, restoring := false) -> Dictionary:
		var fallen := {}
		var pine := get_node_or_null("../../Pine/LookoutPine") as MeshInstance3D
		if pine and not pine.is_queued_for_deletion():
			var hit := pine.position == point if restoring else Timber.strike(
					host, pine.global_transform, pine.get_meta(&"timber"), point, radius)
			if hit:
				fallen[pine.position] = true
				pine.hide()
				pine.queue_free()
		for center: Vector3 in stands:
			var offset := (point - center).abs()
			if maxf(offset.x, offset.z) > TILE_SIZE * .5 + radius + 1:
				continue
			var tile: Tile = stands[center]
			var before := fallen.size()
			for variant in tile.trees.size():
				var data := tile.trees[variant]
				for i in range(0, data.size(), 12):
					var foot := center + Vector3(data[i + 3], data[i + 7], data[i + 11])
					if restoring:
						if foot == point:
							fallen[foot] = true
						continue
					if (foot - point).slide(Vector3.UP).length_squared() > (radius + 1) ** 2:
						continue
					var pose := Transform3D(Vector3(data[i], 0, data[i + 8]), Vector3.UP * data[i + 5],
							Vector3(data[i + 2], 0, data[i + 10]), foot)
					if Timber.strike(host, pose, library.timber[variant], point, radius):
						fallen[foot] = true
			if fallen.size() == before:
				continue
			for variant in tile.trees.size():
				_prune(tile.trees[variant], 12, center, fallen)
			_prune(tile.roots, 12, center, fallen)
			_prune(tile.distant, 16, center, fallen)
			if tile.distant.is_empty():
				crowns[center].hide()
			else:
				crowns[center].multimesh = _multimesh(library.crown, tile.distant, true)
			for batch: Stand in batches.get(center, []):
				batch.hide()
				batch.queue_free()
			batches.erase(center)
			view.eye = Vector3.INF
		if not fallen.is_empty():
			_remove_trunks(fallen)
		return fallen

	static func _prune(data: PackedFloat32Array, stride: int, center: Vector3, fallen: Dictionary) -> void:
		for i in range(data.size() - stride, -1, -stride):
			if fallen.has(center + Vector3(data[i + 3], data[i + 7], data[i + 11])):
				var tail := data.size() - stride
				for j in stride:
					data[i + j] = data[tail + j]
				data.resize(tail)

	func _remove_trunks(fallen: Dictionary) -> void:
		for body in get_parent().get_children():
			if not body.has_meta(&"trunk_tile"):
				continue
			for foot: Vector3 in fallen:
				if body.get_meta(&"trunk_tile") != Vector2i(floori(foot.x / 32), floori(foot.z / 32)):
					continue
				for id in body.get_shape_owners():
					var delta: Vector3 = body.shape_owner_get_transform(id).origin - foot
					if delta.x * delta.x + delta.z * delta.z < .001:
						body.remove_shape_owner(id)
						break

	func _process(_delta: float) -> void:
		var camera := get_viewport().get_camera_3d()
		if not camera or not view.refresh(camera):
			return
		for center: Vector3 in stands:
			var offset := Vector2(view.eye.x - center.x, view.eye.z - center.z).abs()
			var distance := maxf(offset.x, offset.y) - TILE_SIZE * .5
			if distance < 78 and not batches.has(center):
				_open(center, stands[center])
			if not batches.has(center):
				continue
			for batch: Stand in batches[center]:
				if distance > 97:
					batch.queue_free()
				else:
					batch.filter(view)
			if distance > 97:
				batches.erase(center)

	func _open(center: Vector3, tile: Tile) -> void:
		batches[center] = []
		for variant in tile.trees.size():
			var buffer := tile.trees[variant]
			if not buffer.is_empty():
				_batch(center, library.close[variant], buffer, CLOSE)
				_batch(center, library.mid[variant], buffer, DETAIL)
				_batch(center, library.close_shadow[variant], buffer, CLOSE_SHADOW)
				_batch(center, library.mid_shadow[variant], buffer, DETAIL_SHADOW)
		if not tile.roots.is_empty():
			_batch(center, library.roots, tile.roots, ROOTS)

	func _batch(center: Vector3, mesh: Mesh, buffer: PackedFloat32Array, band: Vector4) -> void:
		var batch := Stand.new()
		if band == CLOSE or band == DETAIL:
			batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif band == CLOSE_SHADOW or band == DETAIL_SHADOW:
			batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		batch.position = center
		batch.multimesh = _multimesh(mesh, buffer, false)
		batch.set_instance_shader_parameter("lod_fade_range", band)
		batch.visibility_range_end = band.w + 90.0
		add_child(batch)
		batch.bounds(buffer, band)
		batches[center].append(batch)

	static func _multimesh(mesh: Mesh, buffer: PackedFloat32Array, custom_data: bool) -> MultiMesh:
		var group := MultiMesh.new()
		group.transform_format = MultiMesh.TRANSFORM_3D
		group.use_custom_data = custom_data
		group.mesh = mesh
		group.instance_count = buffer.size() / (16 if custom_data else 12)
		group.buffer = buffer
		return group


class Tile:
	var trees: Array[PackedFloat32Array] = []
	var roots := PackedFloat32Array()
	var distant := PackedFloat32Array()

	func _init() -> void:
		trees.resize(6)


func build(parent: Node3D, land: RefCounted) -> void:
	library = prepare()
	var tiles := scatter(land, library.radii)
	preload("res://scripts/world/alpine/windfall.gd").new().scatter(parent, land)
	attach(parent, library, tiles, true)


func prepare() -> Dictionary:
	var meshes := _grow_trees()
	var crown := QuadMesh.new()
	crown.size = Vector2(16, 24)
	crown.center_offset = Vector3(0, 10, 0)
	var material := ShaderMaterial.new()
	material.shader = preload("res://scripts/world/alpine/forest_crown.gdshader")
	material.set_shader_parameter("atlas", ATLAS)
	crown.material = material

	meshes.crown = crown
	return meshes


func attach(parent: Node3D, meshes: Dictionary, tiles: Dictionary, close: bool) -> void:
	var forest := Groves.new()
	forest.library = meshes
	forest.set_process(close)
	forest.process_priority = 100
	forest.name = "Evergreens"
	parent.add_child(forest)
	for coord: Vector2i in tiles:
		var tile: Tile = tiles[coord]
		var center := _center(coord)
		if close:
			forest.stands[center] = tile
		var stand := MultiMeshInstance3D.new()
		stand.position = center
		stand.multimesh = Groves._multimesh(meshes.crown, tile.distant, true)
		stand.set_instance_shader_parameter("lod_fade_range", DISTANT)
		stand.extra_cull_margin = 12.0
		forest.add_child(stand)
		if close:
			forest.crowns[center] = stand


func _center(coord: Vector2i) -> Vector3:
	return Vector3(coord.x + 0.5, 0, coord.y + 0.5) * TILE_SIZE


func scatter(land: RefCounted, radii: PackedFloat32Array, area := Rect2i(-416, -496, 832, 732)) -> Dictionary:
	var tiles := {}
	var rng := RandomNumberGenerator.new()
	var aspect := FastNoiseLite.new()
	aspect.seed = land.seed + 552
	aspect.frequency = 0.024
	aspect.fractal_octaves = 2
	for row in range(area.position.y / 4, area.end.y / 4):
		for column in range(area.position.x / 4, area.end.x / 4):
			# Clearing a cell should never reshuffle its neighbours.
			rng.seed = WorldGen.chunk_seed(Vector2i(column, row), land.seed + 5541)
			var x := (column + rng.randf_range(0.08, 0.92)) * SPACING
			var z := (row + rng.randf_range(0.08, 0.92)) * SPACING
			var cover: float = land.tree_cover(x, z)
			if rng.randf() >= cover * MAX_OCCUPANCY or land.blocked(x, z):
				continue
			var site := _surface(land, x, z)
			var slope := Vector2(site.x, site.z).length()
			var alpine := smoothstep(76, 160, site.y - land.datum(z))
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
			var root := Vector3(x, site.y, z) - _center(coord)
			var variant := species + 3 * (rng.randi() % 2)
			var radius := radii[variant] * width
			land.register_tree(Vector3(x, site.y, z), radius)
			var angle := rng.randf() * TAU
			var c := cos(angle) * width
			var s := sin(angle) * width
			tile.trees[variant].append_array([
				c, 0, s, root.x, 0, growth, 0, root.y, -s, 0, c, root.z])

			# Shear each root fan onto the local tangent plane. Preserve
			# the vertical axis so downhill shoulders stay joined to the trunk.
			if radius > 0.09:
				var size := radius / 0.30
				var rx := cos(angle) * size
				var rz := sin(angle) * size
				tile.roots.append_array([
					rx, 0, rz, root.x,
					rx * site.x - rz * site.z, size, rz * site.x + rx * site.z, root.y,
					-rz, 0, rx, root.z])
			var cell := 1.0 if species == Species.FIR else 0.0
			var hue := clampf(0.43 + exposure, 0.0, 1.0)
			tile.distant.append_array([
				width, 0, 0, root.x, 0, growth, 0, root.y, 0, 0, width, root.z,
				cell, float(rng.randi() % 2), hue, rng.randf_range(0.81, 1.18)])
	return tiles


## X/Z carry the surface gradient, Y the elevation. Match ground.gd's
## coarse triangles on the outer hills so saplings never float on ridges.
func _surface(land: RefCounted, x: float, z: float) -> Vector3:
	if absf(x) <= 60 or not land.HOME.has_point(Vector2(x, z)):
		return Vector3(land.height(x + 0.5, z) - land.height(x - 0.5, z),
				land.height(x, z), land.height(x, z + 0.5) - land.height(x, z - 0.5))
	var step_x := 2.0
	var step_z := 2.0 if z < -150 or z > 100 else 0.5
	var start := 60.0 * signf(x)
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


func _grow_trees() -> Dictionary:
	var bark := VegetationLibrary.bark_material("oak", preload("res://assets/shaders/bark.gdshader"))
	bark.set_shader_parameter("weathering", preload("res://assets/textures/vegetation/Bark001_1K-JPG_Color.jpg"))
	bark.set_shader_parameter("bark_roughness", preload("res://assets/textures/vegetation/Bark001_1K-JPG_Roughness.jpg"))
	bark.set_shader_parameter("tint", Color(0.74, 0.70, 0.65))
	bark.set_shader_parameter("normal_strength", 1.65)
	bark.set_shader_parameter("moss_amount", 0.61)
	bark.set_shader_parameter("weather_contrast", 0.75)
	var needles := ShaderMaterial.new()
	needles.shader = preload("res://scripts/world/alpine/forest_spray.gdshader")
	needles.set_shader_parameter("leaf_texture", NEEDLES)
	needles.set_shader_parameter("leaf_normal", preload("res://assets/textures/vegetation/leaf_cluster_conifer_normal.png"))
	needles.set_shader_parameter("cool_tint", Color(0.8, 0.97, 1.16))
	needles.set_shader_parameter("translucency", 0.81)
	needles.set_shader_parameter("leaf_specular", 0.14)
	needles.set_shader_parameter("alpha_cutoff", 0.55)
	var generator := Conifer.new()
	generator.near_trunk_segments = 38
	var shadow := ShaderMaterial.new()
	shadow.shader = preload("res://assets/shaders/forest_shadow.gdshader")
	shadow.set_shader_parameter("leaf_texture", NEEDLES)
	shadow.set_shader_parameter("alpha_cutoff", 0.55)
	var trees := {"timber": [], "close": [], "mid": [], "close_shadow": [], "mid_shadow": [],
			"radii": PackedFloat32Array(), "roots": generator.root_fan(bark)}
	for variant in 6:
		var species := variant % 3
		var shape := TreeSpecies.SPRUCE.duplicate(true)
		var tint := Color(0.91, 0.97, 1.05)
		var growth_seed := 707
		# The decimated wood still carries a full crown of fine sprays.
		shape.leaf_size = 0.72
		shape.leaf_density = 13.0
		shape.root_flare = 0.66
		shape.leader_foliage = 0.17
		shape.branch_start = 0.24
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
			shape.branch_start = 0.33
			shape.children = [55, 8]
			shape.whorl_size = 4
			shape.angle_jitter = 1.0
			shape.down_angle[1] = 86.0
			shape.trunk_lean = 0.044
			shape.wobble[0] = 0.02
			shape.tip_lift[1] = 0.78
			tint = Color(1.01, 1.03, 0.91)
		if variant >= 3:
			growth_seed += 341
			shape.branch_start *= 0.84
			shape.children[0] += 10
			shape.trunk_lean *= 1.75
			shape.down_angle[1] += 6.0
			shape.length_ratio[1] *= 0.87
			tint *= Color(0.96, 0.96, 1.04)
		var material := needles.duplicate()
		material.set_shader_parameter("tint", tint)
		var pair := generator.generate_pair(shape, growth_seed)
		var close: Dictionary = pair.near
		var mid: Dictionary = pair.far
		trees.close_shadow.append(VegetationLibrary.shadow_mesh(close, shadow))
		trees.mid_shadow.append(VegetationLibrary.shadow_mesh(generator.shadow(close), shadow))
		trees.radii.append(close.trunk_radius)
		trees.close.append(TreeGenerator.build_mesh(close, bark, material))
		trees.mid.append(TreeGenerator.build_mesh(mid, bark, material))
		trees.timber.append({"woods_near": trees.close.back(), "trunk_stride": close.trunk_stride,
				"trunk_radius": close.trunk_radius, "height": close.height, "crown_radius": close.crown_radius})
	return trees
