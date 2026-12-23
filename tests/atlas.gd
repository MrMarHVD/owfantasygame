extends SceneTree
## godot --headless --fixed-fps 60 --path . -s res://tests/atlas.gd

const Regions := preload("res://scripts/world/atlas/regions.gd")
const STEP := 32
const WEST := Vector2(171, 311)
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failed = true
		push_error(message)


func _run() -> void:
	var before := WorldGen.get_height(0, 0)
	var scene := preload("res://scenes/dev/atlas.tscn").instantiate()
	root.add_child(scene)
	await physics_frame
	await physics_frame
	var player: CharacterBody3D = scene.get_node("Player")
	var map := player.get_node("Inventory/Map")
	var spawn := player.global_position
	var neck := Regions.world(Vector2(924, 144))
	_check(player.creative_mode and player.flying and Vector2(spawn.x, spawn.z).distance_to(neck) < 1.0,
			"Atlas starts in flight above the northern neck")
	_check(spawn.y > WorldGen.get_height(spawn.x, spawn.z), "Spawn below terrain")
	_check_geography()
	_check_collision(scene.get_node("World"), spawn)
	for down in [true, false]:
		var key := InputEventKey.new()
		key.keycode = KEY_M
		key.physical_keycode = KEY_M
		key.pressed = down
		root.push_input(key, true)
	await process_frame
	_check(paused and map.expanded and not player.can_process(), "M must pause and open the survey")
	const Icons := preload("res://scripts/ui/map/landmark_icons.gd")
	var marks: Array = map._atlas.visible_sites()
	_check(marks.size() == 11, "Missing town or regional markers")
	for site in marks:
		_check(site.kind in Icons.KINDS, "Missing engraving for " + site.label)
		_check(WorldGen.get_height(site.position.x, site.position.y) > WorldGen.SEA_LEVEL,
				"Site in open water: " + site.label)
	var target := Regions.world(Vector2(879, 1037))
	var point: Vector2 = map.CHART.get_center() + (target - map._center) / map._units()
	for down in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_RIGHT
		click.position = map._offset() + point * map._scale_factor()
		click.pressed = down
		root.push_input(click, true)
	var pos := player.global_position
	_check(not paused and not map.expanded and player.flying, "Right click must resume flight")
	_check(Vector2(pos.x, pos.z).distance_to(target) < 1 and pos.y > WorldGen.get_height(pos.x, pos.z),
			"Map flight missed the selected point on the southern island")
	scene.free()
	_check(WorldGen.atlas == null and WorldGen.get_height(0, 0) == before, "Atlas leaked into default terrain")
	print("World survey ", "failed" if _failed else "passed")
	quit(1 if _failed else 0)


func _check_collision(world: Node, spawn: Vector3) -> void:
	var coord := WorldGen.chunk_coord_for(spawn)
	var body: StaticBody3D = world._collision_bodies.get(coord)
	_check(body != null, "Spawn collision must be ready on arrival")
	if not body:
		return
	var shape: HeightMapShape3D = body.get_child(0).shape
	var heights := shape.map_data
	var origin := WorldGen.chunk_origin(coord)
	var sampler := WorldGen.HeightSampler.new()
	for z in [0, 13, 64]:
		for x in [0, 27, 64]:
			var height := WorldGen.get_height(origin.x + x, origin.z + z)
			_check(is_equal_approx(height, heights[z * shape.map_width + x]), "Collider misses atlas height")
			_check(is_equal_approx(height, sampler.get_height(origin.x + x, origin.z + z)), "Worker height mismatch")


func _check_geography() -> void:
	# Check the first point of each original survey outline at sea level.
	for pixel: Vector2 in [Vector2(1146, 78.5), Vector2(1046, 976.5), Vector2(780.5, 791),
			Vector2(880, 791), Vector2(955.25, 828.75), Vector2(822.25, 882), Vector2(923.5, 886.5)]:
		var p := Regions.world(pixel)
		_check(absf(WorldGen.get_height(p.x, p.y) - WorldGen.SEA_LEVEL) < 0.1, "Coast shifted at %s" % pixel)
	var land: Dictionary[Vector2i, bool] = {}
	var east := Vector2i(Regions.world(Vector2(1067, 699)).snapped(Vector2.ONE * STEP))
	var biomes := {}
	for z in range(-4992, 5000, STEP):
		for x in range(-4992, 5000, STEP):
			if WorldGen.get_height(x, z) > WorldGen.SEA_LEVEL:
				land[Vector2i(x, z)] = true
				biomes[WorldGen.get_biome(x, z)] = true
	_check(WorldGen.Biome.FOREST in biomes and WorldGen.Biome.GRASSLAND in biomes, "Missing basic cover")
	_check(absf(land.size() * STEP * STEP / 1e6 - 37.49) < 0.1, "Unexpected land area")
	_check(land.has(east), "Missing eastern mainland")
	# Flood-fill the chart. Each anchor represents one separate piece of land.
	for pixel: Vector2 in [WEST, Vector2(879, 1037), Vector2(769, 824),
			Vector2(879, 824), Vector2(971, 848), Vector2(831, 905), Vector2(906, 903)]:
		var start := Vector2i(Regions.world(pixel).snapped(Vector2.ONE * STEP))
		_check(land.has(start), "Missing or merged land at %s" % pixel)
		var stack: Array[Vector2i] = [start]
		while not stack.is_empty():
			var cell := stack.pop_back() as Vector2i
			if not land.erase(cell):
				continue
			for direction in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				stack.append(cell + direction * STEP)
		if pixel == WEST:
			_check(not land.has(east), "Northern link to eastern mainland severed")
	_check(land.is_empty(), "Unexpected separate landmass")
