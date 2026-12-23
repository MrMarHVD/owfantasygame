extends SceneTree
## godot --headless --fixed-fps 60 -s res://tests/longsword_duel.gd
## Exercise real controllers, animated blade contact and the rematch flow.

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


func _tap(key: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = key
		event.pressed = down
		Input.parse_input_event(event)
		Input.flush_buffered_events()


func _run() -> void:
	change_scene_to_file("res://scenes/dev/longsword_duel.tscn")
	await scene_changed
	await _frames(12)
	var duel := current_scene
	var player: CharacterBody3D = duel.get_node("Player")
	var partner: CharacterBody3D = duel.get_node("Partner")
	var fighter: Combatant = player.get_node("Combatant")
	var rival: Combatant = partner.get_node("Combatant")
	_check(player.is_on_floor() and partner.is_on_floor(), "Both fighters should spawn on terrain")

	# Hold a fixed separation to check that the weapon reaches the body.
	partner.set_physics_process(false)
	partner.global_position = player.global_position + Vector3(0, 0, 1.65)
	var attack := InputEventAction.new()
	attack.action = &"attack"
	attack.pressed = true
	player._unhandled_input(attack)
	await _frames(32)
	_check(rival.sheet.get_stat(&"hp") == 750.0, "One left cut must land once")
	_check(fighter.sheet.get_stat(&"stamina") == 820.0, "One left cut must spend 180")
	await _frames(25)
	Input.action_press("guard")
	await _frames(2)
	_check(fighter.action == &"guard", "Holding guard should engage defence")
	Input.action_release("guard")
	await _frames(2)
	Input.action_press("dodge")
	await _frames(2)
	Input.action_release("dodge")
	_check(fighter.action == &"dodge", "Dodge input should initiate a quickstep")
	await _frames(30)
	_check(player.global_position.z < -1.9, "Neutral quickstep should retreat")
	player.set_first_person(true)
	Input.action_press("jump")
	await _frames(3)
	Input.action_release("jump")
	player._unhandled_input(attack)
	await _frames(3)
	_check(not player.is_on_floor() and fighter.action == &"ready", "Reject first-person aerial attacks")
	player.set_first_person(false)
	player._unhandled_input(attack)
	await _frames(18)
	_check(not player.is_on_floor() and fighter.action == &"plunge" and fighter.winding_up(),
			"Orbit attack should load a plunge through the jump")
	player.set_first_person(true)
	_check(not player.first_person, "Keep orbit during a committed plunge")
	await _frames(40)
	_check(player.is_on_floor() and fighter.action == &"plunge" and not fighter.winding_up(),
			"Ground contact must release the plunge")
	await _frames(40)
	_check(fighter.action == &"ready", "Plunge must recover")
	partner.set_physics_process(true)
	for i in 900:
		await physics_frame
		if duel.finished:
			break
	_check(fighter.action == &"death" and duel.finished, "Partner must close distance, strike and win")
	Input.action_press("rematch")
	await _frames(4)
	Input.action_release("rematch")
	_check(current_scene != duel and not current_scene.finished, "Rematch must reset the scene")
	for path in ["Player/Combatant", "Partner/Combatant"]:
		var combatant: Combatant = current_scene.get_node(path)
		_check(combatant.action == &"ready" and combatant.sheet.get_stat(&"hp") == 1000.0 and combatant.sheet.get_stat(&"stamina") == 1000.0, "Rematch must refill both fighters")
	var rematch := current_scene
	await _frames(8)
	rematch.get_node("Partner").set_physics_process(false)
	var runner := rematch.get_node("Player") as CharacterBody3D
	var sheet := runner.get_node("CharacterSheet") as CharacterSheet
	Input.action_press("lock_target")
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await _frames(12)
	Input.action_release("lock_target")
	Input.action_release("move_forward")
	Input.action_release("sprint")
	_check(runner.target_locked, "Toggle opponent tracking")
	_check(is_equal_approx(sheet.get_stat(&"stamina"), 980.0), "Combat sprint must spend 100/s")
	# Recover framing from a steep free-look angle before the next step.
	runner.rotate_camera(0.9, 1.0)
	await _frames(28)
	var focus: Vector3 = rematch.get_node("Partner").global_position + Vector3.UP
	var camera: Camera3D = runner.camera
	var screen := camera.unproject_position(focus) / root.get_visible_rect().size
	_check(camera.is_position_in_frustum(focus) and absf(screen.y - 0.5) < 0.15,
			"Lock should recenter the target on both axes")
	_tap(KEY_I)
	_check(paused, "Open inventory during duel")
	_tap(KEY_X)
	_tap(KEY_I)
	await _frames(2)
	_check(not paused and runner.combatant.action == &"ready", "Ignore heavy input consumed by inventory")
	var wall := StaticBody3D.new()
	wall.collision_layer = 2
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(6, 4, 0.1)
	shape.shape = box
	wall.add_child(shape)
	wall.position = runner.position - Vector3(0, 0, 1)
	rematch.add_child(wall)
	await _frames(2)
	Input.action_press("dodge")
	await _frames(30)
	Input.action_release("dodge")
	_check(runner.position.z > wall.position.z and runner.position.z < wall.position.z + 0.6, "Dodge must stop against a wall")
	_tap(KEY_X)
	await _frames(2)
	_check(runner.combatant.action == &"heavy", "A fresh X press should commit the overhead strike")
	print("Longsword duel integration ", "FAILED" if _failed else "passed")
	quit(1 if _failed else 0)
