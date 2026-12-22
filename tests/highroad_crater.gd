extends SceneTree
## Check an impact beside a rut where four terrain patches meet.
## godot --headless --path . --fixed-fps 60 -s res://tests/highroad_crater.gd

const SITE := Vector2(-11, 234)
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		_failed = true


func _run() -> void:
	var terrain := HighroadTerrain.new()
	var road := HighroadLane.new()
	root.add_child(terrain)
	terrain.build()
	root.add_child(road)
	road.build()
	await physics_frame
	var intact := HighroadTerrain.visual_height(SITE.x, SITE.y)
	var hit := Vector3(SITE.x, intact, SITE.y)
	var grass := HighroadForestFloor.plant_batch(BoxMesh.new(), [
			Transform3D(Basis.IDENTITY, hit), Transform3D(Basis.IDENTITY, hit + Vector3.RIGHT * 7)],
			Vector2(20, 30), true)
	root.add_child(grass)
	_check(terrain.is_in_group(&"blast_terrain"), "Terrain missing from blast targets")
	_check(not terrain.excavate(hit + Vector3.UP * 3, 4.0), "Air burst cut the ground")
	_check(not terrain.excavate(Vector3.ZERO, 4.0), "Blast undermined town foundations")
	var now := Time.get_ticks_usec()
	_check(terrain.excavate(hit, 4.0), "Impact failed to cut terrain")
	print("Highroad four-patch excavation took %.2f ms" % ((Time.get_ticks_usec() - now) * .001))
	await physics_frame
	await physics_frame
	var floor_y := terrain.ground_height(SITE.x, SITE.y)
	_check(absf(intact - floor_y - 1.32) < .001, "Incorrect crater depth")
	# Dummy rendering returns identity transforms for every instance.
	if DisplayServer.get_name() != "headless":
		_check(grass.multimesh.visible_instance_count == 1 and
				grass.multimesh.get_instance_transform(0).origin.x > hit.x + 6, "Uprooted wrong cover")
	_check(terrain.excavate(Vector3(SITE.x, floor_y, SITE.y), 4.0), "Repeat hit missed bare earth")
	_check(is_equal_approx(floor_y, terrain.ground_height(SITE.x, SITE.y)), "Repeat hit dug a shaft")
	_check(is_equal_approx(intact, HighroadTerrain.visual_height(SITE.x, SITE.y)), "Changed placement grid")
	var copies := 0
	for patch in terrain._patches.values():
		var box: AABB = patch.tile.get_aabb()
		if not Rect2(box.position.x, box.position.z, box.size.x, box.size.z).grow(.01).has_point(SITE):
			continue
		var arrays: Array = patch.tile.mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for i in vertices.size():
			var point := vertices[i]
			if Vector2(point.x, point.z) == SITE:
				copies += 1
				_check(absf(point.y - floor_y) < .001, "Open terrain seam")
				_check(arrays[Mesh.ARRAY_COLOR][i].b > .9, "Missing excavated soil")
	_check(copies == 4, "Expected four shared corners")
	var track := 0
	for node in road.get_children():
		if not node is MeshInstance3D:
			continue
		for p: Vector3 in node.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			if Vector2(p.x, p.z).distance_squared_to(SITE) < 4.0:
				track += 1
				_check(p.y < terrain.ground_height(p.x, p.z), "Road bridged crater")
	_check(track > 100, "Missed road surface")
	var space := root.world_3d.direct_space_state
	for direction: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		for distance: float in [.01, 1.77, 3.7, 4.5]:
			var pos := SITE + direction * distance
			var y := terrain.ground_height(pos.x, pos.y)
			var p := Vector3(pos.x, y, pos.y)
			var result := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 3, p - Vector3.UP, 1))
			_check(not result.is_empty() and result.position.distance_to(p) < .002, "Stale collision at %s" % p)
			if distance > 4:
				_check(is_equal_approx(y, HighroadTerrain.visual_height(pos.x, pos.y)), "Blast spread too far")
	var next := hit + Vector3.RIGHT * 2
	next.y = terrain.ground_height(next.x, next.z)
	_check(terrain.excavate(next, 4.0), "Overlap missed crater wall")
	_check(is_equal_approx(floor_y, terrain.ground_height(SITE.x, SITE.y)), "Overlap changed original floor")
	_check(next.y - terrain.ground_height(next.x, next.z) > .4, "Overlap left original wall")
	road.free()
	grass.free()
	await _check_trees(terrain)
	terrain.free()
	if not _failed:
		print("Highroad crater passed")
	quit(1 if _failed else 0)


func _check_trees(terrain: HighroadTerrain) -> void:
	var forest := HighroadForest.new()
	root.add_child(forest)
	forest.library.generate_now()
	# Two mature trees in one set of batches, with a shared root mesh.
	for z in [202.0, 214.0]:
		_check(forest._plant(HighroadPlan.road_x(z) + 7.2, z, 1, 1.3, .2, true), "Missing test oak")
	if forest.tree_count != 2:
		forest.free()
		return
	forest._build_groves()
	forest._roots.finish(forest)
	await physics_frame
	var oak := forest._trees[0]
	var survivor := forest._trees[1]
	var p := oak.pose.origin
	p.y = terrain.ground_height(p.x, p.z)
	var ray := PhysicsRayQueryParameters3D.create(p + Vector3(2, 1, 0), p + Vector3(-2, 1, 0), 2)
	var space := root.world_3d.direct_space_state
	_check(not space.intersect_ray(ray).is_empty(), "Test trunk lacks collision")
	_check(terrain.excavate(p, 4.0), "Tree excavation missed")
	await physics_frame
	await physics_frame
	_check(space.intersect_ray(ray).is_empty(), "Removed trunk still blocks movement")
	_check(forest.tree_count == 1 and forest._trees[0] == survivor and forest._atlas.visible_instance_count == 1,
			"Wrong distant tree removed")
	for batch in forest._batches:
		_check(batch.origins[oak.slot] == Vector3.INF and batch.origins[survivor.slot].is_finite(),
				"Tree or shadow can return after camera movement")
	if DisplayServer.get_name() != "headless":
		var roots := oak.roots
		var wood: PackedVector3Array = roots.wood.surface_get_arrays(roots.surface)[Mesh.ARRAY_VERTEX]
		var leaves: PackedVector3Array = roots.litter.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		_check(wood[roots.first.x].is_zero_approx() and leaves[roots.first.y].is_zero_approx(),
				"Detached roots or ivy left behind")
		_check(not wood[survivor.roots.first.x].is_zero_approx(), "Removed neighbouring roots")
	forest.free()
