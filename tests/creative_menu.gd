extends SceneTree
## godot --headless --path . -s res://tests/creative_menu.gd
const PLAYER := preload("res://scenes/player/player.tscn")
const BAR := PlayerInventory.BAR
const Catalogue := preload("res://scripts/ui/creative/creative_panel.gd")
const Page := Catalogue.Page

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failed = true
		push_error(message)


func _send(event: InputEvent) -> void:
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _key(key: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = down
		_send(event)


func _click(menu: Control, rect: Rect2) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = menu._offset() + rect.get_center() * menu._scale_factor()
		event.pressed = down
		_send(event)


func _layout(menu: Catalogue) -> void:
	for viewport in [Vector2i(800, 600), Vector2i(1024, 768), Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1080)]:
		root.size = viewport
		await process_frame
		var seen := []
		var list := Rect2(30, 135, 430, 486)
		for page in menu.TABS.size():
			_click(menu, menu.TAB_RECTS[page])
			_check(menu._page == page, "Open " + menu.TABS[page])
			var tiles: Array[Rect2] = []
			for index in menu._pages[page].size():
				var rect := menu._item_rect(page as Page, index)
				if page == Page.SPAWN:
					var kind: StringName = ItemCatalog.ITEMS[menu._pages[page][index]].spawn
					var faction: StringName = ItemCatalog.SPAWN_FACTIONS[kind]
					var badge := ItemCatalog.faction_name(faction).to_upper()
					var width := menu._measure(badge, menu.FACTION_CAPTION)
					_check(width > 0.0 and width < 90, "Faction label fits " + kind)
				_check(list.encloses(rect), "Item stays within the catalogue")
				for tile in tiles:
					_check(not tile.intersects(rect), "Items on the same page must not overlap")
				tiles.append(rect)
				_click(menu, rect)
				var id := menu.selected_item()
				_check(id == menu._pages[page][index] and id not in seen, "Select %s in %s" % [id, viewport])
				seen.append(id)
			await process_frame
		for id in ItemCatalog.ITEMS:
			var available: bool = id not in ItemCatalog.LEARNED and ItemCatalog.ITEMS[id].category != "Key"
			_check((id in seen) == available, "Exclude learned spells and location-specific keys")
		for slot in range(BAR, PlayerInventory.SLOTS):
			var rect := menu._slot_rect(slot)
			_check(not rect.intersects(list) and not rect.intersects(menu.REMOVE), "Belt remains clear of list and actions")


func _run() -> void:
	var normal := PLAYER.instantiate()
	normal.creative_mode = false
	root.add_child(normal)
	await process_frame
	_key(KEY_P)
	_check(not paused and not normal.has_node("Inventory/Creative"), "Selector requires creative mode")
	normal.queue_free()
	await process_frame
	var player := PLAYER.instantiate()
	player.creative_mode = true
	root.add_child(player)
	await process_frame
	var ui := player.get_node("Inventory")
	var menu: Catalogue = ui.creative
	var bag: PlayerInventory = ui.bag
	var mouse := Input.mouse_mode
	_key(KEY_P)
	await process_frame
	_check(menu.visible and paused and not player.can_process(), "P pauses play")
	_check(menu.selected_item() == "spawn_knight", "Default command")
	_key(KEY_TAB)
	_check(menu.selected_item() == "knight_helm", "Tab opens Armour")
	_key(KEY_TAB)
	_check(menu.selected_item() == "longsword", "Tab opens Supplies")
	_key(KEY_TAB)
	_check(menu.selected_item() == "spawn_knight", "Tab wraps to Spawn")
	_key(KEY_5)
	_check(bag.is_spell(BAR + 4) and bag.quantity("spawn_knight") == 0, "Respect locked slots atomically")
	_key(KEY_7)
	_key(KEY_ENTER)
	_check(bag.item(BAR + 6) == "spawn_knight" and bag.quantity("spawn_knight") == 1, "Reusable shortcut")
	_key(KEY_RIGHT)
	_click(menu, menu.ADD)
	_click(menu, menu._slot_rect(BAR + 7))
	_check(bag.item(BAR + 7) == "spawn_skeleton" and bag.quantity("spawn_skeleton") == 1, "Mouse binding")
	_key(KEY_DELETE)
	_check(bag.item(BAR + 7) == "" and bag.quantity("spawn_skeleton") == 0, "Removing command clears shortcut")
	_key(KEY_DOWN)
	_check(menu.selected_item() == "rust_helm", "Keyboard jumps to matching armor")
	_key(KEY_UP)
	_key(KEY_RIGHT)
	_key(KEY_9)
	_check(bag.item(BAR + 8) == "spawn_mage" and bag.quantity("spawn_mage") == 1, "Bind mage command")
	_key(KEY_DELETE)
	_key(KEY_DOWN)
	for id in ["mage_hood", "mage_robes", "mage_skirt", "mage_boots"]:
		_check(menu.selected_item() == id, "Navigate to " + id)
		_key(KEY_ENTER)
		_check(bag.quantity(id) == 1, "Add " + id)
		_key(KEY_DELETE)
		_key(KEY_RIGHT)
	_key(KEY_LEFT)
	_key(KEY_UP)
	_check(menu.selected_item() == "spawn_mage", "Mage boots align with mage command")
	for id in ["spawn_knight_archer", "spawn_skeleton_archer"]:
		_key(KEY_RIGHT)
		_check(menu.selected_item() == id, "Find " + id)
		_key(KEY_0)
		_check(bag.item(BAR + 9) == id and bag.quantity(id) == 1, "Bind " + id)
		_key(KEY_DELETE)
		_key(KEY_DOWN)
		var helm := "knight_helm" if id == "spawn_knight_archer" else "rust_helm"
		_check(menu.selected_item() == helm, "Archers share faction armour")
		_key(KEY_UP)
		_check(menu.selected_item() == id, "Return to archer")
	# Moving sideways from a different set must also find the soldier.
	_key(KEY_DOWN)
	for step in 6:
		_key(KEY_LEFT)
	_check(menu.selected_item() == "soldier_boots", "Wrap around to soldier boots")
	_key(KEY_UP)
	_check(menu.selected_item() == "spawn_soldier", "Soldier gear selects the matching command")
	_key(KEY_RIGHT)
	_check(menu.selected_item() == "spawn_aptyne", "Aptyne follows soldier")
	_key(KEY_8)
	_check(bag.item(BAR + 7) == "spawn_aptyne", "Bind Aptyne")
	_key(KEY_DELETE)
	_key(KEY_DOWN)
	_check(menu.selected_item() == "mage_skirt", "Command without matching armour moves to nearest tile")
	_key(KEY_UP)
	_check(menu.selected_item() == "spawn_mage", "Armour returns to the matching command")
	for step in 5:
		_key(KEY_RIGHT)
	_check(menu.selected_item() == "spawn_ocopton", "Ocopton follows Aptyne")
	_key(KEY_8)
	_check(bag.item(BAR + 7) == "spawn_ocopton", "Bind the Ocopton boss")
	_key(KEY_DELETE)
	_key(KEY_RIGHT)
	_check(menu.selected_item() == "spawn_tiamat", "Tiamat follows Ocopton")
	_key(KEY_8)
	_check(bag.item(BAR + 7) == "spawn_tiamat", "Bind Tiamat")
	_key(KEY_DELETE)
	_key(KEY_RIGHT)
	_check(menu.selected_item() == "spawn_dragon", "Dragon follows Tiamat")
	_key(KEY_8)
	_check(bag.item(BAR + 7) == "spawn_dragon", "Bind red dragon")
	_key(KEY_DELETE)
	_key(KEY_RIGHT)
	_check(menu.selected_item() == "spawn_villager", "Villager follows dragon")
	_key(KEY_8)
	_check(bag.item(BAR + 7) == "spawn_villager", "Bind villager")
	_key(KEY_DELETE)
	_key(KEY_DOWN)
	_check(menu.selected_item() == "villager_tunic", "Villager jumps to the tunic")
	_key(KEY_ENTER)
	_check(bag.quantity("villager_tunic") == 1, "Add the tunic to the pack")
	_key(KEY_DELETE)
	_key(KEY_UP)
	_check(menu.selected_item() == "spawn_villager", "Return from the tunic to the villager")
	_key(KEY_RIGHT)
	_check(menu.selected_item() == "spawn_knight", "Commands wrap after villager")
	_key(KEY_LEFT)
	_check(menu.selected_item() == "spawn_villager", "Left from the first command wraps to villager")
	for step in 5:
		_key(KEY_LEFT)
	_key(KEY_8)
	_check(bag.item(BAR + 7) == "spawn_soldier", "Bind soldier")
	_key(KEY_DELETE)
	_key(KEY_DOWN)
	for id in ["soldier_helm", "soldier_cuirass", "soldier_greaves", "soldier_boots"]:
		_check(menu.selected_item() == id, "Navigate to " + id)
		_key(KEY_ENTER)
		_check(bag.quantity(id) == 1, "Add " + id)
		_key(KEY_DELETE)
		_key(KEY_RIGHT)
	_click(menu, menu.TAB_RECTS[Page.SUPPLIES])
	for id in ["shortsword", "battleaxe", "bow"]:
		_click(menu, menu._item_rect(Page.SUPPLIES, menu._pages[Page.SUPPLIES].find(id)))
		_key(KEY_8)
		_check(bag.item(BAR + 7) == id and bag.quantity(id) == 1, "Bind " + id)
	await _layout(menu)
	_click(menu, menu._item_rect(Page.SUPPLIES, menu._pages[Page.SUPPLIES].find("ice_storm")))
	_click(menu, menu.REMOVE)
	_check(bag.is_spell(BAR + 5) and bag.quantity("ice_storm") == 1, "Removal preserves spell slots")
	# Only the knight command has been added to the initial pack.
	_click(menu, menu.TAB_RECTS[Page.ARMOUR])
	for i in PlayerInventory.PACK - ItemCatalog.STARTER.size() - 1:
		_click(menu, menu._item_rect(Page.ARMOUR, i))
		_key(KEY_ENTER)
		_check(bag.quantity(menu.selected_item()) == 1, "Each armor item can be added separately")
	_click(menu, menu.TAB_RECTS[Page.SPAWN])
	_click(menu, menu._item_rect(Page.SPAWN, 1))
	_key(KEY_8)
	_check(bag.item(BAR + 7) == "bow" and ui._message.contains("full"), "Reject new command in a full bag")
	_key(KEY_LEFT)
	_key(KEY_0)
	_check(bag.item(BAR + 9) == "spawn_knight", "Reassign owned command while full")
	_click(menu, menu.CLEAR)
	_check(menu._confirm_clear, "Confirm fighter removal")
	_click(menu, menu.TAB_RECTS[Page.SUPPLIES])
	_check(not menu._confirm_clear and menu.selected_item() == "ice_storm", "Switching pages cancels clear and restores selection")
	_click(menu, menu.CLEAR)
	_key(KEY_X)
	_check(not menu._confirm_clear and not ui._message.is_empty(), "Clear gives feedback")
	_click(menu, menu.INVENTORY)
	_check(paused and ui.panel.visible and not menu.visible, "Open pack from selector")
	_key(KEY_P)
	_key(KEY_B)
	_check(paused and ui.book.visible and not menu.visible, "Spellbook switches directly")
	_key(KEY_M)
	_key(KEY_P)
	_check(paused and menu.visible and not ui.map.expanded, "Selector replaces map")
	_key(KEY_ESCAPE)
	_check(not paused and ui.panel.visible and Input.mouse_mode == mouse, "Esc restores gameplay")
	_key(KEY_P)
	_click(menu, menu.CLOSE)
	_check(not paused and not menu.visible and Input.mouse_mode == mouse, "Close button restores gameplay")
	print("Creative menu ", "failed" if _failed else "passed")
	quit(1 if _failed else 0)
