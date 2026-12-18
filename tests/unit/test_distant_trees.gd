extends TestCase


func test_tile_waits_for_intersecting_terrain_only() -> void:
	var terrain := track(TerrainStreamer.new()) as TerrainStreamer
	var tile := Rect2(-256, 0, 256, 256)
	var coarse := Vector3i(-2, 0, 1)
	var adjacent := Vector3i(0, 0, 2)
	terrain._desired[coarse] = true
	terrain._desired[adjacent] = true
	assert_false(terrain.has_terrain_for(tile), "Trees must wait for the ground underneath")
	terrain._ready_nodes[coarse] = true
	assert_true(terrain.has_terrain_for(tile), "An unloaded neighbour must not hide this grove")


func test_tree_keeps_world_position_across_negative_tile_boundary() -> void:
	var distant := DistantTrees.new()
	var tile := Vector2i(-2, 1)
	var coord := Vector2i(-5, 6)
	var local := Vector3(61, 8, 24)
	var place := func(chunk: Vector2i, _origin: Vector3) -> Dictionary:
		if chunk == coord:
			return {"spruce_b": [Transform3D(Basis.IDENTITY, local)]}
		return {}
	distant._build(tile, place)
	var data: PackedFloat32Array = distant._result.buffer
	assert_eq(data.size(), 16, "One tree should produce one transform and atlas selection")
	if data.size() != 16:
		return
	var origin := WorldGen.chunk_origin(tile * DistantTrees.TILE_CHUNKS)
	assert_eq(origin + Vector3(data[3], data[7], data[11]), WorldGen.chunk_origin(coord) + local)
	assert_eq(Vector2(data[12], data[13]), Vector2(3, 1), "Spruce B occupies the last atlas cell")
