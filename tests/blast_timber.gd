extends SceneTree
## godot --headless --path . --fixed-fps 60 -s res://tests/blast_timber.gd

const BlastTimber := preload("res://scripts/world/blast_timber.gd")
var _failed := false


class Grove extends "res://scripts/world/vegetation.gd":
	func _ready() -> void:
		add_child(_flower_pickup)
		set_process(false)


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		_failed = true


func _run() -> void:
	var forest := HighroadForest.new()
	root.add_child(forest)
	forest.library.generate_now()
	for z in [202.0, 214.0]:
		_check(forest._plant(HighroadPlan.road_x(z) + 7.2, z, 1, 1.3, .2, true), "Missing test oak")
	forest._build_groves()
	forest._roots.finish(forest)
	await physics_frame
	var oak := forest._trees[0]
	var other := forest._trees[1]
	var p := oak.pose.origin
	var center := p + oak.pose.basis.y.normalized() * 4
	_check(forest.is_in_group(&"blast_forest"), "Missing blast receiver")
	_check(not forest.blast(center + Vector3.UP * 40, 4), "Air burst felled an oak")
	_check(forest.blast(center + Vector3.RIGHT * .45, 2), "Elevated strike missed trunk")
	_check(forest.tree_count == 1 and forest._trees[0] == other, "Wrong trunk removed")
	_check(oak.trunk.disabled and not other.trunk.disabled, "Collision out of sync")
	for batch in forest._batches:
		_check(batch.origins[oak.slot] == Vector3.INF and batch.origins[other.slot].is_finite(), "Wrong LOD")
	var wood := get_first_node_in_group(&"blast_timber") as RigidBody3D
	_check(wood != null and wood.linear_velocity.x < 0, "Crown missing or impulse facing inward")
	for frame in 10:
		await physics_frame
	var stumps := get_nodes_in_group(&"blast_forest").filter(func(node): return node is StaticBody3D)
	_check(stumps.size() == 1 and stumps[0].blast(p, 1.5), "Missing or indestructible stump")
	for frame in 480:
		await physics_frame
	_check(get_nodes_in_group(&"blast_timber").is_empty(), "Crown leaked")
	# Exercise the high split on each species, including slender birch and spruce.
	for species: Dictionary in forest.library.trees.values():
		var hit: Vector3 = Vector3.UP * .59 * species.height
		_check(BlastTimber.strike(forest, Transform3D.IDENTITY, species, hit, 1.4), "Missed a high stem")
	_streaming(forest.library)
	forest.free()
	print("Blast timber ", "FAILED" if _failed else "passed")
	quit(1 if _failed else 0)


func _streaming(library: VegetationLibrary) -> void:
	var grove := Grove.new()
	root.add_child(grove)
	grove._library = library
	grove._snapshot_plant_info()
	grove._rock_shapes.rock_boulder_a = library.rocks.rock_boulder_a.mesh.create_convex_shape()
	var p := Vector3(6, 0, 7)
	var b := Vector3(20, 0, 7)
	var rock := Transform3D(Basis.from_scale(Vector3.ONE * 2), b)
	var tree := Transform3D(Basis.IDENTITY, p)
	var items := []
	grove._add_plant_batches(items, "tree", "oak_a", [tree], true)
	items.append({"kind": "rock", "name": "rock_boulder_a",
			"buffer": grove._transforms_to_buffer([rock]), "count": 1})
	var shapes := [{"type": "trunk", "species": "oak_a", "forest": true, "position": p,
			"placement": tree, "index": 0, "radius": .4, "height": 5},
			{"type": "rock", "name": "rock_boulder_a", "transform": rock, "index": 0, "position": b}]
	for cycle in 2:
		var chunk := Node3D.new()
		root.add_child(chunk)
		grove._on_chunk_loaded(Vector2i.ZERO, chunk)
		for item in items:
			grove._build_item(chunk, item)
		grove._build_collision(chunk, shapes)
		if not cycle:
			_check(grove.blast(p + Vector3.UP * 4, 1.8) and grove.last_blast_material == &"wood", "World tree")
			_check(grove.blast(b, .9) and grove.last_blast_material == &"stone", "World boulder")
		var body := chunk.get_node("VegetationCollision")
		_check(body.get_child(0).disabled and chunk.get_node("oak_a_near")._roots[0] == Vector3.INF,
				"Streamed oak came back")
		_check(body.get_child(1).shape is ConcavePolygonShape3D and body.get_child(1).get_child_count() == 1,
				"Partial rock damage did not persist")
		if cycle:
			_check(grove.blast(b, 12.0) and body.get_child(1).disabled, "Rock did not disintegrate")
		grove._on_chunk_unloaded(Vector2i.ZERO)
		chunk.free()
	grove.free()
