class_name ForestBatch
extends MultiMeshInstance3D
## A 64 m chunk can hold over a million triangles per LOD. Keep the existing
## single draw per variant, but only submit roots close enough to contribute.
## The shader still handles the exact transition and its complementary dither.

const STEP := 3.0
const STRIDE := 12
var _buffer: PackedFloat32Array
var _roots := PackedVector3Array()
var _order := PackedInt32Array()
var _selected := PackedInt32Array()
var _half_size: float
var _inner_squared: float
var _outer_squared: float
var _camera := Vector3.INF
var _shadow: ForestBatch


func prepare(buffer: PackedFloat32Array, fade: Vector4, size := WorldGen.CHUNK_SIZE) -> void:
	_half_size = size * 0.5
	# Keep a CPU copy to avoid a GPU readback. Felling uses original indices
	# into _roots even after transforms swap slots in the submitted buffer.
	_buffer = buffer.duplicate()
	_order.resize(buffer.size() / STRIDE)
	for slot in _order.size():
		_order[slot] = slot
		var i := slot * STRIDE
		_roots.append(Vector3(buffer[i + 3], buffer[i + 7], buffer[i + 11]))
	# Rebuild only after STEP metres of motion. The extra metre allows for
	# camera motion later in this frame, before the shader samples its position.
	_inner_squared = maxf(0.0, fade.x - STEP - 1.0) ** 2
	_outer_squared = (fade.w + STEP + 1.0) ** 2
	multimesh.visible_instance_count = 0


## Cast from one wind-animated mesh per plant instead of submitting both
## sides of every colour transition to every directional shadow cascade.
## The intermediate mesh keeps textured leaf cutouts for dappled light.
func add_shadow(band: Vector2, reach: float, caster: Mesh = null) -> void:
	var fade := Vector4(-2.0, -1.0, band.x, band.y)
	_shadow = ForestBatch.new()
	_shadow.name = "Shadow"
	_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	_shadow.multimesh = MultiMesh.new()
	_shadow.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_shadow.multimesh.mesh = caster if caster else multimesh.mesh
	_shadow.multimesh.instance_count = multimesh.instance_count
	_shadow.multimesh.buffer = _buffer
	_shadow.prepare(_buffer, fade)
	_shadow.set_instance_shader_parameter("lod_fade_range", fade)
	_shadow.visibility_range_end = fade.w + reach
	add_child(_shadow)


func hide_tree(index: int) -> void:
	_roots[index] = Vector3.INF
	if _shadow:
		_shadow._roots[index] = Vector3.INF
	if _camera.is_finite():
		update_focus(_camera)


func update_focus(camera: Vector3) -> void:
	_camera = camera
	if _shadow:
		_shadow.update_focus(camera)
	var local_camera := camera - global_position
	# All roots are relative to the chunk centre. Most ground cover is
	# already out of range at the nearest edge, even on steep terrain.
	var dx := maxf(absf(local_camera.x) - _half_size, 0.0)
	var dz := maxf(absf(local_camera.z) - _half_size, 0.0)
	if dx * dx + dz * dz > _outer_squared:
		if not _selected.is_empty():
			_selected.clear()
			multimesh.visible_instance_count = 0
		return
	# Each view overlaps most of the previous one. Partition the current
	# order in place, swapping only visible and hidden roots on the wrong
	# side. Preserve all transforms so the AABB centre remains stationary.
	var front := 0
	var end := _order.size()
	var changed := false
	while front < end:
		var d := local_camera.distance_squared_to(_roots[_order[front]])
		if d >= _inner_squared and d <= _outer_squared:
			front += 1
			continue
		end -= 1
		while end > front:
			d = local_camera.distance_squared_to(_roots[_order[end]])
			if d >= _inner_squared and d <= _outer_squared:
				_swap(front, end)
				changed = true
				front += 1
				break
			end -= 1
	if changed:
		multimesh.buffer = _buffer
	if changed or front != _selected.size():
		_selected = _order.slice(0, front)
		multimesh.visible_instance_count = front


func _swap(a: int, b: int) -> void:
	var index := _order[a]
	_order[a] = _order[b]
	_order[b] = index
	var i := a * STRIDE
	var j := b * STRIDE
	for k in STRIDE:
		var value := _buffer[i + k]
		_buffer[i + k] = _buffer[j + k]
		_buffer[j + k] = value
