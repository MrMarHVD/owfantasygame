extends SceneTree
## Free aim, interrupted windup and weapon changes without a target lock.
## Run with godot --headless --fixed-fps 60 -s res://tests/spell_hands.gd

var _failed := false
var _player: CharacterBody3D


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		_failed = true


func _frames(count: int) -> void:
	for frame in count:
		await physics_frame


func _press(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	_player._unhandled_input(event)


func _run() -> void:
	var arena := Node3D.new()
	root.add_child(arena)
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(40, 1, 40)
	shape.shape = box
	shape.position.y = -0.5
	floor_body.add_child(shape)
	arena.add_child(floor_body)
	_player = load("res://scenes/player/player.tscn").instantiate()
	arena.add_child(_player)
	_player.rotate_camera(0, deg_to_rad(12))
	var partner: CharacterBody3D = load("res://scenes/characters/sparring_partner.tscn").instantiate()
	partner.position.z = 8.0
	arena.add_child(partner)
	partner.set_physics_process(false)
	var sheet: CharacterSheet = _player.combatant.sheet
	var hands: SpellHands = _player.spells
	await _frames(20)

	_player.equip_weapon(&"sword")
	_press(&"heavy_attack")
	_check(_player.equip_spell(&"ice_storm", false), "Equip right hand before physics")
	await _frames(2)
	_check(_player.combatant.action == &"ready" and not hands.casting(), "Drop pending sword inputs")
	_press(&"guard")
	var bag := _player.get_node("Inventory")
	bag._toggle()
	bag._toggle()
	await _frames(2)
	_check(not hands.casting(), "Opening the pack clears a pending cast")
	_press(&"guard")
	await _frames(12)
	_check(hands.casting() and _player.combatant.action == &"ready", "RMB winds up without guarding")
	_player.equip_weapon(&"axe")
	_check(hands.equipped() and not _player.sword_drawn, "No swaps mid-cast")
	_player.combatant.receive_strike(partner.combatant, Combatant.MOVES[0], Vector3.BACK, Vector3.UP)
	await _frames(32)
	_check(not hands.casting() and sheet.get_stat(&"mana") == 100.0, "Interrupt before release without payment")
	_check(hands.cooldown(&"ice_storm") == 0.0, "No cooldown on interrupted spell")
	_press(&"guard")
	_player.equip_weapon(&"sword")
	await _frames(4)
	_check(not hands.equipped() and _player.combatant.action == &"ready", "No spell input leaks into melee")

	# Both hands can carry the same item. Place a motionless opponent's
	# upper chest on the horizontal reticle ray from the offset camera.
	for left in [true, false]:
		_check(_player.equip_spell(&"fireball", left), "Equip fireball")
	await _frames(18)
	var camera: Camera3D = _player.camera
	partner.global_position = camera.global_position - camera.global_basis.z * 11.0
	partner.global_position.y = 0.0
	await _frames(2)
	_press(&"guard")
	await _frames(23)
	_check(hands.cooldown(&"fireball") > 0 and absf(sheet.get_stat(&"mana") - 80.0) < 1, "Spend once on release")
	await _frames(24)
	_check(partner.combatant.sheet.tags.has_tag(&"burning"), "Free aim from the right hand hits at range")
	_press(&"attack")
	await _frames(2)
	_check(not hands.casting(), "Shared cooldown prevents hand swapping for a second cast")
	await _frames(24)
	_check(hands.cooldown(&"fireball") == 0.0, "Ready after cooldown")
	# Chill must affect real travel while casting, using weapons or unarmed.
	SpellRules.hit(partner.combatant.sheet, _player.combatant, sheet.database.get_spell(&"ice_storm"))
	Input.action_press("move_forward")
	for weapon in [&"spells", &"sword", &""]:
		if weapon != &"spells":
			_player.equip_weapon(weapon)
		await _frames(18)
		_check(is_equal_approx(_player.velocity.z, 1.9), "Chilled gait at half speed with " + weapon)
	await _frames(114)
	_check(is_equal_approx(_player.velocity.z, 3.8), "Normal speed on thaw")
	Input.action_release("move_forward")
	arena.queue_free()
	await _frames(8)
	print("Spell hand checks ", "FAILED" if _failed else "passed")
	quit(1 if _failed else 0)
