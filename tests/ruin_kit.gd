extends SceneTree
## godot --headless -s res://tests/ruin_kit.gd

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, reason: String) -> void:
	if not ok:
		push_error(reason)
		_failed = true


func _run() -> void:
	_check(not RuinKit.is_ready(), "The kit should load on demand")
	RuinKit.prefetch()
	RuinKit.prefetch()
	var started := Time.get_ticks_msec()
	while not RuinKit.is_ready():
		if Time.get_ticks_msec() - started > 10000:
			push_error("Ruin kit load timed out")
			quit(1)
			return
		await process_frame
	RuinKit.prefetch()
	_check(RuinKit.is_ready(), "Repeated requests should use cached sections")
	var x := 0.0
	var gate: Node3D
	for kind in RuinKit.KINDS:
		var piece := RuinKit.piece(kind) as StaticBody3D
		root.add_child(piece)
		piece.position.x = x
		x += 12.0
		if kind == "gate":
			gate = piece
		var mesh := (piece.get_node("Masonry") as MeshInstance3D).mesh
		var other := RuinKit.piece(kind)
		_check(other.get_node("Masonry").mesh == mesh, kind + " should share geometry")
		other.free()
		_check(piece.collision_layer == 2 and piece.get_child_count() > 1, kind + " lacks collision")
		_check(mesh.get_aabb().position.y <= -1.20, kind + " lacks foundations")
		_check(mesh.get_surface_count() <= 7, kind + " has excessive surface count")
		for i in mesh.get_surface_count():
			var material := mesh.surface_get_material(i) as StandardMaterial3D
			_check(material != null, kind + " surface lacks material")
			if mesh.surface_get_name(i) == "stone":
				_check(material.normal_enabled and material.albedo_texture != null, "Missing masonry maps")
	await physics_frame
	await physics_frame
	var space := gate.get_world_3d().direct_space_state
	for x_offset in [-2.1, 0.0, 2.1]:
		var ray := PhysicsRayQueryParameters3D.create(Vector3(x_offset, 1.5, 3),
				Vector3(x_offset, 1.5, -3), 2)
		_check(space.intersect_ray(ray).is_empty() == (x_offset == 0.0), "Gate passage or jamb collision")
	if not _failed:
		print("Ruin kit streaming, shared meshes and gate collision passed")
	quit(int(_failed))
