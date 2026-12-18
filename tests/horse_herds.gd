extends SceneTree
## godot --headless --path . --fixed-fps 60 -s res://tests/horse_herds.gd

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		_failed = true


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _press(player: Node, action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	player._unhandled_input(event)


func _run() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	await _frames(24)
	var player := current_scene.get_node("Player")
	var world := current_scene.get_node("World")
	var herd := world.get_chunk_root(Vector2i(-1, 0)) as Node3D
	var horses := herd.find_children("*", "CharacterBody3D", false, false)
	if horses.size() < 3:
		push_error("Missing starting herd")
		quit(1)
		return
	var coats := {}
	for horse: HerdAnimal in get_nodes_in_group("horses"):
		coats[horse.model.coat_index] = true
	_check(coats.size() > 1, "The world should contain varied coats")
	var horse := horses[0] as HerdAnimal
	var start := horse.global_position
	print("Starting horse at ", start, " with ", horses.size(), " herd members")
	var moved := false
	var grazed := false
	for i in 1150:
		await physics_frame
		moved = moved or horse.global_position.distance_to(start) > 0.2
		for member: HerdAnimal in horses:
			grazed = grazed or member.state == &"graze"
		if moved and grazed:
			break
	_check(moved and grazed, "Members should wander and graze")

	# Hold one target broadside at known range for repeated strikes.
	horse.set_physics_process(false)
	horse.rotation.y = PI / 2.0
	horse.global_position = Vector3(-16.0, WorldGen.get_height(-16, 15), 15.0)
	player.global_position = Vector3(-16.0, WorldGen.get_height(-16, 13.5) + 0.05, 13.5)
	await _frames(12)
	_press(player, &"toggle_sword")
	_press(player, &"attack")
	await _frames(50)
	var blade := player.get_node("Model/Skeleton3D/SwordHand/Longsword/Steel/blade") as MeshInstance3D
	_check(horse.combatant.sheet.get_stat(&"hp") == 750.0, "One swing must deal 250")
	var stain := herd.get_node_or_null("BloodStain")
	_check(stain is Decal and blade.material_overlay != null, "A hit must stain ground and blade")
	_press(player, &"toggle_sword")
	_check(not blade.is_visible_in_tree(), "Sheathing hides the sword")
	_press(player, &"toggle_sword")
	_check(blade.is_visible_in_tree() and blade.material_overlay != null, "Redrawing must retain blood")
	# Fast-forward to just before the first hit expires. Later hits must renew it.
	var weapon := player.get_node("Model/Skeleton3D/SwordHand/Longsword")
	weapon._physics_process(595.0)
	for i in 3:
		_press(player, &"attack")
		await _frames(60)
	_check(horse.combatant.action == &"death", "Lethal strikes must stop the horse")
	var wounds := horse.find_children("*", "MeshInstance3D", true, false).filter(func(n): return n is Wound)
	_check(wounds.size() == 4 and wounds.all(func(w): return w.mesh != null), "Four hits must leave four wounds on the body")
	_check(is_instance_valid(stain), "Death should not remove blood")
	player.global_position.x = 420.0
	await _frames(24)
	_check(not is_instance_valid(stain) and not is_instance_valid(horse), "Unload removes stains and herd")
	_check(blade.material_overlay != null, "Unloading the impact chunk must not clean the blade")
	_press(player, &"toggle_sword")
	_check(not blade.is_visible_in_tree() and weapon.is_physics_processing(), "Blood ages while sheathed")
	weapon._physics_process(597.0)
	_check(blade.material_overlay != null, "The latest damaging hit must refresh the timer")
	weapon._physics_process(3.0)
	_press(player, &"toggle_sword")
	_check(blade.is_visible_in_tree() and blade.material_overlay == null, "Blade should clean after ten minutes")
	player.animator.stain_blade()
	weapon._physics_process(599.99)
	_check(blade.material_overlay != null, "Blood must persist until 600 seconds")
	weapon._physics_process(0.02)
	_check(blade.material_overlay == null, "Blood must expire at 600 seconds")
	player.global_position = Vector3(0, WorldGen.get_height(0, 0) + 1, 0)
	await _frames(24)
	var reloaded: Node = world.get_chunk_root(Vector2i(-1, 0))
	var herd_again := reloaded.find_children("*", "CharacterBody3D", false, false)
	_check(herd_again.size() == horses.size() and herd_again[0].global_position.is_equal_approx(start), "Spawn must repeat")
	_check(not reloaded.has_node("BloodStain"), "Blood should not respawn")
	print("Wild horse integration ", "FAILED" if _failed else "passed")
	quit(1 if _failed else 0)
