class_name HighroadForestFloor
extends Node3D
## Shaded banks of bracken and fungi give way to flowering verges in the
## openings. Plants are instanced, with shader-driven motion.

const Deadfall := preload("res://scripts/highroad/highroad_deadfall.gd")
const Herbs := preload("res://scripts/highroad/highroad_herbs.gd")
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
const GRASS_RANGE := 48.0
const SEDGE_RANGE := 44.0
const FLOWER_RANGE := 56.0
const FUNGI_RANGE := 30.0
const SHRUB_FADE := Vector2(82, 108)

# Horizontal spread at full size, including outer fronds and tipped stalks.
const SPREAD := {"hazel_a": 1.92, "shrub_a": 1.54, "bracken": 1.0, "bramble": .76,
		"fern": .78, "plantain": .38, "wood_sorrel": .26, "chanterelle": .23,
		"leaf_litter": .32, "grass": .4, "sedge": .18}
const CROWNS := {"hazel_a": .18, "shrub_a": .16, "bracken": .13, "fern": .10,
		"bramble": .08, "plantain": .065, "wood_sorrel": .075}

var plant_feet := PackedVector4Array()
var _rng := RandomNumberGenerator.new()
var _colony := FastNoiseLite.new()
var _beds := FastNoiseLite.new()
var _exclusion: RefCounted
var _batches := {}


func build(library: VegetationLibrary, feet := PackedVector4Array(), exclusion: RefCounted = null) -> void:
	_exclusion = exclusion
	_rng.seed = HighroadPlan.SEED + 79
	_colony.seed = HighroadPlan.SEED + 80
	_colony.frequency = 0.139
	_colony.fractal_octaves = 2
	_beds.seed = HighroadPlan.SEED + 81
	_beds.frequency = 0.26
	_beds.fractal_octaves = 2
	for side in [-1.0, 1.0]:
		_scatter(side, 3.24, 10.0, 0.40)
		_scatter(side, 10.0, 26.0, 0.96)
		_scatter(side, 26.0, 65.0, 1.7)
		_verge(side)

	_leaf_drift(feet)
	emit_plants(library)
	Deadfall.new().build(self, feet, exclusion)
	_exclusion = null


## Meadow and woodland share meshes and placement rules, but each patch
## has its own deterministic instance colours and visibility bounds.
func emit_plants(library: VegetationLibrary) -> void:
	_rng.seed = HighroadPlan.SEED + 83
	var meshes := library.forest_plants.duplicate()
	var herbs := Herbs.new()
	meshes.merge(herbs.build(), true)
	# Use shorter fades for low cover without changing the lane and cliff meshes.
	const REACH := {"wood_sorrel": 34.0, "leaf_litter": 28.0}
	for species: String in REACH:
		var mesh: ArrayMesh = meshes[species].duplicate()
		var leaves: ShaderMaterial = mesh.surface_get_material(0).duplicate()
		leaves.set_shader_parameter("fade_end", REACH[species])
		mesh.surface_set_material(0, leaves)
		meshes[species] = mesh
	meshes["grass"] = _grass_patch()
	meshes["sedge"] = _grass_patch(true)
	meshes["chanterelle"] = _chanterelles(library.flower_material)
	var flower_material := _fading_material(library.flower_material, FLOWER_RANGE)
	for flower: String in FLOWERS:
		meshes[flower] = herbs.flower(flower, flower_material)
	for name_key in SHRUBS:
		meshes[name_key] = library.bushes[name_key]["woods_far"]
	for kind: String in _batches:
		for transforms: Array in _batches[kind].values():
			_emit(kind, meshes[kind], transforms)
	_batches.clear()


## Stratify samples in road coordinates. Two independent fields give broad
## wet and dry zones broken up by smaller, irregular colonies.
func _scatter(side: float, inner: float, outer: float, pitch: float) -> void:
	var columns := ceili((outer - inner) / pitch)
	for row in ceili(252.0 / pitch):
		for column in columns:
			var z := 68.0 + (row + _rng.randf()) * pitch
			var d := lerpf(inner, outer, (column + _rng.randf()) / columns)
			var edge := smoothstep(3.24, 4.65, d)
			var density := lerpf(0.73, 1.0, edge) * smoothstep(68.0, 77.0, z)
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
			var wet := HighroadPlan.moisture(x, z)
			var bed := _beds.get_noise_2d(x, z)
			var colony := _colony.get_noise_2d(x, z)
			var kind := _choose(d * side, z, shade, wet, bed, colony)
			var size := _rng.randf_range(0.55, 1.22) * (1.0 + 0.26 * bed)
			match kind:
				"leaf_litter":
					if ground.y < .92:
						continue
				"hazel_a", "shrub_a":
					size *= .81
				"fern", "bramble", "bracken":
					size *= lerpf(.72, 1.34, wet)
				"grass":
					size *= lerpf(.74, 1.15, wet)
				"chanterelle":
					if ground.y < .91:
						continue
					size = minf(1.0, size)
			size *= lerpf(0.48, 1.0, edge)
			plant(kind, Vector3(x, ground.w, z), Vector3(ground.x, ground.y, ground.z), size, _rng.randf() * TAU)


## Place the crown at the surface, burying only the root tips. Low plants
## follow the terrain plane. Woody stems turn upwards as they gain height.
func plant(kind: String, point: Vector3, normal: Vector3, size: float, yaw: float) -> void:
	var radius: float = SPREAD.get(kind, .32) * size
	if _exclusion and _exclusion.blocked(point, radius):
		return
	if not _soil_fits(point, normal, radius, kind):
		return
	var sink := .004
	var tile := 17.0
	match kind:
		"leaf_litter":
			sink = -.001
			tile = 31.0
		"hazel_a", "shrub_a":
			normal = normal.lerp(Vector3.UP, .29).normalized()
			tile = 31.0
		"fern", "bracken", "bramble":
			normal = normal.lerp(Vector3.UP, .12).normalized()
			if kind == "bramble":
				tile = 31.0
		"plantain":
			tile = 31.0
		"grass":
			sink = .015
		"sedge":
			sink = .009
	if kind in CROWNS:
		plant_feet.append(Vector4(point.x, point.y, point.z, CROWNS[kind] * size))
	var frame := Basis(Quaternion(Vector3.UP, normal)) * Basis(Vector3.UP, yaw)
	var tr := Transform3D(frame.scaled(Vector3.ONE * size), point - Vector3.UP * sink * size)
	var key := Vector2i(roundi(tr.origin.x / tile), floori(tr.origin.z / tile))
	var tiles: Dictionary = _batches.get_or_add(kind, {})
	tiles.get_or_add(key, []).append(tr)


## A terrain triangle can end halfway across a clump. Avoid spanning a
## sharp crest with shallow roots, or growing a frond into a rising bank.
func _soil_fits(point: Vector3, normal: Vector3, radius: float, kind: String) -> bool:
	const AXES := [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]
	const RIM := [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK,
		Vector3(.707, 0, .707), Vector3(-.707, 0, .707), Vector3(.707, 0, -.707), Vector3(-.707, 0, -.707)]
	var grass := kind == "sedge" or kind == "grass"
	var reach := radius * (.47 if grass else .88)
	var tolerance := reach * (.13 if grass else .15)
	for side: Vector3 in (RIM if radius > .42 else AXES):
		var edge := point + side * reach
		var rise := HighroadTerrain.visual_height(edge.x, edge.z) - point.y
		var offset := rise + normal.dot(side) * reach / normal.y
		if offset > tolerance or (grass and offset < -tolerance):
			return false
	return true


## Fine low cover grows between larger plants, with gaps where the bank
## is steep or trampled. Follow road bends so the fringe stays continuous.
func _verge(side: float) -> void:
	for i in 1720:
		var z := _rng.randf_range(72.0, 307.0)
		var dx := lerpf(2.92, 8.4, pow(_rng.randf(), 1.8))
		var x := HighroadPlan.road_x(z) + side * dx
		var bed := _beds.get_noise_2d(x, z)
		if bed < -.26:
			continue
		var size := lerpf(.64, 1.26, HighroadPlan.moisture(x, z))
		var heading := _rng.randf() * TAU
		for j in _rng.randi_range(3, 6):
			var u := x + side * _rng.randf_range(-.14, .28)
			var v := z + _rng.randf_range(-.36, .36)
			var ground := HighroadTerrain.visual_ground(u, v)
			if ground.y < .77 or absf(HighroadPlan.road_x(v) - u) < 2.78:
				continue
			var normal := Vector3(ground.x, ground.y, ground.z)
			var scale_factor := size * _rng.randf_range(.53, 1.31) * (1.0 + .47 * bed)
			plant("sedge", Vector3(u, ground.w, v), normal, scale_factor, heading + 2.4 * j)


## The lee side of a trunk collects drifted oak and birch leaves. Keep
## clusters compact on uneven terrain so the litter hugs the local plane.
func _leaf_drift(feet: PackedVector4Array) -> void:
	for foot in feet:
		if absf(foot.x - HighroadPlan.road_x(foot.z)) > 16.0:
			continue
		var pile := _rng.randf_range(.84, 1.26)
		var patch := _rng.randf() * TAU
		var companions := HighroadPlan.moisture(foot.x, foot.z) > .42
		for i in 32:
			var bearing := _rng.randfn(.34, 1.3) if i < 14 else _rng.randf() * TAU
			var axis := Vector2.RIGHT.rotated(bearing)
			var point := Vector2(foot.x, foot.z) + axis * (foot.w + _rng.randf_range(.12, 1.92))
			var ground := HighroadTerrain.visual_ground(point.x, point.y)
			if ground.y < .85 or absf(point.x - HighroadPlan.road_x(point.y)) < 3.12:
				continue
			var normal := Vector3(ground.x, ground.y, ground.z)
			var yaw := _rng.randf() * TAU
			var base := Vector3(point.x, ground.w, point.y)
			var size := pile * _rng.randf_range(.48, .96)
			if absf(angle_difference(patch, bearing)) < .72 and absf(point.x - HighroadPlan.road_x(point.y)) > 4.32:
				var herb := "wood_sorrel" if companions else "sedge"
				plant(herb, base, normal, size, yaw)
			plant("leaf_litter", base, normal, size, yaw)


func _choose(offset: float, z: float, shade: float, wet: float, bed: float, colony: float) -> String:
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
	# Sedges along the brighter fringe and occasional rosettes in
	# disturbed soil. Leave the middle of the cart track open.
	if distance < 3.88:
		return "grass" if choice < .87 else "plantain"
	if distance > 6.0 and bed > 0.19 and choice < 0.13:
		return "hazel_a" if wet > .48 else "shrub_a"
	if distance < 15 and wet > .54 and bed > .18 and choice > .85:
		return "chanterelle"
	if choice < .36 * shade and bed < -.05:
		return "leaf_litter"
	# Each rhizome colony has a taller centre and a ragged fringe.
	var fern := smoothstep(.27, .66, wet + colony * .48)
	if distance > 4.32 and choice < fern * .75:
		return "bracken" if colony > .23 and distance < 17.0 else "fern"
	if choice < .88 - .54 * shade + .24 * bed:
		return "grass"
	if bed < -.07 and wet > .36 and distance < 20.0:
		return "wood_sorrel"
	return "bramble" if bed > .13 or distance > 18 else "plantain"


func _emit(kind: String, mesh: Mesh, transforms: Array) -> void:
	var grass := kind in ["grass", "sedge"]
	var fade := SHRUB_FADE if kind in SHRUBS else Vector2.ZERO
	var instance := plant_batch(mesh, transforms, fade, grass)
	instance.name = kind
	if grass:
		for i in transforms.size():
			var tr: Transform3D = transforms[i]
			var wet := HighroadPlan.moisture(tr.origin.x, tr.origin.z)
			var flags := 0.25 if wet > 0.57 else 0.0
			if _rng.randf() < 0.18:
				flags += 0.5
			instance.multimesh.set_instance_custom_data(i, Color(clampf(0.74 - wet, 0.02, 0.85),
					_rng.randf(), _rng.randf(), flags))
	add_child(instance)


## Visibility tests use the batch centre. Keep the entire patch live until
## its nearest plant completes the material fade or the woody LOD fade.
static func plant_batch(mesh: Mesh, transforms: Array, fade := Vector2.ZERO, custom_data := false) -> MultiMeshInstance3D:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_custom_data = custom_data
	batch.mesh = mesh
	batch.instance_count = transforms.size()
	var local := mesh.get_aabb()
	var bounds: AABB = transforms[0] * local
	for i in transforms.size():
		var tr: Transform3D = transforms[i]
		bounds = bounds.merge(tr * local)
		batch.set_instance_transform(i, tr)
	batch.custom_aabb = bounds
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = batch
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var distance := fade.y
	if fade != Vector2.ZERO:
		instance.set_instance_shader_parameter("lod_fade_range", Vector4(-2, -1, fade.x, fade.y))
	else:
		distance = mesh.surface_get_material(0).get_shader_parameter("fade_end")
	var center := bounds.get_center()
	var radius_sq := 0.0
	for tr: Transform3D in transforms:
		radius_sq = maxf(radius_sq, tr.origin.distance_squared_to(center))
	instance.visibility_range_end = distance + sqrt(radius_sq)
	instance.extra_cull_margin = 0.45
	return instance


func _grass_patch(sedge := false) -> ArrayMesh:
	var settings := GrassMeshBuilder.PatchSettings.new()
	settings.seed_value = HighroadPlan.SEED + 82
	settings.grass_blades = 14
	settings.grass_segments = 2
	settings.patch_radius = .16
	settings.stalks = 1
	settings.stalk_segments = 3
	settings.weed_leaves = 2
	settings.blade_width = Vector2(0.009, 0.016)
	settings.blade_height = Vector2(0.13, 0.42)
	if sedge:
		settings.grass_blades = 10
		settings.patch_radius = .07
		settings.stalks = 0
		settings.weed_leaves = 0
		settings.blade_width = Vector2(.006, .012)
		settings.blade_height = Vector2(.10, .23)
	var mesh := GrassMeshBuilder.build_patch(settings)
	var reach := SEDGE_RANGE if sedge else GRASS_RANGE
	var material := _fading_material(GRASS_MATERIAL, reach)
	# Preserve near-field density and use the sparse clumps for the outer half.
	material.set_shader_parameter("density_falloff_end", reach * .5)
	material.set_shader_parameter("far_density_fraction", .31)
	# Gust amplitude is in metres. Short blades must stay above the bank.
	material.set_shader_parameter("wind_strength", .045 if sedge else .095)
	if sedge:
		material.set_shader_parameter("color_lush", Color("547336"))
	mesh.surface_set_material(0, material)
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
	const SIDES := 12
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
	for j in 3:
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
