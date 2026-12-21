extends Node
## A small, deterministic herd per suitable patch of streamed grassland.
## The home chunk owns each group even when flight or pursuit takes it outside.

const HORSE := preload("res://scenes/characters/wild_horse.tscn")
const SHEEP := preload("res://scenes/characters/wild_sheep.tscn")
const CATTLE := preload("res://scenes/characters/wild_cattle.tscn")
const WOLF := preload("res://scenes/characters/wild_wolf.tscn")
const HERD_SALT := 710
const START_PASTURE := Vector2i(-1, 0)
const START_GROUPS := {
	START_PASTURE: HORSE,
	Vector2i(1, 0): SHEEP,
	Vector2i(0, -1): CATTLE,
	Vector2i(-1, -1): WOLF,
}

@onready var _world := $"../World"
@onready var _player: CharacterBody3D = $"../Player"


func _ready() -> void:
	_world.chunk_loaded.connect(_populate)


func _populate(coord: Vector2i, chunk: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = WorldGen.chunk_seed(coord, HERD_SALT)
	# One species per patch. Keep the original horse roll and placement.
	var species: PackedScene = START_GROUPS.get(coord)
	if not species:
		var roll := rng.randf()
		if roll < 0.075:
			species = HORSE
		elif roll < 0.125:
			species = SHEEP
		elif roll < 0.165:
			species = CATTLE
		elif roll < 0.19:
			species = WOLF
		else:
			return
	var minimum := 2 if species == WOLF else 3
	var maximum := 3 if species == WOLF else 5
	for attempt in (48 if START_GROUPS.has(coord) else 8):
		var low := 13.0
		var high := 21.0 if coord == START_PASTURE else WorldGen.CHUNK_SIZE - low
		var x := rng.randf_range(low, high)
		if coord == START_PASTURE:
			x = WorldGen.CHUNK_SIZE - x
		var center := chunk.global_position + Vector3(x, 0, rng.randf_range(low, high))
		if not _has_pasture(center):
			continue
		if WorldGen.get_slope_degrees(center.x, center.z) > 10 or TerrainSurface.get_dirt_amount(center.x, center.z) > 0.5:
			continue
		var count := rng.randi_range(minimum, maximum)
		var points: Array[Vector3] = []
		var angle := rng.randf() * TAU
		for i in count:
			var ray := Vector3.BACK.rotated(Vector3.UP, angle + TAU * i / count)
			var p := center + ray * rng.randf_range(3.0, 6.0)
			if WorldGen.get_water_level(p.x, p.z) == -INF and WorldGen.get_slope_degrees(p.x, p.z) < 14:
				points.append(p)
		if points.size() < minimum:
			continue
		for p in points:
			var animal := species.instantiate() as HerdAnimal
			animal.position = chunk.to_local(p)
			chunk.add_child(animal)
			animal.start(center, rng.randi(), _player)
			animal.combatant.struck.connect(_on_strike)
		return


## Sample the home and its perimeter, allowing 10 m of wandering and room
## for the animal. Clearings still belong to the forest and may hold rocks.
func _has_pasture(center: Vector3) -> bool:
	if not _dry_grassland(center.x, center.z):
		return false
	for i in 8:
		var sample_point := Vector2(center.x, center.z) + Vector2.from_angle(i * TAU / 8.0) * 12.0
		if not _dry_grassland(sample_point.x, sample_point.y):
			return false
	return true


func _dry_grassland(x: float, z: float) -> bool:
	if WorldGen.atlas:
		# Snow, basalt and bare snags also have zero forest weight.
		var region := WorldGen.atlas.regions.region_at(x, z)
		if region in [&"dead", &"frostfall", &"strand", &"volcano", &"islet3", &"tarn"]:
			return false
		if WorldGen.get_height(x, z) - WorldGen.SEA_LEVEL > 130.:
			return false
	return WorldGen.get_forest_weight(x, z) <= 0.0 and WorldGen.get_water_level(x, z) == -INF


func _on_strike(_attacker: Combatant, point: Vector3, direction: Vector3, _type: StringName, damage: float) -> void:
	if damage <= 0.0:
		return
	var chunk: Node3D = _world.get_chunk_root(WorldGen.chunk_coord_for(point))
	if chunk:
		BloodSpill.create(chunk, point, direction)
