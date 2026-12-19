extends SceneTree
## godot --headless --path . -s res://tests/landmark_survey.gd

const Survey := preload("res://scripts/ui/map/landmark_survey.gd")
const EXTENT := 32
var _failed := false


func _initialize() -> void:
	var original := WorldGen.world_seed
	for world_seed in [1337, 42]:
		WorldGen.world_seed = world_seed
		_compare_to_stream()
	WorldGen.world_seed = original
	quit(int(_failed))


func _check(condition: bool, message: String) -> void:
	if not condition and not _failed:
		push_error(message)
		_failed = true


func _compare_to_stream() -> void:
	var expected: Dictionary[Vector2, StringName] = {}
	for x in range(-EXTENT, EXTENT):
		for z in range(-EXTENT, EXTENT):
			var chunk := Vector2i(x, z)
			var ruin := RuinSites.site(chunk)
			if not ruin.is_empty():
				expected[ruin.center] = &"ruin"
			var cave := CaveSites.site(chunk)
			if not cave.is_empty():
				expected[cave.center] = &"den" if cave.den else &"cave"
	for kind: StringName in [&"ruin", &"cave", &"den"]:
		_check(kind in expected.values(), "Missing fixture for " + kind)

	var survey := Survey.new()
	var half := Vector2.ONE * (EXTENT * WorldGen.CHUNK_SIZE)
	var task := WorkerThreadPool.add_task(survey.survey.bind(Rect2(-half, half * 2.0)))
	WorkerThreadPool.wait_for_task_completion(task)
	for site in survey.sites:
		_check(expected.get(site.position) == site.kind, "Unexpected landmark at %s" % site.position)
		_check(not site.label.is_empty(), "Missing landmark label")
		expected.erase(site.position)
		# Split the owner chunk exactly at this site. Only the south-east
		# tile should include it, regardless of world coordinate signs.
		for z in [-1, 0]:
			for x in [-1, 0]:
				var bounds := Rect2(site.position + Vector2(x, z), Vector2.ONE)
				var tile := Survey.in_rect(bounds)
				_check(tile.size() == int(x == 0 and z == 0), "Wrong owner tile at %s" % site.position)
	_check(expected.is_empty(), "Map omitted a generated landmark")
	print("Seed %d, %d landmarks surveyed" % [WorldGen.world_seed, survey.sites.size()])
