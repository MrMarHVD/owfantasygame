class_name FlowerPickup
extends Node3D
## One interaction proxy for all flower MultiMeshes. Never query GPU buffers.
## The seeded clump origin identifies each harvest across chunk reloads.

var _harvested := {}
var _target: MultiMeshInstance3D
var _index := -1


func _ready() -> void:
	hide()
	add_to_group("pickup_sources")
	add_to_group("inventory_pickups")


static func _origin(buffer: PackedFloat32Array, index: int, stride: int) -> Vector3:
	var start := index * stride
	return Vector3(buffer[start + 3], buffer[start + 7], buffer[start + 11])


static func _stride(batch: MultiMeshInstance3D) -> int:
	# Alpine clumps carry an RGBA tint alongside the three transform rows.
	return 16 if batch.multimesh.use_colors else 12


func register_batch(batch: MultiMeshInstance3D, buffer: PackedFloat32Array) -> void:
	batch.add_to_group("flower_batches")
	batch.set_meta("flower_buffer", buffer)
	batch.multimesh.visible_instance_count = batch.multimesh.instance_count
	var coord := WorldGen.chunk_coord_for(batch.global_position)
	if not _harvested.has(coord):
		return
	# Remove in reverse order so a swapped-in survivor is never skipped.
	for index in range(batch.multimesh.instance_count - 1, -1, -1):
		if _harvested[coord].has(batch.global_position + _origin(buffer, index, _stride(batch))):
			_remove(batch, index)


func prepare_pickup(player_position: Vector3) -> void:
	hide()
	_target = null
	var best := 2.5 * 2.5
	for batch: MultiMeshInstance3D in get_tree().get_nodes_in_group("flower_batches"):
		var center := batch.global_position
		var radius := WorldGen.CHUNK_SIZE * 0.5 + 2.5
		if absf(center.x - player_position.x) > radius or absf(center.z - player_position.z) > radius:
			continue
		if not batch.is_visible_in_tree() or batch.get_parent().is_queued_for_deletion():
			continue
		var buffer: PackedFloat32Array = batch.get_meta("flower_buffer")
		var stride := _stride(batch)
		for index in batch.multimesh.visible_instance_count:
			var point := center + _origin(buffer, index, stride)
			var distance := player_position.distance_squared_to(point)
			if distance <= best:
				best = distance
				_target = batch
				_index = index
				global_position = point
	if _target:
		show()


func pickup_id() -> String:
	return "flower"


func pickup_count() -> int:
	return 1


func collected() -> void:
	var coord := WorldGen.chunk_coord_for(_target.global_position)
	if not _harvested.has(coord):
		_harvested[coord] = {}
	_harvested[coord][global_position] = true
	_remove(_target, _index)
	_target = null
	hide()


## Fill the hole with the last visible clump, then shorten the draw.
func _remove(batch: MultiMeshInstance3D, index: int) -> void:
	var mesh := batch.multimesh
	var tail := mesh.visible_instance_count - 1
	if index != tail:
		var buffer: PackedFloat32Array = batch.get_meta("flower_buffer")
		var stride := _stride(batch)
		for i in stride:
			buffer[index * stride + i] = buffer[tail * stride + i]
		batch.set_meta("flower_buffer", buffer)
		mesh.buffer = buffer
	mesh.visible_instance_count = tail
