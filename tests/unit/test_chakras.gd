extends TestCase

var database: GameDatabase = FixtureFactory.create_database()


func _sheet(class_id: StringName = &"", policy: ChakraXpPolicy = null) -> CharacterSheet:
	return track(FixtureFactory.create_sheet(database, class_id, policy))


func test_database_has_seven_chakras() -> void:
	var chakras: Array[ChakraDef] = database.get_all_chakras()
	assert_eq(chakras.size(), 7, "seven chakras")
	for chakra in chakras:
		assert_true(database.get_stat(chakra.stat_id) != null, "stat exists for %s" % chakra.id)
		assert_true(database.get_stat(chakra.spell_power_stat_id) != null, "spell power stat for %s" % chakra.id)


func test_cannot_open_without_slot() -> void:
	var sheet := _sheet()
	sheet.add_experience(500) # level 6, plenty of xp
	var result: CheckResult = sheet.open_chakra(&"solar")
	assert_false(result.is_allowed(), "no slot yet")
	assert_true(result.has_reason(ChakraProgression.REASON_NO_FREE_SLOT), "no slot reason")
	assert_false(sheet.is_chakra_open(&"solar"), "not opened")


func test_choose_chakra_with_spendable_pool_policy() -> void:
	var sheet := _sheet()
	sheet.add_experience(900) # level 10, 900 spendable
	assert_eq(sheet.chakras.get_free_slots(), 1, "one slot")
	var opened: Array = []
	sheet.chakras.chakra_opened.connect(func(chakra_id: StringName, chosen: bool) -> void:
		opened.append([chakra_id, chosen]))
	var result: CheckResult = sheet.open_chakra(&"sacral")
	assert_true(result.is_allowed(), "opened: %s" % result)
	assert_true(sheet.is_chakra_open(&"sacral"), "sacral open")
	assert_eq(sheet.progression.spendable_experience, 800, "cost 100 from pool")
	assert_eq(sheet.progression.experience, 900, "level progress untouched")
	assert_eq(sheet.chakras.get_free_slots(), 0, "slot used")
	assert_eq(opened, [[&"sacral", true]], "signal")
	assert_eq(sheet.chakras.opening_history.size(), 1, "history")
	assert_true(sheet.open_chakra(&"solar").has_reason(ChakraProgression.REASON_NO_FREE_SLOT), "second needs level 20")


func test_level_progress_policy() -> void:
	# Warrior favours Root: opening costs 50 instead of 100.
	var sheet := _sheet(&"fixture_warrior", LevelProgressXpPolicy.new())
	sheet.add_experience(900) # exactly level 10: 0 progress into the level
	var denied: CheckResult = sheet.open_chakra(&"root")
	assert_true(denied.has_reason(ChakraProgression.REASON_NOT_ENOUGH_EXPERIENCE), "no progress to spend")
	sheet.add_experience(60) # 60 into level 10
	var result: CheckResult = sheet.open_chakra(&"root")
	assert_true(result.is_allowed(), "opened: %s" % result)
	assert_eq(sheet.progression.experience, 910, "50 taken from level progress")
	assert_eq(sheet.progression.spendable_experience, 960, "pool untouched")
	assert_eq(sheet.get_level(), 10, "level kept")


func test_prerequisites_and_min_level() -> void:
	var throat: ChakraDef = database.get_chakra(&"throat").duplicate()
	throat.prerequisite_chakras = [&"solar", &"heart"]
	throat.min_level = 20
	database.register(throat, true)
	var sheet := _sheet()
	sheet.add_experience(900)
	var result: CheckResult = sheet.chakras.check_can_open(&"throat")
	assert_true(result.has_reason(ChakraProgression.REASON_LEVEL_TOO_LOW), "level")
	var missing: Array[StringName] = []
	for reason in result.reasons:
		if reason["code"] == ChakraProgression.REASON_MISSING_PREREQUISITE:
			missing.append(reason["chakra"])
	assert_eq(missing, [&"solar", &"heart"] as Array[StringName], "both prerequisites reported")
	assert_false(sheet.chakras.get_openable_chakras().has(&"throat"), "not openable")
	assert_true(sheet.chakras.get_openable_chakras().has(&"solar"), "solar openable")


func test_class_starting_chakra_and_favoured_cost() -> void:
	var sheet := _sheet(&"fixture_warrior")
	assert_true(sheet.is_chakra_open(&"solar"), "warrior starts with solar")
	assert_eq(sheet.chakras.get_chosen_chakras().size(), 0, "granted, not chosen")
	assert_eq(sheet.chakras.get_open_cost(&"root"), 50, "favoured: half cost")
	assert_eq(sheet.chakras.get_open_cost(&"sacral"), 100, "unfavoured: full cost")
	sheet.add_experience(900)
	assert_true(sheet.open_chakra(&"root").is_allowed(), "open root")
	assert_eq(sheet.progression.spendable_experience, 850, "paid 50")


func test_granted_chakra_revoked_on_class_change() -> void:
	var sheet := _sheet(&"fixture_warrior")
	sheet.set_character_class(database.get_character_class(&"fixture_wizard"))
	assert_false(sheet.is_chakra_open(&"solar"), "revoked with class")
