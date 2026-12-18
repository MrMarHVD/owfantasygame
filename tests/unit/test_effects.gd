extends TestCase

var database: GameDatabase = FixtureFactory.create_database()


func _sheet() -> CharacterSheet:
	return track(FixtureFactory.create_sheet(database))


func test_duration_modifier_applies_and_expires() -> void:
	var sheet := _sheet()
	var haste: EffectDef = database.get_effect(&"fixture_haste")
	sheet.apply_effect(haste)
	assert_near(sheet.get_stat(&"move_speed"), 1.2, "hasted")
	sheet.effects.tick(9.5)
	assert_true(sheet.effects.has_effect(haste), "still active at 9.5 s")
	sheet.effects.tick(0.5)
	assert_false(sheet.effects.has_effect(haste), "expired at 10 s")
	assert_near(sheet.get_stat(&"move_speed"), 1.0, "speed restored")


func test_refresh_resets_duration() -> void:
	var sheet := _sheet()
	var haste: EffectDef = database.get_effect(&"fixture_haste")
	sheet.apply_effect(haste)
	sheet.effects.tick(8.0)
	sheet.apply_effect(haste)
	assert_eq(sheet.effects.get_active_effects().size(), 1, "single instance")
	sheet.effects.tick(8.0)
	assert_true(sheet.effects.has_effect(haste), "refreshed")
	assert_near(sheet.get_stat(&"move_speed"), 1.2, "not doubled")


func test_periodic_ticks_exact_count() -> void:
	var sheet := _sheet()
	var poison: EffectDef = database.get_effect(&"fixture_poison")
	sheet.apply_effect(poison)
	for step in 30:
		sheet.effects.tick(0.25) # 7.5 s total; effect lasts 5 s
	assert_near(sheet.get_stat(&"hp"), 1000.0 - 5 * 3.0, "5 ticks of 3 damage")
	assert_false(sheet.effects.has_effect(poison), "expired")


func test_stacking_scales_and_caps() -> void:
	var sheet := _sheet()
	var poison: EffectDef = database.get_effect(&"fixture_poison")
	for application in 5:
		sheet.apply_effect(poison)
	var active: ActiveEffect = sheet.effects.find_effect(poison)
	assert_eq(active.stacks, 3, "capped at max_stacks")
	sheet.effects.tick(1.0)
	assert_near(sheet.get_stat(&"hp"), 991.0, "3 stacks × 3 damage")


func test_independent_and_ignore_policies() -> void:
	var sheet := _sheet()
	var independent: EffectDef = database.get_effect(&"fixture_haste").duplicate()
	independent.stacking = EffectDef.StackingPolicy.INDEPENDENT
	sheet.apply_effect(independent)
	sheet.apply_effect(independent)
	assert_eq(sheet.effects.get_active_effects().size(), 2, "two instances")
	assert_near(sheet.get_stat(&"move_speed"), 1.4, "both apply")

	var ignored: EffectDef = database.get_effect(&"fixture_haste").duplicate()
	ignored.stacking = EffectDef.StackingPolicy.IGNORE
	var first: ActiveEffect = sheet.apply_effect(ignored)
	sheet.effects.tick(5.0)
	sheet.apply_effect(ignored)
	assert_near(first.remaining_time, 5.0, "duration not refreshed")


func test_instant_effect_and_magnitude() -> void:
	var sheet := _sheet()
	sheet.stats.set_base_value(&"hp", 20.0)
	var result: ActiveEffect = sheet.apply_effect(database.get_effect(&"fixture_heal"), null, 2.0)
	assert_true(result == null, "instant effects leave no instance")
	assert_near(sheet.get_stat(&"hp"), 80.0, "heal 30 × magnitude 2")


func test_tags_granted_and_blocking() -> void:
	var sheet := _sheet()
	var silence: EffectDef = database.get_effect(&"fixture_silence")
	sheet.apply_effect(silence)
	assert_true(sheet.tags.has_tag(FixtureFactory.SILENCED_TAG), "tag granted")
	var blocked: EffectDef = database.get_effect(&"fixture_haste").duplicate()
	blocked.blocked_by_tags = [FixtureFactory.SILENCED_TAG]
	assert_true(sheet.apply_effect(blocked) == null, "blocked by tag")
	sheet.effects.tick(3.0)
	assert_false(sheet.tags.has_tag(FixtureFactory.SILENCED_TAG), "tag removed on expiry")


func test_infinite_effect_until_removed() -> void:
	var sheet := _sheet()
	var aura: EffectDef = database.get_effect(&"fixture_haste").duplicate()
	aura.duration_policy = EffectDef.DurationPolicy.INFINITE
	var active: ActiveEffect = sheet.apply_effect(aura, &"amulet")
	sheet.effects.tick(1000.0)
	assert_true(sheet.effects.has_effect(aura), "still active")
	sheet.effects.remove_effects_from_instigator(&"amulet")
	assert_false(sheet.effects.has_effect(aura), "removed by instigator")
	assert_near(sheet.get_stat(&"move_speed"), 1.0, "speed restored")
	assert_true(active != null, "instance returned")
