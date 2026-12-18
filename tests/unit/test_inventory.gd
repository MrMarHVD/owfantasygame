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
