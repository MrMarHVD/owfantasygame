extends TestCase


func test_starting_meadow_and_nearby_forest() -> void:
	for x in range(-110, 111, 10):
		for z in range(-110, 111, 10):
			if x * x + z * z <= 110 * 110:
				assert_eq(WorldGen.get_forest_weight(x, z), 0.0, "Spawn meadow")
	var woods := 0
	for z in range(150, 351, 5):
		if WorldGen.get_canopy(0, z) > 0.9:
			woods += 1
	assert_true(woods >= 20, "Expected dense woodland within walking distance along +Z")


func test_woodland_cover_and_seed_repeatability() -> void:
	var original := WorldGen.world_seed
	var sample := _sample_cover()
	WorldGen.world_seed = -101
	assert_true(_sample_cover() != sample, "Changing the seed must move forests")
	WorldGen.world_seed = original
	assert_eq(_sample_cover(), sample, "Reloading a seed must restore the same woods")


func _sample_cover() -> PackedByteArray:
	var sample := PackedByteArray()
	var forest := 0
	var open := 0
	for x in range(-4096, 4096, 64):
		for z in range(-4096, 4096, 64):
			var biome := WorldGen.get_biome(x, z)
			sample.append(biome)
			if biome == WorldGen.Biome.FOREST:
				forest += 1
				if WorldGen.get_clearing_weight(x, z) > 0.5:
					open += 1
	assert_true(forest > sample.size() * 0.25 and forest < sample.size() * 0.35,
		"Expected broad woodland patches mixed with grassland")
	assert_true(open > forest * 0.02 and open < forest * 0.09, "Clearings should be occasional")
	return sample


func test_clearings_have_one_owner_and_span_chunk_edges() -> void:
	var crossed := 0
	for x in range(-12, 12):
		for z in range(-12, 12):
			var coord := Vector2i(x, z)
			for centre in WorldGen.get_clearings(coord):
				var position := Vector3(centre.x, 0, centre.y)
				assert_eq(WorldGen.chunk_coord_for(position), coord, "Clearing ownership")
				assert_eq(WorldGen.get_forest_weight(centre.x, centre.y), 1.0)
				assert_eq(WorldGen.get_biome(centre.x, centre.y), WorldGen.Biome.FOREST)
				assert_eq(WorldGen.get_canopy(centre.x, centre.y), 0.0)
				for side in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
					var point: Vector3 = position + side * 6.0
					if WorldGen.chunk_coord_for(point) != coord:
						crossed += 1
						assert_eq(WorldGen.get_clearing_weight(point.x, point.z), 1.0,
							"Clearing cut off at chunk boundary")
	assert_true(crossed > 0, "No cross-chunk openings sampled")


func test_clearing_sampler_matches_direct_queries_after_travel_and_reseeding() -> void:
	var sampler := WorldGen.ClearingSampler.new()
	var original := WorldGen.world_seed
	for map_seed in [original, -101, original]:
		WorldGen.world_seed = map_seed
		# Visit the same glade on both sides of each seed change.
		for point in [Vector2(48, 303), Vector2(-210, 298), Vector2(48, 303)]:
			for dx in range(-28, 29):
				var x: float = point.x + dx
				var z: float = point.y
				assert_eq(sampler.get_clearing_weight(x, z), WorldGen.get_clearing_weight(x, z))
