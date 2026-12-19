extends Node
## TerrainMesher cuts entrances at these same coordinates. Subscribe on
## every streamed World, including exploration previews and creative mode.

class Approach:
	var mouth := CaveMouth.new()
	var task: int
	var seed: int

	func _init(site: Dictionary) -> void:
		seed = site.seed
		task = WorkerThreadPool.add_task(mouth.generate.bind(CavePlan.origin(site), seed), false, "Cave mouth")


var _approaches: Dictionary[Vector2i, Approach] = {}
var _retired: Dictionary[int, RefCounted] = {}
var _center := Vector2i.MAX
var _radius := -1
var showcase_seed := -1
var caves: Dictionary[Vector2i, OreicDen] = {}
@onready var _clock := $"../DayNight"


func _ready() -> void:
	get_parent().chunk_loaded.connect(_load_chunk)
	get_parent().chunk_unloaded.connect(_unload_chunk)


func _load_chunk(coord: Vector2i, chunk: Node3D) -> void:
	var site := CaveSites.site(coord)
	if site.is_empty():
		return
	var cave := OreicDen.new()
	cave.name = "OreicDen" if site.den else "Cave"
	cave.position = chunk.to_local(CavePlan.origin(site))
	chunk.add_child(cave)
	# CaveLeaf opens the terrain in this same callback. Never defer the
	# matching surface or collision past it, even on a teleport.
	var pending := _approaches.get(coord) as Approach
	var mouth: CaveMouth
	if pending:
		_approaches.erase(coord)
		WorkerThreadPool.wait_for_task_completion(pending.task)
		if pending.seed == site.seed:
			mouth = pending.mouth
	cave.build(site, site.seed == showcase_seed, mouth)
	caves[coord] = cave


func _unload_chunk(coord: Vector2i) -> void:
	var cave := caves.get(coord) as OreicDen
	if cave:
		# Independent geometry jobs can finish without blocking a teleport.
		cave.retire_jobs(_retired)
		caves.erase(coord)


func _exit_tree() -> void:
	for pending in _approaches.values():
		WorkerThreadPool.wait_for_task_completion(pending.task)
	for task in _retired:
		WorkerThreadPool.wait_for_task_completion(task)


## Warm only the next ring of possible entrances. Ordinarily a whole
## chunk of travel separates this dispatch from the matching terrain cut.
func _prefetch(center: Vector2i, radius: int) -> void:
	_center = center
	_radius = radius
	for coord: Vector2i in _approaches.keys():
		var offset := (coord - center).abs()
		if maxi(offset.x, offset.y) > radius + 1:
			var pending := _approaches[coord]
			_retired[pending.task] = pending.mouth
			_approaches.erase(coord)
	for z in range(-radius, radius + 1):
		for x in range(-radius, radius + 1):
			if maxi(absi(x), absi(z)) != radius:
				continue
			var coord := center + Vector2i(x, z)
			if _approaches.has(coord) or caves.has(coord):
				continue
			var site := CaveSites.site(coord)
			if not site.is_empty():
				_approaches[coord] = Approach.new(site)


func _process(_delta: float) -> void:
	var feet: Vector3 = get_parent()._player_position()
	var center := WorldGen.chunk_coord_for(feet)
	var radius: int = get_parent().content_radius + 1
	if center != _center or radius != _radius:
		_prefetch(center, radius)
	if not _retired.is_empty():
		for task: int in _retired.keys():
			if WorkerThreadPool.is_task_completed(task):
				WorkerThreadPool.wait_for_task_completion(task)
				_retired.erase(task)
	var depth := 0.0
	if not caves.is_empty():
		for cave: OreicDen in caves.values():
			depth = maxf(depth, cave.update_visit(feet, _clock.is_night()))
	_clock.set_underground(depth)
