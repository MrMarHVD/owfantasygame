class_name RuinSites
extends RefCounted
## One potential ruin inside each 4 × 4 chunk region. Most candidates fail
## the terrain checks. No site depends on which chunks are currently loaded.

const SITE_SALT := 9217
const LAYOUT_SALT := 9218
const RADIUS := 12.0
const MARGIN := 16.0
const MAX_RELIEF := 1.6


static func site(coord: Vector2i) -> Dictionary:
	# Signed shifts floor negative coordinates too. Choosing one of the
	# inside four chunks leaves at least 160 m between candidate centres.
	var region := Vector2i(coord.x >> 2, coord.y >> 2)
	var bits := WorldGen.chunk_seed(region, SITE_SALT)
	var owner := region * 4 + Vector2i(1 + (bits & 1), 1 + ((bits >> 1) & 1))
	if coord != owner:
		return {}
	var jitter := Vector2((bits >> 2) & 1023, (bits >> 12) & 1023) / 1023.0
	var center := Vector2(owner) * WorldGen.CHUNK_SIZE + Vector2.ONE * MARGIN \
			+ jitter * (WorldGen.CHUNK_SIZE - 2.0 * MARGIN)
	if WorldGen.atlas and WorldGen.atlas.roads.distance_to(center) < RADIUS + 5.0:
		return {}
	if WorldGen.get_forest_weight(center.x, center.y) < 0.8 or not _suitable(owner, center):
		return {}
	return {"center": center, "seed": WorldGen.chunk_seed(owner, LAYOUT_SALT)}


static func _suitable(owner: Vector2i, center: Vector2) -> bool:
	var low := WorldGen.get_height(center.x, center.y)
	var high := low
	if low < WorldGen.SEA_LEVEL + MAX_RELIEF or WorldGen.get_water_level_at_height(center.x, center.y, low) != -INF:
		return false
	# Check the footprint, including the approaches around the gate and
	# the courtyard inside it. Discard steep candidates as early as possible.
	for ring: int in [2, 1]:
		var samples: int = ring * 8
		for i in samples:
			var p := center + Vector2.from_angle(i * TAU / samples) * (RADIUS * ring * 0.5)
			var h := WorldGen.get_height(p.x, p.y)
			low = minf(low, h)
			high = maxf(high, h)
			if high - low > MAX_RELIEF or WorldGen.get_biome(p.x, p.y) != WorldGen.Biome.FOREST:
				return false
			if WorldGen.get_water_level_at_height(p.x, p.y, h) != -INF:
				return false
	# Leave existing glades and their boulder formations intact, including
	# any outcrop extending into this chunk from a neighbouring clearing.
	for x in range(-1, 2):
		for z in range(-1, 2):
			for clearing in WorldGen.get_clearings(owner + Vector2i(x, z)):
				if center.distance_squared_to(clearing) < 22.0 * 22.0:
					return false
	return true
