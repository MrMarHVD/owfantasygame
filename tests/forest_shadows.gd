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
	_check_shadow_meshes(library)
	_vegetation._library = library
	_vegetation._snapshot_plant_info()
	for z in range(-2, 2):
		for x in range(-2, 2):
			var chunk := Node3D.new()
			chunk.position = WorldGen.chunk_origin(Vector2i(x, z))
			root.add_child(chunk)
			_scatter(chunk, "tree", ["oak_a", "oak_b", "ash_a", "ash_b", "birch_a", "birch_b"], 110)
			_scatter(chunk, "bush", ["shrub_a", "shrub_b", "hazel_a"], 140)
	_check_grove_ranges()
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
		var plants: Dictionary = _vegetation._library.trees if kind == "tree" else _vegetation._library.bushes
		_check(shadow.multimesh.mesh == plants[item.name].shadow, "Wrong shadow mesh")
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


## Mixed terrain still uses the wider grove bands. Start beside an
## isolated oak, then jump beyond the woodland radius in one update.
func _check_grove_ranges() -> void:
	var chunk := Node3D.new()
	chunk.position = WorldGen.chunk_origin(Vector2i(12, 5))
	root.add_child(chunk)
	var items := []
	var plants := [Transform3D(Basis.IDENTITY, _vegetation.CHUNK_CENTER)]
	_vegetation._add_plant_batches(items, "tree", "oak_a", plants, false)
	_vegetation._add_plant_batches(items, "bush", "hazel_a", plants, false)
	for item: Dictionary in items:
		_vegetation._build_item(chunk, item)
	var focus: Vector3 = chunk.position + _vegetation.CHUNK_CENTER
	var oak := chunk.get_node("oak_a_far") as ForestBatch
	var hazel := chunk.get_node("hazel_a_far") as ForestBatch
	var shadow := oak.get_node("Shadow") as ForestBatch
	_vegetation._update_forest(focus)
	_check(shadow.multimesh.visible_instance_count == 1, "Missing grove shadow")
	_vegetation._update_forest(focus + Vector3.RIGHT * 170.0)
	_check(oak.multimesh.visible_instance_count == 1, "Lost oak in billboard fade")
	_check(shadow.multimesh.visible_instance_count == 0, "Distant grove still casts shadows")
	var tile := _vegetation._make_shrub_tile(Vector2i.ZERO, {"hazel_a": _vegetation._transforms_to_buffer(plants)}) as Node3D
	var far := tile.get_node("hazel_a") as ForestBatch
	tile.position = focus - far.position
	root.add_child(tile)
	_vegetation._shrubs._tiles[Vector2i.ZERO] = tile
	var local_fade: Vector4 = hazel.get_instance_shader_parameter("lod_fade_range")
	var distant_fade: Vector4 = far.get_instance_shader_parameter("lod_fade_range")
	_check(Vector2(local_fade.z, local_fade.w) == Vector2(distant_fade.x, distant_fade.y), "Shrub fade gap")
	_check(distant_fade.w >= 520.0 and far.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
			"Meadow shrubs need long-range, shadowless coverage")
	_vegetation._update_forest(focus + Vector3.RIGHT * 175.0)
	_check(hazel.multimesh.visible_instance_count == 1 and far.multimesh.visible_instance_count == 1, "Shrub transition")
	_vegetation._update_forest(focus + Vector3.RIGHT * 190.0)
	_check(hazel.multimesh.visible_instance_count == 0, "Local shrub still submitted")
	_vegetation._update_forest(focus + Vector3.RIGHT * 514.0)
	_check(far.multimesh.visible_instance_count == 1, "Lost grove shrub in fade")
	_vegetation._update_forest(focus + Vector3.RIGHT * 530.0)
	_check(far.multimesh.visible_instance_count == 0, "Distant shrub still submitted")


## The compact caster must carry the complete original geometry and
## deformation, with opaque wood and the same cutout texture as the leaves.
func _check_shadow_meshes(library: VegetationLibrary) -> void:
	var shader := preload("res://assets/shaders/forest_shadow.gdshader")
	_check(not shader.get_shader_uniform_list().is_empty(), "Shadow shader did not parse")
	for plant: Dictionary in library.trees.values() + library.bushes.values():
		var visible: ArrayMesh = plant.woods_far
		var caster: ArrayMesh = plant.shadow
		_check(caster.get_surface_count() == 1, "Shadow draw budget")
		var material: ShaderMaterial = caster.surface_get_material(0)
		var leaf: ShaderMaterial = visible.surface_get_material(1)
		_check(material.shader == shader, "Wrong shadow shader")
		_check(material.get_shader_parameter("leaf_texture") == leaf.get_shader_parameter("leaf_texture"), "Lost leaf cutouts")
		var joined := caster.surface_get_arrays(0)
		var bark := visible.surface_get_arrays(0)
		var leaves := visible.surface_get_arrays(1)
		var offset: int = bark[Mesh.ARRAY_VERTEX].size()
		for channel in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]:
			_check(joined[channel].slice(0, offset) == bark[channel], "Changed bark or wind data")
			_check(joined[channel].slice(offset) == leaves[channel], "Changed card geometry or wind data")
		for i in joined[Mesh.ARRAY_COLOR].size():
			_check((joined[Mesh.ARRAY_COLOR][i].g > 0.1) == (i >= offset), "Incorrect leaf mask")
		var indices: PackedInt32Array = joined[Mesh.ARRAY_INDEX]
		var split: int = bark[Mesh.ARRAY_INDEX].size()
		_check(indices.slice(0, split) == bark[Mesh.ARRAY_INDEX], "Missing wood triangles")
		_check(indices.size() == split + leaves[Mesh.ARRAY_INDEX].size(), "Missing card triangles")
		for i in leaves[Mesh.ARRAY_INDEX].size():
			_check(indices[split + i] == leaves[Mesh.ARRAY_INDEX][i] + offset, "Incorrect card indices")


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
