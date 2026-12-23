extends SceneTree
## godot --headless --fixed-fps 60 --path . -s tests/alpine_crater.gd

const Scene := preload("res://scenes/dev/alpine.tscn")
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		push_error(message)


func _hit(scene: Node3D, x: float, z: float) -> Vector3:
	var top := Vector3(x, scene.land.height(x, z) + 6, z)
	var ray := PhysicsRayQueryParameters3D.create(top, top - Vector3.UP * 12, 1)
	return scene.get_world_3d().direct_space_state.intersect_ray(ray).get("position", Vector3.INF)


func _grass(scene: Node3D, point: Vector3) -> int:
	var count := 0
	for field in scene.get_node("Meadow").get_children():
		if field.is_queued_for_deletion():
			continue
		var mesh: MultiMesh = field.multimesh
		var buffer := mesh.buffer
		for i in mesh.instance_count:
			if FlowerPickup._origin(buffer, i, 16).distance_squared_to(point) < 3.4 * 3.4:
				count += 1
	return count


func _run() -> void:
	var scene := Scene.instantiate()
	root.add_child(scene)
	await physics_frame
	await process_frame
	await physics_frame
	var scars := get_first_node_in_group(&"blast_terrain")
	var near := _hit(scene, -35, 66)
	var far := _hit(scene, -39, 66)
	_check(not scars.excavate(near + Vector3.UP * 2, 3.4), "Air excavation")
	scene.get_node("Meadow")._process(0)
	_check(_grass(scene, near) > 0, "Missing initial grass")
	WorldImpact.explode(scene, near, 3.4)
	await physics_frame
	_check(_grass(scene, near) == 0, "Grass suspended above crater")
	_check(_hit(scene, -35, 66).y < near.y - .8, "Home crater missing")
	_check(_hit(scene, -39, 66).is_equal_approx(far), "Damage outside blast")
	var tree: Vector4 = scene.land.tree_feet[1]
	var strike := Vector3(tree.x, tree.y + 1, tree.z)
	_check(scars.blast(strike, 1.2), "Unbroken evergreen")
	_check(not scars.blast(strike, 1.2), "Evergreen remained in source stand")
	var pine := scene.get_node("Pine/LookoutPine") as MeshInstance3D
	_check(scars.blast(pine.position + Vector3.UP, 1.2), "Unbroken lookout pine")
	var stones := scene.get_node("River/Riverbed")
	var rock: Vector3 = stones._solids.keys()[0]
	_check(stones.blast(rock, 2.5, Vector3.UP), "River rock unaffected")
	_check(not stones._solids.has(rock), "Uncut river stone collision remained")
	var original := Vector3.ZERO
	var remote := Vector3.ZERO
	for pos: Vector2 in [Vector2(-12, 277), Vector2(2160, -1890), Vector2(-12, 277)]:
		scene.player.start_flight()
		scene.player.position = Vector3(pos.x, scene.land.height(pos.x, pos.y) + 6, pos.y)
		for i in 8:
			await physics_frame
		if pos.x != -12:
			continue
		var center := _hit(scene, pos.x, pos.y)
		if original == Vector3.ZERO:
			original = center
			var patch: RefCounted = scene.land.neighbours[scene.land.tile_at(center.x, center.z)]
			var target: Vector4 = patch.tree_feet[0]
			remote = Vector3(target.x, target.y + 1, target.z)
			_check(scars.blast(remote, 1.2), "Remote tree unaffected")
			_check(scars.excavate(center, 3.4), "Remote excavation")
			await physics_frame
			_check(_hit(scene, pos.x, pos.y).y < original.y - .8, "Remote crater missing")
		else:
			_check(center.y < original.y - .8, "Lost crater on reload")
			_check(not scars.blast(remote, 1.2), "Lost tree damage on reload")
	scene.queue_free()
	await process_frame
	print("Alpine crater ", "FAILED" if failed else "passed")
	quit(1 if failed else 0)
