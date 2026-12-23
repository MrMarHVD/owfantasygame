extends SceneTree
## A crater straddles a chunk edge. One side is already loaded, the other
## finishes building afterwards, then the first side streams back in.

var _plants := preload("res://scenes/world/vegetation.tscn").instantiate()
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var library := VegetationLibrary.new()
	library.generate_now()
	_plants._library = library
	_plants._rock_shapes["rock_boulder_a"] = BoxShape3D.new()
	_plants._snapshot_plant_info()
	_plants._forest_camera = Vector3(0, 1, 5)
	var west := _build(Vector2i.LEFT)
	await physics_frame
	_check(_trunk(-1), "no trunk before excavation")
	_plants.clear_clumps(Vector3(0, 0, 5), 4.2)
	_plants.clear_clumps(Vector3(0, 0, 5), 4.2)
	var center := Vector3(128, 0, 128)
	var shrub := _plants._make_shrub_tile(Vector2i.ZERO, {"shrub_a": _plants._transforms_to_buffer(
		[Transform3D(Basis.IDENTITY, Vector3(1, 0, 5)), Transform3D(Basis.IDENTITY, Vector3(7, 0, 5))], center)}) as Node3D
	root.add_child(shrub)
	_check(shrub.get_child(0)._roots[0] == Vector3.INF, "distant shrub regrew on tile load")
	var east := _build(Vector2i.ZERO)
	await physics_frame
	_verify(west, -1)
	_verify(east, 1)
	_plants._on_chunk_unloaded(Vector2i.LEFT)
	west.free()
	west = _build(Vector2i.LEFT)
	await physics_frame
	_verify(west, -1)
	_check(_plants._distant._removed[Vector2i.LEFT].size() == 1, "billboard cut repeated on reload")
	_plants._flower_pickup.free()
	_plants.free()
	print("Blast plant failures: ", _failures)
	quit(1 if _failures else 0)


func _build(coord: Vector2i) -> Node3D:
	var chunk := Node3D.new()
	chunk.position = WorldGen.chunk_origin(coord)
	root.add_child(chunk)
	_plants._on_chunk_loaded(coord, chunk)
	var placements := []
	var shapes := []
	var side := -1 if coord.x < 0 else 1
	for distance in [1, 7]:
		var local := Vector3(side * distance, 0, 5) - chunk.position
		placements.append(Transform3D(Basis.IDENTITY, local))
		shapes.append({"type": "trunk", "radius": .2, "height": 4.0, "position": local})
	var items := []
	_plants._add_plant_batches(items, "tree", "oak_a", placements, true)
	_plants._add_plant_batches(items, "bush", "shrub_a", placements, true)
	items.append({"kind": "flower", "name": "daisy",
		"buffer": _plants._transforms_to_buffer(placements), "count": placements.size()})
	var rock := Transform3D(Basis.IDENTITY, placements[0].origin + Vector3.FORWARD)
	items.append({"kind": "rock", "name": "rock_boulder_a",
		"buffer": _plants._transforms_to_buffer([rock]), "count": 1})
	shapes.append({"type": "rock", "name": "rock_boulder_a", "transform": rock})
	for item in items:
		_plants._build_item(chunk, item)
	_plants._build_collision(chunk, shapes)
	return chunk


func _trunk(x: float) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(Vector3(x, 1, 4), Vector3(x, 1, 6), 2)
	return not root.world_3d.direct_space_state.intersect_ray(ray).is_empty()


func _verify(chunk: Node3D, side: int) -> void:
	_check(not _trunk(side) and _trunk(side * 7), "wrong trunk collision")
	_check(chunk.get_node("VegetationCollision").get_child(2).disabled, "orphan rock collision")
	for node in chunk.get_children():
		if node is ForestBatch:
			_check(node._roots[0] == Vector3.INF and node._roots[1].is_finite(), "LOD retained cleared root")
			if node._shadow:
				_check(node._shadow._roots[0] == Vector3.INF, "orphan shadow")
		elif node.has_meta("rock_roots"):
			_check(node.multimesh.visible_instance_count == 0, "orphan boulder")
		elif node.has_meta("flower_buffer"):
			_check(node.multimesh.visible_instance_count == 1, "flower count")
			var p := FlowerPickup._origin(node.get_meta("flower_buffer"), 0, 12)
			_check((node.global_position + p).x == side * 7, "wrong flower remains available")


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		_failures += 1
