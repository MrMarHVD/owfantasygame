extends SceneTree
## Check both regional geography and metre-scale access to the waterline.
## godot --headless --path . -s res://tests/hydrology.gd

const AREA := Rect2(-5000.0, -5000.0, 10000.0, 10000.0)
const SIDE := 256
const STEP := 100

var _failed := false
var _sampler := WorldGen.HeightSampler.new()


func _initialize() -> void:
	var original := WorldGen.world_seed
	var reference := WorldGen.lakes_in_rect(AREA)
	for seed_value in [1337, 17, 45817]:
		WorldGen.world_seed = seed_value
		_check_continents()
		_check_lakes()
		_check_heights()
	WorldGen.world_seed = original
	_check(reference == WorldGen.lakes_in_rect(AREA), "Seed replay changed lake positions")
	quit(1 if _failed else 0)


func _check(condition: bool, message: String) -> void:
	if not condition and not _failed:
		push_error(message)
		_failed = true


## Flood-fill a 25.6 km square. Insist on multiple contiguous landmasses
## large enough for exploration, separated by swimmable ocean.
func _check_continents() -> void:
	var land := PackedByteArray()
	land.resize(SIDE * SIDE)
	var sea := 0
	var deep := 0
	for z in SIDE:
		for x in SIDE:
			var height := _sampler.get_height((x - SIDE / 2) * STEP, (z - SIDE / 2) * STEP)
			if height < WorldGen.SEA_LEVEL:
				sea += 1
				if height < WorldGen.SEA_LEVEL - 5.0:
					deep += 1
			else:
				land[x + z * SIDE] = 1
	var large := 0
	var largest := 0
	for i in land.size():
		if land[i] == 0:
			continue
		var cells := _flood(land, i)
		if cells >= 400:
			large += 1
		largest = maxi(largest, cells)
	var fraction := float(sea) / land.size()
	print("Seed ", WorldGen.world_seed, " ocean ", snappedf(fraction * 100, 0.1),
		"%, masses over 4 km² ", large, ", largest km² ", largest * 0.01)
	_check(fraction > 0.28 and fraction < 0.72 and deep * 2 > sea, "Ocean extent or depth")
	_check(large >= 2 and largest >= 1600, "Insufficient contiguous land")


func _flood(land: PackedByteArray, start: int) -> int:
	var pending := PackedInt32Array([start])
	land[start] = 0
	var i := 0
	while i < pending.size():
		var cell := pending[i]
		i += 1
		for step in [-SIDE, -1, 1, SIDE]:
			var next: int = cell + step
			if next < 0 or next >= land.size() or land[next] == 0:
				continue
			if absi(next % SIDE - cell % SIDE) > 1:
				continue
			pending.append(next)
			land[next] = 0
	return pending.size()


func _check_lakes() -> void:
	var lakes := WorldGen.lakes_in_rect(AREA)
	var forest := 0
	var nearest := INF
	for lake in lakes:
		var p: Vector2 = lake.center
		nearest = minf(nearest, p.length())
		if WorldGen.get_biome(p.x, p.y) == WorldGen.Biome.FOREST:
			forest += 1
		_check(WorldGen.get_water_level(p.x, p.y) == lake.level, "Lake level disagrees with disk")
		_check(WorldGen.get_water_depth(p.x, p.y) > 2.5, "Shallow lake centre")
		_check(WorldGen.lakes_in_rect(Rect2(p, Vector2.ONE)) == [lake], "Lake lookup")
		for i in 8:
			var axis := Vector2.from_angle(TAU * i / 8.0)
			var rim: Vector2 = p + axis * lake.radius
			_check(WorldGen.get_height(rim.x, rim.y) > lake.level + 1.0, "Exposed water disk edge")
			for d in range(1, ceili(lake.radius), 2):
				var point := p + axis * d
				var y := _sampler.get_height(point.x, point.y)
				if y >= lake.level - 1.5 and y <= lake.level + 0.5:
					_check(_sampler.get_normal(point.x, point.y).y > cos(deg_to_rad(50.0)), "Steep lake exit")
	print("Lakes ", lakes.size(), ", forest lakes ", forest, ", nearest ", roundi(nearest), " m")
	_check(lakes.size() > 40 and forest > 8 and lakes.size() - forest > 8, "Lake distribution")
	if WorldGen.world_seed == 1337:
		_check(nearest < 500.0, "No nearby lake")


func _check_heights() -> void:
	for point in [Vector2.ZERO, Vector2(29, 210), Vector2(23, 265)]:
		_check(WorldGen.get_water_level(point.x, point.y) == -INF, "Submerged starting area")
	for z in range(-2400, 2400, 127):
		for x in range(-2400, 2400, 79):
			var height := WorldGen.get_height(x, z)
			_check(height == _sampler.get_height(x, z), "Worker and direct heights disagree")
			var level := WorldGen.get_water_level(x, z)
			_check(level == WorldGen.get_water_level_at_height(x, z, height), "Water query mismatch")
			_check(maxf(0, level - height) == WorldGen.get_water_depth(x, z), "Depth mismatch")
			if absf(height - WorldGen.SEA_LEVEL) < 1.5:
				_check(WorldGen.get_slope_degrees(x, z) < 50.0, "Steep sea exit")
