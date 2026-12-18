extends SceneTree
## godot --headless --path . --fixed-fps 60 -s res://tests/axe.gd

var failed := false
var world: Node
var player: CharacterBody3D
var forest: Node


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		failed = true


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _grove() -> Node3D:
	for i in 800:
		await physics_frame
		var chunk: Node3D = world.get_chunk_root(Vector2i(-1,0))
		if chunk and chunk.has_node("oak_a_near"):
			await _frames(6)
			return chunk
	push_error("Missing tree batches")
	quit(1)
	return null


func _press(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	player._unhandled_input(event)


func _trace(start: Vector3, end: Vector3) -> Dictionary:
	return player.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(start,end,2))


func _run() -> void:
	change_scene_to_file("res://scenes/dev/axe_test.tscn")
	await scene_changed
	player = current_scene.get_node("Player")
	world = current_scene.get_node("World")
	forest = current_scene.get_node("Vegetation")
	var chunk := await _grove()
	_check(player.combatant.using_axe, "Start with axe")
	_press(&"toggle_sword")
	_check(not player.combatant.using_axe and player.sword_drawn, "Switch to sword")
	_press(&"toggle_axe")
	_check(player.combatant.using_axe, "Switch back to axe")
	var spawn := player.global_position
	player.global_position.x -= 2
	_press(&"attack")
	await _frames(56)
	_check(forest._cuts.is_empty(), "A miss must leave the tree untouched")
	player.global_position = spawn
	await _frames(5)
	var tree: FellingTree
	for i in 4:
		_press(&"attack")
		await _frames(17)
		_check(forest._cuts.is_empty() if i == 0 else tree.progress.hits == i, "Early damage")
		await _frames(38)
		if i == 0:
			for child in chunk.get_children():
				if child is FellingTree:
					tree = child
			if not tree:
				push_error("No contact")
				quit(1)
				return
		_check(tree.progress.hits == i + 1, "Exactly one bite per swing")
		_check(tree.progress.felled == (i == 3), "Incorrect break threshold")
		print("Bite ", i + 1, " depth ", tree.progress.cuts[0].length())
	var base := tree.global_position
	var initial := tree.angle
	await _frames(60)
	var middle := tree.angle
	await _frames(60)
	_check(middle - initial < tree.angle - middle, "Fall should accelerate")
	await _frames(300)
	print("Settled at ", rad_to_deg(tree.angle), " degrees")
	_check(tree.angle == tree.rest_angle and not tree.is_physics_processing(), "Fall must settle")
	var above := base + Vector3.UP * 2
	_check(_trace(above - Vector3.BACK, above + Vector3.BACK).is_empty(), "Old trunk still blocks passage")
	_check(not _trace(above,base).is_empty(), "Missing stump collision")
	_check(not _trace(above + Vector3.BACK * 4, base + Vector3.BACK * 4).is_empty(), "Missing fallen log collision")
	player.global_position.x += 400
	await _frames(28)
	_check(not is_instance_valid(tree), "Unloaded chunk kept a live tree")
	player.global_position = spawn
	chunk = await _grove()
	var restored := 0
	for child in chunk.get_children():
		if child is FellingTree and child.progress.felled:
			restored += 1
			_check(child.angle == child.rest_angle, "A reloaded tree must stay down")
	_check(restored == 1, "Restore a single log")
	_check(forest._distant._removed.size() == 1, "Billboard should be suppressed")
	for lod in ["near", "far"]:
		var batch: MultiMesh = chunk.get_node("birch_a_" + lod).multimesh
		_check(batch.visible_instance_count == 0, "Duplicate standing tree")
	# Exercise the ring split and cut surfaces of every variant.
	for name in forest._library.trees:
		var definition: Dictionary = forest._library.trees[name]
		var cut := CutTrunk.new(definition)
		for upper in [false,true]:
			var mesh := cut.section(1.11, [Vector3.BACK*.6], upper)
			_check(mesh.get_surface_count() == 2 and mesh.get_aabb().has_volume(), "Invalid section for " + name)
	print("Axe ", "FAILED" if failed else "passed")
	quit(1 if failed else 0)
