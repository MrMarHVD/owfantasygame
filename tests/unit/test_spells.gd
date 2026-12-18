extends TestCase

var database: GameDatabase = FixtureFactory.create_database()


func _sheet(class_id: StringName) -> CharacterSheet:
	return track(FixtureFactory.create_sheet(database, class_id))


func test_tier_requires_class_allowance_and_level() -> void:
	var wizard := _sheet(&"fixture_wizard")
	var warrior := _sheet(&"fixture_warrior")
	# Tier 3 requires level 20.
	var low_level: CheckResult = wizard.check_tier_access(3)
	assert_eq(low_level.get_reason_codes(), [SpellAccess.REASON_LEVEL_TOO_LOW] as Array[StringName], "wizard: level only")
	wizard.progression.set_level(20)
	assert_true(wizard.check_tier_access(3).is_allowed(), "wizard level 20: tier 3")

	warrior.progression.set_level(30)
	var denied: CheckResult = warrior.check_tier_access(3)
	assert_eq(denied.get_reason_codes(), [SpellAccess.REASON_TIER_NOT_ALLOWED_BY_CLASS] as Array[StringName], "warrior: class only")
	assert_true(warrior.check_tier_access(1).is_allowed(), "warrior tier 1")


func test_both_reasons_reported() -> void:
	var warrior := _sheet(&"fixture_warrior")
	var result: CheckResult = warrior.check_tier_access(4)
	assert_true(result.has_reason(SpellAccess.REASON_TIER_NOT_ALLOWED_BY_CLASS), "class reason")
	assert_true(result.has_reason(SpellAccess.REASON_LEVEL_TOO_LOW), "level reason")


func test_favour_tier_cap_bonus_within_chakra() -> void:
	var warrior := _sheet(&"fixture_warrior")
	warrior.progression.set_level(10)
	assert_false(warrior.check_tier_access(2).is_allowed(), "tier 2 generally denied")
	assert_true(warrior.check_tier_access(2, &"solar").is_allowed(), "tier 2 allowed for favoured solar")
	assert_eq(SpellAccess.get_accessible_tier_indices(warrior, &"solar"), [1, 2] as Array[int], "solar tiers")


func test_no_class_cannot_access_tiers() -> void:
	var classless := _sheet(&"")
	assert_true(classless.check_tier_access(1).has_reason(SpellAccess.REASON_NO_CLASS), "no class")


func test_spell_castability_reasons() -> void:
	var wizard := _sheet(&"fixture_wizard")
	var meteor: SpellDef = database.get_spell(&"fixture_meteor")
	var result: CheckResult = wizard.check_spell(meteor)
	assert_true(result.has_reason(SpellAccess.REASON_CHAKRA_NOT_OPEN), "chakra closed")
	assert_true(result.has_reason(SpellAccess.REASON_LEVEL_TOO_LOW), "tier level")
	assert_false(result.has_reason(SpellAccess.REASON_INSUFFICIENT_RESOURCE), "mana ok (150)")
	wizard.stats.set_base_value(&"mana", 10.0)
	assert_true(wizard.check_spell(meteor).has_reason(SpellAccess.REASON_INSUFFICIENT_RESOURCE), "mana low")
	assert_false(wizard.check_spell(meteor, false).has_reason(SpellAccess.REASON_INSUFFICIENT_RESOURCE), "costs skipped")

	wizard.progression.set_level(20)
	wizard.stats.refill_resource_pools()
	assert_true(wizard.open_chakra(&"solar").is_allowed(), "open solar")
	assert_true(wizard.check_spell(meteor).is_allowed(), "castable now")


func test_blocked_by_tag() -> void:
	var warrior := _sheet(&"fixture_warrior")
	warrior.chakras.grant_chakra(&"root", &"test")
	var ward: SpellDef = database.get_spell(&"fixture_ward")
	assert_true(warrior.check_spell(ward).is_allowed(), "ward castable")
	warrior.apply_effect(database.get_effect(&"fixture_silence"))
	assert_true(warrior.check_spell(ward).has_reason(SpellAccess.REASON_BLOCKED_BY_TAG), "silenced")


func test_cast_pays_cost_and_applies_effects() -> void:
	var warrior := _sheet(&"fixture_warrior")
	var target := _sheet(&"fixture_wizard")
	var firebolt: SpellDef = database.get_spell(&"fixture_firebolt")
	var result: CheckResult = warrior.cast_spell(firebolt, target)
	assert_true(result.is_allowed(), "cast: %s" % result)
	assert_near(warrior.get_stat(&"mana"), 80.0, "paid 20 mana")
	# Warrior favours Solar: +25 % solar spell power -> 10 × 1.25 damage.
	assert_near(target.get_stat(&"hp"), 980.0 - 12.5, "favoured damage")


func test_favoured_chakra_bonus_applied() -> void:
	var warrior := _sheet(&"fixture_warrior")
	var wizard := _sheet(&"fixture_wizard")
	var firebolt: SpellDef = database.get_spell(&"fixture_firebolt")
	assert_near(warrior.get_stat(&"solar_spell_power"), 1.25, "warrior solar power")
	assert_near(SpellCaster.get_spell_magnitude(warrior, firebolt), 1.25, "warrior magnitude")
	assert_near(SpellCaster.get_spell_magnitude(wizard, firebolt), 1.0, "wizard magnitude")
	assert_true(warrior.character_class.is_favoured(&"solar"), "favoured")
	assert_false(wizard.character_class.is_favoured(&"solar"), "not favoured")


func test_failed_cast_changes_nothing() -> void:
	var wizard := _sheet(&"fixture_wizard")
	var firebolt: SpellDef = database.get_spell(&"fixture_firebolt")
	var result: CheckResult = wizard.cast_spell(firebolt, wizard)
	assert_false(result.is_allowed(), "solar closed")
	assert_near(wizard.get_stat(&"mana"), 150.0, "no mana spent")
