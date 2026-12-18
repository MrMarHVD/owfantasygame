extends SceneTree
## Exercise the entire book → belt → hand → release path in a live duel.
## godot --headless --path . --fixed-fps 60 -s res://tests/tier_one.gd

# Visit each tab from Root to Brow. Preserve starter shortcuts 5 and 6.
const KEYS := {&"brace": KEY_1, &"mend": KEY_2, &"spark_lance": KEY_3,
		&"rally": KEY_4, &"hush": KEY_7, &"second_sight": KEY_8}
var _player: CharacterBody3D
var _sheet: CharacterSheet
var _target: CharacterSheet
var _hands: SpellHands
var _charges: Array[float] = []
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		_failed = true


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _key(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()


func _press(left: bool) -> void:
	for pressed in [true, false]:
		var event := InputEventAction.new()
		event.action = &"attack" if left else &"guard"
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()


func _bind_spells() -> void:
	var inventory := _player.get_node("Inventory")
	var book: Control = inventory.book
	_key(KEY_B)
	_key(KEY_LEFT)
	_key(KEY_LEFT)
	for id: StringName in KEYS:
		var spell := _sheet.database.get_spell(id)
		var page: Dictionary = book._pages[book._page]
		if not spell or spell.chakra_id != page.id or spell.tier_index != 1:
			_check(false, "Missing Tier I spell on %s: %s" % [page.name, id])
			return
		for entry in page.tiers[0].spells:
			if book.selected_spell() == id:
				break
			_key(KEY_DOWN)
		_key(KEYS[id])
		var index: int = PlayerInventory.BAR + KEYS[id] - KEY_1
		_check(inventory.bag.item(index) == id, "Failed to bind " + id)
		_key(KEY_RIGHT)
	_key(KEY_ESCAPE)
	_check(not paused and not _hands.equipped(), "Binding equipped or cast a spell")


func _check_mend_interruptions() -> void:
	_press(true)
	await _frames(2)
	_check(not _hands.casting() and _charges.is_empty(), "Mend charged at full health")
	_sheet.stats.add_to_base_value(&"hp", -400)
	_press(true)
	await _frames(10)
	_check(_hands.casting(), "Mend did not begin channeling")
	# A periodic wound may deal damage without changing the combat action.
	_sheet.stats.add_to_base_value(&"hp", -5)
	var wounded := _sheet.get_stat(&"hp")
	await _frames(3)
	_check(_player.combatant.action == &"ready" and not _hands.casting(), "Damage failed to break Mend")
	await _frames(84)
	_check(_sheet.get_stat(&"hp") == wounded and _charges.is_empty() and _hands.cooldown(&"mend") == 0,
			"Interrupted Mend healed, charged mana or started cooldown")


func _check_silence() -> void:
	_press(false)
	await _frames(6)
	_check(_hands.casting(), "Lance did not start")
	_sheet.tags.add_tag(&"state.silenced")
	await _frames(2)
	_check(not _hands.casting(), "Silence did not interrupt a windup")
	_press(false)
	await _frames(2)
	_check(not _hands.casting(), "Silenced caster began another cast")
	_sheet.tags.remove_tag(&"state.silenced")
	await _frames(26)
	_check(_charges.is_empty() and _hands.cooldown(&"spark_lance") == 0, "Interrupted cast released on unmute")


func _cast(id: StringName) -> void:
	var spell := _sheet.database.get_spell(id)
	var left: bool = ItemCatalog.ITEMS[String(id)].default_left
	_sheet.stats.set_base_value(&"mana", 100)
	_charges.clear()
	_key(KEYS[id])
	_check(_hands.spell(left) == id, "Wrong hand for " + id)
	# Opening the book before the first physics tick must discard the pending cast.
	_press(left)
	_key(KEY_B)
	_key(KEY_ESCAPE)
	await _frames(2)
	_check(not _hands.casting() and _charges.is_empty(), "Input leaked through the book for " + id)
	if id == &"mend":
		await _check_mend_interruptions()
	elif id == &"spark_lance":
		await _check_silence()

	var hp_before := _sheet.get_stat(&"hp")
	var enemy_before := _target.get_stat(&"hp")
	var ticks := ceili(spell.cast_time * Engine.physics_ticks_per_second)
	_press(left)
	await _frames(ticks - 1)
	_check(_hands.casting() and _charges.is_empty() and _hands.cooldown(id) == 0, "Early payment for " + id)
	await _frames(3)
	_check(_hands.cooldown(id) > spell.cooldown - 0.08, "Missing cooldown for " + id)
	match id:
		&"brace": _check(_sheet.tags.has_tag(&"state.braced"), "Missing ward")
		&"mend": _check(_sheet.get_stat(&"hp") > hp_before, "Mend failed to heal")
		&"spark_lance": _check(_target.get_stat(&"hp") < enemy_before, "Lance missed the locked opponent")
		&"rally": _check(_sheet.tags.has_tag(&"state.rallied"), "Missing rally")
		&"hush": _check(_target.tags.has_tag(&"state.silenced"), "Hush missed the locked opponent")
		&"second_sight":
			var sight := _player.get_node_or_null("SecondSight") as SecondSightSpell
			_check(sight and sight._wave and sight._wave.visible, "Missing vision pulse")
	await _frames(24)
	_check(not _hands.casting() and _charges.size() == 1 and is_equal_approx(_charges[0], spell.costs[&"mana"]),
			"Expected one payment on release for %s, got %s" % [id, _charges])


## Class changes during a windup cannot bypass the tier cap at release.
func _check_class_change() -> void:
	_charges.clear()
	_key(KEYS[&"spark_lance"])
	_press(false)
	await _frames(6)
	_check(_hands.casting(), "Lance did not begin before class change")
	var restricted := CharacterClassDef.new()
	restricted.max_tier_index = 0
	_sheet.set_character_class(restricted)
	await _frames(30)
	_check(_charges.is_empty() and _hands.cooldown(&"spark_lance") == 0, "Class lock bypassed at release")


func _run() -> void:
	change_scene_to_file("res://scenes/dev/longsword_duel.tscn")
	await scene_changed
	_player = current_scene.get_node("Player")
	_player.opponent.set_physics_process(false)
	_player.target_locked = true
	_target = _player.opponent.combatant.sheet
	_sheet = _player.combatant.sheet
	_hands = _player.spells
	# Count actual withdrawals independently of mana regeneration.
	_sheet.stats.stat_changed.connect(func(id: StringName, before: float, after: float) -> void:
		if id == &"mana" and after < before:
			_charges.append(before - after))
	await _frames(15)
	_bind_spells()
	if not _failed:
		for id: StringName in KEYS:
			await _cast(id)
		await _check_class_change()
	print("Tier I integration ", "failed" if _failed else "passed")
	quit(1 if _failed else 0)
