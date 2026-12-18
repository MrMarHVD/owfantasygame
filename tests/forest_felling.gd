extends SceneTree
## godot --headless --path . --fixed-fps 60 -s res://tests/forest_felling.gd

const CHUNK := Vector2i(0, 4)
const TILE := Vector2i(0, 1)

## Headless MultiMesh ignores individual transform writes. Check the real
## billboard hide requests and that each resolves to a unique resident root.
class BillboardProbe extends DistantTrees:
	var hidden: Array[Vector3] = []

	func _hide(instance: MultiMeshInstance3D, position: Vector3) -> void:
		for point: Vector3 in instance.get_meta("roots"):
			if (instance.position + point).distance_squared_to(position) < 0.001:
				hidden.append(position)
		super._hide(instance, position)


var _world := preload("res://scenes/world/world.tscn").instantiate()
var _vegetation := preload("res://scenes/world/vegetation.tscn").instantiate()
var _billboards := BillboardProbe.new()
var _camera := Camera3D.new()
var _player := Node3D.new()
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		_failed = true


func _load_grove() -> Node3D:
	_player.position = WorldGen.chunk_origin(CHUNK) + _vegetation.CHUNK_CENTER
	_camera.position = _player.position
	var deadline := Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		var chunk: Node3D = _world.get_chunk_root(CHUNK)
		if chunk and chunk.has_node("oak_a_near") and not _vegetation._chunks.has(CHUNK) and _billboards._tiles.has(TILE):
			return chunk
	push_error("Timed out loading dense oak grove")
	return null


## Centre the camera on the blend band. All data comes from the submitted
## prefix, whose indices can differ from the tree's original collision index.
func _standing(chunk: Node3D, base: Vector3, before: bool) -> Dictionary:
	_vegetation._update_forest(base + Vector3.RIGHT * 27.0)
	var standing := {}
	var casts := false
	for lod in ["oak_a_near", "oak_a_far"]:
		var batch := chunk.get_node(lod) as ForestBatch
		var batches: Array[ForestBatch] = [batch]
		var shadow := batch.get_node_or_null("Shadow") as ForestBatch
		if shadow:
			batches.append(shadow)
		for draw in batches:
			var roots := {}
			var buffer := draw.multimesh.buffer
			for i in draw.multimesh.visible_instance_count:
				var offset := i * ForestBatch.STRIDE
				var p := Vector3(buffer[offset + 3], buffer[offset + 7], buffer[offset + 11])
				roots[draw.global_position + p] = true
			var key := chunk.get_path_to(draw)
			_check(roots.size() == draw.multimesh.visible_instance_count, "Duplicate tree at %s" % key)
			_check(roots.has(base) == before, "Wrong standing tree at %s" % key)
			if draw.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				casts = true
			roots.erase(base)
			_check(not roots.is_empty(), "Missing neighbouring oaks at %s" % key)
			standing[key] = roots
	_check(casts, "Missing tree shadow caster")
	return standing


func _run() -> void:
	root.add_child(_camera)
	root.add_child(_player)
	_player.add_to_group("player")
	_player.position = WorldGen.chunk_origin(CHUNK) + _vegetation.CHUNK_CENTER
	_world.content_radius = 0
	_world.collision_radius = 0
	_world.get_node("Terrain").view_distance = 160.0
	root.add_child(_world)
	_vegetation.world_path = _world.get_path()
	_vegetation._distant = _billboards
	root.add_child(_vegetation)
	var chunk := await _load_grove()
	if not chunk:
		quit(1)
		return
	await physics_frame
	var near := chunk.get_node("oak_a_near") as ForestBatch
	var base := near.global_position + near._roots[near._roots.size() / 2]
	var neighbours := _standing(chunk, base, true)
	var point := base + Vector3.UP
	var ray := PhysicsRayQueryParameters3D.create(point + Vector3.RIGHT, point, 2)
	var hit := _camera.get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty():
		push_error("No trunk collision for oak at %s" % base)
		quit(1)
		return
	var body: StaticBody3D = hit.collider
	var shape := body.shape_owner_get_owner(body.shape_find_owner(hit.shape)) as CollisionShape3D
	var blows := 0
	while shape.has_meta("chop") and blows < 8:
		shape.get_meta("chop").call(hit.position, ray.from)
		blows += 1
		if blows == 1:
			_check(_standing(chunk, base, false) == neighbours, "Promotion changed the wrong tree")
			_check(_billboards.hidden.is_empty(), "Partial cut removed distant tree")
	_check(not shape.has_meta("chop") and blows >= 4, "Oak did not break at the expected threshold")
	# Compact away both mesh LODs before bringing the same patch back into view.
	_vegetation._update_forest(base + Vector3.RIGHT * 120.0)
	_check(_standing(chunk, base, false) == neighbours, "Felling affected neighbouring trees")
	_check(_billboards.hidden == [base], "Wrong billboard removed on felling")

	# Force replacement of both the content chunk and its distant tile.
	_player.position += Vector3.RIGHT * (DistantTrees.TILE_SIZE * (DistantTrees.RADIUS + 1))
	_camera.position = _player.position
	for i in 3:
		await process_frame
	_check(not is_instance_valid(chunk) and not _billboards._tiles.has(TILE), "Grove did not unload")
	chunk = await _load_grove()
	if not chunk:
		quit(1)
		return
	_check(_billboards.hidden == [base, base], "Felled billboard returned on reload")
	_check(_standing(chunk, base, false) == neighbours, "Different trees after reload")
	var restored := 0
	for child in chunk.get_children():
		if child is FellingTree:
			restored += 1
			_check(child.global_position == base and child.progress.felled and child.angle == child.rest_angle,
					"Reloaded log is misplaced or upright")
	_check(restored == 1, "Expected one restored log")
	print("Forest felling at ", base, " blows ", blows, " batches ", neighbours.size())
	quit(1 if _failed else 0)
