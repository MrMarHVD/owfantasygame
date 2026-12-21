extends SceneTree
## godot --headless --fixed-fps 60 --path . -s res://tests/atlas_local_sites.gd
## Exercise the same batch and collision layouts the streamer builds.

const LocalSites := preload("res://scripts/world/atlas/local_sites.gd")
const Icons := preload("res://scripts/ui/map/landmark_icons.gd")
const COORD := Vector2i(-3, 7)

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failed = true
		push_error(message)


func _run() -> void:
	var engraved := Icons.KINDS.size() - Icons.KINDS.find(&"madaf")
	_check(Icons.SURVEY.get_width() == engraved * Icons.SIZE, "The survey sheet is missing symbols")
	for kind in [&"broadleaf", &"spruce", &"waypost", &"ferry"]:
		_check(Icons.title(kind) != "Landmark", "Unlabelled atlas icon " + kind)
	var scene := Node3D.new()
	var world := preload("res://scenes/world/world.tscn").instantiate()
	world.process_mode = Node.PROCESS_MODE_DISABLED
	var player := CharacterBody3D.new()
	scene.add_child(world)
	scene.add_child(player)
	var local := LocalSites.new(player)
	root.add_child(scene)
	var chunk := Node3D.new()
	chunk.position = WorldGen.chunk_origin(COORD)
	world.add_child(chunk)
	world._chunk_roots[COORD] = chunk
	var center := chunk.position + Vector3(32, 0, 32)
	player.position = center
	var view := Rect2(Vector2(center.x, center.z), Vector2.ZERO).grow(32)
	var expected := {}
	var batch := _batch(chunk, "spruce_a_near", Vector3(-12, 0, 8))
	_batch(chunk, "spruce_a_far", Vector3(-12, 0, 8))
	_batch(chunk, "oak_b_near", Vector3(-23, 0, -14))
	expected[&"spruce"] = view.get_center() + Vector2(-12, 8)
	expected[&"broadleaf"] = view.get_center() + Vector2(-23, -14)
	var rock := StaticBody3D.new()
	rock.name = "VegetationCollision"
	chunk.add_child(rock)
	var stone := CollisionShape3D.new()
	stone.shape = ConvexPolygonShape3D.new()
	stone.position = Vector3(45, 0, 11)
	rock.add_child(stone)
	expected[&"boulder"] = view.position + Vector2(45, 11)
	var flowers := _batch(chunk, "campion_", Vector3(15, 0, 22))
	var proxy := FlowerPickup.new()
	chunk.add_child(proxy)
	proxy.register_batch(flowers, flowers._buffer)
	expected[&"flower"] = view.get_center() + Vector2(15, 22)
	var marks := local.visible_sites(view, .05)
	_check(marks.size() == expected.size(), "Unexpected marker count")
	for mark in marks:
		_check(mark.position == expected.get(mark.kind, Vector2.INF), "Wrong anchor for " + str(mark.kind))
		_check(mark.kind in Icons.KINDS, "Missing glyph")
	_check(local.visible_sites(view, 2.0).is_empty(), "Local objects leaked into world overview")
	_check(local.visible_sites(view, 1.0).size() == 4, "Minimap lost a marker")
	proxy.prepare_pickup(center + Vector3(15, 0, 22))
	proxy.collected()
	local._poll()
	_check(local.visible_sites(view, 1.0).size() == 3, "Harvest left a flower in the stationary minimap")
	batch.hide_tree(0)
	var cave := Node3D.new()
	cave.name = "OreicDen"
	cave.position = Vector3(11, 0, 44)
	chunk.add_child(cave)
	local._poll()
	var kinds := local.visible_sites(view, .05).map(func(mark): return mark.kind)
	_check(kinds.size() == 3 and &"den" in kinds and &"flower" not in kinds and &"spruce" not in kinds,
		"Streaming, felling or flower harvest left stale marks")
	world._chunk_roots.erase(COORD)
	world.chunk_unloaded.emit(COORD)
	_check(local.visible_sites(view, .05).is_empty(), "An unloaded chunk retained landmarks")
	scene.free()
	print("Local landmarks ", "failed" if _failed else "passed")
	quit(int(_failed))


func _batch(chunk: Node3D, label: String, offset: Vector3) -> ForestBatch:
	var batch := ForestBatch.new()
	batch.name = label
	batch.position = Vector3(32, 0, 32)
	batch.multimesh = MultiMesh.new()
	batch.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	batch.multimesh.instance_count = 1
	batch.prepare(PackedFloat32Array([1, 0, 0, offset.x, 0, 1, 0, offset.y, 0, 0, 1, offset.z]), Vector4.ZERO)
	chunk.add_child(batch)
	return batch
