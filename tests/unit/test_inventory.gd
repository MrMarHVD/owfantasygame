extends TestCase


func _sample() -> PlayerInventory:
	var bag := PlayerInventory.new()
	for id in ["longsword", "axe", "apple", "tonic", "hide", "wood", "helm", "cuirass", "greaves", "boots"]:
		bag.add(id, {"apple": 4, "tonic": 2, "hide": 3, "wood": 8}.get(id, 1))
	for index in 4:
		bag.move(index, 28 + index)
	return bag


func test_pack_overflow_preserves_contents() -> void:
	var bag := PlayerInventory.new()
	assert_true(bag.add("apple", 239))
	assert_false(bag.add("apple", 2))
	assert_eq(bag.quantity("apple"), 239)
	assert_true(bag.add("apple"))
	assert_false(bag.add("wood"))
	assert_false(bag.remove(0, 11))
	assert_false(bag.add("unknown"))


func test_armour_slot_validation_and_unequip() -> void:
	var bag := _sample()
	for i in 4:
		assert_true(bag.toggle_armour(6 + i))
		assert_false(bag.move(i, 24 + i))
		assert_false(bag.move(24 + i, 24 + (i + 1) % 4))
		assert_true(bag.snapshot("")[24 + i].equipped)
	assert_true(bag.add("wood", 372))
	assert_false(bag.toggle_armour(24))
	assert_eq(bag.item(24), "helm")
	assert_true(bag.remove(4, 3))
	assert_true(bag.toggle_armour(24))
	assert_eq(bag.item(4), "helm")


func test_shortcuts_follow_real_items() -> void:
	var bag := _sample()
	assert_true(bag.move(28, 29))
	assert_eq(bag.item(28), "axe")
	assert_true(bag.move(2, 37))
	assert_eq(bag.item(30), "")
	assert_true(bag.move(2, 14))
	assert_true(bag.remove(37, 4))
	assert_eq(bag.item(37), "")
	assert_eq(bag.item(14), "")
	assert_true(bag.move(6, 37))
	assert_true(bag.toggle_armour(37))
	assert_eq(bag.item(24), "helm")
	assert_true(bag.toggle_armour(37))
	assert_eq(bag.item(24), "")
	bag.clear_shortcut(37)
	assert_eq(bag.quantity("helm"), 1)


func test_stack_merge() -> void:
	var bag := PlayerInventory.new()
	bag.add("tonic", 8)
	bag.remove(0, 2)
	assert_true(bag.move(0, 1))
	assert_eq(bag.snapshot("")[1].count, 5)
	assert_eq(bag.snapshot("")[0].count, 1)
	assert_false(bag.move(0, 1))
	assert_false(bag.move(0, -1))
	assert_false(bag.move(39, 3))


func test_spellbook_binds_owned_spells_to_all_ten_shortcuts() -> void:
	var bag := PlayerInventory.new()
	bag.stock()
	var contents := bag.snapshot("").slice(0, PlayerInventory.BAR)
	var previous := PlayerInventory.BAR + 4
	for index in range(PlayerInventory.BAR, PlayerInventory.SLOTS):
		assert_true(bag.bind_spell("fireball", index))
		assert_eq(bag.item(previous), "")
		assert_eq(bag.item(index), "fireball")
		assert_eq(bag.snapshot("", &"fireball")[index].hand, "L")
		previous = index
	assert_eq(bag.snapshot("").slice(0, PlayerInventory.BAR), contents)
	assert_true(bag.remove(previous))
	assert_eq(bag.item(previous), "")


func test_spellbook_rejects_unknown_unowned_and_invalid_bindings() -> void:
	var bag := _sample()
	bag.add("fireball")
	var before := bag.snapshot("")
	for id in ["", "unknown", "apple", "ice_storm"]:
		assert_false(bag.bind_spell(id, PlayerInventory.BAR))
	for index in [-1, 0, PlayerInventory.BAR - 1, PlayerInventory.SLOTS]:
		assert_false(bag.bind_spell("fireball", index))
	assert_eq(bag.snapshot(""), before)


func test_spell_shortcut_blocks_items_until_cleared() -> void:
	var bag := PlayerInventory.new()
	bag.stock()
	var item := PlayerInventory.BAR
	var spell := PlayerInventory.BAR + 4
	var before := bag.snapshot("")
	var notices := []
	bag.changed.connect(func(): notices.append(true))
	assert_false(bag.move(bag.resolve(item), spell))
	assert_false(bag.move(item, spell))
	assert_eq(bag.snapshot(""), before)
	assert_true(notices.is_empty())
	bag.clear_shortcut(spell)
	assert_true(bag.move(item, spell))
	assert_eq(bag.item(spell), "longsword")
	assert_eq(bag.quantity("fireball"), 1)


func test_shortcut_swaps_cannot_backfill_a_spell_with_an_item() -> void:
	var bag := PlayerInventory.new()
	bag.stock()
	var fire := PlayerInventory.BAR + 4
	var ice := PlayerInventory.BAR + 5
	assert_true(bag.move(fire, ice))
	assert_eq(bag.item(fire), "ice_storm")
	assert_eq(bag.item(ice), "fireball")
	assert_true(bag.move(ice, PlayerInventory.BAR))
	assert_eq(bag.item(PlayerInventory.BAR), "fireball")
	assert_eq(bag.item(ice), "")
	assert_eq(bag.quantity("longsword"), 1)
	assert_eq(bag.quantity("fireball"), 1)
