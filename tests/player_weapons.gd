extends SceneTree
## godot --headless --fixed-fps 60 -s res://tests/player_weapons.gd

var _player: CharacterBody3D
var _shots := 0
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, description: String) -> void:
	if not condition:
		push_error(description)
		_failed = true


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _input_event(action: StringName, pressed := true) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = pressed
	_player._unhandled_input(event)


func _melee() -> void:
	for kind: StringName in [&"shortsword", &"battleaxe"]:
		_player.equip_weapon(kind)
		await _frames(3)
		var fighter: Combatant = _player.combatant
		_check(fighter.weapon_kind == kind and not fighter.using_axe, "Melee selection " + kind)
		Input.action_press("guard")
		await _frames(4)
		_check(fighter.action == &"guard", "Raise guard " + kind)
		Input.action_release("guard")
		await _frames(3)
		_input_event(&"heavy_attack")
		await _frames(3)
		_check(fighter.active_move() == Combatant.weapon_move(kind, &"heavy"), "Heavy input " + kind)
		_player.equip_weapon(&"bow")
		_check(not _player.bow and fighter.weapon_kind == kind, "No swap during a strike")
		await _frames(105)
	_input_event(&"toggle_sword")
	_check(_player.sword_drawn and _player.combatant.weapon_kind == &"longsword", "E selects sword")


func _archery() -> void:
	_player.equip_weapon(&"bow")
	await _frames(5)
	var fov: float = _player.camera.fov
	_input_event(&"attack")
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await _frames(38)
	_check(_player.bow.drawing() and _player.camera.fov < fov, "Aim tightens lens")
	_check(_player.get_real_velocity().length() < 1.6, "Slow to a walk during draw")
	Input.action_release("move_forward")
	Input.action_release("sprint")
	_input_event(&"guard")
	_input_event(&"attack", false)
	await _frames(60)
	_check(_shots == 0 and not _player.bow.drawing(), "Guard cancels bow")
	_check(is_equal_approx(_player.camera.fov, fov), "Release aim lens")
	_input_event(&"attack")
	await _frames(25)
	paused = true
	paused = false
	_input_event(&"attack", false)
	await _frames(40)
	_check(not _player.bow.drawing() and _shots == 0, "Pause cancels bow")
	_player.set_first_person(true)
	_input_event(&"attack")
	await _frames(70)
	_input_event(&"attack", false)
	await _frames(50)
	_check(_shots == 1, "Loose exactly one arrow")
	_player.set_first_person(false)
	_check(_player.equip_spell(&"fireball", true) and not _player.bow, "Magic stows the bow")
	_player.equip_weapon(&"bow")
	_check(_player.bow != null and not _player.spells.equipped(), "Bow replaces magic")


func _swim() -> void:
	var lakes := WorldGen.lakes_in_rect(Rect2(-1500, -1500, 3000, 3000))
	var lake := lakes.front() as Dictionary
	var land := _player.position
	_input_event(&"attack")
	await _frames(25)
	_player.position = Vector3(lake.center.x, lake.level - 1.5, lake.center.y)
	await _frames(5)
	_check(_player.is_swimming and not _player.bow, "Swimming stows bow")
	_input_event(&"attack", false)
	_player.position = land
	await _frames(10)
	_check(_player.bow != null and not _player.bow.drawing() and _shots == 1, "Reequip without firing")
	_player.creative_mode = true
	_input_event(&"jump")
	_input_event(&"jump")
	Input.action_press("jump")
	await _frames(10)
	Input.action_release("jump")
	_input_event(&"attack")
	_input_event(&"attack", false)
	await _frames(50)
	_check(_player.flying and _shots == 2, "Tap fires one arrow in flight")
	_player.equip_weapon(&"")
	await _frames(2)
	_check(_player.animator.active and not _player.sword_drawn, "Unarmed gait restored")


func _run() -> void:
	var ground := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(32, 1, 32)
	collider.shape = box
	ground.position.y = -0.5
	ground.add_child(collider)
	root.add_child(ground)
	_player = preload("res://scenes/player/player.tscn").instantiate()
	root.add_child(_player)
	node_added.connect(func(node: Node) -> void:
		# Lodged arrows are reparented to their target.
		if node is ArrowFlight and node.get_parent() == root:
			_shots += 1)
	await _frames(5)
	await _melee()
	await _archery()
	await _swim()
	if not _failed:
		print("Player weapon controls passed")
	quit(int(_failed))
