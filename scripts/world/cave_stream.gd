extends Node
## TerrainMesher cuts entrances at these same coordinates. Subscribe on
## every streamed World, including exploration previews and creative mode.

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
	cave.build(site, site.seed == showcase_seed)
	caves[coord] = cave


func _unload_chunk(coord: Vector2i) -> void:
	caves.erase(coord)


func _process(_delta: float) -> void:
	var depth := 0.0
	if not caves.is_empty():
		var feet: Vector3 = get_parent()._player_position()
		for cave: OreicDen in caves.values():
			depth = maxf(depth, cave.update_visit(feet, _clock.is_night()))
	_clock.set_underground(depth)
