extends TestCase

const Pages := preload("res://scripts/ui/spellbook/spellbook_pages.gd")
const CHAKRAS := [&"root", &"sacral", &"solar", &"heart", &"throat", &"brow"]
const SOLAR := 2

var database := FixtureFactory.create_database()
var bag := PlayerInventory.new()


func _entry(tier: Dictionary, id: String) -> Dictionary:
	for spell in tier.spells:
		if spell.id == id:
			return spell
	failures.append("Missing %s from %s" % [id, tier.label])
	return {"available": false, "reason": "", "mana": -1}


## Never mutate the ResourceLoader cache shared with other tests.
func _move_to_tier(id: StringName, tier: int) -> SpellDef:
	var spell: SpellDef = database.get_spell(id).duplicate()
	spell.tier_index = tier
	database.register(spell, true)
	return spell


func test_book_has_six_chakras_and_reserves_crown() -> void:
	var sheet: CharacterSheet = track(FixtureFactory.create_sheet(database))
	bag.stock()
	var pages := Pages.build(sheet, bag)
	assert_eq(pages.size(), CHAKRAS.size())
	assert_true(database.get_chakra(&"crown") != null, "Crown remains available to progression")
	if pages.size() != CHAKRAS.size():
		return
	for i in pages.size():
		assert_eq(pages[i].id, CHAKRAS[i])
		assert_eq(pages[i].tiers.size(), 3)
		for j in pages[i].tiers.size():
			for entry in pages[i].tiers[j].spells:
				var spell := database.get_spell(entry.id)
				assert_eq(spell.chakra_id, pages[i].id)
				assert_eq(spell.tier_index, j + 1)
	var basic: Dictionary = pages[SOLAR].tiers[0]
	assert_true(_entry(basic, "fireball").available)
	assert_true(_entry(basic, "ice_storm").available)
	assert_true(_entry(basic, "lightning_bolt").available)
	assert_true(_entry(basic, "explosion").available)
	assert_false(sheet.is_chakra_open(&"solar"), "Reading the book must not unlock Solar")


func test_binding_requires_ownership_but_ignores_current_mana() -> void:
	var sheet: CharacterSheet = track(FixtureFactory.create_sheet(database))
	var spell := database.get_spell(&"fireball")
	assert_false(Pages.binding_error(sheet, bag, spell).is_empty())
	assert_false(_entry(Pages.build(sheet, bag)[SOLAR].tiers[0], "fireball").available)
	assert_true(bag.add("fireball"))
	for mana in [0.0, 100.0]:
		sheet.stats.set_base_value(&"mana", mana)
		assert_eq(Pages.binding_error(sheet, bag, spell), "")
		var entry := _entry(Pages.build(sheet, bag)[SOLAR].tiers[0], "fireball")
		assert_true(entry.available)
		assert_eq(entry.mana, int(spell.costs[&"mana"]))
		assert_near(sheet.get_stat(&"mana"), mana)


func test_favour_raises_only_the_matching_tier_cap() -> void:
	var sheet: CharacterSheet = track(FixtureFactory.create_sheet(database, &"fixture_warrior"))
	bag.stock()
	var fire := _move_to_tier(&"fireball", 2)
	var ice := _move_to_tier(&"ice_storm", 3)
	assert_eq(Pages.binding_error(sheet, bag, fire), "Level 10 required")
	sheet.add_experience(1900)
	var pages := Pages.build(sheet, bag)
	assert_eq(pages[0].tiers[1].status, "Class restricted")
	assert_true(_entry(pages[SOLAR].tiers[1], "fireball").available)
	assert_eq(pages[SOLAR].tiers[2].status, "Class restricted")
	assert_eq(_entry(pages[SOLAR].tiers[2], "ice_storm").reason, "Class restricted")
	assert_eq(Pages.binding_error(sheet, bag, ice), "Class restricted")
	sheet.set_character_class(database.get_character_class(&"fixture_wizard"))
	assert_true(_entry(Pages.build(sheet, bag)[SOLAR].tiers[2], "ice_storm").available)
