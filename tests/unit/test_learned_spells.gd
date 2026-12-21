extends TestCase
## Learned spells share belt controls with physical spell items.

const BAR := PlayerInventory.BAR
const SLOTS := PlayerInventory.SLOTS


func test_grants_need_no_pack_space_or_initial_shortcuts() -> void:
	var bag := PlayerInventory.new()
	for id in ItemCatalog.LEARNED:
		assert_eq(bag.quantity(id), 0)
		assert_false(bag.bind_spell(id, BAR))
		assert_false(bag.add(id))
	bag.stock()
	for i in ItemCatalog.SHORTCUTS.size():
		assert_eq(bag.item(BAR + i), ItemCatalog.SHORTCUTS[i])
	for i in range(BAR + ItemCatalog.SHORTCUTS.size(), SLOTS):
		assert_eq(bag.item(i), "")
	for i in BAR:
		assert_false(bag.item(i) in ItemCatalog.LEARNED)
	for id in ItemCatalog.LEARNED:
		assert_eq(bag.quantity(id), 1)
		assert_false(bag.add(id))
		assert_eq(ItemCatalog.ITEMS[id].default_left, id not in ["spark_lance", "hush", "lightning_bolt"])


func test_learned_spell_binds_once_and_tracks_both_hands() -> void:
	var bag := PlayerInventory.new()
	bag.stock()
	var contents := bag.snapshot("").slice(0, BAR)
	for id in ItemCatalog.LEARNED:
		assert_false(bag.bind_spell(id, BAR - 1))
		assert_false(bag.bind_spell(id, SLOTS))
		for slot in range(BAR, SLOTS):
			assert_true(bag.bind_spell(id, slot))
			if slot > BAR:
				assert_eq(bag.item(slot - 1), "")
			assert_true(bag.is_spell(slot))
			var snapshot: Dictionary = bag.snapshot("", id, id)[slot]
			assert_eq(snapshot.id, id)
			assert_eq(snapshot.count, 1)
			assert_eq(snapshot.hand, "LR")
			assert_true(snapshot.equipped)
		bag.clear_shortcut(SLOTS - 1)
		assert_eq(bag.quantity(id), 1)
	assert_eq(bag.snapshot("").slice(0, BAR), contents)


func test_learned_spells_stay_on_belt_and_block_items_until_cleared() -> void:
	var bag := PlayerInventory.new()
	bag.stock()
	assert_true(bag.bind_spell("brace", BAR + 6))
	assert_true(bag.move(BAR + 6, BAR + 4))
	assert_eq(bag.item(BAR + 6), "fireball")
	assert_true(bag.move(BAR + 4, BAR + 1))
	assert_eq(bag.item(BAR + 4), "")
	assert_eq(bag.quantity("axe"), 1)
	assert_eq(bag.resolve(BAR + 1), -1)
	var before := bag.snapshot("")
	var changes := []
	bag.changed.connect(func(): changes.append(true))
	assert_false(bag.remove(BAR + 1))
	assert_false(bag.toggle_armour(BAR + 1))
	for slot in BAR:
		assert_false(bag.move(BAR + 1, slot))
	assert_false(bag.move(BAR, BAR + 1))
	assert_false(bag.move(0, BAR + 1))
	assert_eq(bag.snapshot(""), before)
	assert_true(changes.is_empty())
	bag.clear_shortcut(BAR + 1)
	assert_true(bag.move(BAR, BAR + 1))
	assert_eq(bag.item(BAR + 1), "longsword")
	assert_eq(bag.quantity("brace"), 1)
