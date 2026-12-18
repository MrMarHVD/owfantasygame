extends SceneTree
## Check final vegetation batches and colliders across 4.19 km², including seams.
## godot --headless --path . -s res://tests/forest_distribution.gd

const RADIUS := 16
const SIZE := WorldGen.CHUNK_SIZE
const SAMPLE_STEP := 8
const FOREST_TILE := Vector2i(0, 1)

var _vegetation := preload("res://scenes/world/vegetation.tscn").instantiate()
var _errors := 0
var _trees := {}
var _near_roots := {}
var _rocks: Array[Vector2] = []
var _clearings: Array[Vector2] = []
var _forest_species := {}
var _deep_counts := {}
var _deep_chunks := 0
var _samples := 0
var _covered := 0
var _seam_samples := 0
var _seam_covered := 0
var _closest := INF


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		if _errors < 5:
			push_error(message)
		_errors += 1


func _run() -> void:
	# Initialise the real worker inputs without streaming chunks around a player.
	var world := preload("res://scenes/world/world.tscn").instantiate()
	world.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(world)
	_vegetation.world_path = world.get_path()
	root.add_child(_vegetation)
	var deadline := Time.get_ticks_msec() + 20000
	while _vegetation._plant_info.is_empty():
		if Time.get_ticks_msec() > deadline:
			push_error("Vegetation generation timed out")
			quit(1)
			return
		await process_frame
	for z in range(-RADIUS, RADIUS):
		for x in range(-RADIUS, RADIUS):
			var coord := Vector2i(x, z)
			var result := {}
			_vegetation._compute_chunk(coord, result)
			if (x + z * RADIUS) % 47 == 0:
				var replay := {}
				var task := WorkerThreadPool.add_task(_vegetation._compute_chunk.bind(coord, replay))
				WorkerThreadPool.wait_for_task_completion(task)
				_check(result == replay, "Worker changed placements at %s" % coord)
			_inspect_batches(coord, result.items)
			_clearings.append_array(WorldGen.get_clearings(coord))
	# Gather all neighbours before checking boundaries, including negative coordinates.
	for z in range(1 - RADIUS, RADIUS - 1):
		for x in range(1 - RADIUS, RADIUS - 1):
			_sample_cover(Vector2i(x, z))
	_check_distant_trees()
	_check_density()
	_check_clearings()
	print("Forest distribution failures: ", _errors)
	quit(1 if _errors else 0)


func _inspect_batches(coord: Vector2i, items: Array) -> void:
	var counts := {}
	var colliders := 0
	var origin := Vector2(coord) * SIZE
	var tile_offset := coord - FOREST_TILE * DistantTrees.TILE_CHUNKS
	var tile := Rect2i(Vector2i.ZERO, Vector2i.ONE * DistantTrees.TILE_CHUNKS)
	for item: Dictionary in items:
		if item.kind == "collision":
			for shape: Dictionary in item.shapes:
				if shape.type == "trunk":
					colliders += 1
					var p: Vector3 = shape.position
					_record_tree(origin + Vector2(p.x, p.z), shape.species)
					if tile.has_point(tile_offset):
						_near_roots[WorldGen.chunk_origin(tile_offset) + p] = shape.species
				else:
					var p: Vector3 = shape.transform.origin
					_rocks.append(origin + Vector2(p.x, p.z))
		elif item.get("lod", "near") == "near":
			var key: String = item.name if item.kind == "forest_plant" else item.kind
			counts[key] = counts.get(key, 0) + item.count
	_check(counts.get("tree", 0) == colliders, "Missing trunk collider at %s" % coord)
	if coord == Vector2i.ZERO:
		_check(counts.get("tree", 0) == 10 and counts.get("flower", 0) == 235,
				"Starter meadow tree or flower placement changed")
		_check(not counts.has("fern"), "Woodland plants in the starter meadow")
	# Require closed forest across the chunk, ignoring boundaries and glades.
	for z in range(4, int(SIZE), 8):
		for x in range(4, int(SIZE), 8):
			if WorldGen.get_canopy(origin.x + x, origin.y + z) < 0.9:
				return
	_deep_chunks += 1
	for key: String in counts:
		_deep_counts[key] = _deep_counts.get(key, 0) + counts[key]


func _record_tree(point: Vector2, species: String) -> void:
	if WorldGen.get_biome(point.x, point.y) != WorldGen.Biome.FOREST:
		return
	_check(species.get_slice("_", 0) in ["oak", "ash", "birch"], "Unexpected %s at %s" % [species, point])
	_check(WorldGen.get_clearing_weight(point.x, point.y) < 0.99, "Trunk in open clearing at %s" % point)
	_forest_species[species] = _forest_species.get(species, 0) + 1
	_closest = minf(_closest, _nearest(point))
	var cell := Vector2i((point / SAMPLE_STEP).floor())
	if not _trees.has(cell):
		_trees[cell] = []
	_trees[cell].append(point)


## Query within one grid cell in each direction, even across a chunk boundary.
func _nearest(point: Vector2) -> float:
	var cell := Vector2i((point / SAMPLE_STEP).floor())
	var best := INF
	for z in range(cell.y - 1, cell.y + 2):
		for x in range(cell.x - 1, cell.x + 2):
			for trunk: Vector2 in _trees.get(Vector2i(x, z), []):
				best = minf(best, point.distance_squared_to(trunk))
	return sqrt(best)


func _sample_cover(coord: Vector2i) -> void:
	var origin := Vector2(coord) * SIZE
	for z in range(0, int(SIZE), SAMPLE_STEP):
		for x in range(0, int(SIZE), SAMPLE_STEP):
			var p := origin + Vector2(x, z)
			if WorldGen.get_canopy(p.x, p.y) < 0.9:
				continue
			var near_tree := int(_nearest(p) <= 6.0)
			_samples += 1
			_covered += near_tree
			if x == 0 or z == 0:
				_seam_samples += 1
				_seam_covered += near_tree


## Compare collision roots with the billboard transforms and atlas cells.
func _check_distant_trees() -> void:
	var distant := DistantTrees.new()
	distant._build(FOREST_TILE, _vegetation._place_trees)
	var buffer: PackedFloat32Array = distant._result.buffer
	_check(_near_roots.size() > 100, "Too few trees to verify far LOD")
	for i in range(0, buffer.size(), 16):
		var root_point := Vector3(buffer[i + 3], buffer[i + 7], buffer[i + 11])
		var variant := int(buffer[i + 12]) + 4 * int(buffer[i + 13])
		var species: String = TreeSpecies.TREE_VARIANTS[variant].name
		_check(_near_roots.get(root_point, "") == species, "Mismatched billboard at %s" % root_point)
		_near_roots.erase(root_point)
	_check(_near_roots.is_empty(), "Missing distant trees")
	print("Distant tree billboards: ", floori(buffer.size() / 16.0))


func _check_density() -> void:
	print("Forest stems by variant: ", _forest_species)
	print("Closest trunks: %.2f m. Samples within 6 m of trunk: %d/%d, seams %d/%d" % [
			_closest, _covered, _samples, _seam_covered, _seam_samples])
	_check(_closest >= 2.9, "Overlapping forest stems")
	_check(_samples > 3000 and _covered >= 0.97 * _samples, "Large gaps away from clearings")
	_check(_seam_samples > 500 and _seam_covered >= 0.97 * _seam_samples, "Gaps at chunk seams")
	_check(_forest_species.size() >= 5, "Too few deciduous variants")
	_check(_deep_chunks >= 10, "Not enough mature forest sampled")
	var minimum := {"tree": 70, "bush": 50, "fern": 400, "wood_sorrel": 80, "leaf_litter": 80,
		"plantain": 450, "bramble": 350}
	for kind: String in minimum:
		var mean := float(_deep_counts.get(kind, 0)) / maxi(1, _deep_chunks)
		print("%s per deep chunk (n=%d): %.1f" % [kind, _deep_chunks, mean])
		_check(mean >= minimum[kind], "Sparse %s under closed canopy" % kind)


func _check_clearings() -> void:
	var rocky := 0
	for centre in _clearings:
		_check(_nearest(centre) >= 7.0, "Tree near clearing centre %s" % centre)
		var found := false
		for point in _rocks:
			if point.distance_to(centre) < 6.0:
				found = true
				rocky += 1
				break
		if maxf(absf(centre.x), absf(centre.y)) < RADIUS * SIZE - 6.0:
			_check(found == _vegetation.clearing_has_boulders(centre), "Boulder mismatch in %s" % centre)
	print("Clearings with collidable boulders: %d/%d" % [rocky, _clearings.size()])
	_check(_clearings.size() >= 30, "Too few clearings sampled")
	_check(rocky > 0.15 * _clearings.size() and rocky < 0.75 * _clearings.size(), "Missing mix of bare and rocky glades")
