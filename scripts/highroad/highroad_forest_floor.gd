class_name HighroadForestFloor
extends Node3D
## Shaded banks of bracken and fungi give way to flowering verges in the
## openings. All cover is static instanced geometry with shader-driven motion.

const GRASS_MATERIAL := preload("res://assets/shaders/grass_material.tres")
# Offset from road, station, width and length of the largest drifts.
const DRIFTS := [
	Vector4(-5.4, 279, 2.1, 6.0), Vector4(5.7, 263, 2.0, 4.0),
	Vector4(-9, 232, 6.5, 9.0), Vector4(5.0, 206, 1.4, 5.0),
	Vector4(-5.8, 184, 2.0, 5.0), Vector4(8.0, 149, 4.0, 13.0),
	Vector4(-5.7, 112, 2.4, 4.0), Vector4(6.0, 85, 2.8, 9.0),
]
const FLOWERS := ["knapweed", "campion", "buttercup", "cornflower"]
const SHRUBS := ["hazel_a", "shrub_a"]
const GRASS_RANGE := 28.0
const FLOWER_RANGE := 34.0
const FUNGI_RANGE := 15.0

var _rng := RandomNumberGenerator.new()
var _moisture := FastNoiseLite.new()
var _beds := FastNoiseLite.new()
var _batches := {}


func build(library: VegetationLibrary) -> void:
	_rng.seed = HighroadPlan.SEED + 79
	_moisture.seed = HighroadPlan.SEED + 80
	_moisture.frequency = 0.087
	_moisture.fractal_octaves = 2
	_beds.seed = HighroadPlan.SEED + 81
	_beds.frequency = 0.26
	_beds.fractal_octaves = 2
	for side in [-1.0, 1.0]:
		_scatter(side, 3.4, 10.0, 0.43)
		_scatter(side, 10.0, 26.0, 0.81)
		_scatter(side, 26.0, 65.0, 1.35)

	var meshes := library.forest_plants.duplicate()
	var ranges := ForestFlora.DISTANCES.duplicate()
	meshes["grass"] = _grass_patch()
	ranges["grass"] = GRASS_RANGE
	meshes["chanterelle"] = _chanterelles(library.flower_material)
	ranges["chanterelle"] = FUNGI_RANGE
	var flower_material := _fading_material(library.flower_material, FLOWER_RANGE)
	for flower: String in FLOWERS:
		# Thin the meadow clumps for sparse woodland blooms.
		var species: Dictionary = FloraGenerator.SPECIES[flower].duplicate()
		species.count = 8
		meshes[flower] = FloraGenerator.build_clump(species, _rng.randi(), flower_material)
		ranges[flower] = FLOWER_RANGE
	for name_key in SHRUBS:
		meshes[name_key] = library.bushes[name_key]["woods_far"]
		ranges[name_key] = 65.0
	for kind: String in _batches:
		for transforms: Array in _batches[kind].values():
			_emit(kind, meshes[kind], ranges[kind], transforms)
	_batches.clear()


## Stratify samples in road coordinates. Two independent fields give broad
## wet and dry zones broken up by smaller, irregular colonies.
func _scatter(side: float, inner: float, outer: float, pitch: float) -> void:
	var columns := ceili((outer - inner) / pitch)
	for row in ceili(252.0 / pitch):
		for column in columns:
			var z := 68.0 + (row + _rng.randf()) * pitch
			var d := lerpf(inner, outer, (column + _rng.randf()) / columns)
			var edge := smoothstep(3.4, 4.9, d)
			var density := lerpf(0.36, 1.0, edge) * smoothstep(68.0, 77.0, z)
			density *= 1.0 - smoothstep(310.0, 320.0, z)
			# Gradually thin the finer lattice to the next band's density.
			if outer == 10.0:
				density *= lerpf(1.0, 0.28, smoothstep(7.5, 10.0, d))
			elif outer == 26.0:
				density *= lerpf(1.0, 0.36, smoothstep(17.0, 26.0, d))
			else:
				density *= 1.0 - smoothstep(49.0, 65.0, d)
			if _rng.randf() > density:
				continue
			var x := HighroadPlan.road_x(z) + d * side
			var ground := HighroadTerrain.visual_ground(x, z)
			if ground.y < 0.66 or ground.w > 28.0:
				continue
			var shade := HighroadPlan.canopy(x, z) * smoothstep(4.0, 9.5, d)
			var wet := smoothstep(-0.48, 0.49, _moisture.get_noise_2d(x, z))
			var bed := _beds.get_noise_2d(x, z)
			var kind := _choose(d * side, z, shade, wet, bed)
			var size := _rng.randf_range(0.69, 1.28)
			var sink := 0.014
			var normal := Vector3(ground.x, ground.y, ground.z)
			match kind:
				"leaf_litter":
					if ground.y < 0.92:
						continue
					sink = 0.002
				"hazel_a", "shrub_a":
					normal = normal.lerp(Vector3.UP, 0.84).normalized()
					size *= 0.81
					sink = 0.1
				"fern", "bramble":
					size *= lerpf(0.72, 1.26, wet)
				"grass":
					size *= lerpf(0.7, 1.0, wet)
			size *= lerpf(0.48, 1.0, edge)
			var frame := Basis(Quaternion(Vector3.UP, normal)) * Basis(Vector3.UP, _rng.randf() * TAU)
			var tr := Transform3D(frame.scaled(Vector3.ONE * size), Vector3(x, ground.w - sink, z))
			var tile := 18.0 if kind == "grass" or kind == "fern" else 30.0
			var key := Vector2i(floori(x / tile), floori(z / tile))
			var tiles: Dictionary = _batches.get_or_add(kind, {})
			tiles.get_or_add(key, []).append(tr)


func _choose(offset: float, z: float, shade: float, wet: float, bed: float) -> String:
	var choice := _rng.randf()
	var distance := absf(offset)
	if distance < 16.0 and bed > -0.17:
		for i in DRIFTS.size():
			var site: Vector4 = DRIFTS[i]
			if absf(z - site.y) > site.w:
				continue
			var radius := Vector2((offset - site.x) / site.z, (z - site.y) / site.w).length()
			if choice < (1.0 - smoothstep(0.1, 1.0, radius)) * 0.45:
				return FLOWERS[i % FLOWERS.size()]
	if distance > 6.0 and bed > 0.21 and choice < 0.13:
		return "hazel_a" if wet > 0.55 else "shrub_a"
	if distance > 5.0 and bed > 0.42 and wet > 0.62 and choice > 0.78:
		return "chanterelle"
	if choice < 0.25 * shade and bed < -0.08:
		return "leaf_litter"
	if choice < 0.88 - 0.68 * shade - 0.21 * wet + 0.25 * bed:
		return "grass"
	if bed < -0.17 and wet > 0.33:
		return "wood_sorrel"
	if wet > 0.57 or (wet > 0.4 and bed > 0.1):
		return "fern"
	return "bramble" if bed > 0.14 else "plantain"


func _emit(kind: String, mesh: Mesh, distance: float, transforms: Array) -> void:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_custom_data = kind == "grass"
	batch.mesh = mesh
	batch.instance_count = transforms.size()
	var local := mesh.get_aabb()
	var bounds: AABB = transforms[0] * local
	for i in transforms.size():
		var tr: Transform3D = transforms[i]
		bounds = bounds.merge(tr * local)
		batch.set_instance_transform(i, tr)
		if batch.use_custom_data:
			var wet := _moisture.get_noise_2d(tr.origin.x, tr.origin.z)
			var flags := 0.25 if wet > 0.2 else 0.0
			if _rng.randf() < 0.18:
				flags += 0.5
			batch.set_instance_custom_data(i, Color(clampf(0.31 - wet, 0.02, 0.85),
					_rng.randf(), _rng.randf(), flags))
	batch.custom_aabb = bounds
	var instance := MultiMeshInstance3D.new()
	instance.name = kind
	instance.multimesh = batch
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Visibility tests use the batch centre. Keep it live until the nearest
	# individual plant has completed its own shader fade.
	instance.visibility_range_end = distance + bounds.size.length() * 0.5
	instance.extra_cull_margin = 0.45
	if kind in SHRUBS:
		instance.set_instance_shader_parameter("lod_fade_range", Vector4(-2, -1, distance - 13.0, distance))
	add_child(instance)


func _grass_patch() -> ArrayMesh:
	var settings := GrassMeshBuilder.PatchSettings.new()
	settings.seed_value = HighroadPlan.SEED + 82
	settings.grass_blades = 16
	settings.grass_segments = 2
	settings.patch_radius = 0.29
	settings.stalks = 1
	settings.stalk_segments = 3
	settings.weed_leaves = 2
	settings.blade_width = Vector2(0.013, 0.022)
	settings.blade_height = Vector2(0.17, 0.43)
	var mesh := GrassMeshBuilder.build_patch(settings)
	mesh.surface_set_material(0, _fading_material(GRASS_MATERIAL, GRASS_RANGE))
	return mesh


func _fading_material(base: ShaderMaterial, distance: float) -> ShaderMaterial:
	var material := base.duplicate() as ShaderMaterial
	material.set_shader_parameter("fade_start", distance * 0.65)
	material.set_shader_parameter("fade_end", distance)
	return material


## Flared chanterelles grow from a pale stalk into an undulating amber
## funnel. Dark radial folds under the cap suggest the forked gills.
func _chanterelles(base: ShaderMaterial) -> ArrayMesh:
	var surface := TreeGenerator.SurfaceArrays.new()
	const SIDES := 16
	const PROFILE := [
		Vector2(0.018, -0.04), Vector2(0.011, 0.06), Vector2(0.023, 0.095),
		Vector2(0.069, 0.121), Vector2(0.070, 0.131), Vector2(0.036, 0.127),
		Vector2(0.009, 0.108),
	]
	const COLORS := [
		Color(0.26, 0.14, 0.05), Color(0.86, 0.63, 0.31), Color(0.69, 0.39, 0.10),
		Color(0.93, 0.50, 0.09), Color(0.96, 0.56, 0.09), Color(0.79, 0.31, 0.04),
		Color(0.46, 0.15, 0.02),
	]
	for j in 4:
		var center := Vector3.RIGHT.rotated(Vector3.UP, j * 2.4) * sqrt(j) * 0.12
		var size := 1.18 - j * 0.17
		for k in PROFILE.size():
			var profile: Vector2 = PROFILE[k]
			var slope: Vector2 = (PROFILE[mini(k + 1, PROFILE.size() - 1)] - PROFILE[maxi(k - 1, 0)]).normalized()
			for i in SIDES:
				var angle := TAU * i / SIDES
				var radial := Vector3(cos(angle), 0, sin(angle))
				var wave := sin(angle * 3.0 + j) + 0.4 * sin(angle * 5.0)
				var point := radial * profile.x * (1.0 + 0.08 * wave)
				point.y = profile.y + wave * profile.x * 0.18
				var color: Color = COLORS[k]
				if k in [2, 3] and i % 2 == 0:
					color = color.darkened(0.31)
				var normal := radial * slope.y - Vector3.UP * slope.x
				var a := surface.add_vertex(center + point * size, normal, radial.cross(Vector3.UP),
						Vector2(j * 0.25, 0), Vector2.ZERO, color)
				if k > 0:
					var b := a + 1 if i < SIDES - 1 else a + 1 - SIDES
					surface.indices.append_array([a - SIDES, b - SIDES, a, a, b - SIDES, b])
		var tip := surface.add_vertex(center + Vector3.UP * 0.105 * size, Vector3.UP, Vector3.RIGHT,
				Vector2.ZERO, Vector2.ZERO, COLORS[-1])
		for i in SIDES:
			surface.indices.append_array([tip - SIDES + i, tip - SIDES + (i + 1) % SIDES, tip])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surface.to_mesh_arrays())
	mesh.surface_set_material(0, _fading_material(base, FUNGI_RANGE))
	return mesh
