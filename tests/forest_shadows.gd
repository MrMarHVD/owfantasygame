extends SceneTree
## Check the cost and continuity of forest shadow submissions. Counts are
## potential triangles before frustum culling and cascade overlap.

var _vegetation := preload("res://scenes/world/vegetation.tscn").instantiate()
var _failed := false
var _visible := 0
var _casters := 0
var _triangles := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var library := VegetationLibrary.new()
	library.generate_now()
	_vegetation._library = library
	_vegetation._snapshot_plant_info()
	for z in range(-2, 2):
		for x in range(-2, 2):
			var chunk := Node3D.new()
			chunk.position = WorldGen.chunk_origin(Vector2i(x, z))
			root.add_child(chunk)
			_scatter(chunk, "tree", ["oak_a", "oak_b", "ash_a", "ash_b", "birch_a", "birch_b"], 110)
			_scatter(chunk, "bush", ["shrub_a", "shrub_b", "hazel_a"], 140)
	print("Tree and shrub shadow triangles per pass: ", _visible, " -> ", _casters)
	_check(_casters > 0 and _casters * 3 < _visible, "Shadow budget exceeded")
	_vegetation._flower_pickup.free()
	_vegetation.free()
	quit(1 if _failed else 0)


func _scatter(chunk: Node3D, kind: String, names: Array, count: int) -> void:
	var items: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([chunk.position, kind])
	for i in names.size():
		var transforms: Array = []
		for j in range(i, count, names.size()):
			var p := Vector3(rng.randf() * 64, 0, rng.randf() * 64)
			transforms.append(Transform3D(Basis.IDENTITY, p))
		_vegetation._add_plant_batches(items, kind, names[i], transforms, true)
	for item: Dictionary in items:
		_vegetation._build_item(chunk, item)
		var colour := chunk.get_child(-1) as ForestBatch
		colour.update_focus(Vector3.ZERO)
		_visible += _cost(colour)
		_check(colour.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "Duplicate caster")
		if item.lod == "near":
			_check(not colour.has_node("Shadow"), "Duplicate near caster")
			continue
		var shadow := colour.get_node("Shadow") as ForestBatch
		_check(shadow.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY, "Visible proxy")
		_check(shadow.multimesh.mesh == colour.multimesh.mesh, "Lost leaf cutouts")
		_casters += _cost(shadow)
		var fade: Vector4 = shadow.get_instance_shader_parameter("lod_fade_range")
		for i in colour._roots.size():
			var distance := (colour.global_position + colour._roots[i]).length()
			if distance < fade.w + ForestBatch.STEP:
				_check(shadow._selected.has(i), "Missing shadow near the fade endpoint")
		if kind == "tree" and not shadow._selected.is_empty():
			# A cut made while the visible far LOD is inactive must still
			# suppress its close shadow after returning to the chunk.
			var index := shadow._selected[0]
			var point := colour.global_position + colour._roots[index]
			colour.update_focus(point)
			colour.hide_tree(index)
			colour.update_focus(point + Vector3.RIGHT * 200.0)
			_check(shadow.multimesh.visible_instance_count == 0, "Stale distant shadows")
			colour.update_focus(point)
			_check(not shadow._selected.has(index), "Resurrected a felled shadow")


func _cost(batch: ForestBatch) -> int:
	var mesh := batch.multimesh.mesh as ArrayMesh
	if not _triangles.has(mesh):
		var triangles := 0
		for i in mesh.get_surface_count():
			triangles += mesh.surface_get_array_index_len(i) / 3
		_triangles[mesh] = triangles
	return _triangles[mesh] * batch.multimesh.visible_instance_count


func _check(ok: bool, message: String) -> void:
	if not ok and not _failed:
		push_error(message)
		_failed = true
