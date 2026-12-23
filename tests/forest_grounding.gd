extends SceneTree
## Check the roots against the rendered triangles on both sides of world zero.
## godot --headless --path . -s res://tests/forest_grounding.gd


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var world := preload("res://scenes/world/world.tscn").instantiate()
	root.add_child(world)
	var vegetation := preload("res://scenes/world/vegetation.tscn").instantiate()
	vegetation.world_path = NodePath("../World")
	root.add_child(vegetation)
	var count := 0
	var worst := 0.0
	var cells := int(WorldGen.CHUNK_SIZE)
	var indices := TerrainMesher.build_indices(cells)
	for coord in [Vector2i(-2, 4), Vector2i(1, 3)]:
		var origin := WorldGen.chunk_origin(coord)
		var arrays := TerrainMesher.build_node_arrays(origin.x, origin.z, WorldGen.CHUNK_SIZE, cells, indices)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var plants: Dictionary = vegetation._place_forest_plants(coord, origin, {})
		for species: String in plants:
			for plant: Transform3D in plants[species]:
				var p := plant.origin
				var offset := 6 * (int(p.z) * cells + int(p.x))
				var error := INF
				for i in [offset, offset + 3]:
					var hit: Variant = Geometry3D.ray_intersects_triangle(p + Vector3.UP, Vector3.DOWN,
						vertices[indices[i]], vertices[indices[i + 1]], vertices[indices[i + 2]])
					if hit != null:
						error = absf(hit.y - p.y)
						break
				worst = maxf(worst, error)
				count += 1
	print("Ground plants: %d checked, maximum root distance %.6f m" % [count, worst])
	quit(0 if count > 1000 and worst < 0.0001 else 1)
