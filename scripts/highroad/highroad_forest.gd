class_name HighroadForest
extends Node3D
## The road bends under old oaks, past a birch glade and over an open saddle.
## Set the oldest trees first, then fill in younger stands around them.

# Signed distance from the lane, station, oak variant, scale. Oak A has an
# ivy-clad trunk and a low +X limb. Oak B has a wide fork reaching to -X/+Z.
const VETERANS := [
	Vector4(6.15, 282, 1, 1.60), Vector4(-6.30, 273, 0, 1.72),
	Vector4(6.40, 264, 0, 1.34), Vector4(-6.75, 252, 1, 1.55),
	Vector4(6.10, 242, 0, 1.61), Vector4(7.20, 218, 1, 1.47),
	Vector4(-6.60, 203, 1, 1.61), Vector4(6.30, 199, 0, 1.55),
	Vector4(-6.15, 181, 0, 1.56), Vector4(-7.25, 162, 1, 1.70),
	Vector4(-6.25, 90, 0, 1.50)
]
const BlastTimber := preload("res://scripts/world/blast_timber.gd")
const TreeBatch := preload("res://scripts/world/forest_view_batch.gd")
const NEAR := Vector4(-2, -1, 16, 21)
const FAR := Vector4(NEAR.z, NEAR.w, DistantTrees.FOREST_FADE.x, DistantTrees.FOREST_FADE.y)
const Roots := preload("res://scripts/highroad/highroad_roots.gd")
const FITTED := 8
const VETERAN := 16
const CELL := 5.0
const TILE := WorldGen.CHUNK_SIZE

var library := VegetationLibrary.new()
var tree_count := 0
# World position and contact radius, consumed by the soil and understorey passes.
var tree_feet := PackedVector4Array()
var root_feet := PackedVector4Array()
var plant_feet := PackedVector4Array()
var _exclusion: RefCounted
var _roots := Roots.new()
var _rng := RandomNumberGenerator.new()
var _root_samples := {}
var _foot_rings := {}
var _sites := {}
var _groves := {}
var _batches: Array[TreeBatch] = []
var _view: TreeBatch.View
var _atlas := MultiMesh.new()
var _trees: Array[Planting] = []

## The near, distant and shadow batches share an original slot even when
## camera culling reorders the submitted transforms.
class Planting:
	var kind: int
	var pose: Transform3D
	var roots: Roots.Span
	var trunk: CollisionShape3D
	var batch: int
	var slot: int


func _init() -> void:
	# Seven samples per oak flute keep the sides of each shoulder rounded.
	library.near_trunk_segments = 42


func build(exclusion: RefCounted = null) -> void:
	_exclusion = exclusion
	if not library.is_ready():
		library.generate_now()
	# This library belongs to the pass. Let the photographed grain show through
	# the white birch paper, especially over the dark broken bark at its foot.
	var birch: ShaderMaterial = library.bark_materials.birch
	birch.set_shader_parameter("birch_white", Color("b4ac99"))
	birch.set_shader_parameter("birch_markings", 0.68)
	birch.set_shader_parameter("weather_contrast", 0.78)
	birch.set_shader_parameter("normal_strength", 1.65)
	for kind in ["birch", "ash", "oak"]:
		library.bark_materials[kind].set_shader_parameter("moss_amount", 0.58)
	_rng.seed = HighroadPlan.SEED ^ 0x628f
	for oak: Vector4 in VETERANS:
		var yaw := -0.57 if oak.z == 1 else PI
		if oak.x < 0:
			yaw += PI
		yaw += _rng.randf_range(-0.30, 0.30)
		_plant(HighroadPlan.road_x(oak.y) + oak.x, oak.y, int(oak.z), oak.w, yaw, true)
	_scatter()
	_build_groves()
	root_feet = _roots.contacts
	_roots.finish(self)
	_roots = null
	_groves.clear()
	_sites.clear()
	_root_samples.clear()
	_foot_rings.clear()
	if exclusion:
		exclusion.add_roots(tree_feet)
		exclusion.add_roots(root_feet)
	var floor_cover := HighroadForestFloor.new()
	add_child(floor_cover)
	floor_cover.build(library, tree_feet, exclusion)
	plant_feet = floor_cover.plant_feet
	_exclusion = null


func _scatter() -> void:
	var stands := FastNoiseLite.new()
	stands.seed = HighroadPlan.SEED
	stands.frequency = 0.032
	stands.fractal_octaves = 2
	for j in range(13, 72):
		for i in range(-21, 21):
			# Editing an individual outcrop should only disturb nearby trees.
			_rng.seed = hash([HighroadPlan.SEED, i, j, 0x628f])
			var x := (i + _rng.randf()) * CELL
			var z := (j + _rng.randf()) * CELL
			var cover := HighroadPlan.canopy(x, z)
			if _rng.randf() >= cover:
				continue
			# Strong local species bias, with scattered outliers. Silver trunks
			# pick up the light along the edges of the meadow and at the pass.
			var patch := stands.get_noise_2d(x, z) + _rng.randf_range(-0.21, 0.21)
			patch += (1.0 - cover) * 0.55
			var kind := 0 if patch < -0.09 else (2 if patch < 0.21 else 4)
			var size := _rng.randf_range(0.86, 1.43)
			if not _plant(x, z, kind + _rng.randi_range(0, 1), size, _rng.randf() * TAU):
				continue
			# Natural regeneration is clumped. Let some young trees lean
			# away from their parent where the forest meets the light.
			if _rng.randf() < 0.18 and absf(x - HighroadPlan.road_x(z)) < 42:
				for child in _rng.randi_range(1, 3):
					var offset := Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(1.8, 4.2)
					_plant(x + offset.x, z + offset.y, kind + _rng.randi_range(0, 1),
							_rng.randf_range(0.24, 0.48), -offset.angle())


func _plant(x: float, z: float, kind: int, size: float, yaw: float, veteran := false) -> bool:
	var dx := x - HighroadPlan.road_x(z)
	# Project across the road normal so tighter bends stay clear, too.
	if absf(dx) < 8 and absf(dx * HighroadPlan.heading(z).z) < 5.65:
		return false
	if HighroadRocks.occupied(x, z) or HighroadPlan.canopy(x, z) < 0.08:
		return false
	var point := Vector2(x, z)
	var cell := Vector2i((point / CELL).floor())
	var radius := 1.60 * size
	for j in range(-1, 2):
		for i in range(-1, 2):
			for other: Vector3 in _sites.get(cell + Vector2i(i, j), []):
				if point.distance_squared_to(Vector2(other.x, other.y)) < (radius + other.z) ** 2:
					return false
	var soil := HighroadTerrain.visual_ground(x, z)
	if soil.y < 0.77 or soil.w > HighroadPlan.grade(z) + 24.0:
		return false
	if _exclusion and _exclusion.blocked(Vector3(x, soil.w, z), radius * .65):
		return false
	_sites.get_or_add(cell, []).append(Vector3(x, z, radius))
	# Large buttresses only suit shallow ground. Birch has narrow feet.
	if soil.y < 0.885 and not veteran:
		kind = 4 + kind % 2
	var origin := Vector3(x, soil.w, z)
	var axes := Basis(Vector3.UP, yaw)
	if veteran:
		axes = Basis(Vector3.BACK, signf(dx) * 0.085) * axes
	else:
		var normal := Vector3(soil.x, soil.y, soil.z)
		origin.y -= size * (0.05 + (1.0 - soil.y) * (0.50 if kind >= 4 else 1.80))
		var lean := 0.09 if kind >= 4 else 0.27
		axes = Basis(Quaternion(Vector3.UP, Vector3.UP.slerp(normal, lean))) * axes
	var pose := Transform3D(axes.scaled(Vector3.ONE * size), origin)
	var fitted := absf(dx) < 36.0 or z < 110.0
	# Only the distant trees use the shared, rigid buttresses.
	if not fitted and kind < 4:
		var lift := _exposure(kind, pose)
		if lift > 0.24 * size:
			kind = 4 + kind % 2
		else:
			pose.origin.y -= lift
	var tree: Dictionary = library.trees[TreeSpecies.TREE_VARIANTS[kind].name]
	# At a lip, the centre can sit on flat ground with half a trunk over
	# the drop. Seat the lowest ring below grade even on the downhill side.
	if not _foot_rings.has(kind):
		var points: PackedVector3Array = tree.woods_near.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		_foot_rings[kind] = points.slice(0, tree.trunk_stride)
	for vertex: Vector3 in _foot_rings[kind]:
		var p := pose * vertex
		pose.origin.y -= maxf(0.0, p.y - HighroadTerrain.visual_height(p.x, p.z) + 0.02)
	var stem: float = tree.trunk_radius * size
	tree_feet.append(Vector4(x, soil.w, z, stem))
	if fitted:
		_roots.grow(pose, tree, stem, kind, absf(dx), veteran)
	var tile := Vector2i((point / TILE).round())
	var grove: Dictionary = _groves.get_or_add(tile, {})
	var group := VETERAN if veteran else (FITTED if fitted else 0)
	grove.get_or_add(kind + group, []).append(pose)
	tree_count += 1
	return true


## Check the underside of each buttress against the triangles below it.
## A single slope sample misses sharp changes at the edge of a bank.
func _exposure(kind: int, pose: Transform3D) -> float:
	if not _root_samples.has(kind):
		var source: ArrayMesh = library.trees[TreeSpecies.TREE_VARIANTS[kind].name].woods_near
		var span: Vector4i = source.get_meta("root_span")
		var vertices: PackedVector3Array = source.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var samples := PackedVector3Array()
		for i in range(span.x, span.z):
			if vertices[i].y < -0.11:
				samples.append(vertices[i])
		_root_samples[kind] = samples
	var lift := 0.0
	for point: Vector3 in _root_samples[kind]:
		var p := pose * point
		lift = maxf(lift, p.y - HighroadTerrain.visual_height(p.x, p.z))
	return lift


## Omit only the generic root triangles on trees with terrain-fitted roots.
## Preserve the contiguous vertex indices for ivy emitted after the roots.
func _stem(source: ArrayMesh) -> ArrayMesh:
	if not source.has_meta("root_span"):
		return source
	var span: Vector4i = source.get_meta("root_span")
	var bark := source.surface_get_arrays(0)
	var indices: PackedInt32Array = bark[Mesh.ARRAY_INDEX]
	bark[Mesh.ARRAY_INDEX] = indices.slice(0, span.y) + indices.slice(span.w)
	return TreeGenerator.build_mesh({"bark": bark, "leaves": source.surface_get_arrays(1)},
			source.surface_get_material(0), source.surface_get_material(1))


func _build_groves() -> void:
	add_to_group(&"blast_forest")
	# The two grove studies rotate the sun and replace Highroad's two
	# reflection probes with local mist. Use the installed light direction.
	process_priority = 100
	var sun := get_viewport().find_child("Sun", true, false) as DirectionalLight3D
	var rays := -sun.global_basis.z if sun else Vector3.ZERO
	var capture := sun and not sun.get_parent().find_children("*", "ReflectionProbe", false, false).is_empty()
	_view = TreeBatch.View.new(rays, 30 if capture else 0)
	var atlas := _atlas
	atlas.transform_format = MultiMesh.TRANSFORM_3D
	atlas.use_custom_data = true
	var quad := QuadMesh.new()
	quad.size = Vector2(24, 24)
	quad.center_offset = Vector3(0, 10, 0)
	var material := ShaderMaterial.new()
	material.shader = preload("res://assets/shaders/distant_tree.gdshader")
	material.set_shader_parameter("atlas", preload("res://assets/textures/vegetation/tree_atlas.png"))
	material.set_shader_parameter("cell_bounds", PackedVector4Array(DistantTrees.ATLAS_BOUNDS))
	quad.material = material
	atlas.mesh = quad
	atlas.instance_count = tree_count
	var index := 0
	var stems := {}
	for tile: Vector2i in _groves:
		var body := StaticBody3D.new()
		body.collision_layer = 2
		body.collision_mask = 0
		body.position = Vector3(tile.x * TILE, 0, tile.y * TILE)
		add_child(body)
		for variant: int in _groves[tile]:
			var kind := variant % FITTED
			var tree: Dictionary = library.trees[TreeSpecies.TREE_VARIANTS[kind].name]
			var buffer := PackedFloat32Array()
			for pose: Transform3D in _groves[tile][variant]:
				var planting := Planting.new()
				planting.kind = kind
				planting.pose = pose
				planting.roots = _roots.spans.get(pose.origin)
				planting.batch = _batches.size()
				planting.slot = buffer.size() / ForestBatch.STRIDE
				_trees.append(planting)
				atlas.set_instance_transform(index, pose)
				atlas.set_instance_custom_data(index, Color(kind % 4, floori(kind / 4.0), FAR.z, FAR.w))
				index += 1
				var p := pose.origin - body.position
				var b := pose.basis
				buffer.append_array(PackedFloat32Array([
						b.x.x, b.y.x, b.z.x, p.x,
						b.x.y, b.y.y, b.z.y, p.y,
						b.x.z, b.y.z, b.z.z, p.z]))
				planting.trunk = _trunk(body, tree, p, b)
			if not stems.has(variant):
				var source: ArrayMesh = tree.near if variant >= VETERAN else tree.woods_near
				stems[variant] = _stem(source) if variant >= FITTED else source
			_batch(body.position, stems[variant], buffer, NEAR)
			_batch(body.position, tree.woods_far, buffer, FAR)
			_batch(body.position, tree.shadow, buffer, Vector4(-2, -1, 46, 64), true)
	var horizon := MultiMeshInstance3D.new()
	horizon.name = "DistantTrees"
	horizon.multimesh = atlas
	horizon.extra_cull_margin = 16.0
	horizon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	horizon.set_instance_shader_parameter("lod_fade_range", Vector4(FAR.z, FAR.w, 710, 820))
	add_child(horizon)


func _trunk(body: StaticBody3D, tree: Dictionary, p: Vector3, axes: Basis) -> CollisionShape3D:
	var size := axes.y.length()
	var radius: float = tree.trunk_radius * size
	if radius < 0.11:
		return null
	var shape := CylinderShape3D.new()
	shape.radius = radius * 0.90
	shape.height = tree.height * size * 0.46 + 0.40
	var trunk := CollisionShape3D.new()
	trunk.shape = shape
	trunk.basis = axes.orthonormalized()
	trunk.position = p + trunk.basis.y * (shape.height * 0.5 - 0.40)
	body.add_child(trunk)
	return trunk


## Remove stems that lost their footing. Compact the billboard atlas
## independently of the three detail batches' camera-dependent ordering.
func excavate(terrain: HighroadTerrain, bounds: Rect2) -> void:
	for i in range(_trees.size() - 1, -1, -1):
		var tree := _trees[i]
		var p := tree.pose.origin
		if not bounds.has_point(Vector2(p.x, p.z)):
			continue
		if HighroadTerrain.visual_height(p.x, p.z) - terrain.ground_height(p.x, p.z) < 0.025:
			continue
		_remove_tree(i)


func blast(point: Vector3, radius: float) -> bool:
	var local := to_local(point)
	var struck := false
	for i in range(_trees.size() - 1, -1, -1):
		var tree := _trees[i]
		var d := tree.pose.origin - local
		if d.x*d.x + d.z*d.z > (radius + 5.0) ** 2:
			continue
		var definition: Dictionary = library.trees[TreeSpecies.TREE_VARIANTS[tree.kind].name]
		if BlastTimber.strike(self, global_transform * tree.pose, definition, point, radius):
			_remove_tree(i)
			struck = true
	return struck


func _remove_tree(i: int) -> void:
	var tree := _trees[i]
	for j in range(tree.batch, tree.batch + 3):
		var batch := _batches[j]
		batch.origins[tree.slot] = Vector3.INF
		batch.hide_tree(tree.slot)
	if tree.roots:
		tree.roots.erase()
	if tree.trunk:
		tree.trunk.disabled = true
		tree.trunk.queue_free()
	tree_count -= 1
	if i != tree_count:
		_trees[i] = _trees[tree_count]
		_atlas.set_instance_transform(i, _trees[i].pose)
		_atlas.set_instance_custom_data(i, _atlas.get_instance_custom_data(tree_count))
	_trees.pop_back()
	_atlas.visible_instance_count = tree_count


func _batch(center: Vector3, mesh: Mesh, buffer: PackedFloat32Array, fade: Vector4, shadow := false) -> void:
	var batch := TreeBatch.new()
	batch.position = center
	batch.multimesh = MultiMesh.new()
	batch.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	batch.multimesh.mesh = mesh
	batch.multimesh.instance_count = buffer.size() / ForestBatch.STRIDE
	batch.multimesh.buffer = buffer
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if shadow \
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	batch.set_instance_shader_parameter("lod_fade_range", fade)
	batch.visibility_range_end = fade.w + 75
	_batches.append(batch)
	add_child(batch)
	batch.bounds(buffer, fade)


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if not camera or not _view or not _view.refresh(camera):
		return
	for batch in _batches:
		batch.filter(_view)
