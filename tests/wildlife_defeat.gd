extends SceneTree
## godot --headless --path . --fixed-fps 60 -s res://tests/wildlife_defeat.gd

var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		failed = true


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _restart() -> void:
	Input.action_press("rematch")
	await _frames(2)
	Input.action_release("rematch")
	await _frames(5)


func _run() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	var player := current_scene.get_node("Player") as CharacterBody3D
	await _frames(36)
	await _restart()
	_check(is_instance_valid(player), "R must not restart exploration while alive")
	var hp: float = player.combatant.sheet.get_stat(&"hp")
	player.set_first_person(true)
	Input.action_press("move_forward")
	await _frames(8)
	var wolf := get_first_node_in_group("wolves") as HerdAnimal
	if not wolf:
		wolf = preload("res://scenes/characters/wild_wolf.tscn").instantiate()
		current_scene.add_child(wolf)
	var bite := MoveDef.new()
	bite.damage_type = &"piercing"
	bite.damage = hp + 1.0
	player.combatant.receive_strike(wolf.combatant, bite, Vector3.BACK, player.global_position + Vector3.UP)
	var start := player.global_position
	Input.action_press("jump")
	await _frames(75)
	Input.action_release("jump")
	Input.action_release("move_forward")
	_check(player.combatant.action == &"death" and not player.first_person, "Fatal bite should leave eye view")
	_check(start.distance_to(player.global_position) < 0.1, "Cannot walk or jump while dead")
	var rig: Skeleton3D = player.model.skeleton
	_check(rig.get_bone_global_pose(rig.find_bone("Hips")).origin.y < 0.4, "Unarmed player must collapse")
	await _restart()
	_check(not is_instance_valid(player), "R should restart the session after defeat")
	_check(current_scene.get_node("Player").combatant.sheet.get_stat(&"hp") == hp, "Restart restores health")
	quit(int(failed))
