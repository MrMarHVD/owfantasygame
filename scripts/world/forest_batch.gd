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
var _shadow: ForestBatch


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
	_shadow.multimesh.buffer = _source
	_shadow.prepare(_source, fade)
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
	var dx := maxf(absf(local_camera.x) - WorldGen.CHUNK_SIZE * 0.5, 0.0)
	var dz := maxf(absf(local_camera.z) - WorldGen.CHUNK_SIZE * 0.5, 0.0)
	if dx * dx + dz * dz > _outer_squared:
		if not _selected.is_empty():
			_selected.clear()
			multimesh.visible_instance_count = 0
		return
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
