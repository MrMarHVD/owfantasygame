class_name CaveSites
extends RefCounted
## One candidate chunk per four-by-four region. The façade, grass cut and
## approach fit one owner, while the underground rooms can cross its border.
## The integer threshold aligns exactly with the finest terrain and Jolt grids.

const SITE_SALT := 9351
const LAYOUT_SALT := 9352
const FOOTPRINT := Rect2(-9, -17, 18, 23)
const APPROACH := Rect2(-5.5, 4, 11, 7)


static func reserved(local: Vector2) -> bool:
	return FOOTPRINT.has_point(local) or APPROACH.has_point(local)


static func site(coord: Vector2i) -> Dictionary:
	var region := Vector2i(coord.x >> 2, coord.y >> 2)
	var bits := WorldGen.chunk_seed(region, SITE_SALT)
	var owner := region * 4 + Vector2i(1 + (bits & 1), 1 + ((bits >> 1) & 1))
	if coord != owner or (absi(coord.x) <= 1 and absi(coord.y) <= 1):
		return {}
	if not RuinSites.site(coord).is_empty():
		return {}
	var rng := RandomNumberGenerator.new()
	rng.seed = bits
	var origin := Vector2(coord) * WorldGen.CHUNK_SIZE
	for attempt in 6:
		var center := origin + Vector2(rng.randi_range(18, 46), rng.randi_range(24, 49))
		if WorldGen.atlas and WorldGen.atlas.roads.distance_to(center) < 23.0:
			continue
		if WorldGen.get_forest_weight(center.x, center.y) < 0.8 or not _suitable(center):
			continue
		return {"center": center, "seed": WorldGen.chunk_seed(coord, LAYOUT_SALT), "den": (bits >> 2) % 3 == 0}
	return {}


static func _suitable(center: Vector2) -> bool:
	var sampler := WorldGen.HeightSampler.new()
	var ground := sampler.get_height(center.x, center.y)
	# Leave a margin below the deepest floor for the ocean. Reject the
	# whole lake disk, even where the visible shore is currently dry.
	if ground < WorldGen.SEA_LEVEL + 12.0:
		return false
	for x in [-2, 0, 2]:
		if absf(sampler.get_height(center.x + x, center.y + 2) - ground) > 0.50:
			return false
	if not WorldGen.lakes_in_rect(Rect2(center - Vector2(25, 63), Vector2(50, 78))).is_empty():
		return false
	# Keep the sloping approach and the chamber roofs below the hillside.
	for depth in range(13, 24, 2):
		for x in range(-4, 5, 2):
			if sampler.get_height(center.x + x, center.y - depth) < ground + 4.5 - depth * (10.0 / 24.0):
				return false
	for z in range(-62, -21, 4):
		for x in range(-24, 25, 4):
			if sampler.get_height(center.x + x, center.y + z) < ground - 3.6:
				return false
	for x in range(-6, 7, 3):
		for z in range(4, 13, 4):
			if WorldGen.get_forest_weight(center.x + x, center.y + z) <= 0.5 \
					or absf(sampler.get_height(center.x + x, center.y + z) - ground) > 2.5:
				return false
	return true
