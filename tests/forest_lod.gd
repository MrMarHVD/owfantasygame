extends SceneTree
## Fixed load independent of scatter tuning: 110 broadleaf trees and 140
## shrubs per chunk. Counts are before frustum culling and shadow passes.

var _vegetation := preload("res://scenes/world/vegetation.tscn").instantiate()
var _failures := 0
var _batches: Array[Dictionary] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var library := VegetationLibrary.new()
	library.generate_now()
	_vegetation._library = library
	_vegetation._snapshot_plant_info()
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234
	for z in range(-3, 4):
		for x in range(-3, 4):
			var chunk := Node3D.new()
			chunk.position = WorldGen.chunk_origin(Vector2i(x, z))
			root.add_child(chunk)
			_build(chunk, rng, "tree", ["oak_a", "oak_b", "ash_a", "ash_b", "birch_a", "birch_b"], 110)
			_build(chunk, rng, "bush", ["shrub_a", "shrub_b", "hazel_a"], 140)
	_check_billboard()
	for focus in [Vector3(32, 2, 32), Vector3(0, 3, 0), Vector3(-24, 4, 17)]:
		_vegetation._update_forest(focus)
		# Camera still inside the movement allowance in ForestBatch.
		_check_budget(focus + Vector3(2.8, 0, 0))
	_check_cut()
	var samples := PackedInt32Array()
	for i in 80:
		var start := Time.get_ticks_usec()
		_vegetation._update_forest(Vector3(-48 + (i % 32) * 3, 3, 0))
		samples.append(Time.get_ticks_usec() - start)
	samples.sort()
	print("Forest LOD update per 3 m, us p50/p95: ", samples[40], "/", samples[76])
	_vegetation._flower_pickup.free()
	_vegetation.free()
	print("Forest LOD failures: ", _failures)
	quit(1 if _failures else 0)


func _build(chunk: Node3D, rng: RandomNumberGenerator, kind: String, names: Array, count: int) -> void:
	var items: Array = []
	for n in names.size():
		var transforms: Array = []
		for i in range(n, count, names.size()):
			var p := Vector3(rng.randf() * 64, rng.randf_range(-4, 4), rng.randf() * 64)
			transforms.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU), p))
		_vegetation._add_plant_batches(items, kind, names[n], transforms, true)
	for item: Dictionary in items:
		_vegetation._build_item(chunk, item)
		var batch := chunk.get_child(-1) as ForestBatch
		var mesh := batch.multimesh.mesh as ArrayMesh
		var triangles := 0
		for surface in mesh.get_surface_count():
			triangles += mesh.surface_get_array_index_len(surface) / 3
		var bounds := AABB()
		for i in batch._roots.size():
			var data: PackedFloat32Array = item.buffer
			var offset := i * 12
			var basis := Basis(Vector3(data[offset], data[offset+4], data[offset+8]), Vector3.UP,
				Vector3(data[offset+2], data[offset+6], data[offset+10]))
			var box := Transform3D(basis, batch._roots[i]) * mesh.get_aabb()
			bounds = box if i == 0 else bounds.merge(box)
		var old := Vector4.ZERO
		if kind == "tree":
			old = _vegetation._plant_fade_range(item.lod, 100, 16, 180)
		else:
			old = _vegetation._plant_fade_range(item.lod, 60, 10, 260)
		_batches.append({"batch": batch, "cost": triangles, "centre": batch.global_position + bounds.get_center(),
			"begin": maxf(0, old.x - item.reach), "end": old.w + item.reach})


func _check_budget(camera: Vector3) -> void:
	var before := 0
	var after := 0
	for entry: Dictionary in _batches:
		var batch: ForestBatch = entry.batch
		var distance := camera.distance_to(entry.centre)
		if distance >= entry.begin and distance <= entry.end:
			before += entry.cost * batch.multimesh.instance_count
		var visible := distance >= batch.visibility_range_begin and distance <= batch.visibility_range_end
		if visible:
			after += entry.cost * batch.multimesh.visible_instance_count
		var fade: Vector4 = batch.get_instance_shader_parameter("lod_fade_range")
		for i in batch._roots.size():
			var d := camera.distance_to(batch.global_position + batch._roots[i])
			if d > fade.x and d < fade.w:
				_check(visible and batch._selected.has(i), "Culled a contributing root")
	print("Camera ", camera, " tree + shrub eligible triangles ", before, " -> ", after)
	_check(after > 0 and after * 4 < before, "Dense geometry budget exceeded")


func _check_cut() -> void:
	for entry: Dictionary in _batches:
		var batch: ForestBatch = entry.batch
		if not batch.name.begins_with("oak") or batch._selected.size() < 3:
			continue
		var submitted := batch.multimesh.buffer
		for i in batch._selected.size():
			var p := Vector3(submitted[12*i + 3], submitted[12*i + 7], submitted[12*i + 11])
			_check(p == batch._roots[batch._selected[i]], "Wrong transform in active prefix")
		var index := batch._selected[1]
		var point := batch.global_position + batch._roots[index]
		_vegetation._hide_tree(batch, {"index": index})
		_vegetation._update_forest(point + Vector3(70, 0, 0))
		_vegetation._update_forest(point)
		_check(not batch._selected.has(index), "Compaction resurrected a cut tree")
		return
	_check(false, "No batch for promotion test")


func _check_billboard() -> void:
	var distant := DistantTrees.new()
	var place := func(chunk: Vector2i, _origin: Vector3) -> Dictionary:
		if chunk == Vector2i(0, 4):
			return {"oak_a": [Transform3D.IDENTITY]}
		return {}
	distant._build(Vector2i(0, 1), place)
	var data: PackedFloat32Array = distant._result.buffer
	var near: Vector4 = root.get_child(-1).get_node("oak_a_near").get_instance_shader_parameter("lod_fade_range")
	var far: Vector4 = root.get_child(-1).get_node("oak_a_far").get_instance_shader_parameter("lod_fade_range")
	_check(Vector2(near.z, near.w) == Vector2(far.x, far.y), "Near/far bands disagree")
	_check(Vector2(data[14], data[15]) == Vector2(far.z, far.w), "Mesh/billboard bands disagree")


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failures += 1
		if _failures < 5:
			push_error(message)
