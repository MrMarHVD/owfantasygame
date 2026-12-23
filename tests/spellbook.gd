extends SceneTree
## Drive the menu through actual keys and pointer events in exploration and combat.
## godot --headless --path . --fixed-fps 60 -s res://tests/spellbook.gd

const CHAKRAS := [&"root", &"sacral", &"solar", &"heart", &"throat", &"brow"]
const BAR := PlayerInventory.BAR

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failed = true
		push_error(message)


func _send(event: InputEvent) -> void:
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _key(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code
		event.pressed = pressed
		_send(event)


func _button(at: Vector2, button: MouseButton, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = at
	event.button_index = button
	event.pressed = pressed
	_send(event)


func _click(at: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	_button(at, button, true)
	_button(at, button, false)


func _center(panel: Control, rect: Rect2) -> Vector2:
	var area := Rect2(panel._offset() + rect.position * panel._scale_factor(), rect.size * panel._scale_factor())
	_check(area.has_area() and Rect2(Vector2.ZERO, panel.size).encloses(area), "Control outside view %s" % area)
	return area.get_center()


func _check_catalogue(book: Control, bag: PlayerInventory) -> void:
	_check(book._pages.size() == CHAKRAS.size() and book._page == 2, "Six tabs opening on Solar")
	var edge := 0.0
	for i in CHAKRAS.size():
		var tab: Rect2 = book._tab_rect(i)
		_check(tab.position.x >= edge, "Overlapping chakra tabs")
		edge = tab.end.x
		_click(_center(book, tab))
		var page: Dictionary = book._pages[book._page]
		_check(page.id == CHAKRAS[i] and page.tiers.size() == 3, "Chakra and tiers for %s" % CHAKRAS[i])
		var bottom := tab.end.y
		for t in page.tiers.size():
			var tier: Dictionary = page.tiers[t]
			_check(not tier.label.is_empty(), "Missing tier label on %s" % page.name)
			_check(book._tier_y(t) > bottom, "Overlapping tiers on %s" % page.name)
			bottom = book._tier_y(t)
			for j in book._rows(t):
				var row: Rect2 = book._spell_rect(t, j)
				_check(row.position.y >= bottom and row.end.y < book._slot_rect(BAR).position.y,
					"Overlapping spell rows on %s" % page.name)
				_click(_center(book, row))
				await process_frame
				_check(book.selected_spell() == tier.spells[j].id, "Select %s" % tier.spells[j].name)
				bottom = row.end.y
		if book.selected_spell().is_empty():
			_key(KEY_1)
			_check(bag.item(BAR) == "longsword", "Empty page must not bind a stale selection")
	_click(_center(book, book._tab_rect(2)))
	_key(KEY_LEFT)
	_check(book._page == 1, "Previous chakra")
	_key(KEY_RIGHT)
	_check(book._page == 2, "Next chakra")
	# The starter spells follow Chain Lightning and Explosion in Solar.
	_select(book, "fireball", KEY_DOWN)
	var fire: Dictionary = book._selection()
	_check(fire.id == "fireball" and fire.mana == 20 and is_equal_approx(fire.cast_time, 0.36)
		and is_equal_approx(fire.cooldown, 0.7)
		and fire.description == preload("res://data/spells/fireball.tres").description, "Fireball details")
	_click(_center(book, book._spell_rect(0, 0)), MOUSE_BUTTON_WHEEL_DOWN)
	_check(book.selected_spell() == "ice_storm"
		and book._selection().description == preload("res://data/spells/ice_storm.tres").description,
		"Scroll down to Ice Storm details")
	_click(_center(book, book._spell_rect(0, 0)), MOUSE_BUTTON_WHEEL_UP)
	_check(book.selected_spell() == "fireball", "Scroll up to previous spell")


func _select(book: Control, id: String, key: Key) -> void:
	# Traverse the real list, including pages beyond the first row of spells.
	for tier in book._pages[book._page].tiers:
		for spell in tier.spells:
			if book.selected_spell() == id:
				return
			_key(key)
	_check(false, "Could not select %s" % id)


func _check_bindings(book: Control, bag: PlayerInventory, mouse: bool) -> void:
	var starters: Array = book._pages[2].tiers[0].spells
	_check(starters.size() >= 2, "Solar starter spells")
	_click(_center(book, book._spell_rect(0, 1)))
	_check(book.selected_spell() == starters[1].id, "Click to select second spell")
	_select(book, "fireball", KEY_UP)
	for i in 10:
		var target := BAR + i
		if mouse:
			_click(_center(book, book._slot_rect(target)))
		else:
			_key(KEY_0 + (i + 1) % 10)
		_check(bag.item(target) == "fireball" and book._slots[target].has("hand"), "Spell slot %d" % i)
		if i > 0:
			_check(bag.item(target - 1) == "", "Moving a spell must clear its previous binding")
	_check(bag.quantity("longsword") == 1, "Binding preserves the displaced item")
	_select(book, "ice_storm", KEY_DOWN)
	_key(KEY_9)
	_check(bag.item(BAR + 8) == "ice_storm", "Next spell")
	_key(KEY_DELETE)
	_check(bag.item(BAR + 8) == "" and bag.quantity("ice_storm") == 1, "Delete unbinds a spell")
	_key(KEY_9)
	_select(book, "lightning_bolt", KEY_DOWN)
	_key(KEY_8)
	_check(bag.item(BAR + 7) == "lightning_bolt" and not book._slots[BAR + 7].default_left,
			"Bind Lightning Bolt to the right hand from Solar")
	_select(book, "explosion", KEY_UP)
	_key(KEY_7)
	_check(bag.item(BAR + 6) == "explosion" and book._slots[BAR + 6].default_left,
			"Bind Explosion to the left hand from Solar")
	_check(book.ICONS.has("explosion") and book.GLYPHS.has("explosion")
			and ResourceLoader.exists("res://assets/textures/cinematic/explosion.png"),
			"Explosion has a pack icon, belt glyph and inspection portrait")


func _check_lock(panel: Control, bag: PlayerInventory) -> void:
	var start := _center(panel, panel._slot_rect(0))
	var target := _center(panel, panel._slot_rect(BAR + 9))
	_click(start)
	_key(KEY_0)
	_check(bag.item(BAR + 9) == "fireball", "Number key replaced a spell with an item")
	_button(start, MOUSE_BUTTON_LEFT, true)
	var motion := InputEventMouseMotion.new()
	motion.position = target
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	_send(motion)
	_button(target, MOUSE_BUTTON_LEFT, false)
	_check(bag.item(BAR + 9) == "fireball", "Dragging an item replaced a spell")


func _check_permissions(player: CharacterBody3D, book: Control, panel: Control, bag: PlayerInventory) -> void:
	var restricted := CharacterClassDef.new()
	restricted.max_tier_index = 0
	player.combatant.sheet.set_character_class(restricted)
	_key(KEY_B)
	_click(_center(book, book._tab_rect(2)))
	_select(book, "fireball", KEY_DOWN)
	_check(not book._selection().available and not book._selection().reason.is_empty(), "Explain class lock")
	_key(KEY_0)
	_check(bag.item(BAR + 9) == "longsword", "Restricted spell bound through book")
	_key(KEY_I)
	for i in PlayerInventory.PACK:
		if bag.item(i) == "fireball":
			_click(_center(panel, panel._slot_rect(i)))
			_key(KEY_0)
			_check(bag.item(BAR + 9) == "longsword", "Restricted spell bound through pack")
			_check(player.spells.spell(true) != &"fireball", "Restricted spell equipped through pack")
			break
	_key(KEY_ESCAPE)


func _run() -> void:
	for duel in [false, true]:
		root.size = Vector2i(2560, 1080) if duel else Vector2i(1024, 768)
		change_scene_to_file("res://scenes/dev/longsword_duel.tscn" if duel else "res://scenes/main.tscn")
		await scene_changed
		for frame in 12:
			await physics_frame
		var player := current_scene.get_node("Player")
		var layer := player.get_node("Inventory")
		var book := layer.get_node("Spellbook") as Control
		var panel := layer.get_node("Panel") as Control
		var bag: PlayerInventory = layer.bag
		var original_mouse := Input.mouse_mode
		_key(KEY_B)
		await process_frame
		_check(paused and layer.opened and book.visible and not player.can_process(), "Book pauses gameplay")
		_check(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE and not layer.get_node("Display").visible, "Book takes focus")
		_check(book.size == Vector2(root.size), "Book fills viewport")
		await _check_catalogue(book, bag)
		_check_bindings(book, bag, duel)
		_click(_center(book, book._inventory_tab_rect(1)))
		_check(paused and panel.visible and panel._tab == 1 and not book.visible, "Book to Armour")
		_click(_center(panel, panel._spellbook_rect()))
		_check(paused and book.visible and not panel.visible, "Armour to book")
		_click(_center(book, book._inventory_tab_rect(0)))
		_check(paused and panel.visible and panel._tab == 0 and not book.visible, "Book to Pack")
		if duel:
			_key(KEY_B)
			_key(KEY_I)
			_check(paused and panel.visible and not book.visible, "Book to inventory via I")
		_check_lock(panel, bag)
		_click(_center(panel, panel._spellbook_rect()))
		_check(paused and book.visible, "Inventory to book")
		_click(_center(book, book._slot_rect(BAR + 9)), MOUSE_BUTTON_RIGHT)
		_check(bag.item(BAR + 9) == "" and bag.quantity("fireball") == 1, "Right click clears spell binding")
		_key(KEY_I)
		_click(_center(panel, panel._slot_rect(0)))
		_key(KEY_0)
		_check(bag.item(BAR + 9) == "longsword", "Item may occupy an explicitly cleared spell slot")
		_key(KEY_B)
		_check(paused and book.visible, "B switches to book without unpausing")
		_key(KEY_ESCAPE)
		_check(not paused and not layer.opened and not book.visible, "Escape closes the book")
		_check(Input.mouse_mode == original_mouse and layer.get_node("Display").visible, "Return cursor and HUD")
		_key(KEY_9)
		_check(player.spells.spell(false) == &"ice_storm", "Book binding equips the correct hand")
		_key(KEY_7)
		_check(player.spells.spell(true) == &"explosion" and player.spells.spell(false) == &"ice_storm",
				"Equipping Explosion preserves the other hand")
		_key(KEY_B)
		_click(_center(book, book._tab_rect(0)))
		if duel:
			_key(KEY_B)
		else:
			_click(_center(book, book.INVENTORY_CLOSE_RECT))
		_check(not paused, "Close book and resume play")
		for frame in 3:
			await process_frame
		_check(not player.spells.casting() and player.spells.spell(false) == &"ice_storm", "Menu clicks leaked into combat")
		if duel:
			_check_permissions(player, book, panel, bag)
	print("Spellbook ", "failed" if _failed else "passed")
	quit(1 if _failed else 0)
