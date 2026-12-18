class_name ForestBatch
extends MultiMeshInstance3D
## A 64 m chunk can hold over a million triangles per LOD. Keep the existing
## single draw per variant, but only submit roots close enough to contribute.
## The shader still handles the exact transition and its complementary dither.

const STEP := 3.0
const STRIDE := 12
var _source: PackedFloat32Array
var _roots := PackedVector3Array()
var _selected := PackedInt32Array()
var _inner_squared: float
var _outer_squared: float
var _camera := Vector3.INF


func prepare(buffer: PackedFloat32Array, fade: Vector4) -> void:
	# Keep immutable CPU data. Reading back a MultiMesh from the GPU stalls,
	# and felling identifies a tree by its original index even after compaction.
	_source = buffer
	for i in range(0, buffer.size(), STRIDE):
		_roots.append(Vector3(buffer[i + 3], buffer[i + 7], buffer[i + 11]))
	# Rebuild only after STEP metres of motion. The extra metre allows for
	# camera motion later in this frame, before the shader samples its position.
	_inner_squared = maxf(0.0, fade.x - STEP - 1.0) ** 2
	_outer_squared = (fade.w + STEP + 1.0) ** 2
	multimesh.visible_instance_count = 0


func hide_tree(index: int) -> void:
	_roots[index] = Vector3.INF
	if _camera.is_finite():
		update_focus(_camera)


func update_focus(camera: Vector3) -> void:
	_camera = camera
	var local_camera := camera - global_position
	var selected := PackedInt32Array()
	for i in _roots.size():
		var d := local_camera.distance_squared_to(_roots[i])
		if d >= _inner_squared and d <= _outer_squared:
			selected.append(i)
	if selected == _selected:
		return
	_selected = selected
	if not selected.is_empty():
		# Preserve the complete set of transforms, including the hidden suffix,
		# so the AABB centre used by Godot's range cull remains stationary.
		var buffer := _source.duplicate()
		var front := 0
		for i in selected:
			if i != front:
				for j in STRIDE:
					buffer[STRIDE * i + j] = buffer[STRIDE * front + j]
					buffer[STRIDE * front + j] = _source[STRIDE * i + j]
			front += 1
		multimesh.buffer = buffer
	multimesh.visible_instance_count = selected.size()
