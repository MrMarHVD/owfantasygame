extends Node
## A small, deterministic herd per suitable patch of streamed grassland.
## The home radius keeps horses and corpses inside their owning chunk.

const HORSE := preload("res://scenes/characters/wild_horse.tscn")
const HERD_SALT := 710
const START_PASTURE := Vector2i(-1, 0)

@onready var _world := $"../World"
@onready var _player: CharacterBody3D = $"../Player"


func _ready() -> void:
	_world.chunk_loaded.connect(_populate)


func _populate(coord: Vector2i, chunk: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = WorldGen.chunk_seed(coord, HERD_SALT)
	if coord != START_PASTURE and rng.randf() >= 0.075:
		return
	for attempt in 8:
		var low := 13.0
		var high := 21.0 if coord == START_PASTURE else WorldGen.CHUNK_SIZE - low
		var x := rng.randf_range(low, high)
		if coord == START_PASTURE:
			x = WorldGen.CHUNK_SIZE - x
		var center := chunk.global_position + Vector3(x, 0, rng.randf_range(low, high))
		if WorldGen.get_slope_degrees(center.x, center.z) > 10 or TerrainSurface.get_dirt_amount(center.x, center.z) > 0.5:
			continue
		var count := rng.randi_range(3, 5)
		var points: Array[Vector3] = []
		var angle := rng.randf() * TAU
		for i in count:
			var ray := Vector3.BACK.rotated(Vector3.UP, angle + TAU * i / count)
			var p := center + ray * rng.randf_range(3.0, 6.0)
			if WorldGen.get_slope_degrees(p.x, p.z) < 14:
				points.append(p)
		if points.size() < 3:
			continue
		for p in points:
			var horse := HORSE.instantiate() as WildHorse
			horse.position = chunk.to_local(p)
			chunk.add_child(horse)
			horse.start(center, rng.randi(), _player)
			horse.combatant.struck.connect(_on_strike)
		return


func _on_strike(attacker: Combatant, point: Vector3, direction: Vector3, _type: StringName, damage: float) -> void:
	if damage <= 0.0:
		return
	var chunk: Node3D = _world.get_chunk_root(WorldGen.chunk_coord_for(point))
	if chunk:
		BloodSpill.create(chunk, point, direction)
		if attacker.get_parent() == _player:
			_player.animator.stain_blade(chunk)
