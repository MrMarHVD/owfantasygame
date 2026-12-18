extends SceneTree
## godot --headless --path . -s res://tests/ruin_sites.gd

const EXTENT := 116
var _failed := false


func _initialize() -> void:
	var original := WorldGen.world_seed
	for world_seed in [1337, 42, 918273]:
		WorldGen.world_seed = world_seed
		_scan()
	WorldGen.world_seed = original
	quit(int(_failed))


func _check(condition: bool, reason: String) -> void:
	if not condition:
		if not _failed:
			push_error(reason)
		_failed = true


func _scan() -> void:
	var found := {}
	var forest := 0
	var size := WorldGen.CHUNK_SIZE
	for x in range(-EXTENT, EXTENT):
		for z in range(-EXTENT, EXTENT):
			var coord := Vector2i(x, z)
			var mid := (Vector2(coord) + Vector2.ONE * 0.5) * size
			if WorldGen.get_biome(mid.x, mid.y) == WorldGen.Biome.FOREST and WorldGen.get_water_level(mid.x, mid.y) == -INF:
				forest += 1
			var site := RuinSites.site(coord)
			if site.is_empty():
				continue
			var center: Vector2 = site.center
			var local := center - Vector2(coord) * size
			_check(minf(local.x, local.y) >= 15 and maxf(local.x, local.y) <= size - 15, "Ruin crosses chunk boundary")
			for other: Dictionary in found.values():
				_check(center.distance_to(other.center) >= 160.0, "Neighbouring ruins are too close")
				_check(site.seed != other.seed, "Repeated layout seed")
			found[coord] = site
			_check_footprint(center)

	var area_per_site := forest * size * size / 1e6 / maxi(found.size(), 1)
	_check(not found.is_empty() and area_per_site >= 0.3 and area_per_site <= 1.0, "Unexpected forest ruin density")
	# Replay in a different order, as happens after unloading and returning.
	var coords := found.keys()
	coords.reverse()
	for coord: Vector2i in coords:
		_check(found[coord] == RuinSites.site(coord), "Unstable ruin placement")
	print("Seed %d, %d ruins, %.3f km² of dry forest per ruin" % [WorldGen.world_seed, found.size(), area_per_site])


func _check_footprint(center: Vector2) -> void:
	# Sample a metre grid independently of the placement algorithm's rings.
	var low := INF
	var high := -INF
	for x in range(-12, 13):
		for z in range(-12, 13):
			if x * x + z * z > 144:
				continue
			var p := center + Vector2(x, z)
			var h := WorldGen.get_height(p.x, p.y)
			_check(WorldGen.get_biome(p.x, p.y) == WorldGen.Biome.FOREST, "Ruin outside forest")
			_check(WorldGen.get_water_level_at_height(p.x, p.y, h) == -INF, "Flooded ruin")
			low = minf(low, h)
			high = maxf(high, h)
	_check(high - low <= 1.8, "Ruin on steep terrain")
