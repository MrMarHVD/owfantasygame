extends SceneTree
## godot --headless --path . -s res://tests/ruin_garden.gd

const VIEW_LIMITS := {&"Garden_fern": 84.0, &"Garden_bramble": 80.0, &"Garden_bells": 70.0}

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		_failed = true


func _run() -> void:
	var one := _site(8973)
	var repeat := _site(8973)
	var other := _site(2310)
	_check(one == repeat and one != other, "Garden layout must use the site seed")
	if not _failed:
		print("Ruin garden paths, grounding, access and seed checks passed")
	quit(int(_failed))


func _site(site_seed: int) -> Dictionary:
	var garden := Node3D.new()
	garden.position = Vector3(-45, WorldGen.get_height(-45, 73), 73)
	garden.rotation.y = 2.3
	root.add_child(garden)
	var pieces: Array[Node3D] = []
	var slots := {"gate": Vector3(0, 0, 4.5), "chest": Vector3(2.3, 0, -3.2),
			"wall": Vector3(5.2, 0, 0), "pillar": Vector3(0, 0, -3.15), "relic": Vector3(-2.2, 0, -6)}
	for kind in slots:
		var child := Node3D.new()
		child.set_meta("kind", kind)
		child.position = slots[kind]
		child.rotation.y = -PI / 2 if kind == "wall" else 0.0
		garden.add_child(child)
		pieces.append(child)
	var start := Time.get_ticks_usec()
	# The headless renderer returns identity transforms for MultiMesh.
	var builder := RuinGarden.new()
	var transforms := builder.plan(garden, pieces, site_seed)
	builder._batch()
	var elapsed := Time.get_ticks_usec() - start
	var layout := {}
	var triangles := 0
	for batch in garden.get_children():
		if batch is not MultiMeshInstance3D:
			continue
		var group: MultiMesh = batch.multimesh
		_check(batch.visibility_range_end <= VIEW_LIMITS.get(batch.name, 72.0), "Garden range for " + str(batch.name))
		_check(group.mesh.get_surface_count() == 1, "Garden surface count for " + str(batch.name))
		triangles += group.instance_count * group.mesh.surface_get_array_index_len(0) / 3
		var samples := PackedVector3Array()
		for i in group.instance_count:
			var item: Transform3D = transforms[String(batch.name).trim_prefix("Garden_")][i]
			var point: Vector3 = batch.to_global(item.origin)
			samples.append(item.origin)
			_check(absf(point.y - WorldGen.get_height(point.x, point.z)) < 0.001, "Detached from ground")
			if batch.name not in [&"Garden_flags", &"Garden_wood_sorrel", &"Garden_plantain"]:
				var flat := item.origin.slide(Vector3.UP)
				var closest := Geometry3D.get_closest_point_to_segment(flat, slots.gate, slots.chest)
				_check(flat.distance_to(closest) >= 1.24, "Blocked path")
		layout[batch.name] = samples
	_check(layout.size() <= 7 and layout.Garden_flags.size() > 25 and layout.has("Garden_bells"), "Sparse ruin")
	print("Garden draws ", layout.size(), ", triangles ", triangles, ", placement usec ", elapsed)
	garden.free()
	return layout
