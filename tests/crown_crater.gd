extends SceneTree
## godot --headless --path . --fixed-fps 60 -s res://tests/crown_crater.gd

const Flora := preload("res://scripts/world/crown_flora.gd")
const Ground := preload("res://scripts/world/crown_ground.gd")
const Plan := preload("res://scripts/world/crown_plan.gd")
const Blast := preload("res://scripts/world/blast_crater.gd")
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		_failed = true


func _height(p: Vector2) -> float:
	var target := Vector3(p.x, Plan.get_height(p.x, p.y), p.y)
	var ray := PhysicsRayQueryParameters3D.create(target + Vector3.UP * 3.0, target - Vector3.UP * 5.0, 1)
	var hit := root.world_3d.direct_space_state.intersect_ray(ray)
	return hit.position.y if hit else INF


func _run() -> void:
	change_scene_to_file("res://scenes/dev/crown_isle.tscn")
	await scene_changed
	var ground := get_first_node_in_group(&"blast_terrain") as Ground
	await physics_frame
	_check(is_equal_approx(_height(Vector2.ZERO), 20.0), "Arena floor height changed")
	# Strike a four-way seam, a scuffed gate approach and a sloping meadow.
	for center: Vector2 in [Vector2.ZERO, Vector2(0, 176.25), Vector2(600.5, 128.5)]:
		var point := Vector3(center.x, _height(center), center.y)
		var start := Time.get_ticks_usec()
		_check(ground.excavate(point, 4.0), "Ground failed to accept blast")
		print("Crown cut ", center, " ", (Time.get_ticks_usec() - start) * 0.001, " ms")
		await physics_frame
		for z in range(-13, 14):
			for x in range(-13, 14):
				var p := center + Vector2(x, z) * 0.5
				var expected := Plan.get_height(p.x, p.y) - Blast.depth(p - center, 4.0)
				var actual := _height(p)
				if absf(expected - actual) > 0.08:
					_check(false, "Crater collision at %s expected %.3f got %.3f" % [p, expected, actual])
					break
		var floor_y := _height(center)
		ground.excavate(point, 4.0)
		ground.excavate(point + Vector3.RIGHT * 2.0, 4.0)
		await physics_frame
		_check(absf(_height(center) - floor_y) < 0.01, "Overlapping hit changed previous floor")
		_check(_height(center + Vector2.RIGHT * 2.0) < Plan.get_height(center.x + 2.0, center.y) - 1.20,
				"Overlapping hit did not extend crater")
	# Drop onto the four-way seam, then walk over its rim at normal speed.
	current_scene._visit(2)
	var player: CharacterBody3D = current_scene.player
	player.position = Vector3(0.0, 20.1, 0.0)
	for frame in 65:
		await physics_frame
	_check(player.is_on_floor() and absf(player.position.y - _height(Vector2.ZERO)) < 0.08,
			"Player did not land on the carved floor")
	Input.action_press("move_forward")
	for frame in 140:
		await physics_frame
	Input.action_release("move_forward")
	_check(player.position.z < -4.5 and absf(player.position.y - 20.0) < 0.1,
			"Player could not climb the crater rim")
	var gate := Vector3(0.0, 20.0, 190.0)
	ground.excavate(gate, 4.0)
	var beach := Vector3(351, 0.0, 695)
	ground.excavate(beach, 4.0)
	await physics_frame
	_check(ground.blast_material(gate) == &"sand" and ground.blast_material(beach) == &"sand",
			"Arena and beach must throw sand")
	_check(ground.blast_material(Vector3(600, 0, 129)) == &"earth", "Meadow must throw earth")
	_check(_height(Vector2(0, 190)) < 19.3 and absf(_height(Vector2(0, 193.5)) - 20.0) < 0.01,
			"Crater must taper into the fixed tunnel foundation")
	_check(ground.height(351.1, 695.3) < 0.0 and absf(ground.height(351.1, 695.3) - _height(Vector2(351.1, 695.3))) < 0.01,
			"Flooded ground height disagrees with collision")
	_check(current_scene._water(351.1, 695.3) == 0.0, "Beach hollow stayed dry")
	var forest := current_scene.get_node("Woodland") as Flora
	current_scene._visit(5)
	for frame in 10:
		await physics_frame
	var coord := Vector2i(-11, 2)
	var trunk := forest._active[coord].get_child(0) as CollisionShape3D
	var before := trunk.global_position
	ground.excavate(before, 4.0)
	for frame in 5:
		await physics_frame
	trunk = forest._active[coord].get_child(0) as CollisionShape3D
	_check(before.y - trunk.global_position.y > 1.15, "Woodland trunk suspended above crater")
	# Visit after cutting so even newly streamed plant layers must respect the strike.
	current_scene._visit(7)
	var tile := Vector2i(25, 5)
	var field := forest._sward
	for frame in 180:
		await physics_frame
		if field._tiles.has(tile):
			break
	_check(field._tiles.has(tile), "Meadow grass did not stream")
	if field._tiles.has(tile):
		var layer: GrassField.Tile = field._tiles[tile]
		while layer:
			var trimmed := GrassField.remove_cleared(layer.clumps, field.clearings[tile])
			_check(trimmed.size() == layer.clumps.size(), "Grass over crater after streaming")
			layer = layer.understory
	print("Crown craters ", "FAILED" if _failed else "passed")
	quit(1 if _failed else 0)
