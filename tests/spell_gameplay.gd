extends SceneTree
## godot --headless --path . --fixed-fps 60 -s res://tests/spell_gameplay.gd
## Exercise inventory, casting input, physical delivery and encounter outcomes together.

var _failed := false
var _player: CharacterBody3D


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		_failed = true


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _load_scene(path: String) -> void:
	change_scene_to_file(path)
	await scene_changed
	_player = current_scene.get_node("Player")
	await _frames(12)


func _key(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()


## Use mapped actions because the headless display cannot capture the mouse.
func _click(action: StringName) -> void:
	for pressed in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()


func _exploration() -> void:
	await _load_scene("res://scenes/main.tscn")
	var sheet: CharacterSheet = _player.combatant.sheet
	_key(KEY_1)
	_key(KEY_5)
	_key(KEY_6)
	_check(not _player.sword_drawn, "Equipping magic sheathes the two-handed weapon")
	_check(_player.spells.spell(true) == &"fireball", "5 equips Fireball in the left hand")
	_check(_player.spells.spell(false) == &"ice_storm", "6 equips Ice Storm in the right hand")
	_click(&"attack")
	_key(KEY_I)
	_check(paused, "Open inventory before the pending cast starts")
	_key(KEY_I)
	await _frames(45)
	_check(sheet.get_stat(&"mana") == 100.0, "A pending click must not survive opening the pack")
	_key(KEY_5)
	_check(_player.spells.spell(true) == &"" and _player.spells.spell(false) == &"ice_storm",
			"Unequipping one hand preserves the other")
	sheet.stats.set_base_value(&"mana", 0.0)
	_click(&"guard")
	await _frames(60)
	_check(is_equal_approx(sheet.get_stat(&"mana"), 8.0), "Failed cast leaves mana regeneration intact")
	_key(KEY_2)
	_check(_player.sword_drawn and _player.combatant.using_axe and not _player.spells.equipped(),
			"Drawing an axe clears magic")
	_key(KEY_5)
	_check(not _player.combatant.using_axe and _player.spells.equipped(), "Switch axe to magic")
	_key(KEY_E)
	_check(_player.sword_drawn and not _player.spells.equipped(), "E switches back to the sword")
	_click(&"attack")
	await _frames(2)
	_check(_player.combatant.action == &"cut_left", "Left click resumes melee after magic")


## Reverse both defaults and close the pack in the same tick. The assignment
## keys must not leak into combat or restart the encounter.
func _reverse_hands() -> void:
	var panel := _player.get_node("Inventory/Panel")
	_key(KEY_I)
	panel.focused.emit(PlayerInventory.BAR + 5)
	_key(KEY_J)
	panel.focused.emit(PlayerInventory.BAR + 4)
	_key(KEY_K)
	_key(KEY_I)
	_check(_player.spells.spell(true) == &"ice_storm" and _player.spells.spell(false) == &"fireball",
			"Either spell can be assigned to either hand")


func _duel() -> void:
	await _load_scene("res://scenes/dev/longsword_duel.tscn")
	var partner := current_scene.get_node("Partner") as CharacterBody3D
	# Keep the target stationary while its CharacterSheet continues to tick.
	partner.set_physics_process(false)
	var rival: Combatant = partner.combatant
	var sheet: CharacterSheet = _player.combatant.sheet
	var impacts: Array[StringName] = []
	rival.impact.connect(func(kind): impacts.append(kind))
	rival.sheet.stats.set_base_value(&"hp", 230.0)
	_key(KEY_5)
	_key(KEY_2)
	_check(_player.spells.equipped() and not _player.combatant.using_axe, "Encounter still excludes axe")
	_key(KEY_1)
	_check(not _player.spells.equipped(), "Sword shortcut restores the encounter weapon")
	_reverse_hands()
	_key(KEY_V)
	Input.action_press("lock_target")
	await _frames(2)
	Input.action_release("lock_target")
	_check(_player.first_person and _player.target_locked, "Spell targeting in first person")
	_click(&"guard")
	await _frames(12)
	_check(sheet.get_stat(&"mana") == 100.0 and rival.sheet.get_stat(&"hp") == 230.0,
			"Fireball must wind up before payment and impact")
	await _frames(33)
	_check(rival.sheet.get_stat(&"hp") == 30.0 and rival.sheet.tags.has_tag(&"burning"),
			"One Fireball impact must ignite the target")
	_check(sheet.get_stat(&"mana") > 80.0 and sheet.get_stat(&"mana") < 85.0, "Pay once at release")
	_check(_player.get_node("Inventory").bag.quantity("fireball") == 1, "Fireball remains in the pack")
	_key(KEY_I)
	await _frames(40)
	_check(rival.sheet.get_stat(&"hp") == 30.0, "Burning pauses in the inventory")
	_key(KEY_I)
	await _frames(50)
	_check(rival.action == &"death" and current_scene.finished and _player.duel_over,
			"Burn tick ends the duel")
	_check(impacts.count(&"death") == 1, "Exactly one death event for a lethal tick")


func _wolf_pack() -> void:
	await _load_scene("res://scenes/dev/wolf_pack.tscn")
	var first := current_scene.get_node("Herd/Wolf1") as HerdAnimal
	var second := current_scene.get_node("Herd/Wolf2") as HerdAnimal
	# Place both live wolves in the storm so they must share the same pulse schedule.
	second.position = first.position + Vector3.RIGHT * 1.4
	_reverse_hands()
	Input.action_press("lock_target")
	await _frames(2)
	Input.action_release("lock_target")
	_click(&"attack")
	var fastest_ratio := 0.0
	for i in 200:
		var before := first.position
		var slowed := first.combatant.sheet.tags.has_tag(&"chilled")
		await physics_frame
		if slowed and first.state == &"walk":
			var step := first.position - before
			# Pursuit and patrol share the walk animation but have different base speeds.
			var base: float = first.CHASE_SPEED if first._hunting else first.walk_speed
			var speed := Vector2(step.x, step.z).length() * Engine.physics_ticks_per_second
			fastest_ratio = maxf(fastest_ratio, speed / base)
	_check(absf(fastest_ratio - 0.5) < 0.01, "Chill halves the wolf’s movement speed")
	for wolf: HerdAnimal in [first, second]:
		var sheet := wolf.combatant.sheet
		_check(sheet.get_stat(&"hp") == 675.0, "Exactly five storm hits on " + wolf.name)
		_check(sheet.get_stat(&"move_speed") == 0.5, "Storm refreshes one slow on " + wolf.name)
		_check(is_equal_approx(sheet.get_stat(&"stamina_regen"), 70.0), "Reduced regeneration on " + wolf.name)
	_check(_player.get_node("Inventory").bag.quantity("ice_storm") == 1, "Ice Storm remains in the pack")
	first.combatant.sheet.stats.set_base_value(&"stamina", 0.0)
	await _frames(60)
	_check(is_equal_approx(first.combatant.sheet.get_stat(&"stamina"), 70.0), "Chill affects recovered stamina")
	await _frames(100)
	for wolf: HerdAnimal in [first, second]:
		var sheet := wolf.combatant.sheet
		_check(not sheet.tags.has_tag(&"chilled") and sheet.get_stat(&"move_speed") == 1.0,
				"Chill expires on " + wolf.name)
		_check(sheet.get_stat(&"stamina_regen") == 200.0, "Regeneration recovers on " + wolf.name)


func _run() -> void:
	await _exploration()
	await _duel()
	await _wolf_pack()
	print("Spell gameplay ", "FAILED" if _failed else "passed")
	quit(1 if _failed else 0)
