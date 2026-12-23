extends SceneTree
## Check the final buffers on dry and submerged sides of both kinds of shore.
## godot --headless --fixed-fps 60 -s res://tests/shore_vegetation.gd

const Vegetation := preload("res://scripts/world/vegetation.gd")
var _plants: Vegetation
var _counts := {}
var _errors := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for seed_value in [1337, 925]:
		WorldGen.world_seed = seed_value
		var world := preload("res://scenes/world/world.tscn").instantiate()
		world.process_mode = Node.PROCESS_MODE_DISABLED
		root.add_child(world)
		_plants = Vegetation.new()
		_plants.world_path = world.get_path()
		root.add_child(_plants)
		_plants.set_process(false)
		while not _plants._library.is_ready():
			await process_frame
		_plants._snapshot_plant_info()
		var biomes := {}
		for lake in WorldGen.lakes_in_rect(Rect2(-3200, -3200, 6400, 6400)):
			var p: Vector2 = lake.center
			var biome := WorldGen.get_biome(p.x, p.y)
			if not biomes.has(biome):
				biomes[biome] = true
				_check_shore(p)
				if biomes.size() == 2:
					break
		_check(biomes.size() == 2, "Need lakes in both forest and meadow")
		_check_shore(_coast())
		_plants.free()
		world.free()
	for kind in ["tree", "bush", "flower", "forest_plant", "rock", "grass", "sedge", "billboard", "collision"]:
		_check(_counts.get(kind, 0) > 0, "Missing land cover: " + kind)
	print("Shore roots checked ", _counts, ", errors ", _errors)
	quit(1 if _errors else 0)


## Walk out from dry spawn, then bisect the first ocean crossing.
func _coast() -> Vector2:
	for axis in [Vector2.LEFT, Vector2.DOWN, Vector2.RIGHT, Vector2.UP]:
		for i in range(1, 70):
			var p: Vector2 = axis * i * 128
			if WorldGen.get_water_level(p.x, p.y) != WorldGen.SEA_LEVEL:
				continue
			var land: Vector2 = p - axis * 128
			for step in 10:
				var mid := (p + land) * 0.5
				if WorldGen.get_water_level(mid.x, mid.y) == WorldGen.SEA_LEVEL:
					p = mid
				else:
					land = mid
			return p
	_check(false, "No ocean crossing")
	return Vector2.ZERO


func _check_shore(point: Vector2) -> void:
	_check(WorldGen.get_water_depth(point.x, point.y) > 0, "Dry reference point")
	var center := Vector2i((point / WorldGen.CHUNK_SIZE).floor())
	for x in range(-1, 2):
		for z in range(-1, 2):
			var coord := center + Vector2i(x, z)
			var origin := WorldGen.chunk_origin(coord)
			var holder := {}
			_plants._compute_chunk(coord, holder)
			for item: Dictionary in holder.items:
				if item.kind == "collision":
					for shape: Dictionary in item.shapes:
						var p: Vector3 = shape.position if shape.type == "trunk" else shape.transform.origin
						_root(origin + p, item.kind)
				elif item.get("lod", "near") == "near":
					_buffer(item.buffer, 12, origin + _plants.CHUNK_CENTER, item.kind)
	var distant := DistantTrees.new()
	var tile := Vector2i((point / DistantTrees.TILE_SIZE).floor())
	distant._build(tile, _plants._place_trees)
	_buffer(distant._result.buffer, 16, WorldGen.chunk_origin(tile * DistantTrees.TILE_CHUNKS), "billboard")
	var middle := Vector2i((point / 16.0).floor())
	for x in range(-3, 4):
		for z in range(-3, 4):
			var coord := middle + Vector2i(x, z)
			var origin := Vector3(coord.x, 0, coord.y) * 16
			var sedges := PackedFloat32Array()
			var grass := GrassField.build_tile_buffer(coord, 16.0, 8.0, sedges)
			_buffer(grass, 16, origin, "grass")
			_buffer(sedges, 16, origin, "sedge")


func _buffer(data: PackedFloat32Array, stride: int, origin: Vector3, kind: String) -> void:
	for i in range(0, data.size(), stride):
		_root(origin + Vector3(data[i+3], data[i+7], data[i+11]), kind)


func _root(p: Vector3, kind: String) -> void:
	_counts[kind] = _counts.get(kind, 0) + 1
	# Check both the simulated ground and rendered roots, including the
	# bottom of a 20 cm dry buffer, independently of the terrain mask.
	if WorldGen.get_water_depth(p.x, p.z) > 0 or WorldGen.get_water_level_at_height(p.x, p.z, p.y - 0.2) != -INF:
		_check(false, "Wet %s at %s" % [kind, p])


func _check(condition: bool, message: String) -> void:
	if not condition:
		if _errors < 5:
			push_error(message)
		_errors += 1
