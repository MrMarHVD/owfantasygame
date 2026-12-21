class_name TerrainSurface
extends RefCounted
## Deterministic ground-cover queries shared by the terrain mesher (baked into
## vertex colours for the terrain shader) and the grass field (to keep grass off
## dirt patches and rock). Pure functions of (WorldGen.world_seed, x, z), safe to
## call from worker threads once warmed up on the main thread.

const AtlasSurface := preload("res://scripts/world/atlas/surface.gd")

## Slope (degrees) where grass starts thinning and where it is fully gone.
const GRASS_SLOPE_START := 30.0
const GRASS_SLOPE_END := 38.0

## Metres above still water where bare sediment first gives way to grass
## and where the usual cover returns. Ocean beaches are broader than lake banks.
const OCEAN_SAND := Vector2(0.45, 1.30)
const LAKE_SAND := Vector2(0.25, 0.85)

static var _noise_seed := -1
static var _dirt_noise: FastNoiseLite
static var _dirt_detail_noise: FastNoiseLite


## Call once on the main thread before any worker thread queries.
static func warm_up() -> void:
	WorldGen.get_height(0.0, 0.0)
	_ensure_noises()


## Local water plane, including the dry rim, for grass and prop placement.
## Pass nearby lakes from WorldGen.lakes_in_rect once per small tile.
static func water_plane(x: float, z: float, lakes: Array[Dictionary]) -> float:
	var point := Vector2(x, z)
	for lake in lakes:
		var radius: float = lake.radius
		if point.distance_squared_to(lake.center) <= radius * radius:
			return lake.level
	return WorldGen.SEA_LEVEL


## Amount of bare dirt/soil in [0, 1]. Patches are larger and more common where
## the ground is dry (low WorldGen moisture).
static func get_dirt_amount(x: float, z: float, moisture := -1.0) -> float:
	if _noise_seed != WorldGen.world_seed:
		_ensure_noises()
	if moisture < 0.0:
		moisture = WorldGen.get_moisture(x, z)
	var dryness := 1.0 - moisture
	var patch := _dirt_noise.get_noise_2d(x, z) * 0.5 + 0.5
	var detail := _dirt_detail_noise.get_noise_2d(x, z) * 0.5 + 0.5
	var value := patch * 0.8 + detail * 0.2 + (dryness - 0.5) * 0.25
	return smoothstep(0.62, 0.78, value)


## R = available moisture, G = bare dirt, B = canopy. When the grass field
## supplies a slope, compute blade coverage in A before packing to float32.
## Grass elevation is metres above sea level. Each worker owns its sampler.
static func get_cover(x: float, z: float, clearings: WorldGen.ClearingSampler,
		slope_degrees := -1.0, elevation := 0.0) -> Color:
	var moisture := WorldGen.get_moisture(x, z)
	var dirt := get_dirt_amount(x, z, moisture)
	var forest := WorldGen.get_forest_weight(x, z)
	var clearing := 0.0
	if forest > 0.0:
		# Grass colonises the sunlit gaps between the trees.
		clearing = forest * clearings.get_clearing_weight(x, z)
		moisture += (1.0 - moisture) * 0.36 * clearing
		dirt *= 1.0 - 0.68 * clearing - 0.8 * (forest - clearing)
	var coverage := get_grass_coverage(slope_degrees, dirt) if slope_degrees >= 0.0 else 1.0
	if WorldGen.atlas:
		var roads := WorldGen.atlas.roads
		var offset := roads.distance_to(Vector2(x, z))
		if slope_degrees >= 0.0:
			coverage *= smoothstep(roads.HALF_WIDTH - 0.4, roads.HALF_WIDTH + 0.6, offset)
			var region := WorldGen.atlas.regions.region_at(x, z)
			return AtlasSurface.grass(Color(moisture, dirt, forest - clearing, coverage), region, elevation)
		# The charted islands have no procedural lakes. Use the
		# otherwise empty lake mask to encode road distance instead.
		coverage = minf(1.0, offset / (2.0 * roads.HALF_WIDTH))
	return Color(moisture, dirt, forest - clearing, coverage)


## Grass coverage in [0, 1] from slope (degrees) and dirt amount.
static func get_grass_coverage(slope_degrees: float, dirt_amount: float) -> float:
	var slope_factor := 1.0 - smoothstep(GRASS_SLOPE_START, GRASS_SLOPE_END, slope_degrees)
	return slope_factor * (1.0 - dirt_amount)


static func _ensure_noises() -> void:
	if _noise_seed == WorldGen.world_seed:
		return
	_dirt_noise = FastNoiseLite.new()
	_dirt_noise.seed = WorldGen.world_seed + 101
	_dirt_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_dirt_noise.frequency = 0.012
	_dirt_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	_dirt_noise.fractal_octaves = 3

	_dirt_detail_noise = FastNoiseLite.new()
	_dirt_detail_noise.seed = WorldGen.world_seed + 102
	_dirt_detail_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_dirt_detail_noise.frequency = 0.09
	_dirt_detail_noise.fractal_type = FastNoiseLite.FRACTAL_NONE
	_noise_seed = WorldGen.world_seed
