extends SceneTree
## godot --headless --path . -s res://tests/cave_streaming.gd
## Compare a staged approach with a teleport. A chunk can disappear during
## either geometry job or while its residents are waiting off-tree.

const COORD := Vector2i(6, -6)
const OUTSIDE := Vector3(0, 40, 90)
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, reason: String) -> void:
	if not ok:
		push_error(reason)
		_failed = true


func _run() -> void:
	var world := preload("res://scenes/world/world.tscn").instantiate()
	root.add_child(world)
	world.set_process(false)
	var stream := world.get_node("Caves")
	stream.set_process(false)
	var site := CaveSites.site(COORD)
	var origin := CavePlan.origin(site)
	stream.showcase_seed = site.seed
	var reference := OreicDen.new()
	reference.position = origin
	root.add_child(reference)
	reference.build(site, true)
	_check(reference.update_visit(origin + CavePlan.HALL, false) == 1.0, "Direct entry needs an immediate floor")
	var expected := _snapshot(reference)
	reference.free()

	# Moving away before a job even starts must not free its target early.
	stream._prefetch(COORD + Vector2i(0, 4), 4)
	_check(stream._approaches.has(COORD), "No prefetch outside the content radius")
	stream._prefetch(COORD + Vector2i(20, 4), 4)
	_check(not stream._approaches.has(COORD), "Stale cave geometry retained")
	for attempt in 3:
		var chunk := Node3D.new()
		chunk.position = WorldGen.chunk_origin(COORD)
		world.add_child(chunk)
		stream._prefetch(COORD + Vector2i(0, 4), 4)
		stream._load_chunk(COORD, chunk)
		var den: OreicDen = stream.caves[COORD]
		den.update_visit(origin + OUTSIDE, false)
		_check(den.has_node("Descent") and not den.has_node("Interior"), "Incorrect mouth or early floor")
		if attempt > 0:
			var deadline := Time.get_ticks_msec() + 10000
			while not den._stages.is_empty() and Time.get_ticks_msec() < deadline:
				await process_frame
				var remaining := den._stages.size()
				den.update_visit(origin + OUTSIDE, false)
				_check(remaining - den._stages.size() <= 1, "Multiple setup steps in one frame")
				_check(not den.has_node("Interior") and get_node_count_in_group(FighterSenses.GROUP) == 0,
						"Prepared actors or interior already active")
			_check(den._stages.is_empty() and den.routine and not den.routine.can_process(), "Watch started early")
		if attempt == 2:
			den.update_visit(origin + Vector3(0, 40, 77), true)
			_check(den.routine.can_process() and den.routine.night, "Watch did not start on approach")
			_check(_snapshot(den) == expected, "Approach changed geometry, collision or garrison")
			_check(get_node_count_in_group(FighterSenses.GROUP) == den.plan.skeleton_count + den.plan.aptyne_count,
					"Defenders did not enter the active roster")
			den.update_visit(origin + OUTSIDE, false)
			_check(not den.routine.can_process(), "Watch stayed active on departure")
		stream._unload_chunk(COORD)
		chunk.free()
		_check(get_node_count_in_group(FighterSenses.GROUP) == 0, "Actor survived chunk disposal")
	world.free()
	quit(int(_failed))


func _snapshot(den: OreicDen) -> Array:
	var snapshot := []
	for mesh: MeshInstance3D in den.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh is ArrayMesh and not den.residents.is_ancestor_of(mesh):
			snapshot.append(hash(mesh.mesh.surface_get_arrays(0)))
	for collider: CollisionShape3D in den.find_children("*", "CollisionShape3D", true, false):
		if collider.shape is ConcavePolygonShape3D:
			snapshot.append(hash(collider.shape.get_faces()))
	for actor: Node3D in den.residents.get_children():
		snapshot.append([actor.name, actor.global_transform])
	return snapshot
