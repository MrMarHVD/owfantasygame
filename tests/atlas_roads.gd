extends SceneTree
## godot --headless --path . -s res://tests/atlas_roads.gd

const Regions := preload("res://scripts/world/atlas/regions.gd")
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok and not _failed:
		_failed = true
		push_error(message)


func _run() -> void:
	WorldGen.atlas = WorldGen.AtlasLand.new()
	TerrainSurface.warm_up()
	_check_network()
	_check_surface()
	_check_scatter()
	WorldGen.atlas = null
	_check(TerrainSurface.get_cover(0, 0, WorldGen.ClearingSampler.new()).a == 1.0, "Atlas mask leaked")
	quit(int(_failed))


func _check_network() -> void:
	var roads := WorldGen.atlas.roads
	var graph := {}
	var steepest := 0.0
	var length := 0.0
	for path in roads.paths:
		for i in range(1, path.size()):
			var a := path[i - 1]
			var b := path[i]
			graph.get_or_add(a, []).append(b)
			graph.get_or_add(b, []).append(a)
			length += a.distance_to(b)
			var count := ceili(a.distance_to(b))
			for j in count:
				var point := a.lerp(b, float(j) / count)
				_check(roads.distance_to(point) < 0.01, "Gap in indexed lane")
				_check(WorldGen.get_height(point.x, point.y) > WorldGen.SEA_LEVEL + 2, "Road below beach")
				steepest = maxf(steepest, WorldGen.get_slope_degrees(point.x, point.y))
	_check(steepest < 40.0, "Grade exceeds walking limit")
	print("Surveyed %.2f km, maximum slope %.1f degrees" % [length / 1000, steepest])
	var visited := {}
	for landing: Vector2 in [Vector2(612, 844), Vector2(879, 1037), Vector2(769, 824),
			Vector2(879, 824), Vector2(971, 848), Vector2(831, 905), Vector2(906, 903)]:
		var start := Regions.world(landing)
		_check(start in graph and start not in visited, "Missing landing or route across open water")
		var stack := [start]
		while not stack.is_empty():
			var vertex: Vector2 = stack.pop_back()
			if vertex not in visited:
				visited[vertex] = true
				stack.append_array(graph.get(vertex, []))
		if landing == Vector2(612, 844):
			for town: Vector2 in [Vector2(204, 83), Vector2(283, 751), Vector2(1088, 814), Vector2(924, 144)]:
				_check(Regions.world(town) in visited, "Missing mainland road")
	_check(visited.size() == graph.size() and Regions.world(Vector2(878, 1161)) in visited, "Disconnected road")


func _check_surface() -> void:
	var road := WorldGen.atlas.roads
	var terrain := TerrainStreamer.new()
	terrain.material = preload("res://assets/shaders/terrain_material.tres").duplicate()
	terrain._ready()
	var material := terrain.material as ShaderMaterial
	_check(material.get_shader_parameter("lane_width") == 2 * road.HALF_WIDTH, "Missing lane material")
	for key in ["trail", "trail_normal", "trail_arm"]:
		_check(material.get_shader_parameter(key) != null, "Missing gravel scan")
	terrain.free()
	for point in road.paths[0]:
		var origin := (point / 64).floor() * 64
		var mesh := TerrainMesher.build_node_arrays(origin.x, origin.y, 64, 64, TerrainMesher.build_indices(64))
		var collider := TerrainMesher.build_collision_heights(Vector2i(origin / 64), 65)
		var local := point.round() - origin
		var i := int(local.y * 65 + local.x)
		_check(mesh[Mesh.ARRAY_COLOR][i].a < 0.16, "Road missing on terrain")
		_check(mesh[Mesh.ARRAY_VERTEX][i].y == collider[i], "Grade detached from collision")
		_check(TerrainSurface.get_cover(point.x, point.y, WorldGen.ClearingSampler.new(), 0).a == 0, "Grass on trail")


func _check_scatter() -> void:
	var world := preload("res://scenes/world/world.tscn").instantiate()
	root.add_child(world)
	var vegetation := preload("res://scenes/world/vegetation.tscn").instantiate()
	vegetation.world_path = NodePath("../World")
	root.add_child(vegetation)
	vegetation._library.generate_now()
	vegetation._snapshot_plant_info()
	var count := 0
	for point in WorldGen.atlas.roads.paths[0]:
		var coord := Vector2i((point / 64).floor())
		var origin := Vector2(coord) * 64
		var holder := {}
		vegetation._compute_chunk(coord, holder)
		for item: Dictionary in holder.items:
			if item.kind != "collision":
				continue
			for shape: Dictionary in item.shapes:
				var p: Vector3 = shape.position if shape.type == "trunk" else shape.transform.origin
				_check(WorldGen.atlas.roads.distance_to(origin + Vector2(p.x, p.z)) > 3.4, "Road blocked")
				count += 1
	_check(count > 0, "Expected trees along the Amenge walk")
	vegetation.free()
	world.free()
