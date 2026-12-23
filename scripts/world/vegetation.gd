extends Node3D
## Scatters trees, bushes, wildflowers and rocks over every terrain chunk the
## World streams in.
##
## Listens to the World node's `chunk_loaded` / `chunk_unloaded` signals. For
## each chunk, placement is computed deterministically (seeded with
## `WorldGen.chunk_seed`) on a worker thread; the main thread then turns the
## results into MultiMeshInstance3D nodes (one per variant and LOD) under the
## chunk root, a few per frame within a small time budget, plus one
## StaticBody3D with trunk and large-rock collision on layer 2.
##
## Open meadows with scattered groves give way to deciduous forests,
## with a continuous canopy broken by occasional glades.

@export var world_path: NodePath
## Max chunk placement jobs running on worker threads at once.
@export var max_parallel_jobs := 2
## Main-thread budget per frame for creating nodes, in milliseconds.
@export var build_budget_ms := 2.0

const BlastCollision := preload("res://scripts/world/blast_collision.gd")
const Debris := preload("res://scripts/world/blast_debris.gd")
const BlastTimber := preload("res://scripts/world/blast_timber.gd")
const AtlasCover := preload("res://scripts/world/atlas/cover.gd")
const FoliageTiles := preload("res://scripts/world/foliage_tiles.gd")
const CHUNK_CENTER := Vector3(WorldGen.CHUNK_SIZE * 0.5, 0.0, WorldGen.CHUNK_SIZE * 0.5)

## Trees and bushes switch LOD per plant with a dithered cross-fade in the
## shaders (see `vegetation_lod_fade.gdshaderinc`), centred on *_LOD_DISTANCE
## and *_LOD_BAND wide; the far LOD dissolves out over the last band before
## *_FAR_END. Distances are from the camera to each plant.
const TREE_LOD_DISTANCE := 72.0
const TREE_LOD_BAND := 16.0
const TREE_FAR_END := 180.0
const BUSH_LOD_DISTANCE := 38.0
const BUSH_LOD_BAND := 10.0
# Meadow shrubs hand off to the distant tiles before content chunks unload.
const BUSH_TILE_START := 180.0
const BUSH_FAR_END := 520.0
const FLOWER_END := 130.0 + WorldGen.CHUNK_SIZE
const BOULDER_END := 400.0
const STONE_END := 110.0
const LOD_FADE_MARGIN := 12.0

const SALT_TREES := 1
const SALT_FOREST_TREES := 102
const SALT_BUSHES := 2
const SALT_FLOWERS := 3
const SALT_ROCKS := 4
const SALT_THICKETS := 5
const SALT_FOREST_PLANTS := 6

## Rocks wider than this (metres, after scaling) get collision.
const LARGE_ROCK_RADIUS := 0.55
const SMALL_ROCKS := ["rock_stone_a", "rock_stone_b"]
const LARGE_ROCKS := ["rock_boulder_a", "rock_boulder_b", "rock_slab", "rock_round"]

var _forest_batches: Dictionary[Vector2i, Array] = {}
var _batch_range_squared: Dictionary[Vector2i, float] = {}
var _forest_camera := Vector3.INF
var last_blast_material: StringName
var _broken_rocks: Dictionary[Vector3, Shape3D] = {}
var _cuts := {}
var _roots: Dictionary[Vector2i, Node3D] = {}
var _clearings: Dictionary[Vector2i, Dictionary] = {}
var _loot: Dictionary[Vector2i, Dictionary] = {}
var _distant := DistantTrees.new()
var _shrubs := FoliageTiles.new()
# Only tiles shared by the shrub, billboard and interactive passes need
# placements. Don't retain every transform out to the 1.4 km horizon.
var _tree_tiles: Dictionary[Vector2i, Dictionary] = {}
var _tree_mutex := Mutex.new()
var _tree_seed := WorldGen.world_seed
var _terrain: TerrainStreamer
var _library: VegetationLibrary
## coord -> { "root": Node3D, "state": "queued"|"computing"|"building", "task": int, "result": Dictionary }
var _chunks: Dictionary = {}
var _queue: Array[Vector2i] = []
var _build_queue: Array[Vector2i] = []
## Snapshot of plain numbers the worker threads need (no Resources).
var _plant_info: Dictionary = {}
var _rock_info: Dictionary = {}
var _rock_shapes: Dictionary = {}

var _grove_noise: FastNoiseLite
var _flower_pickup := FlowerPickup.new()
var _thicket_noise: FastNoiseLite
var _flower_noise: FastNoiseLite
var _flower_species_noise: FastNoiseLite
var _rock_noise: FastNoiseLite


func _ready() -> void:
	add_to_group(&"blast_forest")
	# The player updates the orbit camera during _process. Compact batches
	# afterwards so even a camera mode switch uses the current frame's view.
	process_priority = 1
	add_child(_flower_pickup)
	# Initialise WorldGen's lazily-built noises on the main thread before any
	# worker thread samples them.
	WorldGen.get_height(0.0, 0.0)
	WorldGen.get_moisture(0.0, 0.0)
	_grove_noise = _make_noise(11, 0.0045, 3)
	_thicket_noise = _make_noise(15, 0.066, 2)
	_flower_noise = _make_noise(12, 0.035, 3)
	_flower_species_noise = _make_noise(13, 0.012, 2)
	_rock_noise = _make_noise(14, 0.02, 3)

	_library = VegetationLibrary.new()
	_library.start_generation()
	for rock_name: String in _library.rocks:
		var rock: Dictionary = _library.rocks[rock_name]
		_rock_info[rock_name] = {"radius": rock["radius"], "height": rock["height"]}
		if rock_name in LARGE_ROCKS:
			_rock_shapes[rock_name] = (rock["mesh"] as Mesh).create_convex_shape(true, true)

	var world := get_node_or_null(world_path)
	if world == null:
		push_warning("Vegetation: world_path does not point to a node; nothing will be scattered.")
		return
	_terrain = world.get_node_or_null("Terrain") as TerrainStreamer
	world.chunk_loaded.connect(_on_chunk_loaded)
	world.chunk_unloaded.connect(_on_chunk_unloaded)
	if world.has_signal("ground_cleared"):
		world.ground_cleared.connect(clear_clumps)


func _exit_tree() -> void:
	_distant.stop()
	_shrubs.stop()
	for coord: Vector2i in _chunks:
		var chunk: Dictionary = _chunks[coord]
		if chunk["state"] == "computing" or chunk["state"] == "cancelled":
			WorkerThreadPool.wait_for_task_completion(chunk["task"])
	if _library:
		_library.wait_for_generation()


func _on_chunk_loaded(coord: Vector2i, chunk_root: Node3D) -> void:
	_roots[coord] = chunk_root
	if _chunks.has(coord) and _chunks[coord]["state"] == "cancelled":
		# Reloaded while its old job is still running: reuse that job.
		_chunks[coord]["root"] = chunk_root
		_chunks[coord]["state"] = "computing"
		return
	_chunks[coord] = {"root": chunk_root, "state": "queued", "task": -1, "result": {}}
	_queue.append(coord)


func _on_chunk_unloaded(coord: Vector2i) -> void:
	_roots.erase(coord)
	_forest_batches.erase(coord)
	_batch_range_squared.erase(coord)
	if not _chunks.has(coord):
		return
	var chunk: Dictionary = _chunks[coord]
	if chunk["state"] == "computing":
		# Let the job finish; its result is dropped in _collect_finished_jobs.
		chunk["state"] = "cancelled"
		return
	_chunks.erase(coord)
	_queue.erase(coord)
	_build_queue.erase(coord)


## Record excavated footprints on the main thread. Worker jobs may already
## have rolled the original placements, so apply cuts again at upload time.
func clear_clumps(point: Vector3, radius: float) -> void:
	var center := Vector2(point.x, point.z)
	var margin := Vector3(radius, 0, radius)
	var first := WorldGen.chunk_coord_for(point - margin)
	var last := WorldGen.chunk_coord_for(point + margin)
	var tiles := {}
	for z in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var coord := Vector2i(x, z)
			var marks: Dictionary = _clearings.get_or_add(coord, {})
			if marks.get(center, 0.0) >= radius:
				continue
			marks[center] = radius
			tiles[FoliageTiles.tile_for(WorldGen.chunk_origin(coord))] = true
			if _roots.has(coord):
				for child in _roots[coord].get_children():
					_clear_item(child, center, radius)
	for tile: Vector2i in tiles:
		var shrubs: Node3D = _shrubs._tiles.get(tile, _shrubs._spares.get(tile))
		if shrubs:
			for batch in shrubs.get_children():
				_clear_item(batch, center, radius)


func _apply_clearings(node: Node, coord: Vector2i) -> void:
	if _clearings.has(coord):
		for center: Vector2 in _clearings[coord]:
			_clear_item(node, center, _clearings[coord][center])


func _clear_item(node: Node, center: Vector2, radius: float) -> void:
	if not node is Node3D:
		return
	var offset := center - Vector2(node.global_position.x, node.global_position.z)
	var limit := radius * radius
	if node is ForestBatch:
		# Use stable root indices even if the visible prefix was reordered.
		for i in node._roots.size():
			var p: Vector3 = node._roots[i]
			if offset.distance_squared_to(Vector2(p.x, p.z)) < limit:
				node.hide_tree(i)
	elif node.has_meta("flower_buffer"):
		var buffer: PackedFloat32Array = node.get_meta("flower_buffer")
		for i in range(node.multimesh.visible_instance_count - 1, -1, -1):
			var p := FlowerPickup._origin(buffer, i, 12)
			if offset.distance_squared_to(Vector2(p.x, p.z)) < limit:
				_flower_pickup._remove(node, i)
				if _flower_pickup._target == node:
					_flower_pickup._target = null
					_flower_pickup.hide()
	elif node.has_meta("rock_roots"):
		var roots: PackedVector3Array = node.get_meta("rock_roots")
		for i in roots.size():
			if offset.distance_squared_to(Vector2(roots[i].x, roots[i].z)) < limit:
				_hide_tree(node, {"index": i, "position": roots[i] + CHUNK_CENTER})
	elif node.name == &"VegetationCollision":
		for shape: CollisionShape3D in node.get_children():
			var p := shape.position
			if shape.disabled or offset.distance_squared_to(Vector2(p.x, p.z)) >= limit:
				continue
			shape.disabled = true
			shape.hide()
			if shape.shape is CylinderShape3D:
				var base := shape.global_position - Vector3.UP * (shape.shape as CylinderShape3D).height * .5
				if not _distant._removed.get(FoliageTiles.tile_for(base), []).has(base):
					_distant.remove_tree(base)
	elif node is FellingTree and offset.length_squared() < limit:
		_cuts.erase(node.global_position)
		node.queue_free()


func _process(_delta: float) -> void:
	if not _library.is_ready(int(build_budget_ms * 1000.0)):
		return
	if _plant_info.is_empty():
		_snapshot_plant_info()
	var camera := get_viewport().get_camera_3d()
	if camera and _terrain:
		var center := FoliageTiles.tile_for(camera.global_position)
		if center != _shrubs._center or _tree_seed != WorldGen.world_seed:
			_focus_tree_tiles(center)
		_distant.update(self, _terrain, camera.global_position, _shared_trees,
			TREE_FAR_END - TREE_LOD_BAND, TREE_FAR_END)
		_shrubs.stream(self, _terrain, camera.global_position, BUSH_FAR_END, _scatter_shrub_tile, _make_shrub_tile)
	if camera and camera.global_position.distance_squared_to(_forest_camera) >= ForestBatch.STEP ** 2:
		_update_forest(camera.global_position)
	_collect_finished_jobs()
	_start_jobs()
	_build_within_budget()


func _update_forest(camera: Vector3) -> void:
	_forest_camera = camera
	for tile: Node3D in _shrubs._tiles.values():
		for batch: ForestBatch in tile.get_children():
			batch.update_focus(camera)
	for coord: Vector2i in _forest_batches:
		var centre := WorldGen.chunk_origin(coord) + CHUNK_CENTER
		var distance := Vector2(centre.x - camera.x, centre.z - camera.z)
		# Skip whole chunks beyond the outermost fade plus a half diagonal.
		if distance.length_squared() <= _batch_range_squared[coord]:
			for batch: ForestBatch in _forest_batches[coord]:
				batch.update_focus(camera)


func _snapshot_plant_info() -> void:
	for plants: Dictionary in [_library.trees, _library.bushes]:
		for plant_name: String in plants:
			var plant: Dictionary = plants[plant_name]
			_plant_info[plant_name] = {
				"height": plant["height"], "trunk_radius": plant["trunk_radius"],
				"near": plant["near"].get_aabb(), "far": plant["far"].get_aabb(),
				"woods_near": plant["woods_near"].get_aabb(), "woods_far": plant["woods_far"].get_aabb(),
			}


func _start_jobs() -> void:
	var running := 0
	for coord: Vector2i in _chunks:
		if _chunks[coord]["state"] == "computing" or _chunks[coord]["state"] == "cancelled":
			running += 1
	while running < max_parallel_jobs and not _queue.is_empty():
		var coord: Vector2i = _queue.pop_front()
		var chunk: Dictionary = _chunks[coord]
		chunk["state"] = "computing"
		# The worker writes only into its own holder, never into shared state.
		var holder := {}
		chunk["result"] = holder
		chunk["task"] = WorkerThreadPool.add_task(_compute_chunk.bind(coord, holder), false, "Vegetation chunk")
		running += 1


func _collect_finished_jobs() -> void:
	var finished: Array[Vector2i] = []
	for coord: Vector2i in _chunks:
		var chunk: Dictionary = _chunks[coord]
		if (chunk["state"] == "computing" or chunk["state"] == "cancelled") and WorkerThreadPool.is_task_completed(chunk["task"]):
			finished.append(coord)
	for coord in finished:
		var chunk: Dictionary = _chunks[coord]
		WorkerThreadPool.wait_for_task_completion(chunk["task"])
		if chunk["state"] == "cancelled":
			_chunks.erase(coord)
			continue
		if chunk.result.has("ruin"):
			ForestRuin.new().place(chunk.root, chunk.result.ruin, _loot.get_or_add(coord, {}))
		chunk["state"] = "building"
		_build_queue.append(coord)


## Creates the nodes for queued chunk results, one batch item at a time,
## until the frame budget is used up.
func _build_within_budget() -> void:
	var start_usec := Time.get_ticks_usec()
	var budget_usec := int(build_budget_ms * 1000.0)
	while not _build_queue.is_empty():
		var coord: Vector2i = _build_queue[0]
		var chunk: Dictionary = _chunks.get(coord, {})
		var root: Node3D = chunk.get("root")
		if chunk.is_empty() or not is_instance_valid(root):
			_build_queue.pop_front()
			_chunks.erase(coord)
			continue
		var pending: Array = chunk["result"]["items"]
		if pending.is_empty():
			_build_queue.pop_front()
			_chunks.erase(coord)
			continue
		var item: Dictionary = pending.pop_back()
		_build_item(root, item)
		if Time.get_ticks_usec() - start_usec > budget_usec:
			return


# --- Worker thread: placement -------------------------------------------------

## Runs on a worker thread. Writes holder["items"] = [...] where each item
## describes one MultiMesh (or the collision body) to create.
func _compute_chunk(coord: Vector2i, holder: Dictionary) -> void:
	var origin := WorldGen.chunk_origin(coord)
	var items: Array = []
	var collision_shapes: Array = []

	var trees := _shared_trees(coord, origin)
	var bushes := _place_bushes(coord, origin, trees)
	var flowers := _place_flowers(coord, origin)
	var plants := _place_forest_plants(coord, origin, trees)
	var rocks := _place_rocks(coord, origin)
	var ruin := RuinSites.site(coord)
	if not ruin.is_empty():
		var center: Vector2 = ruin.center - Vector2(origin.x, origin.z)
		_clear_court(rocks, center, RuinSites.RADIUS)
		_clear_court(flowers, center, 7.0)
		_clear_court(plants, center, 7.0)
		holder["ruin"] = ruin

	var cave := CaveSites.site(coord)
	if not cave.is_empty():
		for batches in [rocks, flowers, plants]:
			_clear_mouth(batches, cave.center - Vector2(origin.x, origin.z))

	if WorldGen.atlas and WorldGen.atlas.roads.intersects_chunk(coord):
		_clear_road(rocks, origin, 2.2)
		_clear_road(flowers, origin, 0.15)
		_clear_road(plants, origin, 0.42)

	var forest := DistantTrees.forest_chunk(origin)
	for variant: Dictionary in TreeSpecies.TREE_VARIANTS:
		var name: String = variant["name"]
		var transforms: Array = trees.get(name, [])
		if transforms.is_empty():
			continue
		_add_plant_batches(items, "tree", name, transforms, forest)
		var info: Dictionary = _plant_info[name]
		for index in transforms.size():
			var transform: Transform3D = transforms[index]
			var scale := transform.basis.get_scale().x
			collision_shapes.append({"type": "trunk", "species": name, "forest": forest,
				"index": index, "placement": transform, "radius": info["trunk_radius"] * scale * 1.05,
				"height": minf(info["height"] * 0.35, 5.0) * scale, "position": transform.origin})
	for variant: Dictionary in TreeSpecies.BUSH_VARIANTS:
		var name: String = variant["name"]
		var transforms: Array = bushes.get(name, [])
		if transforms.is_empty():
			continue
		_add_plant_batches(items, "bush", name, transforms, forest)
	for flower_name: String in FloraGenerator.SPECIES:
		var transforms: Array = flowers.get(flower_name, [])
		if transforms.is_empty():
			continue
		items.append({"kind": "flower", "name": flower_name, "buffer": _transforms_to_buffer(transforms), "count": transforms.size()})
	# ForestBatch submits only nearby roots, one draw per species.
	for plant: String in plants:
		var transforms: Array = plants[plant]
		items.append({"kind": "forest_plant", "name": plant, "forest": true,
			"buffer": _transforms_to_buffer(transforms), "count": transforms.size()})
	for rock_name: String in rocks:
		var transforms: Array = rocks[rock_name]
		if transforms.is_empty():
			continue
		items.append({"kind": "rock", "name": rock_name, "buffer": _transforms_to_buffer(transforms), "count": transforms.size()})
		if rock_name in LARGE_ROCKS:
			var radius: float = _rock_info[rock_name]["radius"]
			for index in transforms.size():
				var transform: Transform3D = transforms[index]
				if radius * transform.basis.get_scale().x >= LARGE_ROCK_RADIUS:
					collision_shapes.append({"type": "rock", "name": rock_name, "transform": transform,
							"index": index, "position": transform.origin})
	if not collision_shapes.is_empty():
		items.append({"kind": "collision", "shapes": collision_shapes})
	holder["items"] = items


## Godot measures visibility to the batch AABB centre. The shader measures
## to each plant's roots. Their distance difference is bounded by the most
## distant root, including vertical separation on hills. Compute this once
## per LOD on the worker, with a small allowance for float rounding.
func _add_plant_batches(items: Array, kind: String, plant: String, transforms: Array, forest: bool) -> void:
	var buffer := _transforms_to_buffer(transforms)
	for lod: String in ["near", "far"]:
		# Keep the original grove mesh close up. Its distant LOD can share
		# the trimmed leaf margins and branches of the woodland variant.
		var mesh_key := "woods_" + lod if forest or lod == "far" else lod
		var mesh_bounds: AABB = _plant_info[plant][mesh_key]
		var bounds := AABB()
		for t: Transform3D in transforms:
			var box := t * mesh_bounds
			bounds = bounds.merge(box) if bounds.has_volume() else box
		var center := bounds.get_center()
		var reach := 0.0
		for t: Transform3D in transforms:
			reach = maxf(reach, center.distance_to(t.origin))
		items.append({"kind": kind, "name": plant, "lod": lod, "mesh_key": mesh_key, "buffer": buffer,
			"count": transforms.size(), "reach": reach + 0.1, "forest": forest})


## Each scatter pass has its own terrain cache. The lowest footprint
## elevation keeps trunk roots and sunken rocks clear of wet sand.
class ScatterGround extends WorldGen.HeightSampler:
	var _basins: Array[Dictionary]

	func _init(origin: Vector3) -> void:
		_basins = WorldGen.lakes_in_rect(Rect2(Vector2(origin.x, origin.z), Vector2.ONE * WorldGen.CHUNK_SIZE))

	func shore(x: float, z: float) -> float:
		if _basins.is_empty():
			return WorldGen.SEA_LEVEL + TerrainSurface.OCEAN_SAND.x
		var level := TerrainSurface.water_plane(x, z, _basins)
		return level + (TerrainSurface.LAKE_SAND.x if level > WorldGen.SEA_LEVEL else TerrainSurface.OCEAN_SAND.x)

	func lowest(x: float, z: float, radius: float, height: float) -> float:
		for offset in [Vector2(radius, 0), Vector2(-radius, 0), Vector2(0, radius), Vector2(0, -radius)]:
			height = minf(height, get_height(x + offset.x, z + offset.y))
		return height


## Retain the overlap across adjacent views. Workers that already hold a
## reference to a retired tile can finish without repopulating this table.
func _focus_tree_tiles(center: Vector2i) -> void:
	var radius := ceili(BUSH_FAR_END / FoliageTiles.TILE_SIZE)
	var next: Dictionary[Vector2i, Dictionary] = {}
	_tree_mutex.lock()
	if _tree_seed != WorldGen.world_seed:
		_tree_seed = WorldGen.world_seed
		_tree_tiles.clear()
	for y in range(-radius, radius + 1):
		for x in range(-radius, radius + 1):
			var key := center + Vector2i(x, y)
			next[key] = _tree_tiles.get(key, {})
	_tree_tiles = next
	_tree_mutex.unlock()


## Share immutable placements only. Chopping changes the live batches,
## never the seeded roots used for collisions and shrub exclusion.
func _shared_trees(coord: Vector2i, origin: Vector3) -> Dictionary:
	var key := FoliageTiles.tile_for(origin)
	_tree_mutex.lock()
	var tile: Variant = _tree_tiles.get(key)
	var cached: Variant = tile.get(coord) if tile != null else null
	_tree_mutex.unlock()
	if cached != null:
		return cached
	# Don't serialize scatter jobs. Simultaneous misses produce identical data.
	var trees := _place_trees(coord, origin)
	if tile != null:
		_tree_mutex.lock()
		tile[coord] = trees
		_tree_mutex.unlock()
	return trees


func _place_trees(coord: Vector2i, origin: Vector3) -> Dictionary:
	var sampler := ScatterGround.new(origin)
	var forest := ForestTreeScatter.new(coord)
	var rng := RandomNumberGenerator.new()
	rng.seed = WorldGen.chunk_seed(coord, SALT_TREES)
	var result: Dictionary = {}
	var placed: Array[Vector3] = []
	var cell_size := 16.0
	var cells := int(WorldGen.CHUNK_SIZE / cell_size)
	for cell_z in cells:
		for cell_x in cells:
			var local := Vector3((cell_x + rng.randf()) * cell_size, 0.0, (cell_z + rng.randf()) * cell_size)
			var world_x := origin.x + local.x
			var world_z := origin.z + local.z
			var grove := _grove_noise.get_noise_2d(world_x, world_z)
			# Open meadow almost everywhere; groves where the noise peaks.
			var grove_factor := smoothstep(0.15, 0.45, grove)
			var probability := 0.025 + grove_factor * 0.8
			var roll := rng.randf()
			var cluster_size := 1 + int(grove_factor * rng.randf_range(1.0, 5.0))
			var species_roll := rng.randf()
			if roll > probability:
				continue
			for tree_index in cluster_size:
				var offset := Vector3.ZERO
				if tree_index > 0:
					var angle := rng.randf() * TAU
					offset = Vector3(cos(angle), 0.0, sin(angle)) * rng.randf_range(4.0, 9.0)
				var position := local + offset
				if position.x < 0.0 or position.z < 0.0 or position.x >= WorldGen.CHUNK_SIZE or position.z >= WorldGen.CHUNK_SIZE:
					continue
				if not _has_clearance(placed, position, 4.5):
					continue
				var tree_world_x := origin.x + position.x
				var tree_world_z := origin.z + position.z
				if sampler.get_normal(tree_world_x, tree_world_z).y < cos(deg_to_rad(28.0)):
					continue
				var height := sampler.get_height(tree_world_x, tree_world_z)
				var region := WorldGen.atlas.regions.region_at(tree_world_x, tree_world_z) if WorldGen.atlas else &""
				var variant_name := _pick_tree_variant(tree_world_x, tree_world_z, fposmod(species_roll + tree_index * 0.37, 1.0), rng, height, region)
				var info: Dictionary = _plant_info[variant_name]
				var scale := rng.randf_range(0.82, 1.18)
				if WorldGen.atlas:
					scale *= AtlasCover.tree_scale(region, tree_world_x, tree_world_z, height)
				position.y = sampler.lowest(tree_world_x, tree_world_z, info["trunk_radius"] * scale * 1.5, height) - 0.05
				var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * scale)
				placed.append(position)
				# Filter after all random draws to keep neighbouring meadow groves stable.
				if scale == 0.0 or position.y < sampler.shore(tree_world_x, tree_world_z) + 0.35:
					continue
				if not forest.accepts_meadow_tree(Vector2(position.x, position.z), Vector2(tree_world_x, tree_world_z)):
					continue
				if not result.has(variant_name):
					result[variant_name] = []
				result[variant_name].append(Transform3D(basis, position))
	# Mature overlapping crowns with occasional smaller, younger trees.
	rng.seed = WorldGen.chunk_seed(coord, SALT_FOREST_TREES)
	for site in forest.sites():
		var x := origin.x + site.x
		var z := origin.z + site.y
		var region := WorldGen.atlas.regions.region_at(x, z) if WorldGen.atlas else &""
		var variant_name := _pick_tree_variant(x, z, rng.randf(), rng, -INF, region)
		var scale := rng.randf_range(1.08, 1.6) if rng.randf() > 0.12 else rng.randf_range(0.76, 1.08)
		var yaw := rng.randf() * TAU
		var height := sampler.get_height(x, z)
		if WorldGen.atlas:
			scale *= AtlasCover.tree_scale(region, x, z, height)
			if scale == 0.0:
				continue
		var basis := Basis(Vector3.UP, yaw).scaled(Vector3.ONE * scale)
		var bank := sampler.shore(x, z) + 0.35
		if height < bank or sampler.get_normal(x, z).y < cos(deg_to_rad(39.0)):
			continue
		var radius: float = _plant_info[variant_name]["trunk_radius"] * scale
		var position := Vector3(site.x, sampler.lowest(x, z, radius * 1.5, height) - 0.05, site.y)
		if position.y < bank:
			continue
		if not result.has(variant_name):
			result[variant_name] = []
		result[variant_name].append(Transform3D(basis, position))
	# Distant tree impostors share this pass. Filter after all random draws
	# so the clearing remains identical across LOD and streaming boundaries.
	var ruin := RuinSites.site(coord)
	if not ruin.is_empty():
		_clear_court(result, ruin.center - Vector2(origin.x, origin.z), RuinSites.RADIUS)
	var cave := CaveSites.site(coord)
	if not cave.is_empty():
		_clear_mouth(result, cave.center - Vector2(origin.x, origin.z))
	if WorldGen.atlas and WorldGen.atlas.roads.intersects_chunk(coord):
		_clear_road(result, origin, 1.2)
	return result


static func _clear_road(batches: Dictionary, origin: Vector3, margin: float) -> void:
	var roads := WorldGen.atlas.roads
	for key in batches.keys():
		var kept: Array = []
		var reach: float = AtlasCover.LOW_REACH.get(key, 0.0)
		for t: Transform3D in batches[key]:
			var p := origin + t.origin
			# Allow branch tips along the outer half metre of the verge.
			var clearance := margin
			if reach > 0.0:
				var scale := t.basis.x.length()
				clearance = maxf(margin, scale * reach - minf(scale, 0.5))
			if not roads.reserved(Vector2(p.x, p.z), clearance):
				kept.append(t)
		if kept.is_empty():
			batches.erase(key)
		else:
			batches[key] = kept


static func _clear_mouth(batches: Dictionary, center: Vector2) -> void:
	for key in batches.keys():
		var kept: Array = batches[key].filter(func(t: Transform3D) -> bool:
			return not CaveSites.reserved(Vector2(t.origin.x, t.origin.z) - center))
		if kept.is_empty():
			batches.erase(key)
		else:
			batches[key] = kept


static func _clear_court(batches: Dictionary, center: Vector2, radius: float) -> void:
	for key in batches.keys():
		var kept: Array = []
		for t: Transform3D in batches[key]:
			var point := Vector2(t.origin.x, t.origin.z)
			if point.distance_squared_to(center) >= radius * radius:
				kept.append(t)
		if kept.is_empty():
			batches.erase(key)
		else:
			batches[key] = kept


## Moisture picks the species mix: birch in damp ground, oak on dry, ash in
## between; the odd spruce on higher ground outside the forest.
func _pick_tree_variant(world_x: float, world_z: float, roll: float, rng: RandomNumberGenerator,
		meadow_height := -INF, region := &"") -> String:
	var species := AtlasCover.species(region, roll) if WorldGen.atlas else ""
	var spruce_chance := 0.0
	if meadow_height != -INF and not WorldGen.atlas:
		spruce_chance = 0.06 + clampf((meadow_height - 6.0) / 20.0, 0.0, 0.3)
	if roll < spruce_chance:
		species = "spruce"
	elif species.is_empty():
		var moisture := WorldGen.get_moisture(world_x, world_z)
		var remaining := (roll - spruce_chance) / (1.0 - spruce_chance)
		var birch_share := lerpf(0.1, 0.55, moisture)
		var oak_share := lerpf(0.55, 0.15, moisture)
		if remaining < birch_share:
			species = "birch"
		elif remaining < birch_share + oak_share:
			species = "oak"
		else:
			species = "ash"
	var candidates: Array[String] = []
	for variant: Dictionary in TreeSpecies.TREE_VARIANTS:
		if (variant["name"] as String).begins_with(species):
			candidates.append(variant["name"])
	return candidates[rng.randi_range(0, candidates.size() - 1)]


func _place_bushes(coord: Vector2i, origin: Vector3, trees: Dictionary) -> Dictionary:
	var sampler := ScatterGround.new(origin)
	var rng := RandomNumberGenerator.new()
	rng.seed = WorldGen.chunk_seed(coord, SALT_BUSHES)
	var result: Dictionary = {}
	var positions: Array[Vector3] = []
	# Undergrowth around trees.
	for tree_name: String in trees:
		for transform: Transform3D in trees[tree_name]:
			var root := origin + transform.origin
			if WorldGen.get_forest_weight(root.x, root.z) > 0.1:
				continue
			var count := rng.randi_range(0, 3)
			for bush_index in count:
				var angle := rng.randf() * TAU
				var distance := rng.randf_range(2.5, 7.0)
				positions.append(transform.origin + Vector3(cos(angle), 0.0, sin(angle)) * distance)
	# Scattered shrubs in the open, a bit more where it is damp.
	for candidate in 6:
		var local := Vector3(rng.randf() * WorldGen.CHUNK_SIZE, 0.0, rng.randf() * WorldGen.CHUNK_SIZE)
		var moisture := WorldGen.get_moisture(origin.x + local.x, origin.z + local.z)
		if rng.randf() < 0.12 + moisture * 0.25:
			positions.append(local)
	var placed: Array[Vector3] = []
	for position in positions:
		if position.x < 0.0 or position.z < 0.0 or position.x >= WorldGen.CHUNK_SIZE or position.z >= WorldGen.CHUNK_SIZE:
			continue
		if not _has_clearance(placed, position, 1.8):
			continue
		var world_x := origin.x + position.x
		var world_z := origin.z + position.z
		if WorldGen.get_forest_weight(world_x, world_z) > 0.1:
			continue
		var normal := sampler.get_normal(world_x, world_z)
		if rad_to_deg(acos(clampf(normal.y, -1.0, 1.0))) > 35.0:
			continue
		var variant_name: String = TreeSpecies.BUSH_VARIANTS[rng.randi_range(0, TreeSpecies.BUSH_VARIANTS.size() - 1)].name
		var scale := rng.randf_range(0.75, 1.3)
		if WorldGen.atlas:
			var region := WorldGen.atlas.regions.region_at(world_x, world_z)
			scale *= AtlasCover.shrub_scale(region)
			if scale == 0.0:
				continue
			if region == &"islet5":
				variant_name = "hazel_a"
		var up := Vector3.UP.lerp(normal, 0.4).normalized()
		var basis := _basis_with_up(up, rng.randf() * TAU).scaled(Vector3.ONE * scale)
		position.y = sampler.get_height(world_x, world_z) - 0.05
		if WorldGen.atlas and AtlasCover.above_snow(position.y):
			continue
		placed.append(position)
		if position.y < sampler.shore(world_x, world_z) + 0.2:
			continue
		if not result.has(variant_name):
			result[variant_name] = []
		result[variant_name].append(Transform3D(basis, position))
	# A separate jittered lattice avoids per-tree clusters and a quadratic
	# spacing search under the dense canopy. Noise leaves gaps between thickets.
	rng.seed = WorldGen.chunk_seed(coord, SALT_THICKETS)
	var occupied := _trunk_mask(trees, 1.15)
	const CELLS := 24
	const STEP := WorldGen.CHUNK_SIZE / CELLS
	for z in CELLS:
		for x in CELLS:
			var local := Vector3((x + rng.randf_range(0.18, 0.82)) * STEP, 0.0, (z + rng.randf_range(0.18, 0.82)) * STEP)
			var world := origin + local
			var canopy := WorldGen.get_canopy(world.x, world.z)
			if canopy <= 0.1 or occupied.has(Vector2i(int(local.x), int(local.z))):
				continue
			var moisture := WorldGen.get_moisture(world.x, world.z)
			var thicket := smoothstep(-0.2, 0.3, _thicket_noise.get_noise_2d(world.x, world.z))
			# Light along glade and woodland edges favours taller, denser shrubs.
			var light := 1.0 - canopy
			var density := (0.085 + 0.57 * thicket) * (0.75 + 0.5 * moisture)
			if rng.randf() > density * smoothstep(0.1, 0.7, canopy) * (1.0 + light):
				continue
			var normal := sampler.get_normal(world.x, world.z)
			if normal.y < 0.82:
				continue
			var hazel := rng.randf() < 0.18 + 0.12 * moisture + 0.2 * light
			var species := "hazel_a" if hazel else ("shrub_a" if rng.randf() < 0.5 else "shrub_b")
			var scale := rng.randf_range(0.53, 1.01) + light * 0.25
			if WorldGen.atlas:
				var region := WorldGen.atlas.regions.region_at(world.x, world.z)
				scale *= AtlasCover.shrub_scale(region)
				if scale == 0.0:
					continue
				if region == &"islet5":
					species = "hazel_a"
			var up := Vector3.UP.lerp(normal, 0.4).normalized()
			local.y = sampler.get_height(world.x, world.z) - 0.04
			if WorldGen.atlas and AtlasCover.above_snow(local.y):
				continue
			var basis := _basis_with_up(up, rng.randf() * TAU).scaled(Vector3.ONE * scale)
			if local.y < sampler.shore(world.x, world.z) + 0.2:
				continue
			result.get_or_add(species, []).append(Transform3D(basis, local))
	# Apply the same exclusions to both detailed and distant batches.
	var ruin := RuinSites.site(coord)
	if not ruin.is_empty():
		_clear_court(result, ruin.center - Vector2(origin.x, origin.z), 9.5)
	var cave := CaveSites.site(coord)
	if not cave.is_empty():
		_clear_mouth(result, cave.center - Vector2(origin.x, origin.z))
	if WorldGen.atlas and WorldGen.atlas.roads.intersects_chunk(coord):
		_clear_road(result, origin, 0.8)
	return result


## Only meadow shrubs outlive their content chunk. Reuse the same seeded
## placements, grouped into a single shadowless far draw per variant per tile.
func _scatter_shrub_tile(tile: Vector2i, result: Dictionary) -> void:
	var base := tile * FoliageTiles.TILE_CHUNKS
	var centre := WorldGen.chunk_origin(base) + CHUNK_CENTER * FoliageTiles.TILE_CHUNKS
	var grouped := {}
	for z in FoliageTiles.TILE_CHUNKS:
		for x in FoliageTiles.TILE_CHUNKS:
			var coord := base + Vector2i(x, z)
			var origin := WorldGen.chunk_origin(coord)
			if DistantTrees.forest_chunk(origin):
				continue
			var bushes := _place_bushes(coord, origin, _shared_trees(coord, origin))
			for species: String in bushes:
				var transforms: Array = grouped.get_or_add(species, [])
				for bush: Transform3D in bushes[species]:
					transforms.append(bush.translated(origin - centre))
	for species: String in grouped:
		result[species] = _transforms_to_buffer(grouped[species], Vector3.ZERO)


func _make_shrub_tile(tile: Vector2i, result: Dictionary) -> Node3D:
	var root := Node3D.new()
	var fade := Vector4(BUSH_TILE_START - BUSH_LOD_BAND, BUSH_TILE_START, BUSH_FAR_END - 40.0, BUSH_FAR_END)
	for species: String in result:
		var buffer: PackedFloat32Array = result[species]
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = _library.bushes[species].woods_far
		batch.instance_count = buffer.size() / ForestBatch.STRIDE
		batch.buffer = buffer
		var view := ForestBatch.new()
		view.name = species
		view.multimesh = batch
		view.position = CHUNK_CENTER * FoliageTiles.TILE_CHUNKS
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		view.set_instance_shader_parameter("lod_fade_range", fade)
		view.prepare(buffer, fade, FoliageTiles.TILE_SIZE)
		root.add_child(view)
		if _forest_camera.is_finite():
			view.ready.connect(view.update_focus.bind(_forest_camera), CONNECT_ONE_SHOT)
	if not _clearings.is_empty():
		root.ready.connect(_clear_shrub_tile.bind(root, tile), CONNECT_ONE_SHOT)
	return root


func _clear_shrub_tile(root: Node3D, tile: Vector2i) -> void:
	for z in FoliageTiles.TILE_CHUNKS:
		for x in FoliageTiles.TILE_CHUNKS:
			var coord := tile * FoliageTiles.TILE_CHUNKS + Vector2i(x, z)
			for batch in root.get_children():
				_apply_clearings(batch, coord)


## Mark metre squares touched by each trunk, so each plant needs one lookup.
func _trunk_mask(trees: Dictionary, radius: float) -> Dictionary:
	var occupied := {}
	for species: String in trees:
		for tree: Transform3D in trees[species]:
			var root := tree.origin
			for z in range(floori(root.z - radius), floori(root.z + radius) + 1):
				for x in range(floori(root.x - radius), floori(root.x + radius) + 1):
					occupied[Vector2i(x, z)] = true
	return occupied


## Sample the same alternating one-metre triangles as TerrainMesher. Low
## leaves otherwise float or disappear where the noise curves between vertices.
func _forest_ground(x: float, z: float, origin: Vector3, heights: PackedFloat32Array, sampler: ScatterGround) -> Plane:
	const ROW := int(WorldGen.CHUNK_SIZE) + 1
	# A jitter offset can round to the exact upper chunk boundary.
	var gx := mini(floori(x), ROW - 2)
	var gz := mini(floori(z), ROW - 2)
	var fx := x - gx
	var fz := z - gz
	var even := (gx + gz) % 2 == 0
	var right := fx + fz > 1.0 if even else fx > fz
	var bottom := right if even else not right
	var dx := -1 if right else 1
	var dz := -1 if bottom else 1
	gx += int(right)
	gz += int(bottom)
	# Dense colonies reuse most of the same terrain vertices.
	var i := gx + gz * ROW
	var j := i + dx
	var k := i + dz * ROW
	if heights[i] == INF:
		heights[i] = sampler.get_height(origin.x + gx, origin.z + gz)
	if heights[j] == INF:
		heights[j] = sampler.get_height(origin.x + gx + dx, origin.z + gz)
	if heights[k] == INF:
		heights[k] = sampler.get_height(origin.x + gx, origin.z + gz + dz)
	var h := heights[i]
	var slope_x := (heights[j] - h) * dx
	var slope_z := (heights[k] - h) * dz
	# Express the plane relative to this plant to retain precision far from spawn.
	return Plane(Vector3(-slope_x, 1.0, -slope_z).normalized(), Vector3(gx - x, h, gz - z))


func _place_forest_plants(coord: Vector2i, origin: Vector3, trees: Dictionary) -> Dictionary:
	var sampler := ScatterGround.new(origin)
	var rng := RandomNumberGenerator.new()
	rng.seed = WorldGen.chunk_seed(coord, SALT_FOREST_PLANTS)
	var result := {}
	var occupied := _trunk_mask(trees, 0.50)
	const SPECIES := ["fern", "wood_sorrel", "leaf_litter", "plantain", "bramble"]
	const STEP := 2.0
	const CELLS := int(WorldGen.CHUNK_SIZE / STEP)
	const ROW := int(WorldGen.CHUNK_SIZE) + 1
	var heights := PackedFloat32Array()
	heights.resize(ROW * ROW)
	heights.fill(INF)
	var glades := WorldGen.ClearingSampler.new()
	# A single location sample supports several layers. Independent patches
	# prevent straight borders between banks of ferns, sorrel and fallen leaves.
	for z in CELLS:
		for x in CELLS:
			var cell := Vector3(x * STEP, 0.0, z * STEP)
			var world := origin + cell + Vector3(STEP * 0.5, 0, STEP * 0.5)
			var canopy := WorldGen.get_forest_weight(world.x, world.z)
			if canopy <= 0.0:
				continue
			canopy *= 1.0 - glades.get_clearing_weight(world.x, world.z)
			if canopy <= 0.0:
				continue
			var moisture := WorldGen.get_moisture(world.x, world.z)
			var fern := smoothstep(-0.15, 0.31, _thicket_noise.get_noise_2d(world.x + 123.0, world.z))
			var sorrel := smoothstep(-0.13, 0.28, _thicket_noise.get_noise_2d(world.x, world.z + 217.0))
			var leaf := _thicket_noise.get_noise_2d(world.x - 86.0, world.z)
			# Bramble and plantain fill drier gaps between fern colonies.
			var densities := [
				0.32 + 0.5 * fern + 0.22 * moisture,
				0.09 + sorrel * 0.66,
				0.48 + 0.61 * leaf,
				0.86 - fern * 0.28 + leaf * 0.23,
				0.71 - sorrel * 0.33 - leaf * 0.4,
			]
			for layer in SPECIES.size():
				if rng.randf() >= densities[layer] * canopy:
					continue
				var local := cell + Vector3(rng.randf() * STEP, 0.0, rng.randf() * STEP)
				if occupied.has(Vector2i(int(local.x), int(local.z))):
					continue
				if WorldGen.atlas:
					var region := WorldGen.atlas.regions.region_at(origin.x + local.x, origin.z + local.z)
					if region in AtlasCover.BARE:
						continue
					if region in AtlasCover.CONIFERS and SPECIES[layer] in ["leaf_litter", "bramble"]:
						continue
				var plane := _forest_ground(local.x, local.z, origin, heights, sampler)
				if plane.normal.y < 0.8:
					continue
				local.y = plane.d / plane.normal.y
				if WorldGen.atlas and AtlasCover.above_snow(local.y):
					continue
				var species: String = SPECIES[layer]
				var scale := rng.randf_range(0.7, 1.46) if species == "plantain" else rng.randf_range(0.86, 1.52)
				var angle := rng.randf() * TAU
				if local.y < sampler.shore(origin.x + local.x, origin.z + local.z):
					continue
				var up := plane.normal
				if species == "fern":
					scale *= 1.06
					up = Vector3.UP.lerp(plane.normal, 0.6).normalized()
				var basis := _basis_with_up(up, angle).scaled(Vector3.ONE * scale)
				result.get_or_add(species, []).append(Transform3D(basis, local))
	return result


func _place_flowers(coord: Vector2i, origin: Vector3) -> Dictionary:
	var sampler := ScatterGround.new(origin)
	var rng := RandomNumberGenerator.new()
	rng.seed = WorldGen.chunk_seed(coord, SALT_FLOWERS)
	var species_names: Array = FloraGenerator.SPECIES.keys()
	var result: Dictionary = {}
	# One reachable patch in front of spawn without changing the scatter RNG.
	if coord == Vector2i.ZERO and not WorldGen.atlas:
		var spot := Vector3(1.1, sampler.get_height(1.1, 1.7), 1.7)
		result["campion"] = [Transform3D(_basis_with_up(sampler.get_normal(spot.x, spot.z), 0.0), spot)]
	var cell_size := 2.0
	var cells := int(WorldGen.CHUNK_SIZE / cell_size)
	for cell_z in cells:
		for cell_x in cells:
			var local := Vector3((cell_x + rng.randf()) * cell_size, 0.0, (cell_z + rng.randf()) * cell_size)
			var world_x := origin.x + local.x
			var world_z := origin.z + local.z
			# Consume the same four draws even for rejected candidates.
			var roll := rng.randf()
			var scale := rng.randf_range(0.8, 1.3)
			var angle := rng.randf() * TAU
			var species_jitter := rng.randf_range(-0.12, 0.12)
			# A thin sprinkle everywhere. Above that floor, moisture can
			# only reduce the drift probability.
			if roll > 0.025:
				var drift := smoothstep(-0.05, 0.4, _flower_noise.get_noise_2d(world_x, world_z))
				if roll > drift or roll > drift * lerpf(0.55, 1.0, WorldGen.get_moisture(world_x, world_z)):
					continue
			# Meadow flowers still flourish in glades. Only occasional
			# clumps survive in shade. Preserve all original RNG draws.
			var canopy := WorldGen.get_canopy(world_x, world_z)
			if roll > lerpf(1.0, 0.009, canopy):
				continue
			# Each drift is dominated by one species; edges mix.
			var species_value := (_flower_species_noise.get_noise_2d(world_x, world_z) + 1.0) * 0.5 + species_jitter
			var species_index := clampi(int(species_value * species_names.size() * 1.6 - species_names.size() * 0.3), 0, species_names.size() - 1)
			var species_name: String = species_names[species_index]
			if WorldGen.atlas:
				var region := WorldGen.atlas.regions.region_at(world_x, world_z)
				if region in AtlasCover.BARE:
					continue
				species_name = AtlasCover.flower(region, species_value, species_name)
			var position := Vector3(local.x, sampler.get_height(world_x, world_z), local.z)
			if WorldGen.atlas and AtlasCover.above_snow(position.y):
				continue
			if position.y < sampler.shore(world_x, world_z):
				continue
			var normal := sampler.get_normal(world_x, world_z)
			var basis := _basis_with_up(normal, angle).scaled(Vector3.ONE * scale)
			if not result.has(species_name):
				result[species_name] = []
			result[species_name].append(Transform3D(basis, position))
	return result


func _place_rocks(coord: Vector2i, origin: Vector3) -> Dictionary:
	var sampler := ScatterGround.new(origin)
	var rng := RandomNumberGenerator.new()
	rng.seed = WorldGen.chunk_seed(coord, SALT_ROCKS)
	var result: Dictionary = {}
	var cell_size := 8.0
	var cells := int(WorldGen.CHUNK_SIZE / cell_size)
	for cell_z in cells:
		for cell_x in cells:
			var local := Vector3((cell_x + rng.randf()) * cell_size, 0.0, (cell_z + rng.randf()) * cell_size)
			var world_x := origin.x + local.x
			var world_z := origin.z + local.z
			var cluster := smoothstep(0.1, 0.55, _rock_noise.get_noise_2d(world_x, world_z))
			var roll := rng.randf()
			var stones_around := rng.randi_range(1, 5)
			# Even the steepest exposed hillside cannot exceed this chance.
			var base_chance := 0.02 + cluster * 0.45
			if roll > base_chance + 0.18:
				continue
			var slope := rad_to_deg(acos(clampf(sampler.get_normal(world_x, world_z).y, -1.0, 1.0)))
			var height := sampler.get_height(world_x, world_z)
			var slope_factor := smoothstep(6.0, 25.0, slope)
			# Flat lowland meadows are nearly stone-free.
			var lowland_penalty := lerpf(0.35, 1.0, clampf(slope_factor + smoothstep(-6.0, 6.0, height), 0.0, 1.0))
			var probability := (base_chance + slope_factor * 0.18) * lowland_penalty
			if roll > probability:
				continue
			# A main rock (boulder when the cluster is strong) plus loose stones around it.
			var boulder := rng.randf() < 0.25 + cluster * 0.5
			var main_name: String = LARGE_ROCKS[rng.randi_range(0, LARGE_ROCKS.size() - 1)] if boulder else SMALL_ROCKS[rng.randi_range(0, 1)]
			var main_scale := rng.randf_range(0.45, 0.9) + (rng.randf() * rng.randf() * 1.6 if boulder else rng.randf() * 0.8)
			_add_rock(result, main_name, origin, local, main_scale, rng, sampler)
			var spread: float = _rock_info.get(main_name, {"radius": 1.0})["radius"] * main_scale + 0.8
			for stone_index in stones_around:
				var angle := rng.randf() * TAU
				var stone_local := local + Vector3(cos(angle), 0.0, sin(angle)) * spread * rng.randf_range(0.8, 2.2)
				if stone_local.x < 0.0 or stone_local.z < 0.0 or stone_local.x >= WorldGen.CHUNK_SIZE or stone_local.z >= WorldGen.CHUNK_SIZE:
					continue
				_add_rock(result, SMALL_ROCKS[rng.randi_range(0, 1)], origin, stone_local, rng.randf_range(0.4, 1.4), rng, sampler)
	# Reproduce nearby formations on either side of a seam. Each chunk
	# keeps only its own rocks, regardless of streaming order.
	var bounds := Rect2(Vector2(origin.x, origin.z), Vector2.ONE * WorldGen.CHUNK_SIZE).grow(6.0)
	for x in range(-1, 2):
		for z in range(-1, 2):
			for centre in WorldGen.get_clearings(coord + Vector2i(x, z)):
				if bounds.has_point(centre) and clearing_has_boulders(centre):
					_place_outcrop(result, origin, centre)
	return result


static func clearing_has_boulders(centre: Vector2) -> bool:
	return WorldGen.chunk_seed(Vector2i(centre.floor()), 422) % 100 < 43


## One prominent boulder, sometimes flanked by smaller broken shoulders
## and a fan of loose stones. Keep the whole formation in the open core.
func _place_outcrop(result: Dictionary, origin: Vector3, centre: Vector2) -> void:
	var sampler := ScatterGround.new(origin)
	var rng := RandomNumberGenerator.new()
	rng.seed = WorldGen.chunk_seed(Vector2i(centre.floor()), 431)
	var offset := Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.3, 1.5)
	var base := Vector3(centre.x, 0.0, centre.y) + Vector3(offset.x, 0.0, offset.y)
	var primary: String = ["rock_boulder_a", "rock_boulder_b", "rock_round"][rng.randi_range(0, 2)]
	var radius := rng.randf_range(1.35, 2.15)
	_add_rock(result, primary, origin, base - origin, radius / _rock_info.get(primary, {"radius": 1.0})["radius"], rng, sampler, true)
	# Work in world space so both sides of a seam sample identical normals.
	_fractures(result, origin, base, radius, rng.state, sampler)
	var axis := rng.randf() * TAU
	for index in rng.randi_range(0, 2):
		var shoulder: String = LARGE_ROCKS[rng.randi_range(0, LARGE_ROCKS.size() - 1)]
		var size := rng.randf_range(0.65, 1.1)
		var angle := axis + index * rng.randf_range(1.4, 3.2)
		var distance := (radius + size) * rng.randf_range(0.7, 1.04)
		var position := base + Vector3(cos(angle), 0.0, sin(angle)) * distance
		_add_rock(result, shoulder, origin, position - origin, size / _rock_info.get(shoulder, {"radius": 1.0})["radius"], rng, sampler, true)
	for index in rng.randi_range(3, 8):
		var angle := axis + rng.randf_range(-2.2, 0.5)
		var distance := radius + rng.randf_range(0.0, 1.9)
		var position := base + Vector3(cos(angle), 0.0, sin(angle)) * distance
		_add_rock(result, SMALL_ROCKS[rng.randi_range(0, 1)], origin, position - origin, rng.randf_range(0.4, 1.3), rng, sampler, true)


func _add_rock(result: Dictionary, rock_name: String, origin: Vector3, local: Vector3, scale: float,
		rng: RandomNumberGenerator, sampler: ScatterGround, outcrop := false) -> void:
	if not _rock_info.has(rock_name):
		return
	var info: Dictionary = _rock_info[rock_name]
	var world_x := origin.x + local.x
	var world_z := origin.z + local.z
	# Consume the same draws before filtering, including on adjacent chunks.
	var tilt := Vector3(rng.randf_range(-0.25, 0.25), 0.0, rng.randf_range(-0.25, 0.25))
	var yaw := rng.randf() * TAU
	var sink: float = info["height"] * scale * rng.randf_range(0.05, 0.3)
	var radius: float = info["radius"] * scale
	if outcrop:
		if local.x < 0.0 or local.z < 0.0 or local.x >= WorldGen.CHUNK_SIZE or local.z >= WorldGen.CHUNK_SIZE:
			return
	elif rock_name in LARGE_ROCKS:
		# Keep random meadow boulders out of trunks and unselected glades.
		if WorldGen.get_biome(world_x, world_z) == WorldGen.Biome.FOREST or WorldGen.get_clearing_weight(world_x, world_z) > 0.0:
			return
	var normal := sampler.get_normal(world_x, world_z)
	var up := (normal + tilt).normalized()
	var basis := _basis_with_up(up, yaw).scaled(Vector3.ONE * scale)
	var footprint := radius * 0.7
	# Meadow rocks sit on the lowest ground under the footprint. Outcrops
	# tilt into the hillside and stay exposed even on steeper slopes.
	var ground := sampler.get_height(world_x, world_z)
	if not outcrop:
		ground = sampler.lowest(world_x, world_z, footprint, ground)
	var position := Vector3(local.x, ground - sink, local.z)
	if position.y < sampler.shore(world_x, world_z):
		return
	if not result.has(rock_name):
		result[rock_name] = []
	result[rock_name].append(Transform3D(basis, position))
	if not outcrop and rock_name in LARGE_ROCKS and radius > 0.8:
		_fractures(result, origin, local + origin, radius, rng.state, sampler)


## Short runs of tilted ledges peel away from a boulder into fans of scree.
## Draw only from a local stream so adding chips cannot move later rocks.
func _fractures(result: Dictionary, origin: Vector3, base: Vector3, radius: float,
		rock_seed: int, sampler: ScatterGround) -> void:
	const FLAKE := "rock_stone_b"
	if not _rock_info.has(FLAKE):
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = rock_seed
	var angle := rng.randf() * TAU
	for fan in rng.randi_range(2, 3):
		angle += rng.randf_range(1.45, 2.65)
		var outward := Vector3(sin(angle), 0.0, cos(angle))
		var along := Vector3(outward.z, 0.0, -outward.x)
		var dip := rng.randf_range(0.09, 0.33)
		var depth := minf(radius * 0.26, 0.48)
		var edge := base + outward * radius * rng.randf_range(0.71, 0.97)
		for i in rng.randi_range(5, 8):
			var ledge := i < 3
			var distance := i * depth * 0.61 if ledge else rng.randf_range(0.52, 1.6)
			var offset := rng.randf_range(-0.16, 0.16) if ledge else rng.randf_range(-0.55, 0.55)
			var point := edge + outward * distance + along * offset
			var local := point - origin
			# Keep raised lips below the step height and width below the
			# collision threshold. The parent keeps its original convex hull.
			var size := depth * (1.0 - i * 0.16) if ledge else rng.randf_range(0.05, 0.19)
			var yaw := angle + (rng.randf_range(-0.22, 0.22) if ledge else rng.randf() * TAU)
			var width := rng.randf_range(0.63, 0.98)
			if local.x < 0 or local.z < 0 or local.x >= WorldGen.CHUNK_SIZE or local.z >= WorldGen.CHUNK_SIZE:
				continue
			var x := point.x
			var z := point.z
			local.y = sampler.get_height(x, z) - size * 0.07
			if local.y < sampler.shore(x, z):
				continue
			var up := (sampler.get_normal(x, z) + outward * dip).normalized()
			var scale: float = size / _rock_info[FLAKE].radius
			var basis := _basis_with_up(up, yaw).scaled_local(Vector3(1, 1.2, width) * scale)
			result.get_or_add(FLAKE, []).append(Transform3D(basis, local))


# --- Main thread: node creation -----------------------------------------------

func _build_item(root: Node3D, item: Dictionary) -> void:
	var kind: String = item["kind"]
	if kind == "collision":
		_build_collision(root, item["shapes"])
		return
	var mesh: Mesh
	var range_end := 0.0
	var cast_shadows := GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var plant_fade := Vector4.ZERO
	var forest: bool = item.get("forest", false)
	var caster: Mesh
	match kind:
		"tree":
			var tree: Dictionary = _library.trees[item["name"]]
			caster = tree.shadow
			mesh = tree[item.mesh_key]
			if forest:
				var fade := DistantTrees.FOREST_FADE
				plant_fade = _plant_fade_range(item["lod"], 28.0, fade.y - fade.x, fade.y)
			else:
				plant_fade = _plant_fade_range(item["lod"], TREE_LOD_DISTANCE, TREE_LOD_BAND, TREE_FAR_END)
		"bush":
			var bush: Dictionary = _library.bushes[item["name"]]
			caster = bush.shadow
			mesh = bush[item.mesh_key]
			if forest:
				plant_fade = _plant_fade_range(item["lod"], 18.0, 10.0, 136.0)
			else:
				plant_fade = _plant_fade_range(item["lod"], BUSH_LOD_DISTANCE, BUSH_LOD_BAND, BUSH_TILE_START)
		"flower":
			mesh = _library.flowers[item["name"]]
			range_end = FLOWER_END
			cast_shadows = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		"forest_plant":
			mesh = _library.forest_plants[item["name"]]
			# Per-root culling mirrors the shader range. The outer bound
			# includes a half chunk diagonal and margin for terrain relief.
			plant_fade.w = ForestFlora.DISTANCES[item["name"]]
			range_end = plant_fade.w + WorldGen.CHUNK_SIZE
			cast_shadows = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		"rock":
			mesh = _library.rocks[item["name"]]["mesh"]
			range_end = STONE_END if item["name"] in SMALL_ROCKS else BOULDER_END
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = item["count"]
	multimesh.buffer = item["buffer"]
	# Mixed chunks can have only a few trunks, but submitting a whole
	# grove past the forest edge still draws both LODs in each cascade.
	var instance := ForestBatch.new() if forest or caster else MultiMeshInstance3D.new()
	instance.name = "%s_%s" % [item["name"], item.get("lod", "")]
	instance.multimesh = multimesh
	instance.position = CHUNK_CENTER
	if instance is ForestBatch:
		instance.prepare(item["buffer"], plant_fade)
		cast_shadows = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if item.get("lod") == "far":
			var shadow_band := Vector2(46.0, 64.0) if kind == "tree" else Vector2(18.0, 30.0)
			instance.add_shadow(shadow_band, item["reach"], caster)
		var coord := WorldGen.chunk_coord_for(root.global_position)
		_forest_batches.get_or_add(coord, []).append(instance)
		var extent := plant_fade.w + WorldGen.CHUNK_SIZE
		_batch_range_squared[coord] = maxf(_batch_range_squared.get(coord, 0.0), extent * extent)
	if kind == "tree":
		for record: Dictionary in root.get_meta("promoted", []):
			if record.species == item.name:
				_hide_tree(instance, record)
	instance.cast_shadow = cast_shadows
	if kind == "tree" or kind == "bush":
		# Submit both LODs wherever even one plant can be in transition.
		var reach: float = item["reach"]
		instance.set_instance_shader_parameter("lod_fade_range", plant_fade)
		instance.visibility_range_begin = maxf(0.0, plant_fade.x - reach)
		instance.visibility_range_end = plant_fade.w + reach
	elif kind == "forest_plant" or kind == "flower":
		instance.visibility_range_end = range_end
	else:
		# Rocks use a batch fade. All plant fades are per root.
		instance.visibility_range_end = range_end
		instance.visibility_range_end_margin = LOD_FADE_MARGIN
		instance.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	root.add_child(instance)
	if instance is ForestBatch and _forest_camera.is_finite():
		instance.update_focus(_forest_camera)
	if kind == "flower":
		_flower_pickup.register_batch(instance, item["buffer"])
	elif kind == "rock":
		# Never stall the renderer to read back a MultiMesh on impact.
		var roots := PackedVector3Array()
		for i in item.count:
			roots.append(FlowerPickup._origin(item.buffer, i, 12))
		instance.set_meta("rock_roots", roots)
	_apply_clearings(instance, WorldGen.chunk_coord_for(root.global_position))


## Shader fade bands (see `vegetation_lod_fade.gdshaderinc`) for one LOD:
## the near LOD fades out across the LOD band, the far LOD fades in across
## the same band and out before `far_end`.
func _plant_fade_range(lod: String, lod_distance: float, band: float, far_end: float) -> Vector4:
	var band_start := lod_distance - band * 0.5
	var band_end := lod_distance + band * 0.5
	if lod == "near":
		return Vector4(-2.0, -1.0, band_start, band_end)
	return Vector4(band_start, band_end, far_end - band, far_end)


func blast(point: Vector3, radius: float) -> bool:
	var margin := Vector3(radius + 5, 0, radius + 5)
	var first := WorldGen.chunk_coord_for(point - margin)
	var last := WorldGen.chunk_coord_for(point + margin)
	last_blast_material = &""
	var closest := INF
	for z in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var root: Node3D = _roots.get(Vector2i(x, z))
			if not root:
				continue
			var body := root.get_node_or_null("VegetationCollision")
			if not body:
				continue
			for shape: CollisionShape3D in body.get_children():
				if shape.disabled:
					continue
				if shape.has_meta("rock"):
					var distance := _break_rock(root, shape, point, radius)
					if distance < closest:
						closest = distance
						last_blast_material = &"stone"
					continue
				if not shape.has_meta("tree"):
					continue
				var data: Dictionary = shape.get_meta("tree")
				var pose: Transform3D = root.global_transform * data.placement
				var base := pose.origin
				if _cuts.has(base) and _cuts[base].felled:
					continue
				if not BlastTimber.strike(self, pose, _library.trees[data.species], point, radius):
					continue
				if _cuts.has(base):
					for node in root.get_children():
						if node is FellingTree and node.position == data.position:
							node.hide()
							node.queue_free()
				else:
					_hide_original(root, data)
				shape.disabled = true
				_cuts[base] = {"blasted": true, "felled": true}
				_distant.remove_tree(base)
				var distance := (base - point).slide(Vector3.UP).length()
				if distance < closest:
					closest = distance
					last_blast_material = &"wood"
	return last_blast_material != &""


## Cut a single boulder with the same faceted volume used on buildings.
## The static body also holds every other tree and rock in this chunk.
func _break_rock(root: Node3D, shape: CollisionShape3D, point: Vector3, radius: float) -> float:
	var data: Dictionary = shape.get_meta("rock")
	var mesh: Mesh = _library.rocks[data.name].mesh
	var bounds := mesh.get_aabb()
	var local := shape.to_local(point)
	var contact := shape.to_global(local.clamp(bounds.position, bounds.end))
	var distance := point.distance_to(contact)
	if distance >= radius:
		return INF
	var stone := StaticBody3D.new()
	stone.collision_layer = 0
	root.add_child(stone)
	var part := CollisionShape3D.new()
	part.transform = shape.transform
	part.shape = shape.shape
	stone.add_child(part)
	if not BlastCollision.cut(stone, point, radius):
		stone.free()
		return INF
	_broken_rocks[shape.global_position] = part.shape
	stone.free()
	_retire_rock(root, shape, data, shape.global_position)
	var axis := (point - shape.to_global(bounds.get_center())).normalized()
	Debris.erupt(self, contact, Vector3.UP if axis.is_zero_approx() else axis,
			radius, &"stone", Color("938774"), 14 if shape.disabled else 7)
	return distance


## Promote just this instance. Rebuild any remaining shell directly from
## the capped collision faces, including on a streamed chunk reload.
func _retire_rock(root: Node3D, shape: CollisionShape3D, data: Dictionary, key: Vector3) -> void:
	var batch := root.get_node_or_null(data.name + "_")
	if batch:
		_hide_tree(batch, data)
	for old in shape.get_children():
		old.free()
	shape.shape = _broken_rocks[key]
	shape.disabled = not shape.shape
	if shape.disabled:
		return
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(_library.rock_material)
	surface.set_smooth_group(-1)
	for vertex in (shape.shape as ConcavePolygonShape3D).get_faces():
		surface.add_vertex(vertex)
	surface.generate_normals()
	var shell := MeshInstance3D.new()
	shell.mesh = surface.commit()
	shell.visibility_range_end = BOULDER_END
	shape.add_child(shell)


func _build_collision(root: Node3D, shapes: Array) -> void:
	var body := StaticBody3D.new()
	body.name = "VegetationCollision"
	body.collision_layer = 1 << 1  # layer 2: static_props
	body.collision_mask = 0
	for shape_data: Dictionary in shapes:
		var collision := CollisionShape3D.new()
		if shape_data["type"] == "trunk":
			var cylinder := CylinderShape3D.new()
			cylinder.radius = shape_data["radius"]
			cylinder.height = shape_data["height"]
			collision.shape = cylinder
			if shape_data.has("placement"):
				collision.set_meta("tree", shape_data)
			collision.set_meta("chop", _promote.bind(root, collision, shape_data))
			collision.position = shape_data["position"] + Vector3(0.0, cylinder.height * 0.5, 0.0)
		else:
			collision.shape = _rock_shapes[shape_data["name"]]
			collision.transform = shape_data["transform"]
			if shape_data.has("index"):
				collision.set_meta("rock", shape_data)
				if _broken_rocks.has(root.global_position + collision.position):
					_retire_rock(root, collision, shape_data, root.global_position + collision.position)
		body.add_child(collision)
	root.add_child(body)
	_apply_clearings(body, WorldGen.chunk_coord_for(root.global_position))
	if not _cuts.is_empty():
		for i in shapes.size():
			var data: Dictionary = shapes[i]
			if data.type == "trunk" and not body.get_child(i).disabled and _cuts.has(root.global_position + data.position):
				if _cuts[root.global_position + data.position].has("blasted"):
					_hide_original(root, data)
					body.get_child(i).disabled = true
				else:
					_restore(root, body.get_child(i), data)


func _hide_tree(batch: MultiMeshInstance3D, data: Dictionary) -> void:
	if batch is ForestBatch:
		batch.hide_tree(data.index)
		return
	if batch.multimesh.instance_count == 1:
		batch.multimesh.visible_instance_count = 0
		return
	var hidden := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * .00001), data.position - CHUNK_CENTER)
	batch.multimesh.set_instance_transform(data.index, hidden)


func _promote(point: Vector3, attacker: Vector3, root: Node3D, shape: CollisionShape3D, data: Dictionary) -> void:
	var base: Vector3 = root.global_position + data.position
	var direction := (base - attacker).slide(Vector3.UP).normalized()
	_cuts[base] = {"height": clampf(point.y - base.y, .52, 1.53), "direction": direction,
		"hits": 0, "required": clampi(roundi(3 + 7 * data.radius), 4, 8), "cuts": [], "felled": false}
	var tree := _restore(root, shape, data)
	tree.chop(point, attacker)


func _hide_original(root: Node3D, data: Dictionary) -> void:
	var promoted: Array = root.get_meta("promoted", [])
	promoted.append(data)
	root.set_meta("promoted", promoted)
	for lod in ["near", "far"]:
		var batch := root.get_node_or_null(data.species + "_" + lod)
		if batch:
			_hide_tree(batch, data)


func _restore(root: Node3D, shape: CollisionShape3D, data: Dictionary) -> FellingTree:
	_hide_original(root, data)
	var definition: Dictionary = _library.trees[data.species]
	if not definition.has("cut_trunk"):
		definition.cut_trunk = CutTrunk.new(definition)
	var tree := FellingTree.new()
	tree.position = data.position
	root.add_child(tree)
	tree.fell.connect(_distant.remove_tree.bind(tree.global_position))
	var fade := DistantTrees.FOREST_FADE if data.forest else Vector2(TREE_FAR_END - TREE_LOD_BAND, TREE_FAR_END)
	tree.setup(definition, _cuts[tree.global_position], shape, data.placement, fade)
	return tree


# --- Helpers ------------------------------------------------------------------

## Packs transforms (chunk-local) into a MultiMesh TRANSFORM_3D buffer,
## relative to the MultiMeshInstance3D placed at the chunk centre.
func _transforms_to_buffer(transforms: Array, center := CHUNK_CENTER) -> PackedFloat32Array:
	var buffer := PackedFloat32Array()
	buffer.resize(transforms.size() * 12)
	var index := 0
	for transform: Transform3D in transforms:
		var basis := transform.basis
		var position := transform.origin - center
		buffer[index + 0] = basis.x.x
		buffer[index + 1] = basis.y.x
		buffer[index + 2] = basis.z.x
		buffer[index + 3] = position.x
		buffer[index + 4] = basis.x.y
		buffer[index + 5] = basis.y.y
		buffer[index + 6] = basis.z.y
		buffer[index + 7] = position.y
		buffer[index + 8] = basis.x.z
		buffer[index + 9] = basis.y.z
		buffer[index + 10] = basis.z.z
		buffer[index + 11] = position.z
		index += 12
	return buffer


func _has_clearance(placed: Array[Vector3], position: Vector3, min_distance: float) -> bool:
	for other in placed:
		if Vector2(other.x - position.x, other.z - position.z).length() < min_distance:
			return false
	return true


## Basis whose Y axis is `up`, rotated by `yaw` around it.
func _basis_with_up(up: Vector3, yaw: float) -> Basis:
	var reference := Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.95 else Vector3.RIGHT
	var x_axis := reference.cross(up).normalized()
	var z_axis := x_axis.cross(up).normalized()
	return Basis(x_axis, up, z_axis) * Basis(Vector3.UP, yaw)


func _make_noise(salt: int, frequency: float, octaves: int) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.seed = WorldGen.world_seed * 31 + salt
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = frequency
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = octaves
	return noise
