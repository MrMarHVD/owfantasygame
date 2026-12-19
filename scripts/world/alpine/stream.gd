extends Node3D
## Keep the seven original viewpoints resident. Beyond the valley, load
## walkable terrain ahead of the player, then the forests and distant skyline.

const Region := preload("region.gd")
const Valley := preload("valley.gd")
const Ground := preload("ground.gd")
const Flowers := preload("flowers.gd")
const River := preload("river.gd")
const DETAIL := 133.0
const WOODS := 715.0
const HORIZON := 1160.0
const WORKERS := 3

var _land: Valley
var _plants: Flowers
var _trees: Dictionary
var _rocks := River.sculpts()
var _soil := Ground.soil()
var _loaded: Dictionary[Vector2i, int] = {}
var _surfaces: Dictionary[Vector2i, MeshInstance3D] = {}
var _tasks: Dictionary[Vector2i, Region] = {}
var _wanted := {}
var _queue: Array[Vector2i] = []
var _last := Vector2.INF


func start(land: Valley, trees: Dictionary, plants: Flowers) -> void:
	_land = land
	_trees = trees
	_plants = plants
	_preview(Vector2(-35, 66))


func _preview(focus: Vector2) -> void:
	_refresh(focus)
	# Establish the skyline before the first frame, even during a survey.
	for key: Vector2i in _wanted:
		if _loaded.has(key):
			continue
		var region := Region.new(key, 12)
		region.generate(_trees.radii, _rocks)
		_install(region)
	_refresh(_last)


func _exit_tree() -> void:
	for region: Region in _tasks.values():
		WorkerThreadPool.wait_for_task_completion(region.task)
		region.root.free()
	_tasks.clear()


func _install(region: Region) -> void:
	var key := region.key
	_retire(key)
	region.enter(self, _soil, _trees, _plants)
	_loaded[key] = region.step
	_surfaces[key] = region.root
	if region.step == 1:
		_land.neighbours[key] = region.land


func _retire(key: Vector2i) -> void:
	if not _loaded.has(key):
		return
	var old := _surfaces[key]
	_surfaces.erase(key)
	remove_child(old)
	old.queue_free()
	_loaded.erase(key)
	_land.neighbours.erase(key)


func _refresh(focus: Vector2) -> void:
	_last = focus
	_wanted.clear()
	_queue.clear()
	var center := Valley.tile_at(focus.x, focus.y)
	var distances := {}
	for z in range(center.y - 9, center.y + 10):
		for x in range(center.x - 11, center.x + 12):
			var key := Vector2i(x, z)
			var area := Rect2(Valley.bounds(key))
			if Valley.HOME.has_point(area.get_center()):
				continue
			var distance := focus.distance_to(focus.clamp(area.position, area.end))
			var previous: int = _loaded.get(key, 0)
			if distance > HORIZON + (65 if previous else 0):
				continue
			var step := 12
			if distance < DETAIL + (42 if previous == 1 else 0):
				step = 1
			elif distance < WOODS + (65 if previous == 4 else 0) or (z in [-6, -5] and absi(x) <= 3):
				step = 4
			_wanted[key] = step
			if previous != step and not _tasks.has(key):
				_queue.append(key)
				distances[key] = distance
	for key: Vector2i in _loaded.keys():
		if not _wanted.has(key):
			_retire(key)
	_queue.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return distances[a] > distances[b])


func follow(p: Vector3) -> void:
	var focus := Vector2(p.x, p.z)
	if focus.distance_squared_to(_last) > 420 * 420:
		_preview(focus)
	elif focus.distance_squared_to(_last) > 20 * 20:
		_refresh(focus)
	# Teleports and unusually fast flight may outrun the queue. Prioritize
	# the occupied cell before the next physics step, including on a seam.
	var key := Valley.tile_at(p.x, p.z)
	if _wanted.has(key) and _loaded.get(key) != 1:
		var region: Region = _tasks.get(key)
		if region:
			WorkerThreadPool.wait_for_task_completion(region.task)
			_tasks.erase(key)
			if region.step != 1:
				region.root.free()
				region = null
		if not region:
			region = Region.new(key, 1)
			region.generate(_trees.radii, _rocks)
		_queue.erase(key)
		_install(region)


func _process(_delta: float) -> void:
	for key: Vector2i in _tasks.keys():
		var region := _tasks[key]
		if not WorkerThreadPool.is_task_completed(region.task):
			continue
		WorkerThreadPool.wait_for_task_completion(region.task)
		_tasks.erase(key)
		if _wanted.get(key) != region.step:
			region.root.free()
			if _wanted.has(key) and _wanted[key] != _loaded.get(key):
				_queue.append(key)
		else:
			_install(region)
			if region.step == 1:
				break
	while _tasks.size() < WORKERS and not _queue.is_empty():
		var key: Vector2i = _queue.pop_back()
		var region := Region.new(key, _wanted[key])
		_tasks[key] = region
		region.task = WorkerThreadPool.add_task(region.generate.bind(_trees.radii, _rocks), false, "Alpine terrain")
