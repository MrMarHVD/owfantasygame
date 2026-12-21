extends SceneTree
## Exercise the Journey generators away from the original study coordinates.
const Itinerary := preload("res://scripts/world/atlas/itinerary.gd")
const Habitats := preload("res://scripts/world/atlas/habitats.gd")
const Cover := preload("res://scripts/world/atlas/cover.gd")
const Icons := preload("res://scripts/ui/map/landmark_icons.gd")
const EXPECTED := {
	"Madaf": &"alpine", "Gumuoros": &"dead", "Amenge": &"magic", "Dugilarans": &"deciduousEast",
	"Synunros": &"south", "Bloom Isle": &"islet1", "Oak Isle": &"islet2", "Gull Rock": &"islet3",
	"Twin Pines": &"islet4", "Hazel Isle": &"islet5", "South Landing": &"south",
	"Alpine": &"alpine", "Elderwood": &"elderwood", "Magic Forest": &"magic",
	"Frostfall": &"frostfall", "Mt. Davimishi": &"volcano", "Highlands": &"highlands",
	"Tarnmoor": &"tarn", "Cinder Strand": &"strand", "Windscar Heath": &"heath",
	"Deciduous": &"deciduousEast", "Meadows": &"meadows", "Dead Wood": &"dead",
	"Spruce": &"spruce", "Northern Pass": &"heath",
}
var _failed := false
var _stream := Habitats.new()


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok and not _failed:
		push_error(label)
		_failed = true


func _run() -> void:
	var scene := preload("res://scenes/world/journey.tscn").instantiate()
	root.add_child(scene)
	for i in 10:
		await process_frame
	var atlas := WorldGen.atlas
	var world := scene.get_node("World")
	var sites = scene._chart._local
	var route := Itinerary.new()
	var start: Vector2 = route.stops.Amenge
	var first := Vector2i((start / WorldGen.CHUNK_SIZE).floor())
	var page = sites._scan_chunk(world.get_chunk_root(first))
	_check(page.sites.any(func(mark): return mark.kind == &"wisteria"), "No live wisteria at spawn")
	_check(page.sites.any(func(mark): return mark.kind == &"fungi"), "No live fungi at spawn")
	var vegetation := scene.get_node("Vegetation")
	vegetation._library.generate_now()
	vegetation._snapshot_plant_info()
	_check_alpine_stands(vegetation)
	var reports := {}
	for label in route.stops:
		var p := route.stops[label]
		var region := atlas.regions.region_at(p.x, p.y)
		_check(region == EXPECTED[label], "Wrong biome at " + label)
		if region in Cover.BARE:
			_check(not scene.get_node("Wildlife")._dry_grassland(p.x, p.y), "Pasture in " + region)
		var coord := Vector2i((p / WorldGen.CHUNK_SIZE).floor())
		var origin := WorldGen.chunk_origin(coord)
		var trees: Dictionary = vegetation._place_trees(coord, origin)
		for kind: String in trees:
			for t: Transform3D in trees[kind]:
				var at := origin + t.origin
				var habitat := atlas.regions.region_at(at.x, at.z)
				_check(habitat not in Cover.BARE, "Living tree in " + habitat)
				if habitat in Cover.CONIFERS:
					_check(kind.begins_with("spruce"), "Wrong conifer at " + label)
					_check(not atlas.roads.reserved(Vector2(at.x, at.z), t.basis.x.length() * 4.2),
							"Spruce obscures the road at " + label)
				if habitat in [&"south", &"deciduousEast"]:
					_check(not kind.begins_with("spruce"), "Spruce in deciduous grove")
		if not Habitats.GENERATORS.has(region):
			_check(not trees.is_empty(), "Missing woodland at " + label)
			continue
		for shift: Vector2i in [Vector2i.ZERO, Vector2i(1, -1)]:
			var tile := coord + shift
			var features := _features(tile)
			if shift == Vector2i.ZERO:
				_check(not features.is_empty(), "Empty feature layer at " + label)
			reports[tile] = features
	for tile: Vector2i in reports:
		_check(reports[tile] == _features(tile), "Tile changed on revisiting " + str(tile))
	var missing := 0
	for z in range(-5000, 5000, 8):
		for x in range(-5000, 5000, 8):
			if atlas.coast.distance(x, z) > 0 and atlas.regions.region_at(x, z) == &"":
				missing += 1
	_check(missing == 0, "Land missing a habitat")
	var wet := {}
	for pool: Vector4 in atlas.basins.values():
		_check(WorldGen.get_water_depth(pool.x, pool.y) > 0., "Empty pool")
		wet[atlas.regions.region_at(pool.x, pool.y)] = true
	_check(wet.has(&"tarn"), "No wetland pools")
	print("Checked ", route.stops.size(), " stops, ", reports.size(), " special feature tiles, ",
			atlas.basins.size(), " basins, ", missing, " unassigned land samples")
	scene.free()
	_check(WorldGen.atlas == null, "Atlas leaked")
	quit(int(_failed))


func _features(coord: Vector2i) -> Array:
	var chunk := Node3D.new()
	chunk.position = WorldGen.chunk_origin(coord)
	_stream.populate(chunk, coord)
	var result := []
	for layer in chunk.get_children():
		var marks: Dictionary = layer.get_meta(&"atlas_marks", {})
		for kind in marks:
			_check(kind in Icons.KINDS, "Unknown local symbol")
			result.append(marks[kind])
		for item in layer.get_children():
			if item is MultiMeshInstance3D:
				result.append(item.multimesh.instance_count)
			elif item is StaticBody3D:
				result.append(item.get_shape_owners().size())
			elif item.has_meta(&"atlas_kind"):
				result.append(item.transform)
	chunk.free()
	return result


## Dense lowland spruce along the Madaf route, including a stand off the road.
func _check_alpine_stands(vegetation: Node) -> void:
	var total := 0
	for coord: Vector2i in [Vector2i(-52, -23), Vector2i(-53, -25), Vector2i(-57, -28)]:
		var origin := WorldGen.chunk_origin(coord)
		var trees: Dictionary = vegetation._place_trees(coord, origin)
		_check(trees == vegetation._shared_trees(coord, origin), "Alpine impostors disagree with trunks")
		var count := 0
		for batch: Array in trees.values():
			count += batch.size()
		_check(count < 60, "Alpine crowns close the whole stand at " + str(coord))
		total += count
	_check(total > 30, "Alpine glades have replaced the forest")
