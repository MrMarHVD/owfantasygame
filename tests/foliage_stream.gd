extends SceneTree
## Exercise the production worker queue with cheap stand-ins for generated plants.
## godot --headless --path . --fixed-fps 60 -s res://tests/foliage_stream.gd

const Vegetation := preload("res://scripts/world/vegetation.gd")
const Tiles := preload("res://scripts/world/foliage_tiles.gd")

class Ground extends TerrainStreamer:
	var available := true

	func has_terrain_for(_footprint: Rect2) -> bool:
		return available

var _ground := Ground.new()
var _parent := Node3D.new()
var _built := 0
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.add_child(_parent)
	await _cross(DistantTrees.END, 145, 13)
	await _cross(Vegetation.BUSH_FAR_END, 37, 7)
	_ground.free()
	await _check_placements()
	quit(1 if _failed else 0)


func _check_placements() -> void:
	var world := preload("res://scenes/world/world.tscn").instantiate()
	world.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(world)
	var plants := Vegetation.new()
	plants.world_path = world.get_path()
	root.add_child(plants)
	plants.set_process(false)
	var library := plants._library
	var previous_count := 0
	while not library.is_ready(0):
		var count := library.trees.size() + library.bushes.size()
		_check(count <= previous_count + 1, "Budgeted plant generation exceeded one variant")
		previous_count = count
		await process_frame
	_check(previous_count == VegetationLibrary.VARIANTS.size() - 1, "Skipped staged mesh finalization")
	plants._snapshot_plant_info()
	var key := Vector2i(-1, 0)
	var origin := WorldGen.chunk_origin(key)
	var before := {}
	plants._compute_chunk(key, before)
	plants._focus_tree_tiles(Vector2i.ZERO)
	var trees := plants._shared_trees(key, origin)
	var after := {}
	plants._compute_chunk(key, after)
	_check(var_to_bytes(before) == var_to_bytes(after), "Shared placements changed detailed batches or collisions")
	var raw := {}
	var shared := {}
	plants._distant._build_tile(key, raw, plants._place_trees)
	plants._distant._build_tile(key, shared, plants._shared_trees)
	_check(raw.buffer == shared.buffer, "Shared placements changed distant tree buffers")
	plants._focus_tree_tiles(key)
	_check(is_same(trees, plants._shared_trees(key, origin)), "Overlapping placement was regenerated")
	plants._focus_tree_tiles(key * 50)
	_check(not plants._tree_tiles.has(key), "Old placement retained after teleport")
	plants._focus_tree_tiles(key)
	var previous := plants._shared_trees(key, origin)
	var old_seed := WorldGen.world_seed
	WorldGen.world_seed = old_seed + 1
	plants._focus_tree_tiles(key)
	_check(not is_same(previous, plants._shared_trees(key, origin)), "Reused placements from another seed")
	WorldGen.world_seed = old_seed
	plants.free()
	world.free()


func _cross(reach: float, count: int, strip: int) -> void:
	var tiles := Tiles.new()
	_built = 0
	var left := Vector3(-0.01, 1, 1)
	var right := Vector3(0.01, 1, 1)
	await _settle(tiles, left, reach)
	var initial := tiles._tiles.duplicate()
	_check(_built == count, "Wrong initial tile coverage")
	await _settle(tiles, right, reach)
	_check(_built == count + strip and tiles._spares.size() == strip, "Wrong strip size")
	_ground.available = false
	tiles.stream(_parent, _ground, left, reach, _build, _finish)
	_check(tiles._waiting_for_terrain.size() == strip, "Restored tiles bypassed the terrain check")
	for key in tiles._waiting_for_terrain:
		_check(not tiles._tiles[key].visible, "Restored foliage floated above missing terrain")
	_ground.available = true
	for pass_index in 4:
		await _settle(tiles, right, reach)
		await _settle(tiles, left, reach)
		for key in initial:
			_check(tiles._tiles.get(key) == initial[key] and initial[key].visible, "Replacement on reversal")
		for node: Node3D in tiles._spares.values():
			_check(not node.visible, "Retained batch still visible")
	_check(_built == count + strip, "Repeated boundary crossing rebuilt a tile")
	print("Range ", reach, ", initial ", count, ", new on first crossing ", strip,
			", extra builds on reversals ", _built - count - strip)
	tiles.stream(_parent, _ground, Vector3(9000, 0, -9000), reach, _build, _finish)
	_check(tiles._spares.is_empty() and tiles._tiles.is_empty(), "Retained old tiles after teleport")
	tiles.stop()


func _settle(tiles: Tiles, camera: Vector3, reach: float) -> void:
	for frame in 5000:
		tiles.stream(_parent, _ground, camera, reach, _build, _finish)
		if tiles.is_settled():
			return
		await process_frame
	_check(false, "Foliage queue did not settle")


static func _build(key: Vector2i, result: Dictionary) -> void:
	result.key = key


func _finish(key: Vector2i, result: Dictionary) -> Node3D:
	_check(result.key == key, "Mismatched worker result")
	_built += 1
	return Node3D.new()


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failed = true
		push_error(message)
