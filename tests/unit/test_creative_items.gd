extends TestCase


func test_spawn_commands_bind_without_displacing_spells() -> void:
	var bag := PlayerInventory.new()
	bag.stock()
	for kind in [&"knight", &"skeleton", &"mage", &"knight_archer", &"skeleton_archer", &"soldier", &"aptyne", &"dragon", &"villager"]:
		var id := "spawn_" + String(kind)
		assert_eq(bag.quantity(id), 0)
		assert_true(bag.add(id))
		var index := bag.snapshot("").find_custom(func(slot: Dictionary) -> bool: return slot.get("id", "") == id)
		assert_false(bag.move(index, PlayerInventory.BAR + 4))
		assert_true(bag.move(index, PlayerInventory.SLOTS - 1))
		var shortcut: Dictionary = bag.snapshot("").back()
		assert_eq(shortcut.spawn, kind)
		assert_false(bag.is_spell(PlayerInventory.SLOTS - 1))
		bag.clear_shortcut(PlayerInventory.SLOTS - 1)
		assert_eq(bag.quantity(id), 1)
		assert_true(bag.remove(index))


func test_spawn_faction_labels() -> void:
	for kind in [&"knight", &"knight_archer", &"soldier"]:
		assert_eq(ItemCatalog.faction_name(ItemCatalog.SPAWN_FACTIONS[kind]), "Knight")
	for kind in [&"skeleton", &"skeleton_archer", &"mage", &"aptyne"]:
		assert_eq(ItemCatalog.faction_name(ItemCatalog.SPAWN_FACTIONS[kind]), "Oreum")
	assert_eq(ItemCatalog.faction_name(ItemCatalog.SPAWN_FACTIONS.dragon), "Dragon")
	assert_eq(ItemCatalog.faction_name(ItemCatalog.SPAWN_FACTIONS.villager), "Neutral")
	assert_eq(ItemCatalog.faction_name(&"harbour_guard"), "Harbour Guard")


func test_fighter_armour_swaps_and_unequips_by_slot() -> void:
	var bag := PlayerInventory.new()
	var pieces := ["helm", "cuirass", "greaves", "boots"]
	for armor_set in ["knight", "rust"]:
		for piece in pieces:
			var id: String = armor_set + "_" + piece
			assert_eq(ItemCatalog.ITEMS[id].armor_set, armor_set)
			assert_true(bag.add(id))
		for i in pieces.size():
			assert_true(bag.toggle_armour(i))
			assert_eq(bag.item(PlayerInventory.PACK + i), armor_set + "_" + pieces[i])
	for i in pieces.size():
		assert_eq(bag.item(i), "knight_" + pieces[i])
		assert_true(bag.toggle_armour(PlayerInventory.PACK + i))
		assert_eq(bag.item(PlayerInventory.PACK + i), "")
		assert_eq(bag.quantity("rust_" + pieces[i]), 1)
