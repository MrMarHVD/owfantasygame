extends SceneTree
## Sweep a dense understorey across chunk boundaries and back. Verify every
## transform, including hidden ones used for bounds, at repeated stops and teleports.

var _batches: Array[ForestBatch] = []
var _original: Array[PackedFloat32Array] = []
var _mesh := BoxMesh.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 8573
	for z in range(-1, 2):
		for x in range(-1, 2):
			for radius in [18, 22, 27, 34, 36]:
				_build(rng, Vector3(x, 0, z) * 64.0, radius)
	var times := PackedInt32Array()
	for i in 128:
		var x := -48.0 + 3.0 * (i % 32)
		var camera := Vector3(x, 1.0, 30.0 * sin(i * 0.05))
		var start := Time.get_ticks_usec()
		for batch in _batches:
			batch.update_focus(camera)
		times.append(Time.get_ticks_usec() - start)
		if i % 9 == 0 or i % 32 == 0:
			for j in _batches.size():
				if not _verify(_batches[j], _original[j], camera):
					quit(1)
					return
	times.sort()
	print("Forest floor update per 3 m, us p50/p95: ", times[64], "/", times[121])
	quit()


func _build(rng: RandomNumberGenerator, centre: Vector3, radius: int) -> void:
	var batch := ForestBatch.new()
	batch.position = centre
	batch.multimesh = MultiMesh.new()
	batch.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	batch.multimesh.mesh = _mesh
	batch.multimesh.instance_count = 505
	var source := PackedFloat32Array()
	for i in batch.multimesh.instance_count:
		var x := rng.randf_range(-32, 32)
		var z := rng.randf_range(-32, 32)
		var c := cos(x)
		var s := sin(x)
		source.append_array([c, 0, s, x, 0, 1.0 + z * 0.01, 0, x * 0.2, -s, 0, c, z])
	batch.multimesh.buffer = source
	batch.prepare(source, Vector4(0, 0, 0, radius))
	root.add_child(batch)
	_batches.append(batch)
	_original.append(source)


func _verify(batch: ForestBatch, source: PackedFloat32Array, camera: Vector3) -> bool:
	var count := batch.multimesh.visible_instance_count
	var data := batch.multimesh.buffer
	var indices := {}
	for i in batch._roots.size():
		indices[batch._roots[i]] = i
	for i in batch._roots.size():
		var k := i * ForestBatch.STRIDE
		var p := Vector3(data[k + 3], data[k + 7], data[k + 11])
		var original: int = indices.get(p, -1)
		var active := (batch.global_position + p).distance_squared_to(camera) <= batch._outer_squared
		if original < 0 or active != (i < count) or (active and batch._selected[i] != original):
			push_error("Missing or duplicate root, or incorrect visible prefix")
			return false
		indices.erase(p)
		for j in ForestBatch.STRIDE:
			if data[k + j] != source[original * ForestBatch.STRIDE + j]:
				push_error("Compaction corrupted a transform")
				return false
	return true
