extends SceneTree
## Drive the real pack and bound mouse actions, including closing the pack
## in the same frame as the last button press.

var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		failed = true


func _send(event: InputEvent) -> void:
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code
		event.pressed = down
		_send(event)


func _button(at: Vector2, button: MouseButton, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = at
	event.button_index = button
	event.pressed = pressed
	_send(event)


func _click(at: Vector2, button: MouseButton) -> void:
	_button(at, button, true)
	_button(at, button, false)


func _slot(panel: Control, index: int) -> Vector2:
	return panel._offset() + panel._slot_rect(index).get_center() * panel._scale_factor()


func _run() -> void:
	change_scene_to_file("res://scenes/dev/longsword_duel.tscn")
	await scene_changed
	for frame in 12:
		await physics_frame
	var player := current_scene.get_node("Player")
	var pack := player.get_node("Inventory")
	var panel: Control = pack.panel
	var bag: PlayerInventory = pack.bag
	var hands: SpellHands = player.spells
	var fire := PlayerInventory.BAR + 4
	var ice := PlayerInventory.BAR + 5
	_check(bag.item(fire) == "fireball" and bag.item(ice) == "ice_storm", "Starter shortcuts")
	_key(KEY_I)
	var start := _slot(panel, bag.resolve(fire))
	var end := _slot(panel, bag.resolve(ice))
	_click(start, MOUSE_BUTTON_LEFT)
	_click(end, MOUSE_BUTTON_RIGHT)
	_check(hands.spell(true) == &"fireball" and hands.spell(false) == &"ice_storm", "Independent hand clicks")
	_check(panel._slots[fire].hand == "L" and panel._slots[ice].hand == "R", "Hand labels on shortcuts")
	_check(not panel._slots[PlayerInventory.BAR].equipped, "Sword sheathed")
	_button(start, MOUSE_BUTTON_LEFT, true)
	var drag := InputEventMouseMotion.new()
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	drag.position = end
	_send(drag)
	_button(end, MOUSE_BUTTON_LEFT, false)
	_check(_slot(panel, bag.resolve(fire)) == end and hands.spell(true) == &"fireball", "Dragging preserves assignments")
	_click(start, MOUSE_BUTTON_LEFT)
	_check(panel._slots[ice].hand == "LR" and panel._slots[bag.resolve(ice)].hand == "LR", "One spell in both hands")
	_key(KEY_J)
	_check(hands.spell(true) == &"" and hands.spell(false) == &"ice_storm", "Clear left hand")
	_key(KEY_K)
	_check(not hands.equipped() and panel._slots[PlayerInventory.BAR].equipped, "Clear right hand to restore sword")
	_click(_slot(panel, ice), MOUSE_BUTTON_RIGHT)
	_key(KEY_I)
	for frame in 3:
		await physics_frame
	_check(hands.spell(false) == &"ice_storm" and not hands.casting(), "Pack clicks must not cast on resume")
	_key(KEY_I)
	_button(_slot(panel, ice), MOUSE_BUTTON_RIGHT, true)
	_key(KEY_I)
	for frame in 3:
		await physics_frame
	_check(not hands.equipped() and player.combatant.action == &"ready", "Pack clicks must not guard on resume")
	_button(_slot(panel, ice), MOUSE_BUTTON_RIGHT, false)
	_button(_slot(panel, ice), MOUSE_BUTTON_RIGHT, true)
	for frame in 2:
		await physics_frame
	_check(player.combatant.action == &"guard", "A fresh guard press works after closing the pack")
	_button(_slot(panel, ice), MOUSE_BUTTON_RIGHT, false)
	for frame in 2:
		await physics_frame
	_key(KEY_5)
	_check(bag.quantity("fireball") == 1 and hands.spell(true) == &"fireball", "Equipping keeps ownership")
	bag.remove(fire)
	_check(not hands.equipped() and bag.item(fire) == "", "Losing a spell clears both shortcut and hand")
	print("Inventory spells ", "FAILED" if failed else "passed")
	quit(1 if failed else 0)
